#!/bin/bash

# Launch a built DiskHog.app outside XCTest and verify that it remains alive
# long enough to catch startup crashes. This is a smoke test, not a UI test.
#
# Usage:
#   ./scripts/smoke-launch.sh
#   ./scripts/smoke-launch.sh ./build/Build/Products/Release/DiskHog.app
#
# Environment:
#   SMOKE_SECONDS  Number of seconds to keep the app alive (default: 5)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

APP_PATH="${1:-./build/Build/Products/Release/DiskHog.app}"
APP_EXECUTABLE="$APP_PATH/Contents/MacOS/DiskHog"
SMOKE_SECONDS="${SMOKE_SECONDS:-5}"
LOG_FILE="$(mktemp "${TMPDIR:-/tmp}/diskhog-smoke.XXXXXX.log")"
APP_PID=""

cleanup() {
    if [ -n "$APP_PID" ] && kill -0 "$APP_PID" >/dev/null 2>&1; then
        kill "$APP_PID" >/dev/null 2>&1 || true
        wait "$APP_PID" >/dev/null 2>&1 || true
    fi
    rm -f "$LOG_FILE"
}
trap cleanup EXIT

if [ ! -x "$APP_EXECUTABLE" ]; then
    echo "❌ DiskHog executable not found at $APP_EXECUTABLE"
    exit 1
fi

echo "🚀 Launching $APP_PATH for ${SMOKE_SECONDS}s..."

DISKHOG_UI_TESTING=1 "$APP_EXECUTABLE" >"$LOG_FILE" 2>&1 &
APP_PID=$!

sleep "$SMOKE_SECONDS"

if ! kill -0 "$APP_PID" >/dev/null 2>&1; then
    echo "❌ DiskHog exited during launch smoke test."
    if [ -s "$LOG_FILE" ]; then
        echo ""
        echo "App output:"
        sed -n '1,120p' "$LOG_FILE"
    fi
    exit 1
fi

echo "✅ DiskHog stayed alive for ${SMOKE_SECONDS}s."
