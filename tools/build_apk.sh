#!/usr/bin/env bash
# Builds shiftline.apk for the server in .env. Uses Flutter, or Docker when Flutter is not installed;
# the first build with Docker downloads about 2 GB. ENV_FILE and OUT choose other files.
# BUNDLE=1 builds shiftline.aab for Google Play instead; see docs/release.md.
set -euo pipefail
cd "$(dirname "$0")/.."
. tools/env.sh
need SUPABASE_URL SUPABASE_PUBLISHABLE_KEY
out=${OUT:-shiftline.apk}
build="flutter build apk --release --target-platform android-arm64 --split-per-abi --dart-define-from-file"
made=build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
if [ -n "${BUNDLE:-}" ]; then
  need SUPPORT_EMAIL
  [ -f flutter_app/android/key.properties ] || { echo "Missing flutter_app/android/key.properties; see docs/release.md." >&2; exit 1; }
  out=${OUT:-shiftline.aab}
  build="flutter build appbundle --release --target-platform android-arm64 --dart-define-from-file"
  made=build/app/outputs/bundle/release/app-release.aab
fi
tools/export_game.sh
if command -v flutter >/dev/null; then
  settings=$(realpath "$env_file")
  (cd flutter_app && $build="$settings")
  cp "flutter_app/$made" "$out"
else
  # Works on a copy, so nothing in the project ends up owned by root.
  mkdir -p "$(dirname "$out")"
  docker run --rm -v "$PWD/flutter_app:/src:ro" -v "$(realpath "$env_file"):/settings.env:ro" \
    -v "$(realpath "$(dirname "$out")"):/out" -v usr-gradle:/root/.gradle -v usr-ndk:/opt/android-sdk-linux/ndk \
    -v usr-cmake:/opt/android-sdk-linux/cmake ghcr.io/cirruslabs/flutter:stable bash -c "
      set -e; cp -r /src /app; cd /app; $build=/settings.env
      install -o $(id -u) -g $(id -g) -m 644 $made '/out/$(basename "$out")'"
fi
echo "Built $out for $SUPABASE_URL"
