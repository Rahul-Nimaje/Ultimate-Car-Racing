#!/usr/bin/env bash
# Tests the driving model, tracks, race rules and ceremonies without opening a window, four at a time
# (JOBS=2 for fewer). Every failed test shows its whole output.
set -euo pipefail
cd "$(dirname "$0")/.."
export GODOT="${GODOT:-../tools/godot}"
"$GODOT" --headless --import >/dev/null 2>&1
one() {
  local out
  # A script error does not always end a test with an error, so it counts as one.
  if out=$("$GODOT" --headless "$@" 2>&1) && ! grep -q "SCRIPT ERROR" <<<"$out"; then
    grep -E "PASSED|passed" <<<"$out" || echo "ok: $*"
  else
    printf 'FAILED: %s\n%s\n' "$*" "$(head -60 <<<"$out")" >&2
    return 1
  fi
}
export -f one
{
  # The longest first.
  echo "--fixed-fps 60 --script res://tests/play_test.gd"
  echo "--fixed-fps 60 --script res://tests/touch_test.gd"
  # Every way to steer, on a quick phone and on a slow one.
  for fps in 60 15; do
    for way in buttons swipe wheel tilt; do echo "--fixed-fps $fps --script res://tests/steering_test.gd -- $way"; done
  done
  for mode in always skip never; do echo "--fixed-fps 60 --script res://tests/ceremony_test.gd -- $mode"; done
  for people in three two one champion; do echo "--script res://tests/podium_test.gd -- $people"; echo "--script res://tests/overlap_test.gd -- $people"; done
  for map in harbor_loop old_town skyline_ring riverside; do
    echo "--script res://tests/maps_test.gd -- $map"
    echo "--script res://tests/traffic_test.gd -- $map"
  done
  echo "--script res://tests/core_test.gd"
} | xargs -P "${JOBS:-4}" -I{} bash -c 'one $1' _ {}
echo ALL GAME TESTS PASSED
