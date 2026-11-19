#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/environment.sh"
cd "$READER_ROOT/Vendor/xn-ptts"
./ios/build-xcframework.sh
