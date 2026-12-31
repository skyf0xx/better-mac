#!/bin/bash
# Builds "build/Better Mac <version>.dmg". The version comes from Resources/Shell-Info.plist.
set -euo pipefail
source "$(dirname "$0")/env.sh"
scripts/bundle.sh
version=$(plutil -extract CFBundleShortVersionString raw Resources/Shell-Info.plist)
image="build/Better Mac $version.dmg"
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto "build/Better Mac.app" "$staging/Better Mac.app"
ln -s /Applications "$staging/Applications"
hdiutil create -quiet -ov -format UDZO -volname "Better Mac" -srcfolder "$staging" "$image"
hdiutil verify -quiet "$image"
echo "$image"
