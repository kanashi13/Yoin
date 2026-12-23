//! tinyasr backend over its C API (include/tinyasr.h). All unsafe code lives in this file.
//! Model files: recognizer .tzf must be UNCOMPRESSED and silero_vad.onnx is required.
use std::ffi::{c_char, c_int, CStr, CString};
use std::marker::PhantomData;
use std::path::Path;
use std::ptr;

use crate::json::{parse_file_pieces, parse_session_events};
use crate::{CancelToken, EngineError, Event, Segment, StreamSession, SttEngine, SAMPLE_RATE};

#[repr(C)]
struct RawModels {
    _p: [u8; 0],
}
#[repr(C)]
struct RawSession {
    _p: [u8; 0],
}
#[repr(C)]
struct RawFile {
    _p: [u8; 0],
}

extern "C" {
    fn tinyasr_load_file(
        asr: *const c_char,
        vad: *const c_char,
        err: *mut c_char,
        err_len: usize,
    ) -> *mut RawModels;
    fn tinyasr_free(m: *mut RawModels);
    fn tinyasr_chunk_ms(m: *const RawModels) -> u32;
    fn tinyasr_set_threads(m: *mut RawModels, threads: u32);

    fn tinyasr_session_new(
        m: *const RawModels,
        langs: *const c_char,
        start_lang: *const c_char,
        clock: Option<extern "C" fn() -> f64>,
        beam: u32,
        low_cpu: c_int,
    ) -> *mut RawSession;
    fn tinyasr_session_push(s: *mut RawSession, pcm: *const f32, n: usize) -> *const c_char;
    fn tinyasr_session_finish(s: *mut RawSession) -> *const c_char;
    fn tinyasr_session_free(s: *mut RawSession);

    fn tinyasr_file_new(m: *const RawModels, langs: *const c_char, beam: u32) -> *mut RawFile;
    fn tinyasr_file_push(f: *mut RawFile, pcm: *const f32, n: usize);
    fn tinyasr_file_finish(f: *mut RawFile);
    fn tinyasr_file_next(f: *mut RawFile) -> *const c_char;
    fn tinyasr_file_progress(f: *const RawFile) -> f32;
    fn tinyasr_file_position(f: *const RawFile) -> f32;
    fn tinyasr_file_free(f: *mut RawFile);
}

fn c_path(path: &Path) -> Result<CString, EngineError> {
    CString::new(path.to_string_lossy().as_bytes())
        .map_err(|_| EngineError::Model("path contains NUL".into()))
}

/// Copies a returned string (valid only until the next call on that object).
unsafe fn take(ptr: *const c_char) -> Option<String> {
    if ptr.is_null() {
        None
    } else {
        Some(CStr::from_ptr(ptr).to_string_lossy().into_owned())
    }
}

pub struct TinyAsrEngine {
    models: *mut RawModels,
    langs: Option<CString>,
    chunk_ms: u32,
}

// The models object may move to a worker thread. It is not accessed concurrently through this engine.
unsafe impl Send for TinyAsrEngine {}

impl TinyAsrEngine {
    /// `asr_tzf`: uncompressed recognizer model; `vad_onnx`: Silero VAD v5 or v6.
    pub fn load(asr_tzf: &Path, vad_onnx: &Path) -> Result<Self, EngineError> {
        let (asr, vad) = (c_path(asr_tzf)?, c_path(vad_onnx)?);
        let mut err = vec![0 as c_char; 512];
        let models =
            unsafe { tinyasr_load_file(asr.as_ptr(), vad.as_ptr(), err.as_mut_ptr(), err.len()) };
        if models.is_null() {
            let message = unsafe { CStr::from_ptr(err.as_ptr()) }
                .to_string_lossy()
                .into_owned();
            return Err(EngineError::Model(if message.is_empty() {
                "load failed".into()
            } else {
                message
            }));
        }

        // Configure the model before creating any file/session objects.
        let threads = std::thread::available_parallelism()
            .map(|n| (n.get() as u32 / 2).max(1))
            .unwrap_or(1);
        unsafe { tinyasr_set_threads(models, threads) };
        let chunk_ms = unsafe { tinyasr_chunk_ms(models) };
        Ok(Self {
            models,
            langs: None,
            chunk_ms,
        })
    }

    /// Restrict recognition languages, e.g. "fa" or "fa,en". None means all model languages.
    pub fn set_languages(&mut self, languages: Option<&str>) {
        self.langs = languages.and_then(|value| CString::new(value).ok());
    }

    pub fn chunk_ms(&self) -> u32 {
        self.chunk_ms
    }

    fn langs_ptr(&self) -> *const c_char {
        self.langs
            .as_ref()
            .map_or(ptr::null(), |value| value.as_ptr())
    }

    fn drain_each(job: &FileJob, on_segment: &mut dyn FnMut(Segment)) -> Result<(), EngineError> {
        while let Some(json) = unsafe { take(tinyasr_file_next(job.0)) } {
            for segment in parse_file_pieces(&json)? {
                on_segment(segment);
            }
        }
        Ok(())
    }

    fn transcribe_file_events(
        &mut self,
        samples: &[f32],
        cancel: &CancelToken,
        on_event: &mut dyn FnMut(Event),
    ) -> Result<(), EngineError> {
        if cancel.is_cancelled() {
            return Err(EngineError::Cancelled);
        }

        let raw = unsafe { tinyasr_file_new(self.models, self.langs_ptr(), 0) };
        if raw.is_null() {
            return Err(EngineError::Unavailable(
                "tinyasr_file_new returned NULL".into(),
            ));
        }
        let job = FileJob(raw);
        let total_ms = samples.len() as u64 * 1000 / SAMPLE_RATE as u64;

        // TinyASR accepts arbitrary input chunk lengths. One-second pushes give the host
        // regular cancellation points while preserving TinyASR's own VAD/sliding-window logic.
        for block in samples.chunks(SAMPLE_RATE as usize) {
            if cancel.is_cancelled() {
                return Err(EngineError::Cancelled);
            }
            unsafe { tinyasr_file_push(job.0, block.as_ptr(), block.len()) };

            Self::drain_each(&job, &mut |segment| on_event(Event::Final(segment)))?;

            // Header contract: progress is the fraction of audio pushed so far (0..1).
            // It is not a prediction of the decoder's remaining compute time.
            let fraction = unsafe { tinyasr_file_progress(job.0) };
            let fraction = if fraction.is_finite() {
                fraction.clamp(0.0, 1.0)
            } else {
                0.0
            };
            let done_ms = (fraction as f64 * total_ms as f64).round() as u64;
            on_event(Event::Progress { done_ms, total_ms });
        }

        if cancel.is_cancelled() {
            return Err(EngineError::Cancelled);
        }
        unsafe { tinyasr_file_finish(job.0) };
        Self::drain_each(&job, &mut |segment| on_event(Event::Final(segment)))?;
        on_event(Event::Progress {
            done_ms: total_ms,
            total_ms,
        });
        Ok(())
    }
}

impl Drop for TinyAsrEngine {
    fn drop(&mut self) {
        unsafe { tinyasr_free(self.models) }
    }
}

struct FileJob(*mut RawFile);
impl Drop for FileJob {
    fn drop(&mut self) {
        unsafe { tinyasr_file_free(self.0) }
    }
}

struct LiveSession<'a> {
    raw: *mut RawSession,
    _engine: PhantomData<&'a mut TinyAsrEngine>,
}

impl StreamSession for LiveSession<'_> {
    fn feed(&mut self, samples: &[f32]) -> Result<Vec<Event>, EngineError> {
        let json = unsafe {
            take(tinyasr_session_push(
                self.raw,
                samples.as_ptr(),
                samples.len(),
            ))
        };
        json.map_or(Ok(vec![]), |value| parse_session_events(&value))
    }

    fn finish(&mut self) -> Result<Vec<Event>, EngineError> {
        let json = unsafe { take(tinyasr_session_finish(self.raw)) };
        json.map_or(Ok(vec![]), |value| parse_session_events(&value))
    }
}

impl Drop for LiveSession<'_> {
    fn drop(&mut self) {
        unsafe { tinyasr_session_free(self.raw) }
    }
}

impl SttEngine for TinyAsrEngine {
    fn name(&self) -> &str {
        "tinyasr"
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
        let raw = unsafe { tinyasr_file_new(self.models, self.langs_ptr(), 0) };
        if raw.is_null() {
            return Err(EngineError::Unavailable(
                "tinyasr_file_new returned NULL".into(),
            ));
        }
        let job = FileJob(raw);
        unsafe { tinyasr_file_push(job.0, samples.as_ptr(), samples.len()) };
        let mut output = Vec::new();
        Self::drain_each(&job, &mut |mut segment| {
            segment.start_ms = segment.start_ms.saturating_add(offset_ms);
            segment.end_ms = segment.end_ms.saturating_add(offset_ms);
            output.push(segment);
        })?;
        unsafe { tinyasr_file_finish(job.0) };
        Self::drain_each(&job, &mut |mut segment| {
            segment.start_ms = segment.start_ms.saturating_add(offset_ms);
            segment.end_ms = segment.end_ms.saturating_add(offset_ms);
            output.push(segment);
        })?;
        Ok(output)
    }

    fn transcribe_file(
        &mut self,
        samples: &[f32],
        cancel: &CancelToken,
        on_progress: &mut dyn FnMut(u64, u64),
    ) -> Result<Vec<Segment>, EngineError> {
        let mut output = Vec::new();
        self.transcribe_file_events(samples, cancel, &mut |event| match event {
            Event::Final(segment) => output.push(segment),
            Event::Progress { done_ms, total_ms } => on_progress(done_ms, total_ms),
            _ => {}
        })?;
        Ok(output)
    }

    fn transcribe_file_streaming(
        &mut self,
        samples: &[f32],
        cancel: &CancelToken,
        on_event: &mut dyn FnMut(Event),
    ) -> Result<(), EngineError> {
        self.transcribe_file_events(samples, cancel, on_event)
    }

    fn start_stream(&mut self) -> Result<Box<dyn StreamSession + '_>, EngineError> {
        // beam 0: default full-context passes; low_cpu 0.
        let raw =
            unsafe { tinyasr_session_new(self.models, self.langs_ptr(), ptr::null(), None, 0, 0) };
        if raw.is_null() {
            return Err(EngineError::Unavailable(
                "tinyasr_session_new returned NULL".into(),
            ));
        }
        Ok(Box::new(LiveSession {
            raw,
            _engine: PhantomData,
        }))
    }
}

#[allow(dead_code)]
fn _position_api_is_available(file: *const RawFile) -> f32 {
    // Kept as a small compile-time reference to the API's decoded-position function.
    unsafe { tinyasr_file_position(file) }
}
