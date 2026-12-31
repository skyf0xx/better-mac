#!/bin/bash
# Builds "build/Mac Desktop <version>.dmg". The version comes from Resources/Shell-Info.plist.
set -euo pipefail
source "$(dirname "$0")/env.sh"
scripts/bundle.sh
version=$(plutil -extract CFBundleShortVersionString raw Resources/Shell-Info.plist)
image="build/Mac Desktop $version.dmg"
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto "build/Mac Desktop.app" "$staging/Mac Desktop.app"
ln -s /Applications "$staging/Applications"
hdiutil create -quiet -ov -format UDZO -volname "Mac Desktop" -srcfolder "$staging" "$image"
hdiutil verify -quiet "$image"
echo "$image"
