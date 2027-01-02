#!/bin/bash
# Usage: scripts/playground.sh [-tour YES]. Opens the taskbar previews with made-up apps, next to the installed app.
# With -tour it plays every animation once, slowly, and quits.
set -euo pipefail
source "$(dirname "$0")/env.sh"
export PREVIEW_PLAYGROUND=1
scripts/generate-features.sh
build=(--scratch-path .build/playground --product PreviewPlayground)
swift build "${build[@]}"
exec "$(swift build "${build[@]}" --show-bin-path)/PreviewPlayground" "$@"
