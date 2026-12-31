#!/bin/bash
# Usage: scripts/release.sh "<what changed>". Tests, builds, pushes and publishes the version in Resources/Shell-Info.plist.
set -euo pipefail
source "$(dirname "$0")/release-env.sh"
changes=${1:?say what changed, for the release notes}
version=$(plutil -extract CFBundleShortVersionString raw Resources/Shell-Info.plist)
tag="v$version"
image="build/release/Better-Mac.dmg"
fail() { echo "$1" >&2; exit 1; }

[ "$(git branch --show-current)" = master ] || fail "releases are made from master"
git diff --quiet HEAD || fail "commit your changes first"
[ "$version" = "$(plutil -extract CFBundleShortVersionString raw Resources/Explorer-Info.plist)" ] || fail "the two apps have different versions"
[ -z "$(git ls-remote --tags origin "$tag")" ] || fail "$tag is already released, raise the version"

scripts/test.sh core
password=$(security find-generic-password -s "$release_keychain_item" -w) || fail "run scripts/release-identity.sh first"
security unlock-keychain -p "$password" "$release_keychain"
mkdir -p "$(dirname "$image")"
SIGN_IDENTITY="$release_identity" SIGN_KEYCHAIN="$release_keychain" scripts/package.sh "$image"
# An Apple certificate would publish the developer's name.
[ "$(codesign -dvv "build/Better Mac.app" 2>&1 | grep -c '^Authority=')" = 1 ] || fail "the build has the wrong signature"
if LC_ALL=C grep -rqaF "$HOME" "build/Better Mac.app"; then fail "the build contains paths of this Mac"; fi

git push origin master
gh release create "$tag" "$image" --target "$(git rev-parse HEAD)" --title "Better Mac $version" --notes "$changes

Needs macOS 27 and Apple Silicon.

$(sed -e '1s/^/### /' "Resources/If macOS blocks Better Mac.txt")"
git fetch -q --tags origin
