\set ON_ERROR_STOP on
create function pg_temp.fails(q text, expected text) returns void language plpgsql as $$
begin
  begin execute q;
  exception when others then
    if sqlerrm like '%' || expected || '%' then return; end if;
    raise exception 'expected "%", got "%" for: %', expected, sqlerrm, q;
  end;
  raise exception 'expected "%" but succeeded: %', expected, q;
end $$;
create function pg_temp.splits(total int, n int default 16) returns int[] language sql as
  $$ select array_agg(total * i / n order by i) from generate_series(1, n) i $$;

\set a '''00000000-0000-4000-8000-00000000000a'''
\set b '''00000000-0000-4000-8000-00000000000b'''
insert into auth.users values (:a, '{"username":"alice"}'), (:b, '{"username":"alice"}');

-- Signup
do $$ begin
  assert (select count(*) from profiles where username = 'alice') = 1, 'duplicate name falls back';
  assert (select count(*) from profiles where selected_player_car_id is not null) = 2, 'starter selected';
  assert (select bool_and(coins = 1000) from currencies), 'starting coins';
end $$;

-- Race validation
create temp table s as select (start_race(:a, 'harbor_loop') ->> 'sessionId')::uuid id;
do $$
declare a uuid := '00000000-0000-4000-8000-00000000000a'; b uuid := '00000000-0000-4000-8000-00000000000b';
  sid uuid := (select id from s); r jsonb; r2 jsonb;
begin
  perform pg_temp.fails(format('select submit_race(%L,%L,pg_temp.splits(110000))', b, sid), 'SESSION_NOT_FOUND');
  update race_sessions set started_at = now() - interval '130 seconds' where id = sid;
  r := submit_race(a, sid, pg_temp.splits(110000));
  assert (r ->> 'accepted')::bool, r::text;
  r2 := submit_race(a, sid, pg_temp.splits(70000));
  assert r2 = r, 'retry returns the original';
  assert (select coins from currencies where player_id = a) = 1250, 'paid once';
  assert (select count(*) from player_achievements) = 1, 'achievement';
end $$;
do $$
declare a uuid := '00000000-0000-4000-8000-00000000000a'; c record; sid uuid; r jsonb;
begin
  for c in select * from (values
    (pg_temp.splits(30000), 'IMPOSSIBLE_TIME'), (pg_temp.splits(150000), 'CLOCK_MISMATCH'),
    (pg_temp.splits(110000, 15), 'BAD_CHECKPOINT_COUNT'), ('{}'::int[], 'BAD_CHECKPOINT_COUNT'),
    (null::int[], 'BAD_CHECKPOINT_COUNT'),
    (array_fill(110000, array[16]), 'BAD_SPLITS'),
    (array[null]::int[] || (pg_temp.splits(110000))[2:16], 'BAD_SPLITS')) v(splits, why) loop
    sid := (start_race(a, 'harbor_loop') ->> 'sessionId')::uuid;
    update race_sessions set started_at = clock_timestamp() - interval '130 seconds' where id = sid;
    r := submit_race(a, sid, c.splits);
    assert r ->> 'reason' = c.why, format('%s: %s', c.why, r);
  end loop;
  assert (select coins from currencies where player_id = a) = 1250, 'rejections pay nothing';
  for i in 1..10 loop perform start_race(a, 'harbor_loop'); end loop;
  perform pg_temp.fails(format('select start_race(%L,%L)', a, 'harbor_loop'), 'RATE_LIMITED');
end $$;

-- Every map has its own laps, limit and best times
begin;
do $$
declare b uuid := '00000000-0000-4000-8000-00000000000b'; c record; l jsonb; r jsonb;
begin
  assert (select count(*) from races where is_active) = 4, 'four maps';
  for c in select * from races where id <> 'harbor_loop' loop
    l := start_race(b, c.id);
    assert l ->> 'raceId' = c.id and (l ->> 'laps')::int = c.laps, l::text;
    update race_sessions set started_at = clock_timestamp() - interval '500 seconds' where id = (l ->> 'sessionId')::uuid;
    r := submit_race(b, (l ->> 'sessionId')::uuid, pg_temp.splits(c.min_time_ms - 1, c.laps * 8));
    assert r ->> 'reason' = 'IMPOSSIBLE_TIME', r::text;
    l := start_race(b, c.id);
    update race_sessions set started_at = clock_timestamp() - interval '500 seconds' where id = (l ->> 'sessionId')::uuid;
    r := submit_race(b, (l ->> 'sessionId')::uuid, pg_temp.splits(480000, c.laps * 8));
    assert (r ->> 'accepted')::bool and (r ->> 'coins')::int = c.reward_coins, r::text;
    assert (select count(*) from get_leaderboard(c.id)) = 1, c.id || ' has its own times';
  end loop;
end $$;
rollback;

-- Economy
do $$
declare a uuid := '00000000-0000-4000-8000-00000000000a'; b uuid := '00000000-0000-4000-8000-00000000000b';
  car uuid := (select selected_player_car_id from profiles where id = a); l jsonb;
begin
  perform pg_temp.fails(format('select purchase_car(%L,%L)', a, 'kaido_rs'), 'INSUFFICIENT_COINS');
  assert (select count(*) from player_cars where player_id = a) = 1, 'failed purchase rolled back';
  perform pg_temp.fails(format('select purchase_car(%L,%L)', a, 'vento_s'), 'ALREADY_OWNED');
  perform pg_temp.fails(format('select purchase_upgrade(%L,%L,%L)', a, car, 'engine_2'), 'PREVIOUS_LEVEL_REQUIRED');
  perform pg_temp.fails(format('select purchase_upgrade(%L,%L,%L)', b, car, 'engine_1'), 'CAR_NOT_FOUND');
  l := purchase_upgrade(a, car, 'engine_1');
  assert (l ->> 'topSpeedKph')::numeric = 219.3, l::text;
  perform pg_temp.fails(format('select purchase_upgrade(%L,%L,%L)', a, car, 'engine_1'), 'ALREADY_OWNED');
  assert (select bool_and(c.coins = (select sum(coins_delta) from currency_ledger g where g.player_id = c.player_id))
          from currencies c), 'ledger matches balances';
end $$;

-- RLS, as player B
create temp table acar as select selected_player_car_id id from profiles where id = :a;
grant select on acar to authenticated;
set role authenticated;
select set_config('request.jwt.claim.sub', :b, false);
do $$
declare t text; n int;
begin
  foreach t in array array['profiles','player_stats','currencies','player_cars'] loop
    execute format('select count(*) from public.%I', t) into n;
    assert n = 1, t || ' leaks rows';
  end loop;
  assert (select count(*) from race_results) = 0 and (select count(*) from player_upgrades) = 0, 'leak';
  assert (select count(*) from get_leaderboard('harbor_loop')) = 1, 'leaderboard is shared';
  perform pg_temp.fails('update public.currencies set coins = 999999', 'permission denied');
  perform pg_temp.fails('update public.player_cars set car_id = ''apex_v12''', 'permission denied');
  perform pg_temp.fails('insert into public.race_results default values', 'permission denied');
  perform pg_temp.fails('select public.spend_coins(auth.uid(), -5000, ''x'')', 'permission denied');
  perform pg_temp.fails('select public.start_race(auth.uid(), ''harbor_loop'')', 'permission denied');
  perform pg_temp.fails('update public.profiles set selected_player_car_id = (select id from acar)', 'profiles_selected_car_owned');
  update public.player_cars set paint_hex = '#112233';
  get diagnostics n = row_count;
  assert n = 1, 'paint updates only own car';
end $$;
reset role;
set role anon;
do $$ begin perform pg_temp.fails('select * from public.cars', 'permission denied'); end $$;
reset role;
-- Achievements come with the race that earns them, once.
begin;
do $$
declare b uuid := '00000000-0000-4000-8000-00000000000b'; c record; l jsonb; r jsonb; got text := '';
begin
  delete from race_sessions where player_id = b;
  delete from player_achievements where player_id = b;
  update player_stats set races_finished = 6 where player_id = b;
  for c in select * from races where is_active order by id loop
    l := start_race(b, c.id);
    update race_sessions set started_at = clock_timestamp() - interval '500 seconds' where id = (l ->> 'sessionId')::uuid;
    r := submit_race(b, (l ->> 'sessionId')::uuid, pg_temp.splits(480000, c.laps * 8));
    got := got || (r ->> 'achievements');
  end loop;
  assert got = '["First Finish"][][]["City Tour", "Regular"]', got;
end $$;
rollback;

-- A player deletes the account: nothing of it stays, and nobody else loses anything.
set role authenticated;
do $$ begin perform pg_temp.fails('select public.delete_player(auth.uid())', 'permission denied'); end $$;
reset role;
select delete_player(:a);
