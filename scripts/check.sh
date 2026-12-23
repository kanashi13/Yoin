#!/usr/bin/env bash
# Everything CI runs, locally: Rust fmt + clippy + tests, and Flutter analyze/test when Flutter is installed.
source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"
need cargo
cd core
cargo fmt --all -- --check || { echo "formatting differs: run 'cargo fmt --all' in core/"; exit 1; }
cargo clippy --all-targets -- -D warnings
cargo test --all
cd ..
if command -v flutter >/dev/null 2>&1; then
  ( cd app && flutter pub get && flutter analyze && flutter test )
else
  echo "(flutter not installed: skipped app checks)"
fi
echo "ALL CHECKS PASSED"
