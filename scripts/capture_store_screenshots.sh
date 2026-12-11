#!/bin/bash
# App Store screenshots of the purchase flow (M272), status bar included.
# Usage: scripts/capture_store_screenshots.sh [simulator-id]
# Default: the iPhone 17 Pro Max simulator (1320x2868, the App Store's 6.9").
set -euo pipefail
SIM=${1:-$(xcrun simctl list devices available | grep -m1 "iPhone 17 Pro Max" | grep -oE '[0-9A-F-]{36}')}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT="$ROOT/apps/mobile_flutter/build/screenshots"
LOG=$(mktemp)
rm -rf "$OUT" && mkdir -p "$OUT"
xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl bootstatus "$SIM" -b >/dev/null
xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState charged \
  --batteryLevel 100 --cellularBars 4 --wifiBars 3 --dataNetwork wifi
xcrun simctl ui "$SIM" appearance dark
# Watch the log: each STORE_SHOT:<name> marker → a simulator screenshot.
( tail -n0 -F "$LOG" 2>/dev/null | while read -r line; do
    case "$line" in
      *STORE_SHOT:*) name=${line##*STORE_SHOT:}; name=${name//[^A-Za-z0-9_]/}
        sleep 3
        xcrun simctl io "$SIM" screenshot --type=png "$OUT/$name.png" >/dev/null 2>&1 \
          && echo "[shots] $name" ;;
    esac
  done ) &
WATCH=$!
cd "$ROOT/apps/mobile_flutter"
flutter drive --flavor dev --dart-define=ROAVVY_ENV=dev --dart-define=ROAVVY_COMMERCE=true \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/screenshots/store_screenshots_test.dart \
  -d "$SIM" > "$LOG" 2>&1 || { tail -30 "$LOG"; kill $WATCH; exit 1; }
sleep 4; kill $WATCH 2>/dev/null || true
grep -E "All tests|Some tests" "$LOG" || true
ls "$OUT"
