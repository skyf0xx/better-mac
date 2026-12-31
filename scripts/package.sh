#!/bin/bash
# Usage: scripts/package.sh [image]. Builds "build/Better Mac <version>.dmg", or the image named. The version comes from Resources/Shell-Info.plist.
set -euo pipefail
source "$(dirname "$0")/env.sh"
scripts/bundle.sh
version=$(plutil -extract CFBundleShortVersionString raw Resources/Shell-Info.plist)
image=${1:-"build/Better Mac $version.dmg"}
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto "build/Better Mac.app" "$staging/Better Mac.app"
cp "Resources/If macOS blocks Better Mac.txt" "$staging/"
ln -s /Applications "$staging/Applications"
hdiutil create -quiet -ov -format UDZO -volname "Better Mac" -srcfolder "$staging" "$image"
hdiutil verify -quiet "$image"
echo "$image"
