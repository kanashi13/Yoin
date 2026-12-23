//! Engine abstraction. The UI/core never talks to a concrete ASR directly.
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

pub mod json;
#[cfg(feature = "tinyasr")]
pub mod tinyasr_backend;

/// Required input format: mono, 16 kHz, f32 in [-1, 1].
pub const SAMPLE_RATE: u32 = 16_000;

#[derive(Debug, thiserror::Error)]
pub enum EngineError {
    #[error("engine not available: {0}")]
    Unavailable(String),
    #[error("model error: {0}")]
    Model(String),
    #[error("engine returned invalid data: {0}")]
    Protocol(String),
    #[error("cancelled")]
    Cancelled,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Word {
    pub text: String,
    pub start_ms: u64,
    pub end_ms: u64,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Segment {
    pub start_ms: u64,
    pub end_ms: u64,
    pub text: String,
    pub words: Vec<Word>,
}

/// Events the UI receives from a stream.
#[derive(Debug, Clone, PartialEq)]
pub enum Event {
    /// Words not final yet; replaces the previous partial.
    Partial(String),
    /// Final words, appended.
    Final(Segment),
    /// At finish (when a paragraph model is set): replaces all committed text of the session.
    Replace(Vec<Segment>),
    Language(String),
    Progress {
        done_ms: u64,
        total_ms: u64,
    },
    Error(String),
}

/// Cooperative cancellation token (one per job).
#[derive(Clone, Default)]
pub struct CancelToken(Arc<AtomicBool>);

impl CancelToken {
    pub fn new() -> Self {
        Self::default()
    }
    pub fn cancel(&self) {
        self.0.store(true, Ordering::SeqCst);
    }
    pub fn is_cancelled(&self) -> bool {
        self.0.load(Ordering::SeqCst)
    }
}

/// Live streaming session (greedy decoding).
pub trait StreamSession {
    /// Feed 16 kHz mono f32 samples (any length); returns events produced so far.
    fn feed(&mut self, samples: &[f32]) -> Result<Vec<Event>, EngineError>;
    /// Flush the tail and finish.
    fn finish(&mut self) -> Result<Vec<Event>, EngineError>;
}

pub trait SttEngine {
    fn name(&self) -> &str;

    /// Full pass over one piece of audio (beam 4). Timestamps are shifted by `offset_ms`.
    fn transcribe_chunk(
        &mut self,
        samples: &[f32],
        offset_ms: u64,
        cancel: &CancelToken,
    ) -> Result<Vec<Segment>, EngineError>;

    /// Whole recording, full-context pass. `on_progress(done_ms, total_ms)`.
    /// Default: fixed 30 s pieces. Real engines may override with their own VAD-aware sliding window.
    fn transcribe_file(
        &mut self,
        samples: &[f32],
        cancel: &CancelToken,
        on_progress: &mut dyn FnMut(u64, u64),
    ) -> Result<Vec<Segment>, EngineError> {
        let total_ms = samples.len() as u64 * 1000 / SAMPLE_RATE as u64;
        let piece = 30 * SAMPLE_RATE as usize;
        let mut out = Vec::new();
        let mut offset_ms = 0u64;
        for chunk in samples.chunks(piece) {
            if cancel.is_cancelled() {
                return Err(EngineError::Cancelled);
            }
            out.extend(self.transcribe_chunk(chunk, offset_ms, cancel)?);
            offset_ms += chunk.len() as u64 * 1000 / SAMPLE_RATE as u64;
            on_progress(offset_ms.min(total_ms), total_ms);
        }
        Ok(out)
    }

    /// Event-oriented file transcription. Engines with incremental output should override this.
    /// The default preserves compatibility with engines that only return a Vec of final segments.
    fn transcribe_file_streaming(
        &mut self,
        samples: &[f32],
        cancel: &CancelToken,
        on_event: &mut dyn FnMut(Event),
    ) -> Result<(), EngineError> {
        let segments = {
            let mut progress = |done_ms, total_ms| {
                on_event(Event::Progress { done_ms, total_ms });
            };
            self.transcribe_file(samples, cancel, &mut progress)?
        };
        for segment in segments {
            on_event(Event::Final(segment));
        }
        Ok(())
    }

    fn start_stream(&mut self) -> Result<Box<dyn StreamSession + '_>, EngineError>;
}

/// Deterministic fake engine for tests and for running the pipeline without a model.
pub struct MockEngine;

impl SttEngine for MockEngine {
    fn name(&self) -> &str {
        "mock"
    }

    fn transcribe_chunk(
        &mut self,
        samples: &[f32],
        offset_ms: u64,
        cancel: &CancelToken,
    ) -> Result<Vec<Segment>, EngineError> {
        if cancel.is_cancelled() {
            return Err(EngineError::Cancelled);
        }
        let dur = samples.len() as u64 * 1000 / SAMPLE_RATE as u64;
        Ok(vec![Segment {
            start_ms: offset_ms,
            end_ms: offset_ms + dur,
            text: format!("[mock {} ms]", dur),
            words: vec![],
        }])
    }

    fn start_stream(&mut self) -> Result<Box<dyn StreamSession + '_>, EngineError> {
        Ok(Box::new(MockStream { n: 0 }))
    }
}

struct MockStream {
    n: usize,
}

impl StreamSession for MockStream {
    fn feed(&mut self, samples: &[f32]) -> Result<Vec<Event>, EngineError> {
        self.n += samples.len();
        Ok(vec![Event::Partial(format!("[mock {} samples]", self.n))])
    }

    fn finish(&mut self) -> Result<Vec<Event>, EngineError> {
        Ok(vec![Event::Final(Segment {
            start_ms: 0,
            end_ms: self.n as u64 * 1000 / SAMPLE_RATE as u64,
            text: "[mock final]".into(),
            words: vec![],
        })])
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn mock_respects_cancel() {
        let token = CancelToken::new();
        token.cancel();
        assert!(matches!(
            MockEngine.transcribe_chunk(&[0.0; 160], 0, &token),
            Err(EngineError::Cancelled)
        ));
    }

    #[test]
    fn default_transcribe_file_reports_progress() {
        let mut last = (0, 0);
        let segments = MockEngine
            .transcribe_file(&vec![0.0; 16_000 * 70], &CancelToken::new(), &mut |d, t| {
                last = (d, t)
            })
            .unwrap();
        assert_eq!(segments.len(), 3);
        assert_eq!(last, (70_000, 70_000));
    }

    #[test]
    fn default_streaming_emits_final_segments_and_progress() {
        let mut events = Vec::new();
        MockEngine
            .transcribe_file_streaming(&vec![0.0; 16_000], &CancelToken::new(), &mut |event| {
                events.push(event)
            })
            .unwrap();
        assert!(events.iter().any(|e| matches!(e, Event::Progress { .. })));
        assert!(events.iter().any(|e| matches!(e, Event::Final(_))));
    }
}
