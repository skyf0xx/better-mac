#!/bin/bash
# Usage: scripts/test.sh <runtime|core|system|features> [module]
set -euo pipefail
source "$(dirname "$0")/env.sh"
layer=${1:?layer required}
case "$layer" in
  runtime) dir=Tests/RuntimeTests ;;
  core) dir=Tests/CoreTests ;;
  system) dir=Tests/SystemTests ;;
  features) dir=Tests/FeaturesTests ;;
  *) echo "unknown layer: $layer" >&2; exit 2 ;;
esac
[ $# -ge 2 ] && dir="$dir/$2"
grep -rqs '@Test' "$dir" || { echo "no tests in $dir" >&2; exit 1; }
if grep -rnE '^ *(@[A-Za-z_]+ +)*import +(AppKit|SwiftUI|Cocoa|ApplicationServices|ScreenCaptureKit)' Sources/Core; then
  echo "Sources/Core must not import macOS UI frameworks" >&2; exit 1
fi
scripts/generate-features.sh
swift test
