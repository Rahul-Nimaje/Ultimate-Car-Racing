#!/usr/bin/env bash
# Downloads the Godot editor used by play.sh, the tests and the Android build.
set -euo pipefail
cd "$(dirname "$0")"
version=4.8-stable
[ -x godot ] && exit 0
base="https://github.com/godotengine/godot/releases/download/$version"
zip="Godot_v${version}_linux.x86_64.zip"
curl -fLO "$base/$zip"
curl -fsL "$base/SHA512-SUMS.txt" | grep " $zip\$" | sha512sum -c
unzip -qo "$zip" && rm "$zip"
mv "Godot_v${version}_linux.x86_64" godot
