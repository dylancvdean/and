#!/bin/sh
set -eu
cd "$(dirname "$0")"
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
if [ ! -x .venv/bin/python ]; then
    echo "Install the MLX runtime first. See README.md." >&2
    exit 1
fi
export HF_HUB_OFFLINE=1
export BASE_URL=http://127.0.0.1:8291/v1
export INSTRUCT_URL=$BASE_URL
./inference/local.sh --slots "${SLOTS:-2}" --budget-gib "${BUDGET_GIB:-0}" --max-request-kib "${MAX_REQUEST_KIB:-4096}" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for n in $(seq 1 60); do
    kill -0 "$pid" 2>/dev/null || exit 1
    if curl -fsS "$BASE_URL/health" >/dev/null 2>&1; then
        if [ "${1:-}" = "--server" ]; then
            "$godot" --headless -- --live "$@"
        else
            "$godot" -- --live "$@"
        fi
        exit 0
    fi
    sleep 0.5
done
echo "MLX did not start on port 8291" >&2
exit 1
