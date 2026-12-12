#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export HF_HUB_OFFLINE=1
export BASE_URL=http://127.0.0.1:8294/v1
export INSTRUCT_URL=$BASE_URL
./inference/local.sh --slots "${SLOTS:-2}" --port 8294 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for n in $(seq 1 60); do
    kill -0 "$pid"
    if curl -fsS "$BASE_URL/health" >/dev/null 2>&1; then
        "${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}" --headless --script tests/expedition.gd -- --live
        exit 0
    fi
    sleep 0.5
done
exit 1
