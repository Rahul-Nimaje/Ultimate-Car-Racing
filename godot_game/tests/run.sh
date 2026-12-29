#!/usr/bin/env bash
# Tests the driving model, track and race rules without opening a window.
set -euo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-../tools/godot}"
"$godot" --headless --import >/dev/null 2>&1
"$godot" --headless --script res://tests/core_test.gd &
core=$!
"$godot" --headless --fixed-fps 60 --script res://tests/touch_test.gd &
touch=$!
"$godot" --headless --fixed-fps 60 --script res://tests/play_test.gd
wait "$core"
wait "$touch"
# Every map.
waiting=()
for map in harbor_loop old_town skyline_ring riverside; do
  "$godot" --headless --script res://tests/maps_test.gd -- "$map" &
  waiting+=($!)
done
for one in "${waiting[@]}"; do wait "$one"; done
# Every way to steer, on a quick phone and on a slow one.
for fps in 60 15; do
  waiting=()
  for way in buttons swipe wheel tilt; do
    "$godot" --headless --fixed-fps "$fps" --script res://tests/steering_test.gd -- "$way" &
    waiting+=($!)
  done
  for one in "${waiting[@]}"; do wait "$one"; done
done
