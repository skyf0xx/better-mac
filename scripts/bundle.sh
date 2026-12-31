#!/bin/bash
# Builds and signs build/Shell.app and build/Explorer.app.
set -euo pipefail
source "$(dirname "$0")/env.sh"
scripts/generate-features.sh
swift build -c release
bin=$(swift build -c release --show-bin-path)
for app in Shell Explorer; do
  root="build/$app.app/Contents"
  rm -rf "build/$app.app"
  mkdir -p "$root/MacOS"
  cp "$bin/$app" "$root/MacOS/$app"
  cp "Resources/$app-Info.plist" "$root/Info.plist"
  if [ -f "Resources/$app.icns" ]; then
    mkdir -p "$root/Resources"
    cp "Resources/$app.icns" "$root/Resources/$app.icns"
  fi
  codesign --force --options runtime --sign "Apple Development" "build/$app.app"
  codesign --verify --strict "build/$app.app"
done
