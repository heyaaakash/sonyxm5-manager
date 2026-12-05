#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
CONFIGURATION=debug SKIP_DMG=1 APP_OUTPUT_DIR=.build ./build_app.sh
open -n ".build/Sony XM5 Manager.app" --args "$@"
