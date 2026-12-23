# Contributing to Yoin 余韻

## Setup
- Rust (stable), Flutter (stable) for the app.
- Core: `cd core && cargo test`. Real engine: see `docs/BUILDING.md`.
- App: `cd app && flutter create --platforms=windows,android . && flutter pub get && flutter test`.

## Rules
- The UI talks only to the core API (`YoinCore`); never call the engine from the UI.
- Raw transcript text is never overwritten; normalize only for display, search and WER.
- No raw colors in widgets: use `design/tokens.json` / `YoinColors`.
- Every decision that changes architecture gets a short ADR in `docs/adr/`.
- Adding a feature to the MVP means removing another one.
- Before a PR: `cargo fmt --all`, `cargo clippy --all-targets -- -D warnings`, `cargo test --all`, `flutter analyze`, `flutter test`.

## License
By contributing you agree your work is licensed under GPL-3.0-or-later.
