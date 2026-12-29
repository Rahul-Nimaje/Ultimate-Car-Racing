#!/usr/bin/env bash
# Puts the game's server on the internet, so friends can join from any network. Safe to run again after changes.
#   1. Create a project at https://supabase.com/dashboard, only for this game
#   2. Put its address in .env as SUPABASE_URL
#   3. npx supabase@3.8.0 login
#   4. tools/deploy_server.sh
# It asks before it changes settings or the database, and fills in the publishable key in .env when it is empty.
set -euo pipefail
cd "$(dirname "$0")/.."
. tools/env.sh
need SUPABASE_URL
[[ $SUPABASE_URL =~ ^https://([a-z]{20})\.supabase\.co$ ]] || { echo "SUPABASE_URL must look like https://<20 letters>.supabase.co" >&2; exit 1; }
ref=${BASH_REMATCH[1]}
supabase=${SUPABASE:-npx --yes supabase@3.8.0}
$supabase link --project-ref "$ref"
$supabase db push --remote="$ref"
$supabase config push --remote="$ref"
$supabase functions deploy --remote="$ref"
curl -fsS "$SUPABASE_URL/functions/v1/race-invite/ABCD2345" | grep -q ABCD2345
if [ -z "${SUPABASE_PUBLISHABLE_KEY:-}" ]; then
  key=$($supabase projects api-keys --remote="$ref" -o json | grep -oE -m1 'sb_publishable_[A-Za-z0-9_-]+' | head -1 || true)
  if [ -n "$key" ]; then sed -i "s/^SUPABASE_PUBLISHABLE_KEY=.*/SUPABASE_PUBLISHABLE_KEY=$key/" "$env_file"
  else echo "Copy the publishable key from the dashboard (Settings, API keys) into $env_file."; fi
fi
echo "The server is ready at $SUPABASE_URL. Build the app with tools/build_apk.sh"
