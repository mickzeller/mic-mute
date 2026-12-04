#!/bin/bash
# Builds MicMute, installs it to /Applications, and starts it, replacing any running copy.
set -euo pipefail
cd "$(dirname "$0")"

DEST="/Applications/MicMute.app"

./build.sh
./check.sh

# Stopping it this way leaves a muted mic muted; the new copy picks that state up on launch.
pkill -x MicMute || true
while pgrep -x MicMute >/dev/null; do sleep 0.1; done

rm -rf "$DEST"
ditto build/MicMute.app "$DEST"
# One copy on the machine: the build output has done its job.
rm -rf build/MicMute.app
open "$DEST"

echo "Installed and launched $DEST"
