#!/bin/bash
set -eu
set -o pipefail
cd "$(dirname "$0")/.."
export HOME="$PWD/.godot/test-home"
export XDG_DATA_HOME="$HOME"
mkdir -p "$HOME"
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
slot="test_$$"
port=$((20000 + $$ % 30000))
run() {
  output=$("$godot" --headless --quit-after 1200 "$@" 2>&1)
  echo "$output"
  if echo "$output" | grep -q 'SCRIPT ERROR'; then exit 1; fi
}
for test in tests/{run,party,tactics,world,content,expedition,decisions,history,timeline,survey,residents,chronicle,desync,landing,shore,arrival,board,stories,new_game,verticality,party_sites,recruit,loom,intent_coherence,discovery_coherence,effect_transactions,state_coherence,living_world,v5_wiring,m1_entities,m2_orchestration,m3_living_scenes,m4_tactical_5e,m5_world_and_memory,m6_client_2d,m7_release}.gd client/checks.gd; do
  run --script "$test" | grep PASS
done
run -- --offline --slot="$slot" --smoke | grep 'Snapshot 4'
run -- --offline --slot="$slot" --smoke | grep 'Snapshot 4'
for mode in server host; do
  "$godot" --headless --quit-after 1800 -- --offline "--$mode" --port="$port" --slot="${slot}_$mode" &
  pid=$!
  trap 'kill "$pid" 2>/dev/null || true' EXIT
  sleep 1
  run -- --join=127.0.0.1 --port="$port" --smoke | grep 'Snapshot 4'
  kill "$pid"
  wait "$pid" || true
  trap - EXIT
done
