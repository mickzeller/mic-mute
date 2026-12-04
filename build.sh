#!/bin/bash
# Builds build/MicMute.app with just the Command Line Tools (no Xcode project needed).
set -euo pipefail
cd "$(dirname "$0")"

APP="build/MicMute.app"
BINARY="$APP/Contents/MacOS/MicMute"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -O -swift-version 5 \
    -target "$(uname -m)-apple-macos14.0" \
    -module-cache-path build/ModuleCache \
    Sources/*.swift \
    -o "$BINARY"

cp Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature with the hardened runtime and NO entitlements. Without the
# audio-input entitlement the OS refuses to let this process record, so
# "this app can't listen" is enforced by macOS, not just by our code.
codesign --force --sign - --options runtime "$APP"

echo "Built $APP"
