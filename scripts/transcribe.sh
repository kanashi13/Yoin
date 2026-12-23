#!/usr/bin/env bash
# Transcribe one file with the real engine and print time + peak memory.
# Usage: scripts/transcribe.sh <audio-file> [lang-codes, default fa]   (env FORMAT=txt|srt|vtt)
source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"
need cargo
FILE="${1:?usage: scripts/transcribe.sh <audio-file> [lang]}"
LANGS="${2:-fa}"
[ -f "$MODEL_TZF" ] || { echo "Model missing: run scripts/setup_engine.sh first"; exit 1; }
[ -f "$VAD_ONNX" ]  || { echo "VAD missing: run scripts/setup_engine.sh <silero_vad.onnx>"; exit 1; }
export YOIN_TINYASR_LIB_DIR="${YOIN_TINYASR_LIB_DIR:-$ROOT/third_party/tinyasr/target/release}"

echo "building (release, feature tinyasr)..."
cargo build -q --release --manifest-path "$CORE" -p yoin-cli --features tinyasr 2>&1 | tee logs/build.log
BIN="$ROOT/core/target/release/yoin"

DUR=""
if command -v ffprobe >/dev/null 2>&1; then
  DUR="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$FILE" || true)"
fi
TIMEBIN=""; [ -x /usr/bin/time ] && TIMEBIN="/usr/bin/time -v"
START="$(date +%s.%N)"
set +e
$TIMEBIN "$BIN" transcribe "$FILE" --model "$MODEL_TZF" --vad "$VAD_ONNX" --lang "$LANGS" --format "${FORMAT:-txt}" \
  > logs/transcript.out 2> logs/transcribe.err
RC=$?
set -e
END="$(date +%s.%N)"
cat logs/transcript.out
echo "-----"
WALL="$(echo "$END - $START" | bc -l 2>/dev/null || echo "?")"
echo "exit code: $RC | wall time: ${WALL}s | audio duration: ${DUR:-unknown}s"
[ -n "$DUR" ] && command -v bc >/dev/null && echo "RTF ~ $(echo "$WALL / $DUR" | bc -l | cut -c1-5)"
grep -E "Maximum resident|engine:|warning:" logs/transcribe.err || true
[ "$RC" -ne 0 ] && { echo "--- stderr tail ---"; tail -n 20 logs/transcribe.err; }
exit "$RC"
