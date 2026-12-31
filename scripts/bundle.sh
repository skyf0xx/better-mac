#!/bin/bash
# Builds and signs "build/Mac Desktop.app", which holds Explorer.app.
# To run it without installing: open "build/Mac Desktop.app" --args -runInPlace YES
set -euo pipefail
source "$(dirname "$0")/env.sh"
scripts/generate-features.sh
swift build -c release
bin=$(swift build -c release --show-bin-path)
main="build/Mac Desktop.app"
explorer="$main/Contents/Applications/Explorer.app"
rm -rf "$main"

assemble() { # <executable> <app>
  mkdir -p "$2/Contents/MacOS" "$2/Contents/Resources"
  cp "$bin/$1" "$2/Contents/MacOS/$1"
  cp "Resources/$1-Info.plist" "$2/Contents/Info.plist"
  cp "Resources/$1.icns" "$2/Contents/Resources/$1.icns"
}
assemble Shell "$main"
assemble Explorer "$explorer"
# Inner app first: the outer signature covers it.
for app in "$explorer" "$main"; do
  codesign --force --options runtime --entitlements Resources/App.entitlements --sign "Apple Development" "$app"
done
codesign --verify --strict --deep "$main"
