#!/bin/bash
# Redraws icon/AppIcon.icns from icon/draw.swift. Only needed after changing the drawing;
# the .icns is checked in, so a normal build doesn't run this.
set -euo pipefail
cd "$(dirname "$0")/.."

ICONSET="build/AppIcon.iconset"

mkdir -p build
swiftc -O -swift-version 5 -module-cache-path build/ModuleCache icon/draw.swift -o build/draw-icon

rm -rf "$ICONSET"
build/draw-icon "$ICONSET"
iconutil --convert icns --output icon/AppIcon.icns "$ICONSET"

echo "Wrote icon/AppIcon.icns"
