#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p .build/screenshot-tools .build/module-cache
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/module-cache}"
tools="$PWD/.build/screenshot-tools"
output="${1:-$PWD/Docs/Images}"
mkdir -p "$output"

# A file named main.swift lets the preview compile with the app's source files.
cp scripts/RenderScreenshots.swift "$tools/main.swift"
swiftc -target "$(uname -m)-apple-macosx13.0" \
    Sources/Device/*.swift Sources/Protocol/*.swift Sources/Bluetooth/*.swift \
    Sources/UI/*.swift "$tools/main.swift" -o "$tools/render"
"$tools/render" "$output"

swift Resources/RenderIcon.swift "$tools/icon.png"
sips -z 160 160 "$tools/icon.png" --out "$output/icon.png" >/dev/null
