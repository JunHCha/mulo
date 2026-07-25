#!/bin/bash
# Builds Mulo.app into ./build. Usage: ./build.sh [--run]
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP=build/Mulo.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/Mulo "$APP/Contents/MacOS/Mulo"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

echo "✓ $APP"
if [[ "${1:-}" == "--run" ]]; then
    open "$APP"
fi
