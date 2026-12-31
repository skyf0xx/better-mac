#!/bin/bash
# Builds and signs "build/Better Mac.app", which holds Explorer.app.
# Signs with SIGN_IDENTITY from SIGN_KEYCHAIN when they are set, or else with the Apple Development certificate.
# To run it without installing: open "build/Better Mac.app" --args -runInPlace YES
set -euo pipefail
source "$(dirname "$0")/env.sh"
scripts/generate-features.sh
swift build -c release
bin=$(swift build -c release --show-bin-path)
main="build/Better Mac.app"
explorer="$main/Contents/Applications/Explorer.app"
rm -rf "$main"

assemble() { # <executable> <app>
  mkdir -p "$2/Contents/MacOS" "$2/Contents/Resources"
  cp "$bin/$1" "$2/Contents/MacOS/$1"
  # The debug information holds the source paths, and so the developer's account name.
  strip -S "$2/Contents/MacOS/$1"
  cp "Resources/$1-Info.plist" "$2/Contents/Info.plist"
  cp "Resources/$1.icns" "$2/Contents/Resources/$1.icns"
}
assemble Shell "$main"
assemble Explorer "$explorer"
signing=(--sign "${SIGN_IDENTITY:-Apple Development}")
[ -n "${SIGN_KEYCHAIN:-}" ] && signing+=(--keychain "$SIGN_KEYCHAIN")
# Inner app first: the outer signature covers it.
for app in "$explorer" "$main"; do
  codesign --force --options runtime --entitlements Resources/App.entitlements "${signing[@]}" "$app"
done
codesign --verify --strict --deep "$main"
