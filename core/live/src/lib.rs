//! Live pipeline. The UI never calls the engine: it pushes raw device audio here and polls events.
//! Rules (from the project doc): engine on its own thread, bounded channel, one job at a time per handle.
use std::sync::mpsc::{self, Receiver, SyncSender, TrySendError};
use std::thread::JoinHandle;

use yoin_audio::{to_mono, StreamResampler};
use yoin_engine::{EngineError, Event, SttEngine};

const QUEUE_DEPTH: usize = 64;

enum Msg {
    Audio(Vec<f32>),
    Stop,
}

#[derive(Debug, PartialEq, Eq)]
pub enum PushError {
    /// The engine is behind; this buffer was dropped (the mic callback must never block).
    Full,
    /// The worker has already stopped (e.g. engine error); check `poll()` for the error event.
    Closed,
}

pub struct LiveHandle {
    tx: SyncSender<Msg>,
    rx: Receiver<Event>,
    join: Option<JoinHandle<()>>,
}

impl LiveHandle {
    /// `factory` runs on the worker thread (so the engine need not be `Send`).
    /// `input_rate` / `channels`: format of the device audio you will push (interleaved f32).
    pub fn start<F>(factory: F, input_rate: u32, channels: u16) -> Self
    where
        F: FnOnce() -> Result<Box<dyn SttEngine>, EngineError> + Send + 'static,
    {
        let (tx, rx_audio) = mpsc::sync_channel::<Msg>(QUEUE_DEPTH);
        let (tx_ev, rx) = mpsc::channel::<Event>();
        let join =
            std::thread::spawn(move || worker(factory, input_rate, channels, rx_audio, tx_ev));
        Self {
            tx,
            rx,
            join: Some(join),
        }
    }

    /// Non-blocking; safe to call from an audio callback.
    pub fn push(&self, interleaved: Vec<f32>) -> Result<(), PushError> {
        self.tx
            .try_send(Msg::Audio(interleaved))
            .map_err(|e| match e {
                TrySendError::Full(_) => PushError::Full,
                TrySendError::Disconnected(_) => PushError::Closed,
            })
    }

    /// Events produced so far.
    pub fn poll(&self) -> Vec<Event> {
        self.rx.try_iter().collect()
    }

    fn shutdown(&mut self) {
        if let Some(j) = self.join.take() {
            let _ = self.tx.send(Msg::Stop);
            let _ = j.join();
        }
    }

    /// Flush the engine, wait for the worker, and return all remaining events.
    pub fn stop(mut self) -> Vec<Event> {
        self.shutdown();
        self.rx.try_iter().collect()
    }
}

impl Drop for LiveHandle {
    fn drop(&mut self) {
        self.shutdown();
    }
}

fn fail(tx: &mpsc::Sender<Event>, e: impl std::fmt::Display) {
    let _ = tx.send(Event::Error(e.to_string()));
}

fn worker<F>(factory: F, rate: u32, channels: u16, rx: Receiver<Msg>, tx: mpsc::Sender<Event>)
where
    F: FnOnce() -> Result<Box<dyn SttEngine>, EngineError>,
{
    let mut engine = match factory() {
        Ok(e) => e,
        Err(e) => return fail(&tx, e),
    };
    let mut session = match engine.start_stream() {
        Ok(s) => s,
        Err(e) => return fail(&tx, e),
    };
    let mut rs = match StreamResampler::new(rate) {
        Ok(r) => r,
        Err(e) => return fail(&tx, e),
    };
    let send_all = |evs: Vec<Event>| {
        evs.into_iter().for_each(|e| {
            let _ = tx.send(e);
        })
    };

    loop {
        match rx.recv() {
            Ok(Msg::Audio(buf)) => {
                let mono = to_mono(&buf, channels.max(1) as usize);
                let samples = match rs.process(&mono) {
                    Ok(s) => s,
                    Err(e) => return fail(&tx, e),
                };
                if samples.is_empty() {
                    continue;
                }
                match session.feed(&samples) {
                    Ok(evs) => send_all(evs),
                    Err(e) => return fail(&tx, e),
                }
            }
            // Stop, or the handle was dropped: flush what is buffered, then finish.
            Ok(Msg::Stop) | Err(_) => {
                if let Ok(tail) = rs.finish() {
                    if !tail.is_empty() {
                        match session.feed(&tail) {
                            Ok(evs) => send_all(evs),
                            Err(e) => return fail(&tx, e),
                        }
                    }
                }
                match session.finish() {
                    Ok(evs) => send_all(evs),
                    Err(e) => fail(&tx, e),
                }
                return;
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use yoin_engine::MockEngine;

    fn mock() -> Result<Box<dyn SttEngine>, EngineError> {
        Ok(Box::new(MockEngine))
    }

    #[test]
    fn stereo_48k_flows_to_events_and_finishes() {
        let h = LiveHandle::start(mock, 48_000, 2);
        for _ in 0..10 {
            h.push(vec![0.0; 9_600]).unwrap(); // 0.1 s of 48 kHz stereo
        }
        let evs = h.stop();
        assert!(evs.iter().any(|e| matches!(e, Event::Partial(_))));
        assert!(matches!(evs.last(), Some(Event::Final(_))));
    }

    #[test]
    fn engine_load_failure_is_reported_not_panicked() {
        let h = LiveHandle::start(|| Err(EngineError::Model("no model".into())), 16_000, 1);
        let evs = h.stop();
        assert!(matches!(&evs[0], Event::Error(m) if m.contains("no model")));
    }

    #[test]
    fn drop_without_stop_does_not_hang() {
        let h = LiveHandle::start(mock, 16_000, 1);
        h.push(vec![0.0; 1_600]).unwrap();
        drop(h);
    }
}
