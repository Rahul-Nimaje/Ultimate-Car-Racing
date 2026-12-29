#!/usr/bin/env bash
# Plays the race on this computer.
set -euo pipefail
cd "$(dirname "$0")"
tools/setup.sh
[ -d godot_game/.godot ] || tools/godot --headless --path godot_game --import >/dev/null 2>&1
exec tools/godot --path godot_game "$@"
