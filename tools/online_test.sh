#!/usr/bin/env bash
# Guest login and friends races against a real Supabase, with three copies of the game racing each other.
# Takes about four minutes. Needs a running `supabase start`, and:
#   SUPABASE_URL=… SUPABASE_PUBLISHABLE_KEY=… tools/online_test.sh
# FLUTTER is the command for Flutter, when it is not just "flutter".
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
server=("--dart-define=SUPABASE_URL=$SUPABASE_URL" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$SUPABASE_PUBLISHABLE_KEY" "--dart-define=RACE_DIR=$work")
(cd flutter_app && ${FLUTTER:-flutter} test test_server/server_test.dart "${server[@]}")
python3 godot_game/tests/friends.py "$work"/launch{0,1,2}.json | tee "$work/log"
tail -1 "$work/log" >"$work/results.json"
(cd flutter_app && ${FLUTTER:-flutter} test test_server/finish_race.dart "${server[@]}")
echo "ONLINE TEST PASSED"
