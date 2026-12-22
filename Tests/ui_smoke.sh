#!/bin/bash
# UI smoke test: launches the app with SNOOPY_SMOKE=1, which opens Settings → History →
# Diagnostics programmatically and quits after ~1.5 s with SNOOPY_SMOKE_OK.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
APP="${SNOOPY_APP:-$ROOT/Snoopy.app}"
if [ ! -x "$APP/Contents/MacOS/Snoopy" ]; then
  echo "Snoopy.app topilmadi — avval ./build.sh" >&2
  exit 1
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
LOG="$TMP/smoke.log"
SNOOPY_SMOKE=1 SNOOPY_SUPPORT_DIR="$TMP/support" "$APP/Contents/MacOS/Snoopy" > "$LOG" 2>&1 &
PID=$!
for _ in $(seq 1 30); do
  if ! kill -0 "$PID" 2>/dev/null; then break; fi
  if grep -q "SNOOPY_SMOKE_OK" "$LOG" 2>/dev/null; then break; fi
  sleep 0.5
done
if grep -q "SNOOPY_SMOKE_OK" "$LOG"; then
  wait "$PID" 2>/dev/null || true
  echo "UI SMOKE PASSED"
  exit 0
fi
kill "$PID" 2>/dev/null || true
echo "UI SMOKE FAILED" >&2
cat "$LOG" >&2
exit 1
