#!/bin/bash
# Usage: scripts/probe.sh <module>. Compiles Probes/<module>/*.swift and runs it.
set -euo pipefail
source "$(dirname "$0")/env.sh"
module=${1:?module required}
compgen -G "Probes/$module/*.swift" >/dev/null || { echo "no probe for $module" >&2; exit 1; }
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
swiftc -swift-version 6 -parse-as-library Probes/"$module"/*.swift -o "$out/probe"
"$out/probe"
