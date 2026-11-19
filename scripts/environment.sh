#!/bin/bash
# Source from any working directory; never changes shell startup files.
READER_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [ -d "$READER_ROOT/.tools/cargo" ]; then
  export CARGO_HOME="$READER_ROOT/.tools/cargo"
  export RUSTUP_HOME="$READER_ROOT/.tools/rustup"
  export PATH="$CARGO_HOME/bin:$PATH"
fi
