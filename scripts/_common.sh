#!/usr/bin/env bash
# Shared helpers. Always quote paths: the project folder may contain spaces.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
mkdir -p logs models-cache
need() { command -v "$1" >/dev/null 2>&1 || { echo "ERROR: '$1' is not installed."; exit 1; }; }
MODEL_TZF="$ROOT/models-cache/en-fa.tzf"
VAD_ONNX="$ROOT/models-cache/silero_vad.onnx"
CORE="$ROOT/core/Cargo.toml"
