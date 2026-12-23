# Building
Default build and tests need nothing from tinyasr:
```
cd core && cargo test
```

# Building with the real engine
```
git clone https://github.com/dkaraush/tinyasr.git third_party/tinyasr      # (or: git submodule update --init inside a git repo)
(cd third_party/tinyasr && cargo build --release --features c-api)          # -> target/release/libtinyasr.a
cd core
cargo run --release -p yoin-cli -- prepare-model ../third_party/tinyasr/models/en-fa.tzf.gz ../models-cache/en-fa.tzf   # prints SHA-256 of the .tzf
# silero_vad.onnx (v5 or v6, MIT) is also required; put it in models-cache/
cargo run --release -p yoin-cli --features tinyasr -- transcribe clip.wav --model ../models-cache/en-fa.tzf --vad ../models-cache/silero_vad.onnx --lang fa
```
Set `YOIN_TINYASR_LIB_DIR` if libtinyasr.a is somewhere else. On Windows (MSVC) the file is tinyasr.lib; if the linker reports duplicate Rust runtime symbols, tell us the exact message.

Model files (official repo):
- https://github.com/dkaraush/tinyasr/blob/main/models/en-fa.tzf.gz  (default; the model in the project doc)
- https://github.com/dkaraush/tinyasr/blob/main/models/fa.tzf.gz  (alternative; do not assume it is better)
Download link form: replace `blob` with `raw`.

# Helper scripts (Linux/macOS)
```
scripts/setup_engine.sh [silero_vad.onnx]   # clone + build tinyasr, prepare en-fa, find the VAD; PREPARE_FA=1 also prepares fa
scripts/transcribe.sh clip.wav [fa]          # real-engine run with time / RTF / peak memory (FORMAT=srt|vtt|txt)
scripts/check.sh                             # fmt + clippy + tests (+ flutter analyze/test)
scripts/report.sh                            # writes logs/report.txt to send when something fails
```
