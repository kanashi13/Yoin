# Architecture
Flutter UI -> Rust core API (flutter_rust_bridge) -> `SttEngine` trait -> tinyasr.
Crates: `yoin-text` (normalize/WER/SRT/VTT), `yoin-engine` (trait, events, mock), `yoin-audio` (Symphonia + rubato + chunker), `yoin-models` (manifest/hash/cache), `yoin-cli`.
Rules: UI never calls the engine directly; one engine job at a time; each job has a cancel token; raw text is never overwritten (normalize on display/search/WER only); the core stores no data (SQLite lives in the Flutter layer).
