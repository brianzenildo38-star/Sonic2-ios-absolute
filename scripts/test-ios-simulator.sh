#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT/ios/Sonic2Absolute.xcodeproj"
SCHEME="Sonic2Absolute"
BUNDLE_ID="com.brianzenildo.sonic2absolute"
DERIVED="$ROOT/build/ios/simulator-test-derived"
RESULT="$ROOT/build/ios/Sonic2AbsoluteUITests.xcresult"

command -v xcodebuild >/dev/null 2>&1 || { echo "::error::xcodebuild is unavailable."; exit 1; }
command -v xcrun >/dev/null 2>&1 || { echo "::error::xcrun is unavailable."; exit 1; }

SIMULATOR_UDID="${IOS_SIMULATOR_UDID:-}"
if [[ -z "$SIMULATOR_UDID" ]]; then
    SIMULATOR_UDID="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
payload = json.load(sys.stdin)
for runtime, devices in payload.get("devices", {}).items():
    for device in devices:
        if device.get("isAvailable") and device.get("name", "").startswith("iPhone"):
            print(device["udid"])
            raise SystemExit(0)
raise SystemExit("No available iPhone simulator was found.")
')"
fi

echo "Using iOS Simulator device: $SIMULATOR_UDID"
xcrun simctl boot "$SIMULATOR_UDID" 2>/dev/null || true
xcrun simctl bootstatus "$SIMULATOR_UDID" -b

rm -rf "$RESULT"
xcodebuild test \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
    -derivedDataPath "$DERIVED" \
    -resultBundlePath "$RESULT" \
    -parallel-testing-enabled NO \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO

APP_CONTAINER="$(xcrun simctl get_app_container "$SIMULATOR_UDID" "$BUNDLE_ID" data)"
LOG="$APP_CONTAINER/Documents/log.txt"
if [[ ! -s "$LOG" ]]; then
    echo "::error::The simulator app did not create Documents/log.txt."
    exit 1
fi

echo "----- Sonic 2 Absolute simulator log -----"
tail -n 240 "$LOG"
echo "----- End simulator log -----"

require_log() {
    local marker="$1"
    if ! grep -Fq "$marker" "$LOG"; then
        echo "::error::Missing runtime verification marker: $marker"
        tail -n 160 "$LOG" || true
        exit 1
    fi
    echo "Verified: $marker"
}

require_log "iOS startup: InitUserdata complete"
require_log "iOS startup: InitMods complete"
require_log "loaded datapack"
require_log "iOS startup: GameConfig loaded"
require_log "iOS startup: render device ready"
require_log "iOS startup: audio initialization complete"
require_log "iOS startup: first stage initialized"
require_log "[iOS runtime] STAGE_READY list=0 scene=0 folder="
require_log "[iOS test] selecting first regular stage from GameConfig."
require_log "[iOS runtime] STAGE_READY list=1 scene=0 folder="
require_log "[iOS touch] SDL finger-down"
require_log "[iOS touch] hit rect="

if grep -Fq "[iOS runtime] SCRIPT_ERROR" "$LOG"; then
    echo "::error::The engine reported a script error while loading a tested scene."
    exit 1
fi

echo "All iOS simulator startup, title-stage, regular-stage, and touch-hit checks passed."
