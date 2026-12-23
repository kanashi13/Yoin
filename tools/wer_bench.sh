#!/usr/bin/env bash
# Usage: tools/wer_bench.sh clips_dir   (each clip: name.wav + name.txt reference)
# Prints per-clip WER using the Yoin CLI. Phase 0 benchmark helper.
set -euo pipefail
dir="${1:?clips dir}"
for wav in "$dir"/*.wav; do
  base="${wav%.wav}"
  hyp="$(mktemp)"
  cargo run -q --release -p yoin-cli --manifest-path core/Cargo.toml -- transcribe "$wav" > "$hyp"
  echo "$(basename "$base") $(cargo run -q --release -p yoin-cli --manifest-path core/Cargo.toml -- wer "$base.txt" "$hyp")"
  rm -f "$hyp"
done
