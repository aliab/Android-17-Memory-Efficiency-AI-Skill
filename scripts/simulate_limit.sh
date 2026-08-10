#!/usr/bin/env bash
# Enforce an Android 17 memory limit on a running app and watch what happens.
#
# Usage: ./simulate_limit.sh <applicationId> [limitMB]
#   ./simulate_limit.sh com.example.app 256
#   ./simulate_limit.sh com.example.app          # just report status + meminfo
#
# The limit is a no-op on devices that don't impose memory limits.
# The PID changes on every process restart — re-run after a kill.

set -uo pipefail
PKG="${1:-}"
LIMIT="${2:-}"

[ -z "$PKG" ] && { echo "Usage: $0 <applicationId> [limitMB]" >&2; exit 1; }
command -v adb >/dev/null || { echo "adb not on PATH" >&2; exit 1; }

DEVICES=$(adb devices | awk 'NR>1 && $2=="device" {print $1}' | wc -l | tr -d ' ')
[ "$DEVICES" -eq 0 ] && { echo "No device connected." >&2; exit 1; }

echo "== Limiter status =="
adb shell am memory-limiter status 2>&1 || echo "  (this device may not impose memory limits)"

PID=$(adb shell pidof "$PKG" | tr -d '\r' | awk '{print $1}')
[ -z "$PID" ] && { echo "$PKG is not running. Launch it first." >&2; exit 1; }
echo "PID: $PID"

echo
echo "== Baseline meminfo =="
adb shell dumpsys meminfo "$PKG" | sed -n '1,30p'

if [ -n "$LIMIT" ]; then
  echo
  echo "== Imposing ${LIMIT}MB limit on PID $PID =="
  adb shell am memory-limiter manual "$PID" "${LIMIT}MB"
  echo "Now exercise the app: navigate the heaviest screens, rotate, background/foreground."
  echo "Ctrl-C to stop watching. Restore with:"
  echo "    adb shell am memory-limiter manual $PID none"
  echo
  while true; do
    sleep 5
    ALIVE=$(adb shell pidof "$PKG" | tr -d '\r' | awk '{print $1}')
    if [ -z "$ALIVE" ]; then
      echo
      echo "*** Process died. Checking exit reason ***"
      adb shell dumpsys activity exit-info "$PKG" 2>/dev/null | grep -iE 'reason|description|MemoryLimiter' \
        || echo "  Query ApplicationExitInfo in-app for the 'MemoryLimiter:AnonSwap' description."
      exit 0
    fi
    TOTAL=$(adb shell dumpsys meminfo "$PKG" | grep -E '^\s+TOTAL PSS' | head -1 | tr -d '\r')
    echo "alive (pid $ALIVE)  $TOTAL"
  done
fi
