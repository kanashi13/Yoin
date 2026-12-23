# ADR-0003: Engine feasibility gate (Phase 0) — OPEN
Status: proposed

To fill in after building libtinyasr (`cargo build --release --features c-api`) and reading `include/tinyasr.h`:
- input format (expected: mono 16 kHz f32), chunk size (expected: 5120 samples), stream API
- exact model path in the official repo and SHA-256 per file
- WER / RTF / first-partial latency / peak memory on the personal test set
Decision: keep tinyasr, or switch the SttEngine backend to sherpa-onnx.

## Update (benchmark skipped by owner decision)
Phase 0 benchmark is skipped; tinyasr with the official `en-fa` model is the chosen engine.
Integration: upstream repo as git submodule `third_party/tinyasr`, used as a Rust path dependency behind the `tinyasr` feature.
Remaining to confirm from the source: public Rust API of `Session` (streaming) and `Transcription` (file), exact model filename in `models/`.
The sherpa-onnx fallback stays available through the `SttEngine` trait if quality proves insufficient later.

## Update 2 (header read)
Confirmed from tinyasr.h: input mono 16 kHz f32; chunk size comes from `tinyasr_chunk_ms`; models load from an UNCOMPRESSED .tzf plus silero_vad.onnx (v5/v6);
output is JSON (events: commit / replace / partial / language / eou); the file API has its own VAD-aware sliding window (~2-3 MiB RAM), so Yoin does not segment files itself.
Integration is through the C API in `core/engine/src/tinyasr_backend.rs`, linking libtinyasr.a from build.rs (a path dependency was dropped: cargo reads optional path manifests even when the feature is off).

Model source confirmed: `models/en-fa.tzf.gz` (default) and `models/fa.tzf.gz` in dkaraush/tinyasr. SHA-256 still to be pinned after the first download.
