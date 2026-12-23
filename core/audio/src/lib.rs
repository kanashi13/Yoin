//! Decode any supported file to mono 16 kHz f32, plus a chunker for streaming.
use std::fs::File;
use std::path::Path;

use rubato::{FftFixedIn, Resampler};
use symphonia::core::audio::SampleBuffer;
use symphonia::core::codecs::{DecoderOptions, CODEC_TYPE_NULL};
use symphonia::core::errors::Error as SymError;
use symphonia::core::formats::FormatOptions;
use symphonia::core::io::MediaSourceStream;
use symphonia::core::meta::MetadataOptions;
use symphonia::core::probe::Hint;

pub const TARGET_RATE: u32 = 16_000;

#[derive(Debug, thiserror::Error)]
pub enum AudioError {
    #[error("io: {0}")]
    Io(#[from] std::io::Error),
    #[error("decode: {0}")]
    Decode(String),
    #[error("resample: {0}")]
    Resample(String),
    #[error("no audio track")]
    NoTrack,
}

/// Interleaved f32 -> mono by averaging channels.
pub fn to_mono(interleaved: &[f32], channels: usize) -> Vec<f32> {
    if channels <= 1 {
        return interleaved.to_vec();
    }
    interleaved
        .chunks_exact(channels)
        .map(|f| f.iter().sum::<f32>() / channels as f32)
        .collect()
}

/// Resample mono audio to 16 kHz.
pub fn resample_to_16k(mono: &[f32], from_rate: u32) -> Result<Vec<f32>, AudioError> {
    if from_rate == TARGET_RATE || mono.is_empty() {
        return Ok(mono.to_vec());
    }
    let chunk = 1024;
    let mut rs = FftFixedIn::<f32>::new(from_rate as usize, TARGET_RATE as usize, chunk, 2, 1)
        .map_err(|e| AudioError::Resample(e.to_string()))?;
    let mut out: Vec<f32> =
        Vec::with_capacity(mono.len() * TARGET_RATE as usize / from_rate as usize + chunk);
    let mut pos = 0;
    while pos + chunk <= mono.len() {
        let res = rs
            .process(&[&mono[pos..pos + chunk]], None)
            .map_err(|e| AudioError::Resample(e.to_string()))?;
        out.extend_from_slice(&res[0]);
        pos += chunk;
    }
    if pos < mono.len() {
        let res = rs
            .process_partial(Some(&[&mono[pos..]]), None)
            .map_err(|e| AudioError::Resample(e.to_string()))?;
        out.extend_from_slice(&res[0]);
    }
    let tail = rs
        .process_partial(None::<&[&[f32]]>, None)
        .map_err(|e| AudioError::Resample(e.to_string()))?;
    out.extend_from_slice(&tail[0]);
    Ok(out)
}

/// Streaming resampler to 16 kHz: accepts mono audio of any length per call and keeps its own tail.
pub struct StreamResampler {
    rs: Option<FftFixedIn<f32>>,
    buf: Vec<f32>,
}

impl StreamResampler {
    pub fn new(from_rate: u32) -> Result<Self, AudioError> {
        if from_rate == TARGET_RATE {
            return Ok(Self {
                rs: None,
                buf: Vec::new(),
            });
        }
        let rs = FftFixedIn::<f32>::new(from_rate as usize, TARGET_RATE as usize, 1024, 2, 1)
            .map_err(|e| AudioError::Resample(e.to_string()))?;
        Ok(Self {
            rs: Some(rs),
            buf: Vec::new(),
        })
    }

    pub fn process(&mut self, mono: &[f32]) -> Result<Vec<f32>, AudioError> {
        let Some(rs) = self.rs.as_mut() else {
            return Ok(mono.to_vec());
        };
        self.buf.extend_from_slice(mono);
        let mut out = Vec::new();
        loop {
            let need = rs.input_frames_next();
            if self.buf.len() < need {
                break;
            }
            let res = rs
                .process(&[&self.buf[..need]], None)
                .map_err(|e| AudioError::Resample(e.to_string()))?;
            out.extend_from_slice(&res[0]);
            self.buf.drain(..need);
        }
        Ok(out)
    }

    /// Flush the buffered tail at end of stream.
    pub fn finish(&mut self) -> Result<Vec<f32>, AudioError> {
        let Some(rs) = self.rs.as_mut() else {
            return Ok(Vec::new());
        };
        let mut out = Vec::new();
        if !self.buf.is_empty() {
            let res = rs
                .process_partial(Some(&[&self.buf[..]]), None)
                .map_err(|e| AudioError::Resample(e.to_string()))?;
            out.extend_from_slice(&res[0]);
            self.buf.clear();
        }
        let tail = rs
            .process_partial(None::<&[&[f32]]>, None)
            .map_err(|e| AudioError::Resample(e.to_string()))?;
        out.extend_from_slice(&tail[0]);
        Ok(out)
    }
}

/// Decode a file (WAV/MP3/FLAC/OGG/AAC/M4A/MP4 audio track) to mono 16 kHz f32.
pub fn decode_file(path: &Path) -> Result<Vec<f32>, AudioError> {
    let file = File::open(path)?;
    let mss = MediaSourceStream::new(Box::new(file), Default::default());
    let mut hint = Hint::new();
    if let Some(ext) = path.extension().and_then(|e| e.to_str()) {
        hint.with_extension(ext);
    }
    let probed = symphonia::default::get_probe()
        .format(
            &hint,
            mss,
            &FormatOptions::default(),
            &MetadataOptions::default(),
        )
        .map_err(|e| AudioError::Decode(e.to_string()))?;
    let mut format = probed.format;
    let track = format
        .tracks()
        .iter()
        .find(|t| t.codec_params.codec != CODEC_TYPE_NULL)
        .ok_or(AudioError::NoTrack)?
        .clone();
    let rate = track
        .codec_params
        .sample_rate
        .ok_or_else(|| AudioError::Decode("unknown sample rate".into()))?;
    let mut decoder = symphonia::default::get_codecs()
        .make(&track.codec_params, &DecoderOptions::default())
        .map_err(|e| AudioError::Decode(e.to_string()))?;

    let mut mono: Vec<f32> = Vec::new();
    loop {
        let packet = match format.next_packet() {
            Ok(p) => p,
            Err(SymError::IoError(e)) if e.kind() == std::io::ErrorKind::UnexpectedEof => break,
            Err(SymError::ResetRequired) => break,
            Err(e) => return Err(AudioError::Decode(e.to_string())),
        };
        if packet.track_id() != track.id {
            continue;
        }
        match decoder.decode(&packet) {
            Ok(buf) => {
                let spec = *buf.spec();
                let mut sb = SampleBuffer::<f32>::new(buf.capacity() as u64, spec);
                sb.copy_interleaved_ref(buf);
                mono.extend(to_mono(sb.samples(), spec.channels.count()));
            }
            Err(SymError::DecodeError(_)) => continue, // skip corrupt packet
            Err(e) => return Err(AudioError::Decode(e.to_string())),
        }
    }
    resample_to_16k(&mono, rate)
}

/// Collects samples and releases fixed-size chunks (e.g. 5120 samples = 320 ms).
pub struct Chunker {
    size: usize,
    buf: Vec<f32>,
}

impl Chunker {
    pub fn new(size: usize) -> Self {
        Self {
            size,
            buf: Vec::new(),
        }
    }

    pub fn push(&mut self, samples: &[f32]) -> Vec<Vec<f32>> {
        self.buf.extend_from_slice(samples);
        let mut out = Vec::new();
        while self.buf.len() >= self.size {
            out.push(self.buf.drain(..self.size).collect());
        }
        out
    }

    /// Remaining partial chunk at end of stream.
    pub fn flush(&mut self) -> Option<Vec<f32>> {
        if self.buf.is_empty() {
            None
        } else {
            Some(std::mem::take(&mut self.buf))
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn mono_mix() {
        assert_eq!(to_mono(&[1.0, 0.0, 0.5, 0.5], 2), vec![0.5, 0.5]);
    }

    #[test]
    fn chunker_splits_and_flushes() {
        let mut c = Chunker::new(4);
        assert_eq!(c.push(&[1.0; 3]).len(), 0);
        let out = c.push(&[1.0; 6]);
        assert_eq!(out.len(), 2);
        assert_eq!(c.flush().unwrap().len(), 1);
        assert!(c.flush().is_none());
    }

    #[test]
    fn stream_resampler_odd_sizes() {
        let mut r = StreamResampler::new(48_000).unwrap();
        let mut total = 0;
        for n in [1000usize, 777, 5000, 123, 41_100] {
            total += r.process(&vec![0.0; n]).unwrap().len();
        }
        total += r.finish().unwrap().len();
        assert!((total as i64 - 16_000).abs() < 2_000, "got {total}");
    }

    #[test]
    fn stream_resampler_passthrough_at_16k() {
        let mut r = StreamResampler::new(16_000).unwrap();
        assert_eq!(r.process(&[0.1, 0.2]).unwrap(), vec![0.1, 0.2]);
    }

    #[test]
    fn resample_length_roughly_right() {
        let input = vec![0.0f32; 48_000];
        let out = resample_to_16k(&input, 48_000).unwrap();
        assert!((out.len() as i64 - 16_000).abs() < 2_000);
    }
}
