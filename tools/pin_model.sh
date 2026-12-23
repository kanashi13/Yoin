#!/usr/bin/env bash
# Prints the SHA-256 of the official en-fa model shipped inside the tinyasr submodule.
# Paste the result into core/models (ModelFile.sha256) so integrity checks are pinned.
set -euo pipefail
f="third_party/tinyasr/models/en-fa.tzf.gz"
[ -f "$f" ] || { echo "missing $f - run: git submodule update --init"; ls third_party/tinyasr/models 2>/dev/null; exit 1; }
sha256sum "$f"
