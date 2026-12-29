#!/usr/bin/env bash
# Applies every migration to a throwaway Postgres and runs the SQL tests. Needs only Docker.
set -euo pipefail
cd "$(dirname "$0")/.."
name="usr-dbtest-$$"
docker run -d --rm --name "$name" -e POSTGRES_PASSWORD=x "${PG_IMAGE:-postgres:17-alpine}" >/dev/null
trap 'docker stop "$name" >/dev/null' EXIT
# TCP check: the image's init phase only listens on the unix socket.
for _ in $(seq 60); do docker exec "$name" pg_isready -q -h 127.0.0.1 && break; sleep 0.5; done
cat tests/stub.sql migrations/*.sql tests/game_test.sql tests/friends_test.sql |
  docker exec -i "$name" psql -q -v ON_ERROR_STOP=1 -U postgres

# Ten players open the same link at the same moment, and swap rooms: the limit holds and nothing locks up.
sql() { docker exec -i "$name" psql -qtA -U postgres; }
sql < tests/crowd_setup.sql
code=$(echo "select code from race_lobbies where max_players = 4 and host_id = (select id from auth.users order by id limit 1)" | sql)
for i in $(seq 2 11); do
  echo "select join_lobby(('00000000-0000-4000-8000-' || lpad('$i', 12, '0'))::uuid, '$code')" | sql >/dev/null 2>&1 &
done
wait
echo "select 'ten at once: ' || count(*) || ' got in, ' || count(distinct slot) || ' places' from race_lobby_players
  where lobby_id = (select id from race_lobbies where code = '$code')" | sql | tee /dev/stderr | grep -q "4 got in, 4 places"
sql < tests/crowd_swap.sql
for i in 1 2; do
  { for n in $(seq 40); do echo "select join_lobby(('00000000-0000-4000-8000-' || lpad('2$i', 12, '0'))::uuid, (select code from race_lobbies where id = ('00000000-0000-4000-9000-00000000000' || (1 + ($n + $i) % 2))::uuid)) is null;"; done; } |
    docker exec -i "$name" psql -qtA -v ON_ERROR_STOP=1 -U postgres >/dev/null &
  swaps[i]=$!
done
for one in "${swaps[@]}"; do wait "$one"; done
echo ALL DATABASE TESTS PASSED
