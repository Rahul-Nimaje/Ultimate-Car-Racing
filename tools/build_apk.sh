#!/usr/bin/env bash
# Builds ultimate-racing.apk for the server in .env. Uses Flutter, or Docker when Flutter is not installed;
# the first build with Docker downloads about 2 GB. ENV_FILE and OUT choose other files.
set -euo pipefail
cd "$(dirname "$0")/.."
. tools/env.sh
need SUPABASE_URL SUPABASE_PUBLISHABLE_KEY
out=${OUT:-ultimate-racing.apk}
tools/export_game.sh
build="flutter build apk --release --target-platform android-arm64 --split-per-abi --dart-define-from-file"
if command -v flutter >/dev/null; then
  settings=$(realpath "$env_file")
  (cd flutter_app && $build="$settings")
  cp flutter_app/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk "$out"
else
  # Works on a copy, so nothing in the project ends up owned by root.
  mkdir -p "$(dirname "$out")"
  docker run --rm -v "$PWD/flutter_app:/src:ro" -v "$(realpath "$env_file"):/settings.env:ro" \
    -v "$(realpath "$(dirname "$out")"):/out" -v usr-gradle:/root/.gradle -v usr-ndk:/opt/android-sdk-linux/ndk \
    -v usr-cmake:/opt/android-sdk-linux/cmake ghcr.io/cirruslabs/flutter:stable bash -c "
      set -e; cp -r /src /app; cd /app; $build=/settings.env
      install -o $(id -u) -g $(id -g) -m 644 build/app/outputs/flutter-apk/app-arm64-v8a-release.apk '/out/$(basename "$out")'"
fi
echo "Built $out for $SUPABASE_URL"
