//! Asynchronous C ABI for Dart FFI.
//! Supports file transcription and live microphone transcription.

use std::collections::HashMap;
use std::ffi::{c_char, c_int, CStr, CString};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};

use serde::Serialize;
use yoin_audio::decode_file;
use yoin_engine::{CancelToken, EngineError, Event, SttEngine};
use yoin_live::{LiveHandle, PushError};

// ============================================================
// File transcription events
// ============================================================

const EVENT_PROGRESS: c_int = 1;
const EVENT_FINAL: c_int = 2;
const EVENT_ERROR: c_int = 3;
const EVENT_COMPLETED: c_int = 4;
const EVENT_CANCELLED: c_int = 5;
const EVENT_DONE: c_int = 6;

type EventCallback = extern "C" fn(c_int, *mut c_char, u64);

static JOBS: OnceLock<Mutex<HashMap<u64, CancelToken>>> = OnceLock::new();

fn jobs() -> &'static Mutex<HashMap<u64, CancelToken>> {
    JOBS.get_or_init(|| Mutex::new(HashMap::new()))
}

#[derive(Serialize)]
struct ProgressPayload {
    done_ms: u64,
    total_ms: u64,
}

#[derive(Serialize)]
struct FinalPayload {
    text: String,
    start_ms: u64,
    end_ms: u64,
}

#[derive(Serialize)]
struct ErrorPayload {
    message: String,
}

// ============================================================
// Shared helpers
// ============================================================

fn emit<T: Serialize>(callback: EventCallback, job_id: u64, kind: c_int, payload: &T) {
    let json = serde_json::to_string(payload).unwrap_or_else(|_| "{}".to_owned());

    let pointer = CString::new(json)
        .map(CString::into_raw)
        .unwrap_or(std::ptr::null_mut());

    callback(kind, pointer, job_id);
}

unsafe fn copy_c_string(pointer: *const c_char, field: &'static str) -> Result<String, String> {
    if pointer.is_null() {
        return Err(format!("{field} is null"));
    }

    CStr::from_ptr(pointer)
        .to_str()
        .map(str::to_owned)
        .map_err(|_| format!("{field} is not valid UTF-8"))
}

fn json_string_pointer(value: serde_json::Value) -> *mut c_char {
    let json = value.to_string();

    CString::new(json)
        .map(CString::into_raw)
        .unwrap_or(std::ptr::null_mut())
}

// ============================================================
// File transcription
// ============================================================

fn run_job(
    audio_path: String,
    model_path: String,
    vad_path: String,
    language: Option<String>,
    cancel: CancelToken,
    callback: EventCallback,
    job_id: u64,
) -> Result<(), JobFailure> {
    if cancel.is_cancelled() {
        return Err(JobFailure::Cancelled);
    }

    let samples = decode_file(&PathBuf::from(audio_path))
        .map_err(|error| JobFailure::Failed(format!("decode: {error}")))?;

    if cancel.is_cancelled() {
        return Err(JobFailure::Cancelled);
    }

    let mut engine = yoin_engine::tinyasr_backend::TinyAsrEngine::load(
        &PathBuf::from(model_path),
        &PathBuf::from(vad_path),
    )
    .map_err(|error| JobFailure::Failed(format!("load: {error}")))?;

    engine.set_languages(language.as_deref());

    engine
        .transcribe_file_streaming(&samples, &cancel, &mut |event| match event {
            Event::Progress { done_ms, total_ms } => {
                emit(
                    callback,
                    job_id,
                    EVENT_PROGRESS,
                    &ProgressPayload { done_ms, total_ms },
                );
            }

            Event::Final(segment) => {
                emit(
                    callback,
                    job_id,
                    EVENT_FINAL,
                    &FinalPayload {
                        text: segment.text,
                        start_ms: segment.start_ms,
                        end_ms: segment.end_ms,
                    },
                );
            }

            Event::Partial(_) | Event::Replace(_) | Event::Language(_) | Event::Error(_) => {}
        })
        .map_err(|error| match error {
            EngineError::Cancelled => JobFailure::Cancelled,
            other => JobFailure::Failed(format!("transcribe: {other}")),
        })?;

    Ok(())
}

#[derive(Debug)]
enum JobFailure {
    Cancelled,
    Failed(String),
}

/// Start file transcription on a native worker thread.
///
/// Return codes:
///  0 = started
/// -1 = invalid arguments
/// -2 = duplicate or zero job id
/// -3 = thread spawn failed
#[no_mangle]
pub extern "C" fn yoin_transcribe_file_start(
    audio_path: *const c_char,
    model_tzf: *const c_char,
    vad_onnx: *const c_char,
    lang: *const c_char,
    job_id: u64,
    callback: EventCallback,
) -> c_int {
    if job_id == 0 {
        return -2;
    }

    let copied = catch_unwind(AssertUnwindSafe(|| unsafe {
        let audio = copy_c_string(audio_path, "audio_path")?;
        let model = copy_c_string(model_tzf, "model_tzf")?;
        let vad = copy_c_string(vad_onnx, "vad_onnx")?;

        let language = if lang.is_null() {
            None
        } else {
            Some(copy_c_string(lang, "lang")?)
        };

        Ok::<_, String>((audio, model, vad, language))
    }));

    let (audio, model, vad, language) = match copied {
        Ok(Ok(values)) => values,
        _ => return -1,
    };

    let cancel = CancelToken::new();

    {
        let mut registry = jobs()
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());

        if registry.contains_key(&job_id) {
            return -2;
        }

        registry.insert(job_id, cancel.clone());
    }

    let worker_cancel = cancel.clone();

    let spawn_result = std::thread::Builder::new()
        .name(format!("yoin-transcribe-{job_id}"))
        .spawn(move || {
            let result = catch_unwind(AssertUnwindSafe(|| {
                run_job(audio, model, vad, language, worker_cancel, callback, job_id)
            }));

            match result {
                Ok(Ok(())) => {
                    emit(callback, job_id, EVENT_COMPLETED, &serde_json::json!({}));
                }

                Ok(Err(JobFailure::Cancelled)) => {
                    emit(callback, job_id, EVENT_CANCELLED, &serde_json::json!({}));
                }

                Ok(Err(JobFailure::Failed(message))) => {
                    emit(callback, job_id, EVENT_ERROR, &ErrorPayload { message });
                }

                Err(_) => {
                    emit(
                        callback,
                        job_id,
                        EVENT_ERROR,
                        &ErrorPayload {
                            message: "native worker panicked".to_owned(),
                        },
                    );
                }
            }

            emit(callback, job_id, EVENT_DONE, &serde_json::json!({}));

            let mut registry = jobs()
                .lock()
                .unwrap_or_else(|poisoned| poisoned.into_inner());

            registry.remove(&job_id);
        });

    if spawn_result.is_err() {
        let mut registry = jobs()
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());

        registry.remove(&job_id);

        return -3;
    }

    0
}

/// Request cooperative cancellation.
/// Returns 1 if the job was found, otherwise 0.
#[no_mangle]
pub extern "C" fn yoin_cancel(job_id: u64) -> c_int {
    let token: Option<CancelToken> = {
        let registry = jobs()
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());

        registry.get(&job_id).cloned()
    };

    if let Some(token) = token {
        token.cancel();
        1
    } else {
        0
    }
}

// ============================================================
// Live transcription
// ============================================================

static LIVE_SESSIONS: OnceLock<Mutex<HashMap<u64, LiveHandle>>> = OnceLock::new();

fn live_sessions() -> &'static Mutex<HashMap<u64, LiveHandle>> {
    LIVE_SESSIONS.get_or_init(|| Mutex::new(HashMap::new()))
}

// ------------------------------------------------------------
// Live event serialization
// ------------------------------------------------------------

fn segment_to_json(segment: &yoin_engine::Segment) -> serde_json::Value {
    serde_json::json!({
        "text": segment.text,
        "start_ms": segment.start_ms,
        "end_ms": segment.end_ms
    })
}

fn live_event_to_json(event: Event) -> serde_json::Value {
    match event {
        Event::Partial(text) => {
            serde_json::json!({
                "type": "partial",
                "text": text
            })
        }

        Event::Final(segment) => {
            serde_json::json!({
                "type": "final",
                "segment": segment_to_json(&segment)
            })
        }

        Event::Replace(segments) => {
            let items: Vec<_> = segments.iter().map(segment_to_json).collect();

            serde_json::json!({
                "type": "replace",
                "segments": items
            })
        }

        Event::Language(language) => {
            serde_json::json!({
                "type": "language",
                "language": language
            })
        }

        Event::Progress { done_ms, total_ms } => {
            serde_json::json!({
                "type": "progress",
                "done_ms": done_ms,
                "total_ms": total_ms
            })
        }

        Event::Error(message) => {
            serde_json::json!({
                "type": "error",
                "message": message
            })
        }
    }
}

fn live_events_to_json(events: Vec<Event>) -> *mut c_char {
    let values: Vec<_> = events.into_iter().map(live_event_to_json).collect();

    json_string_pointer(serde_json::json!(values))
}

// ------------------------------------------------------------
// Start live session
// ------------------------------------------------------------

/// Start a live transcription session.
///
/// Audio input format:
/// - float32
/// - interleaved channels
/// - input_rate = microphone sample rate
///
/// Return codes:
///  0 = started
/// -1 = invalid arguments
/// -2 = invalid or duplicate session id
/// -3 = internal panic
#[no_mangle]
pub extern "C" fn yoin_live_start(
    model_tzf: *const c_char,
    vad_onnx: *const c_char,
    lang: *const c_char,
    input_rate: u32,
    channels: u16,
    session_id: u64,
) -> c_int {
    if session_id == 0 || !(8000..=192000).contains(&input_rate) || channels == 0 || channels > 8 {
        return -1;
    }

    let copied = catch_unwind(AssertUnwindSafe(|| unsafe {
        let model = copy_c_string(model_tzf, "model_tzf")?;
        let vad = copy_c_string(vad_onnx, "vad_onnx")?;

        let language = if lang.is_null() {
            None
        } else {
            Some(copy_c_string(lang, "lang")?)
        };

        Ok::<_, String>((model, vad, language))
    }));

    let (model, vad, language) = match copied {
        Ok(Ok(values)) => values,
        _ => return -1,
    };

    let mut registry = live_sessions()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());

    if registry.contains_key(&session_id) {
        return -2;
    }

    let result = catch_unwind(AssertUnwindSafe(|| {
        LiveHandle::start(
            move || {
                let mut engine = yoin_engine::tinyasr_backend::TinyAsrEngine::load(
                    &PathBuf::from(model),
                    &PathBuf::from(vad),
                )?;

                engine.set_languages(language.as_deref());

                Ok::<Box<dyn SttEngine>, EngineError>(Box::new(engine))
            },
            input_rate,
            channels,
        )
    }));

    match result {
        Ok(handle) => {
            registry.insert(session_id, handle);
            0
        }

        Err(_) => -3,
    }
}

// ------------------------------------------------------------
// Push microphone audio
// ------------------------------------------------------------

/// Push interleaved float32 audio samples.
///
/// Return codes:
///  0 = accepted
///  1 = queue full; this chunk was dropped
/// -1 = session not found or worker closed
/// -2 = invalid audio buffer
///
/// The samples are copied before this function returns.
#[no_mangle]
pub extern "C" fn yoin_live_push(session_id: u64, samples: *const f32, len: usize) -> c_int {
    if len == 0 {
        return 0;
    }

    if samples.is_null() || len > 2_000_000 {
        return -2;
    }

    let audio = unsafe { std::slice::from_raw_parts(samples, len).to_vec() };

    let registry = live_sessions()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());

    let Some(handle) = registry.get(&session_id) else {
        return -1;
    };

    match handle.push(audio) {
        Ok(()) => 0,
        Err(PushError::Full) => 1,
        Err(PushError::Closed) => -1,
    }
}

// ------------------------------------------------------------
// Poll live events
// ------------------------------------------------------------

/// Poll available live transcription events.
///
/// Returns a JSON array.
/// If the session does not exist, returns a JSON object with an error.
///
/// Caller must release the returned string using yoin_free_string.
#[no_mangle]
pub extern "C" fn yoin_live_poll(session_id: u64) -> *mut c_char {
    let result = catch_unwind(AssertUnwindSafe(|| {
        let registry = live_sessions()
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());

        match registry.get(&session_id) {
            Some(handle) => live_events_to_json(handle.poll()),

            None => json_string_pointer(serde_json::json!({
                "error": "session not found"
            })),
        }
    }));

    match result {
        Ok(pointer) => pointer,

        Err(_) => json_string_pointer(serde_json::json!({
            "error": "native poll panicked"
        })),
    }
}

// ------------------------------------------------------------
// Stop live session
// ------------------------------------------------------------

/// Stop a live session, flush remaining audio and return final events.
///
/// Returns a JSON array.
/// Caller must release the returned string using yoin_free_string.
#[no_mangle]
pub extern "C" fn yoin_live_stop(session_id: u64) -> *mut c_char {
    let handle = {
        let mut registry = live_sessions()
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());

        registry.remove(&session_id)
    };

    let Some(handle) = handle else {
        return json_string_pointer(serde_json::json!({
            "error": "session not found"
        }));
    };

    let result = catch_unwind(AssertUnwindSafe(|| live_events_to_json(handle.stop())));

    match result {
        Ok(pointer) => pointer,

        Err(_) => json_string_pointer(serde_json::json!({
            "error": "native stop panicked"
        })),
    }
}

// ============================================================
// Memory management
// ============================================================

/// Free a string allocated by this library.
///
/// Dart must call this for every non-null returned JSON payload.
#[no_mangle]
pub extern "C" fn yoin_free_string(pointer: *mut c_char) {
    if pointer.is_null() {
        return;
    }

    unsafe {
        let _ = CString::from_raw(pointer);
    }
}
