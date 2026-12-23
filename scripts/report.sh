#!/usr/bin/env bash
# Collect versions + log tails into logs/report.txt to paste/send when something fails.
source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"
OUT="$ROOT/logs/report.txt"
{
  echo "date: $(date -u +%FT%TZ)"
  echo "os: $(uname -srm)"; command -v lscpu >/dev/null && lscpu | grep -E 'Model name|^CPU\(s\)|Flags' | cut -c1-160
  command -v free >/dev/null && free -m | head -2
  echo "rustc: $(rustc --version 2>&1)"; echo "cargo: $(cargo --version 2>&1)"
  command -v flutter >/dev/null && flutter --version 2>&1 | head -1
  echo; echo "--- models-cache ---"; ls -la models-cache 2>&1; cat models-cache/SHA256SUMS.txt 2>/dev/null || true
  for f in setup.log build.log transcribe.err transcript.out; do
    echo; echo "--- logs/$f (last 40 lines) ---"; tail -n 40 "logs/$f" 2>/dev/null || echo "(none)"
  done
} > "$OUT" 2>&1
echo "wrote $OUT"
