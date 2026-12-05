#!/bin/bash
# Builds build/MicMute.app with just the Command Line Tools (no Xcode project needed).
set -euo pipefail
cd "$(dirname "$0")"

APP="build/MicMute.app"
BINARY="$APP/Contents/MacOS/MicMute"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 \
    -target "$(uname -m)-apple-macos14.0" \
    -module-cache-path build/ModuleCache \
    Sources/*.swift \
    -o "$BINARY"

cp Info.plist "$APP/Contents/Info.plist"
# Drawn by icon/make.sh and checked in, so building doesn't depend on redrawing it.
cp icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# If this folder was downloaded as a zip, its files carry a "downloaded from the internet"
# flag, and cp brings that along. The app is built here, so don't mark it as a download.
xattr -cr "$APP"

# Ad-hoc signature with the hardened runtime and NO entitlements. Without the
# audio-input entitlement the OS refuses to let this process record, so
# "this app can't listen" is enforced by macOS, not just by our code.
codesign --force --sign - --options runtime "$APP"

echo "Built $APP"
