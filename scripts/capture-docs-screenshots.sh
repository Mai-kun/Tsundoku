#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DATA_DIR="${1:-data-dev}"
OUT_DIR="${2:-docs/images}"
PORT="${3:-5199}"

if [ ! -f "$DATA_DIR/tracker.db" ]; then
  node scripts/seed-dev-db.mjs --data-dir "$DATA_DIR" --port "$((PORT - 1))"
fi

SERVER_BIN="$ROOT/dist/Tsundoku-Portable/Tsundoku"
if [ -x "$SERVER_BIN" ]; then
  "$SERVER_BIN" --headless --data-dir "$ROOT/$DATA_DIR" --port "$PORT" &
else
  dotnet run --project MediaTracker.Server -- --headless --data-dir "$ROOT/$DATA_DIR" --port "$PORT" &
fi
SRV_PID=$!
trap 'kill "$SRV_PID" 2>/dev/null || true' EXIT

for _ in $(seq 1 90); do
  if curl -fsS "http://127.0.0.1:$PORT/api/media" >/dev/null 2>&1; then
    break
  fi
  sleep 0.3
done

mkdir -p "$ROOT/$OUT_DIR"
export TSUNDOKU_SCREENSHOT_BASE_URL="http://127.0.0.1:$PORT"
export TSUNDOKU_SCREENSHOT_OUT_DIR="$ROOT/$OUT_DIR"
(cd tsundoku-flutter && flutter test test/screenshots/docs_screenshots_test.dart)
