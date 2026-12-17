#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
port=$((20000 + $$ % 30000))
dir=$(mktemp -d "${TMPDIR:-/tmp}/and-peers.XXXXXXXX")
round_dir="$dir"
server=""
a=""
b=""
stop_peer() {
    if [[ -n "$1" ]]; then
        kill "$1" 2>/dev/null || true
        wait "$1" 2>/dev/null || true
    fi
}
cleanup() {
    local status=$?
    stop_peer "$a"
    stop_peer "$b"
    stop_peer "$server"
    if ((status)); then
        cat "$round_dir"/*.log >&2
    fi
    rm -rf -- "$dir"
}
trap cleanup EXIT
mkdir "$dir/server" "$dir/clients"
echo peers-test-private-note > "$dir/note"
# Separate storage prevents a client from relying on the host's campaign files.
launch() {
    local home="$1"
    shift
    HOME="$dir/$home" XDG_DATA_HOME="$dir/$home" exec "$godot" --headless --script tests/peers.gd -- --offline --port="$port" "$@"
}
await_line() {
    local pid="$1" file="$2" expected="$3"
    for ((i=0;i<120;i++)); do
        if [[ -f "$file" ]] && grep -q "^$expected" "$file"; then return 0; fi
        kill -0 "$pid" 2>/dev/null || return 1
        sleep 0.1
    done
    echo "Timeout waiting for $expected" >&2
    return 1
}
round() {
    local first="$1" second="$2"
    shift 2
    round_dir=$(mktemp -d "$dir/round.XXXXXXXX")
    local barrier="$round_dir/start"
    local slot=expedition
    local options=()
    if [[ "$first" == north ]]; then options=(--notes="$dir/note"); else options=(--resume); fi
    if [[ "${1:-}" == --split-disconnect ]]; then slot=split; fi
    launch server --server --slot="$slot" "${options[@]}" "$@" >"$round_dir/server.log" 2>&1 &
    server=$!
    await_line "$server" "$round_dir/server.log" "SERVER READY"
    launch clients --join=127.0.0.1 --profile="$first" --barrier="$barrier" "$@" >"$round_dir/first.log" 2>&1 &
    a=$!
    await_line "$a" "$round_dir/first.log" "JOINED"
    launch clients --join=127.0.0.1 --profile="$second" --barrier="$barrier" "$@" >"$round_dir/second.log" 2>&1 &
    b=$!
    await_line "$b" "$round_dir/second.log" "JOINED"
    touch "$barrier"
    await_line "$b" "$round_dir/second.log" "PASS"
    await_line "$a" "$round_dir/first.log" "PASS"
    if [[ "$slot" == split ]]; then await_line "$server" "$round_dir/server.log" "DELEGATION SAVED"; fi
    wait "$a"
    a=""
    wait "$b"
    b=""
    stop_peer "$server"
    server=""
    if grep -q 'SCRIPT ERROR' "$round_dir"/*.log; then return 1; fi
    grep '^PASS' "$round_dir/first.log" "$round_dir/second.log" | cut -d: -f2-
}
round north south
# Reverse the order so fresh first-come assignments cannot accidentally pass.
round south north --resume
round north south --split-disconnect
round_dir=$(mktemp -d "$dir/round.XXXXXXXX")
launch server --host --slot=loom --state-loom --barrier="$round_dir/loom" >"$round_dir/server.log" 2>&1 &
server=$!
await_line "$server" "$round_dir/server.log" "SERVER READY"
launch clients --join=127.0.0.1 --profile=south --state-loom --barrier="$round_dir/loom" >"$round_dir/guest.log" 2>&1 &
a=$!
await_line "$a" "$round_dir/guest.log" "PASS"
await_line "$server" "$round_dir/server.log" "PASS"
wait "$a"
a=""
stop_peer "$server"
server=""
if grep -q 'SCRIPT ERROR' "$round_dir"/*.log; then exit 1; fi
grep '^PASS' "$round_dir/server.log" "$round_dir/guest.log" | cut -d: -f2-
echo "PASS two client seats, independent movement, private projection and restart"
