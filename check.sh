#!/bin/bash
# Checks a built MicMute.app against the security claims in the README:
# signed with the hardened runtime, no entitlements, and no imports that could
# record audio, read the keyboard, reach the network, or run other programs.
set -euo pipefail
cd "$(dirname "$0")"

APP="${1:-build/MicMute.app}"
BINARY="$APP/Contents/MacOS/MicMute"
failed=0

fail() {
    echo "FAIL: $1"
    failed=1
}

codesign --verify --strict "$APP" || fail "signature does not verify"

signature="$(codesign -d --verbose=2 "$APP" 2>&1)"
grep -q 'flags=.*runtime' <<<"$signature" || fail "hardened runtime is not enabled"

entitlements="$(codesign -d --entitlements - "$APP" 2>/dev/null)"
[ -z "$entitlements" ] || fail "app has entitlements, expected none"

if /usr/libexec/PlistBuddy -c "Print :NSMicrophoneUsageDescription" "$APP/Contents/Info.plist" >/dev/null 2>&1; then
    fail "Info.plist asks for microphone access"
fi

imports="$(nm -u "$BINARY" 2>/dev/null)"
# Positive control: if we can't see a symbol we know is there, the scan below proves nothing.
grep -q '^_AudioObjectSetPropertyData$' <<<"$imports" || fail "could not read the binary's imports"

# C functions, matched exactly.
forbidden_functions='socket|connect|getaddrinfo|sendto|recvfrom|system|popen|posix_spawn|posix_spawnp|execv|execve|execvp|fork|dlopen|AudioDeviceStart|AudioDeviceCreateIOProcID|AudioDeviceCreateIOProcIDWithBlock|CGEventTapCreate|CGEventSourceKeyState'
# Framework families, matched anywhere in the symbol name.
forbidden_families='NSURLSession|NSURLConnection|CFNetwork|CFSocket|CFStream|NSStream|nw_connection|AVCapture|AVAudio|AudioUnit|AudioQueue|AudioComponent|IOHID|NSTask|NSAppleScript'

hits="$(grep -E "^_($forbidden_functions)\$|$forbidden_families" <<<"$imports" || true)"
if [ -n "$hits" ]; then
    fail "binary imports symbols it should not need:"
    echo "$hits"
fi

if [ "$failed" -ne 0 ]; then
    exit 1
fi
echo "OK: $APP is signed with the hardened runtime, has no entitlements, and imports nothing forbidden."
