#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/module-cache
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/module-cache}"

args=(--disable-xctest)
if [[ "${SWIFTPM_DISABLE_SANDBOX:-0}" == 1 ]]; then args+=(--disable-sandbox); fi

swiftc_path="$(xcrun --find swiftc)"
testing_plugins="$(dirname "$swiftc_path")/../lib/swift/host/plugins/testing"
if [[ -f "$testing_plugins/libTestingMacros.dylib" ]]; then
    args+=(-Xswiftc -plugin-path -Xswiftc "$testing_plugins")
fi

swift test "${args[@]}" "$@"
