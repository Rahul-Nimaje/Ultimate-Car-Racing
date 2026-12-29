-- Guests and races between friends. Runs after game_test.sql, whose helpers it uses.
\set g '''00000000-0000-4000-8000-0000000000a1'''
insert into auth.users (id, raw_user_meta_data, is_anonymous) values
  ('00000000-0000-4000-8000-0000000000a1', '{"username":"sneaky"}', true),
  ('00000000-0000-4000-8000-0000000000a2', '{}', true),
  ('00000000-0000-4000-8000-0000000000a3', '{"username":"carol"}', false),
  ('00000000-0000-4000-8000-0000000000a4', '{"username":"dave"}', false);

-- Guests
do $$
declare g uuid := '00000000-0000-4000-8000-0000000000a1'; car uuid; taken text;
begin
  assert (select is_guest and username ~ '^guest_[0-9a-f]{12}$' from profiles where id = g), 'guest id';
  assert (select count(distinct username) from profiles where is_guest) = 2, 'guest ids differ';
  assert not (select is_guest from profiles where username = 'carol'), 'an account is no guest';
  assert (select coins from currencies where player_id = g) = 1000, 'guests start like anyone';
  -- A guest name that someone else took does not stop the sign-in.
  taken := 'guest_' || substr(md5('00000000-0000-4000-8000-0000000000a9'), 1, 12);
  update profiles set username = taken where username = 'dave';
  insert into auth.users (id, is_anonymous) values ('00000000-0000-4000-8000-0000000000a9', true);
  assert (select username like 'guest_%' and username <> taken from profiles
          where id = '00000000-0000-4000-8000-0000000000a9'), 'spare guest id';
  update profiles set username = 'dave' where username = taken;

  -- Registering keeps the id, and with it everything the guest owns.
  car := (select selected_player_car_id from profiles where id = g);
  perform purchase_upgrade(g, car, 'engine_1');
  update auth.users set raw_user_meta_data = '{}' where id = g;
  assert (select is_guest from profiles where id = g), 'other changes leave a guest a guest';
  update auth.users set is_anonymous = false where id = g;
  assert (select not p.is_guest and c.coins = 600 and p.selected_player_car_id = car
          from profiles p join currencies c on c.player_id = p.id where p.id = g), 'progress is kept';
  assert (select count(*) from player_upgrades where player_car_id = car) = 1, 'upgrades are kept';
end $$;

-- Rooms
do $$
declare
  h uuid := '00000000-0000-4000-8000-0000000000a1'; j uuid := '00000000-0000-4000-8000-0000000000a2';
  c uuid := '00000000-0000-4000-8000-0000000000a3'; d uuid := '00000000-0000-4000-8000-0000000000a4';
  l jsonb; l2 jsonb; r jsonb; code text; id uuid; n int;
begin
  perform pg_temp.fails(format('select create_lobby(%L,%L,1)', h, 'harbor_loop'), 'BAD_PLAYER_LIMIT');
  perform pg_temp.fails(format('select create_lobby(%L,%L,9)', h, 'harbor_loop'), 'BAD_PLAYER_LIMIT');
  perform pg_temp.fails(format('select create_lobby(%L,%L,2)', h, 'moon'), 'RACE_NOT_FOUND');
  l := create_lobby(h, 'harbor_loop', 3); code := l ->> 'code'; id := (l ->> 'lobbyId')::uuid;
  assert code ~ '^[A-HJKMNP-Z2-9]{8}$' and l ->> 'status' = 'open' and l ->> 'launch' is null, l::text;
  assert (l ->> 'expiresInMs')::int between 3590000 and 3600000, 'an hour to join';
  perform pg_temp.fails(format('select start_lobby(%L,%L)', h, id), 'NEED_MORE_PLAYERS');
  perform pg_temp.fails(format('select join_lobby(%L,%L)', j, 'ZZZZZZZZ'), 'INVITE_INVALID');

  -- Joining, twice, in either case of letters
  l := join_lobby(j, lower(code));
  l2 := join_lobby(j, code);
  assert jsonb_array_length(l -> 'players') = 2 and l -> 'players' = l2 -> 'players', 'a second join changes nothing';
  assert (select count(*) from jsonb_array_elements(l -> 'players') p where (p ->> 'isMe')::bool) = 1, 'me';
  assert join_lobby(h, code) -> 'players' -> 0 ->> 'isHost' = 'true', 'the host can open their own link';
  perform join_lobby(c, code);
  perform pg_temp.fails(format('select join_lobby(%L,%L)', d, code), 'LOBBY_FULL');
  assert jsonb_array_length(join_lobby(c, code) -> 'players') = 3, 'full, but members can come back';
  perform leave_lobby(c, id);
  assert jsonb_array_length(join_lobby(d, code) -> 'players') = 3, 'a freed place can be taken';

  -- Expiry
  update race_lobbies set expires_at = clock_timestamp() - interval '1 second' where race_lobbies.id = (l ->> 'lobbyId')::uuid;
  perform pg_temp.fails(format('select join_lobby(%L,%L)', c, code), 'INVITE_EXPIRED');
  perform pg_temp.fails(format('select join_lobby(%L,%L)', j, code), 'INVITE_EXPIRED');
  perform pg_temp.fails(format('select start_lobby(%L,%L)', h, id), 'INVITE_EXPIRED');
  update race_lobbies set expires_at = clock_timestamp() + interval '1 hour' where race_lobbies.id = (l ->> 'lobbyId')::uuid;

  -- The host leaves, the next player takes over; someone who vanished is dropped
  perform leave_lobby(h, id);
  assert (select host_id from race_lobbies where race_lobbies.id = (l ->> 'lobbyId')::uuid) = j, 'host handed on';
  perform pg_temp.fails(format('select start_lobby(%L,%L)', d, id), 'NOT_HOST');
  perform pg_temp.fails(format('select start_lobby(%L,%L)', c, id), 'LOBBY_NOT_FOUND');
  update race_lobby_players set seen_at = clock_timestamp() - interval '6 minutes' where player_id = j;
  l := join_lobby(c, code);
  assert (select host_id from race_lobbies where race_lobbies.id = (l ->> 'lobbyId')::uuid) = d, 'absent host replaced';

  -- Start: sessions for all, no gaps on the grid
  l := start_lobby(d, id);
  assert l ->> 'status' = 'racing' and l -> 'launch' ->> 'sessionId' is not null, l::text;
  assert (select array_agg((p ->> 'slot')::int) from jsonb_array_elements(l -> 'players') p) = array[0, 1], l::text;
  assert l -> 'launch' ->> 'sessionId' = start_lobby(d, id) -> 'launch' ->> 'sessionId', 'starting twice is harmless';
  assert l -> 'launch' ->> 'sessionId' <> join_lobby(c, code) -> 'launch' ->> 'sessionId', 'own session each';
  perform pg_temp.fails(format('select join_lobby(%L,%L)', h, code), 'RACE_STARTED');

  -- Results are checked and paid as always; giving up is visible
  update race_sessions set started_at = clock_timestamp() - interval '130 seconds'
    where race_sessions.id = (l -> 'launch' ->> 'sessionId')::uuid;
  r := submit_race(d, (l -> 'launch' ->> 'sessionId')::uuid, pg_temp.splits(110000));
  assert (r ->> 'accepted')::bool, r::text;
  perform leave_lobby(d, id); perform leave_lobby(c, id);
  l := lobby_view(d, id);
  assert l -> 'players' -> 0 ->> 'totalMs' = '110000' and l -> 'players' -> 0 ->> 'gaveUp' = 'false', l::text;
  assert l -> 'players' -> 1 ->> 'gaveUp' = 'true' and l ->> 'launch' is null, l::text;

  -- One waiting room at a time, and not too many
  l := create_lobby(h, 'harbor_loop', 2);
  l2 := create_lobby(h, 'harbor_loop', 2);
  assert (select status from race_lobbies where race_lobbies.id = (l ->> 'lobbyId')::uuid) = 'closed', 'old room closed';
  perform pg_temp.fails(format('select join_lobby(%L,%L)', j, l ->> 'code'), 'INVITE_EXPIRED');
  for n in 1..7 loop perform create_lobby(h, 'harbor_loop', 2); end loop;
  perform create_lobby(h, 'harbor_loop', 2);
  perform pg_temp.fails(format('select create_lobby(%L,%L,2)', h, 'harbor_loop'), 'TOO_MANY_ROOMS');
end $$;

-- What players can reach themselves: only the room they are in, and only its channel
create temp table room as select create_lobby('00000000-0000-4000-8000-0000000000a3', 'harbor_loop', 2) as v;
select join_lobby('00000000-0000-4000-8000-0000000000a2', v ->> 'code') is null from room \g /dev/null
select start_lobby('00000000-0000-4000-8000-0000000000a3', (v ->> 'lobbyId')::uuid) is null from room \g /dev/null
grant select on room to authenticated;
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-0000000000a2', false) \g /dev/null
do $$
declare id text := (select v ->> 'lobbyId' from room);
begin
  assert watch_lobby(id::uuid) ->> 'status' = 'racing', 'members can watch';
  perform pg_temp.fails('select * from public.race_lobbies', 'permission denied');
  perform pg_temp.fails('select * from public.race_lobby_players', 'permission denied');
  perform pg_temp.fails(format('select public.join_lobby(auth.uid(), %L)', 'AAAAAAAA'), 'permission denied');
  perform pg_temp.fails(format('select public.lobby_view(auth.uid(), %L)', id), 'permission denied');
  perform set_config('realtime.topic', 'race:' || id, false);
  insert into realtime.messages (topic, extension) values ('race:' || id, 'broadcast');
  assert (select count(*) from realtime.messages) = 1, 'members hear their race';
  perform set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-0000000000a4', false);
  assert (select count(*) from realtime.messages) = 0, 'others do not';
  perform pg_temp.fails(format('insert into realtime.messages (topic, extension) values (%L, %L)', 'race:' || id, 'broadcast'), 'row-level security');
  perform pg_temp.fails(format('select watch_lobby(%L)', id), 'LOBBY_NOT_FOUND');
end $$;
reset role;
-- Accounts can be deleted while they are in rooms.
delete from auth.users where id in ('00000000-0000-4000-8000-0000000000a2', '00000000-0000-4000-8000-0000000000a3');
\echo SQL TESTS PASSED
