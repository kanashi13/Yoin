#!/usr/bin/env bash
# One-time setup of the real engine: clone tinyasr, build libtinyasr.a, prepare the en-fa model, locate silero_vad.onnx.
# Usage: scripts/setup_engine.sh [/path/to/silero_vad.onnx]
source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"
exec > >(tee logs/setup.log) 2>&1
need git; need cargo; need sha256sum
VAD_SRC="${1:-}"

echo "== 1/4 tinyasr source =="
if [ -d third_party/tinyasr/.git ]; then
  git -C third_party/tinyasr pull --ff-only
else
  git clone --depth 1 https://github.com/dkaraush/tinyasr.git third_party/tinyasr
fi
git -C third_party/tinyasr log -1 --format='tinyasr commit: %H'

echo "== 2/4 build libtinyasr.a (c-api) =="
( cd third_party/tinyasr && cargo build --release --features c-api )
if [ ! -f third_party/tinyasr/target/release/libtinyasr.a ]; then
  echo "ERROR: libtinyasr.a not found. Contents of target/release:"
  ls third_party/tinyasr/target/release || true
  exit 1
fi

echo "== 3/4 model (en-fa) =="
GZ="third_party/tinyasr/models/en-fa.tzf.gz"
if [ ! -f "$GZ" ]; then
  echo "ERROR: $GZ missing. Available models:"; ls third_party/tinyasr/models || true; exit 1
fi
{
  echo "# SHA-256 (paste the .gz and .tzf lines to the assistant to pin them in yoin-models)"
  sha256sum "$GZ"
} > models-cache/SHA256SUMS.txt
cargo run -q --release --manifest-path "$CORE" -p yoin-cli -- prepare-model "$GZ" "$MODEL_TZF" \
  | sed 's/$/  en-fa.tzf (uncompressed)/' >> models-cache/SHA256SUMS.txt
cat models-cache/SHA256SUMS.txt
if [ "${PREPARE_FA:-0}" = "1" ] && [ -f third_party/tinyasr/models/fa.tzf.gz ]; then
  cargo run -q --release --manifest-path "$CORE" -p yoin-cli -- prepare-model \
    third_party/tinyasr/models/fa.tzf.gz "$ROOT/models-cache/fa.tzf" | sed 's/$/  fa.tzf (uncompressed)/' | tee -a models-cache/SHA256SUMS.txt
fi

echo "== 4/4 silero_vad.onnx =="
if [ -n "$VAD_SRC" ]; then
  cp "$VAD_SRC" "$VAD_ONNX"
elif [ ! -f "$VAD_ONNX" ]; then
  FOUND="$(find third_party/tinyasr -name 'silero_vad*.onnx' 2>/dev/null | head -n1 || true)"
  [ -n "$FOUND" ] && cp "$FOUND" "$VAD_ONNX"
fi
if [ -f "$VAD_ONNX" ]; then
  echo "VAD ready: $VAD_ONNX"; sha256sum "$VAD_ONNX" | tee -a models-cache/SHA256SUMS.txt
  echo; echo "DONE. Next: scripts/transcribe.sh <audio-file>"
else
  echo "VAD NOT FOUND. Get silero_vad.onnx (Silero VAD v5 or v6, MIT) and run:"
  echo "  scripts/setup_engine.sh /path/to/silero_vad.onnx"
  exit 2
fi
