#!/usr/bin/env bash
# Runs the game's server on this computer, so phones on the same WiFi can play together without a Supabase
# account. Needs Docker and Node. `tools/local_server.sh stop` ends it; players and results are kept.
set -euo pipefail
cd "$(dirname "$0")/.."
supabase=${SUPABASE:-npx --yes supabase@3.8.0}
if [ "${1:-}" = stop ]; then exec $supabase stop; fi
$supabase start -x studio,imgproxy,storage-api,logflare,vector,postgres-meta,supavisor >/dev/null
$supabase migration up --local >/dev/null
address=$(ip -4 route get 1.1.1.1 | grep -oP 'src \K\S+')
key=$($supabase status -o env 2>/dev/null | sed -n 's/^PUBLISHABLE_KEY="\(.*\)"$/\1/p')
cat >.env.local <<TEXT
SUPABASE_URL=http://$address:54321
SUPABASE_PUBLISHABLE_KEY=$key
TEXT
cat <<TEXT
The server is running at http://$address:54321, and its settings are in .env.local.
Build an app for it with:
  ENV_FILE=.env.local OUT=ultimate-racing-wifi.apk tools/build_apk.sh
The address is part of the app. When the router gives this computer another one, run both again.
TEXT
