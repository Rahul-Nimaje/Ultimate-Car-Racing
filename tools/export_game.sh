#!/usr/bin/env bash
# Puts the game into the Android app's assets. Run before `flutter build apk` or `flutter run`.
set -euo pipefail
cd "$(dirname "$0")/.."
tools/setup.sh
assets=flutter_app/android/app/src/main/assets
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
tools/godot --headless --path godot_game --import >/dev/null 2>&1
tools/godot --headless --path godot_game --export-pack Pack "$tmp/game.zip" >/dev/null
rm -rf "$assets" && mkdir -p "$assets"
unzip -q "$tmp/game.zip" -d "$assets"
test -f "$assets/project.binary"
# Every script and scene must be there; a missing one would only show when a race starts.
(cd godot_game && find . -name .godot -prune -o \( -name '*.gd' -o -name '*.tscn' \) -not -path './tests/*' -not -path './tools/*' -print) | while read -r file; do
  test -f "$assets/$file.remap" || { echo "Missing in the export: $file" >&2; exit 1; }
done
echo "Game exported to $assets"
