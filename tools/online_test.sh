#!/usr/bin/env bash
# Guest login and friends races against a real Supabase, with three copies of the game racing each other.
# Takes about four minutes and leaves test guests and results on the server in .env. To use the one of
# tools/local_server.sh instead: ENV_FILE=.env.local tools/online_test.sh
# FLUTTER is the command for Flutter, when it is not just "flutter".
set -euo pipefail
cd "$(dirname "$0")/.."
. tools/env.sh
need SUPABASE_URL SUPABASE_PUBLISHABLE_KEY
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
server=("--dart-define=SUPABASE_URL=$SUPABASE_URL" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$SUPABASE_PUBLISHABLE_KEY" "--dart-define=RACE_DIR=$work")
# Supabase on the internet refuses the test's made-up email addresses, so email accounts are only tested locally.
case "$SUPABASE_URL" in
  https://*.supabase.co) server+=("--dart-define=SKIP_EMAIL=true"); echo "Skipping the email account tests on a hosted server." ;;
esac
(cd flutter_app && ${FLUTTER:-flutter} test test_server/server_test.dart "${server[@]}")
python3 godot_game/tests/friends.py "$work"/launch{0,1,2}.json | tee "$work/log"
tail -1 "$work/log" >"$work/results.json"
(cd flutter_app && ${FLUTTER:-flutter} test test_server/finish_race.dart "${server[@]}")
echo "ONLINE TEST PASSED"
