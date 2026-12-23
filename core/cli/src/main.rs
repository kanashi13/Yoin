use std::path::PathBuf;

use clap::{Parser, Subcommand};
use yoin_engine::{CancelToken, MockEngine, SttEngine};
use yoin_text::{to_srt, to_vtt, wer, TimedSegment};

#[derive(Parser)]
#[command(name = "yoin", version, about = "Yoin 余韻 – offline speech-to-text")]
struct Cli {
    #[command(subcommand)]
    cmd: Cmd,
}

#[derive(Subcommand)]
enum Cmd {
    /// Transcribe an audio/video file.
    Transcribe {
        file: PathBuf,
        /// txt | srt | vtt
        #[arg(long, default_value = "txt")]
        format: String,
        /// Uncompressed recognizer model (.tzf). Without it (or without the `tinyasr` feature) a mock engine is used.
        #[arg(long)]
        model: Option<PathBuf>,
        /// silero_vad.onnx
        #[arg(long)]
        vad: Option<PathBuf>,
        /// Language codes, e.g. "fa" or "fa,en"
        #[arg(long)]
        lang: Option<String>,
    },
    /// Decompress a .tzf.gz model from the tinyasr repo into the .tzf the engine loads.
    PrepareModel { gz: PathBuf, out: PathBuf },
    /// Word error rate (%) between a reference text file and a hypothesis text file.
    Wer {
        reference: PathBuf,
        hypothesis: PathBuf,
    },
}

#[allow(unused_variables)]
fn make_engine(
    model: Option<PathBuf>,
    vad: Option<PathBuf>,
    lang: Option<String>,
) -> Result<Box<dyn SttEngine>, Box<dyn std::error::Error>> {
    #[cfg(feature = "tinyasr")]
    if let (Some(m), Some(v)) = (&model, &vad) {
        let mut e = yoin_engine::tinyasr_backend::TinyAsrEngine::load(m, v)?;
        e.set_languages(lang.as_deref());
        return Ok(Box::new(e));
    }
    eprintln!("warning: using the mock engine (give --model and --vad, and build with --features tinyasr)");
    Ok(Box::new(MockEngine))
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    match Cli::parse().cmd {
        Cmd::Wer {
            reference,
            hypothesis,
        } => {
            let r = std::fs::read_to_string(reference)?;
            let h = std::fs::read_to_string(hypothesis)?;
            println!("{:.2}", wer(&r, &h));
        }
        Cmd::PrepareModel { gz, out } => {
            yoin_models::gunzip_file(&gz, &out)?;
            println!("{}", yoin_models::sha256_file(&out)?);
        }
        Cmd::Transcribe {
            file,
            format,
            model,
            vad,
            lang,
        } => {
            let samples = yoin_audio::decode_file(&file)?;
            let mut engine = make_engine(model, vad, lang)?;
            eprintln!("engine: {}", engine.name());
            let segs: Vec<TimedSegment> = engine
                .transcribe_file(&samples, &CancelToken::new(), &mut |d, t| {
                    eprintln!("progress: {d} ms / {t} ms")
                })?
                .into_iter()
                .map(|s| TimedSegment {
                    start_ms: s.start_ms,
                    end_ms: s.end_ms,
                    text: s.text,
                })
                .collect();
            match format.as_str() {
                "srt" => print!("{}", to_srt(&segs)),
                "vtt" => print!("{}", to_vtt(&segs)),
                _ => segs.iter().for_each(|s| println!("{}", s.text)),
            }
        }
    }
    Ok(())
}
