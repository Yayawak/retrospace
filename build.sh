#!/usr/bin/env bash
# Build RetroSpace.app into ./build. Usage: ./build.sh [--universal]
set -euo pipefail
cd "$(dirname "$0")"

ARCH=()
if [[ "${1:-}" == "--universal" ]]; then ARCH=(--arch arm64 --arch x86_64); fi

command -v swift >/dev/null || { echo "swift not found. Install Xcode Command Line Tools: xcode-select --install"; exit 1; }

swift build -c release ${ARCH[@]+"${ARCH[@]}"}
BIN_DIR=$(swift build -c release ${ARCH[@]+"${ARCH[@]}"} --show-bin-path)

APP=build/RetroSpace.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/RetroSpace" "$APP/Contents/MacOS/RetroSpace"
strip -x "$APP/Contents/MacOS/RetroSpace"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "warning: ad-hoc codesign failed (app still runs locally)"

BYTES=$(stat -f%z "$APP/Contents/MacOS/RetroSpace")
echo "Built $APP"
echo "Binary: $BYTES bytes ($(( BYTES / 1024 )) KiB), archs: $(lipo -archs "$APP/Contents/MacOS/RetroSpace")"
echo "Bundle: $(du -sk "$APP" | cut -f1) KiB"
