#!/bin/bash
# Lists every Sources/Features/<module> folder; each must define <Module>Feature.
set -euo pipefail
source "$(dirname "$0")/env.sh"
out=Sources/Features/FeatureList.generated.swift
tmp=$(mktemp)
entries=""
for dir in Sources/Features/*/; do
  [ -d "$dir" ] || continue
  name=$(basename "$dir")
  entries+="    $(tr '[:lower:]' '[:upper:]' <<<"${name:0:1}")${name:1}Feature.self,"$'\n'
done
if [ -n "$entries" ]; then
  printf 'import DeskRuntime\n\n@MainActor public let allFeatures: [any Feature.Type] = [\n%s]\n' "$entries" > "$tmp"
fi
cmp -s "$tmp" "$out" 2>/dev/null || cp "$tmp" "$out"
rm -f "$tmp"
