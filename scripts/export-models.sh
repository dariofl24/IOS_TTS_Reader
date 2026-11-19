#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/environment.sh"
mkdir -p "$READER_ROOT/.build-logs"
cd "$READER_ROOT/Vendor/xn-ptts"
# The pinned model and public voice revisions are recorded in docs/.
python3 "$READER_ROOT/scripts/prepare-voices.py"
STAGING="$(mktemp -d "$READER_ROOT/.model-export.XXXXXX")"
cargo run --release -p ptts --example export_coreml --features hub -- \
  --model hf://gradium/phonon-40m-multilingual@1537ce46c64f42903e0d608b132ccb073dac46d2 \
  --voices "$READER_ROOT/.voice-input" "$STAGING"
python3 "$READER_ROOT/scripts/verify-models.py" "$STAGING"
if [ -d "$READER_ROOT/Models" ]; then
  BACKUP="$(mktemp -d "$READER_ROOT/.build-logs/model-backup.XXXXXX")"
  mv "$READER_ROOT/Models" "$BACKUP/Models"
fi
mv "$STAGING" "$READER_ROOT/Models"
printf 'Exported multilingual models to %s/Models\n' "$READER_ROOT"
