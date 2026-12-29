#!/usr/bin/env bash
# Puts the game's server on the internet, so friends can join from any network. Safe to run again after changes.
#   1. Create a project at https://supabase.com/dashboard, only for this game
#   2. npx supabase@3.8.0 login
#   3. tools/deploy_server.sh <project ref>     the ref is the <ref> in https://<ref>.supabase.co
# It asks before it changes settings or the database.
set -euo pipefail
cd "$(dirname "$0")/.."
ref=${1:?Usage: tools/deploy_server.sh <project ref>}
[[ $ref =~ ^[a-z]{20}$ ]] || { echo "A project ref has 20 small letters." >&2; exit 1; }
supabase=${SUPABASE:-npx --yes supabase@3.8.0}
$supabase link --project-ref "$ref"
$supabase db push
$supabase config push --remote="$ref"
$supabase functions deploy --remote="$ref"
url=https://$ref.supabase.co
curl -fsS "$url/functions/v1/race-invite/ABCD2345" | grep -q ABCD2345
cat <<TEXT

The server is ready at $url
Build the app with the publishable key from the dashboard (Settings, API keys; never the secret one):
  cd flutter_app && flutter build apk --release --target-platform android-arm64 --split-per-abi \\
    --dart-define=SUPABASE_URL=$url --dart-define=SUPABASE_PUBLISHABLE_KEY=<key>
TEXT
