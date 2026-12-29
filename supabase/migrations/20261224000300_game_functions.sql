-- Game operations. All but get_leaderboard are service_role only, called from Edge Functions.
-- Business errors use SQLSTATE P0001 with a stable code as the message.

create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_name text := new.raw_user_meta_data ->> 'username';
  v_car uuid;
begin
  if v_name is null or v_name !~ '^[A-Za-z0-9_]{3,20}$' then
    v_name := 'racer_' || substr(md5(new.id::text), 1, 12);
  end if;
  insert into public.profiles (id, username) values (new.id, v_name) on conflict (username) do nothing;
  if not found then
    insert into public.profiles (id, username) values (new.id, 'racer_' || substr(md5(new.id::text), 1, 12));
  end if;
  insert into public.player_stats (player_id) values (new.id);
  insert into public.currencies (player_id, coins) values (new.id, 1000);
  insert into public.currency_ledger (player_id, coins_delta, reason) values (new.id, 1000, 'signup');
  insert into public.player_cars (player_id, car_id)
    select new.id, c.id from public.cars c where c.is_starter returning id into v_car;
  update public.profiles set selected_player_car_id = v_car where id = new.id;
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Base stats plus purchased upgrades, in the units the game uses.
create function public.car_loadout(p_player_car uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'carId', c.id,
    'paintHex', pc.paint_hex,
    'topSpeedKph', round(c.top_speed_kph * (1 + coalesce(sum(u.top_speed_pct), 0) / 100), 2),
    'accelerationMps2', round(c.acceleration_mps2 * (1 + coalesce(sum(u.acceleration_pct), 0) / 100), 2),
    'brakingMps2', round(c.braking_mps2 * (1 + coalesce(sum(u.braking_pct), 0) / 100), 2),
    'gripG', round(c.grip_g * (1 + coalesce(sum(u.grip_pct), 0) / 100), 3))
  from public.player_cars pc
  join public.cars c on c.id = pc.car_id
  left join public.player_upgrades pu on pu.player_car_id = pc.id
  left join public.car_upgrades u on u.id = pu.upgrade_id
  where pc.id = p_player_car
  group by c.id, pc.id
$$;

create function public.start_race(p_player uuid, p_race text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_race public.races;
  v_car uuid;
  v_session uuid;
begin
  -- Row lock serialises concurrent calls so the rate limit cannot be raced.
  select selected_player_car_id into v_car from public.profiles where id = p_player for update;
  if v_car is null then raise exception 'NO_CAR_SELECTED'; end if;
  select * into v_race from public.races where id = p_race and is_active;
  if not found then raise exception 'RACE_NOT_FOUND'; end if;
  if (select count(*) from public.race_sessions
      where player_id = p_player and started_at > clock_timestamp() - interval '1 minute') >= 10 then
    raise exception 'RATE_LIMITED';
  end if;
  insert into public.race_sessions (player_id, race_id, player_car_id)
    values (p_player, p_race, v_car) returning id into v_session;
  return jsonb_build_object(
    'protocol', 1,
    'sessionId', v_session,
    'raceId', v_race.id,
    'laps', v_race.laps,
    'checkpointsPerLap', v_race.checkpoints_per_lap,
    'car', public.car_loadout(v_car));
end $$;

-- Safe to retry: a session already accepted returns its original result without paying twice.
create function public.submit_race(p_player uuid, p_session uuid, p_splits integer[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_session public.race_sessions;
  v_race public.races;
  v_result public.race_results;
  v_total integer;
  v_elapsed_ms numeric;
  v_reject text;
begin
  select * into v_session from public.race_sessions
    where id = p_session and player_id = p_player for update;
  if not found then raise exception 'SESSION_NOT_FOUND'; end if;

  if v_session.status = 'accepted' then
    select * into v_result from public.race_results where session_id = p_session;
    return jsonb_build_object('accepted', true, 'totalMs', v_result.total_ms,
      'coins', v_result.coins_awarded, 'xp', v_result.xp_awarded);
  elsif v_session.status = 'rejected' then
    return jsonb_build_object('accepted', false, 'reason', v_session.reject_reason);
  end if;

  select * into v_race from public.races where id = v_session.race_id;
  v_total := p_splits[cardinality(p_splits)];
  v_elapsed_ms := extract(epoch from clock_timestamp() - v_session.started_at) * 1000;

  v_reject := case
    when v_elapsed_ms > 24 * 3600 * 1000 then 'SESSION_EXPIRED'
    when coalesce(cardinality(p_splits), 0) <> v_race.laps * v_race.checkpoints_per_lap then 'BAD_CHECKPOINT_COUNT'
    when array_position(p_splits, null) is not null or p_splits[1] <= 0 or exists (
      select 1 from generate_series(2, cardinality(p_splits)) i where p_splits[i] <= p_splits[i - 1])
      then 'BAD_SPLITS'
    when v_total < v_race.min_time_ms then 'IMPOSSIBLE_TIME'
    -- The race cannot have taken longer than the wall clock since we issued the session.
    when v_total > v_elapsed_ms then 'CLOCK_MISMATCH'
  end;
  if v_reject is not null then
    update public.race_sessions set status = 'rejected', reject_reason = v_reject where id = p_session;
    return jsonb_build_object('accepted', false, 'reason', v_reject);
  end if;

  insert into public.race_results
    (session_id, player_id, race_id, player_car_id, total_ms, splits_ms, coins_awarded, xp_awarded)
    values (p_session, p_player, v_race.id, v_session.player_car_id, v_total, p_splits,
            v_race.reward_coins, v_race.reward_xp);
  update public.race_sessions set status = 'accepted' where id = p_session;
  update public.currencies set coins = coins + v_race.reward_coins where player_id = p_player;
  insert into public.currency_ledger (player_id, coins_delta, reason)
    values (p_player, v_race.reward_coins, 'race:' || p_session);
  update public.player_stats set xp = xp + v_race.reward_xp, races_finished = races_finished + 1
    where player_id = p_player;
  insert into public.player_achievements (player_id, achievement_id)
    values (p_player, 'first_finish') on conflict do nothing;
  return jsonb_build_object('accepted', true, 'totalMs', v_total,
    'coins', v_race.reward_coins, 'xp', v_race.reward_xp);
end $$;

create function public.spend_coins(p_player uuid, p_amount integer, p_reason text) returns void
language plpgsql set search_path = '' as $$
begin
  update public.currencies set coins = coins - p_amount where player_id = p_player and coins >= p_amount;
  if not found then raise exception 'INSUFFICIENT_COINS'; end if;
  insert into public.currency_ledger (player_id, coins_delta, reason) values (p_player, -p_amount, p_reason);
end $$;

-- The unique ownership keys make a duplicate purchase fail, rolling back its payment.
create function public.purchase_car(p_player uuid, p_car text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_price integer; v_id uuid;
begin
  select price into v_price from public.cars where id = p_car;
  if not found then raise exception 'CAR_NOT_FOUND'; end if;
  insert into public.player_cars (player_id, car_id) values (p_player, p_car)
    on conflict do nothing returning id into v_id;
  if v_id is null then raise exception 'ALREADY_OWNED'; end if;
  perform public.spend_coins(p_player, v_price, 'car:' || p_car);
  return jsonb_build_object('playerCarId', v_id);
end $$;

create function public.purchase_upgrade(p_player uuid, p_player_car uuid, p_upgrade text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_up public.car_upgrades;
begin
  perform 1 from public.player_cars where id = p_player_car and player_id = p_player for update;
  if not found then raise exception 'CAR_NOT_FOUND'; end if;
  select * into v_up from public.car_upgrades where id = p_upgrade;
  if not found then raise exception 'UPGRADE_NOT_FOUND'; end if;
  if exists (select 1 from public.player_upgrades where player_car_id = p_player_car and upgrade_id = p_upgrade) then
    raise exception 'ALREADY_OWNED';
  end if;
  if v_up.level > 1 and not exists (
    select 1 from public.player_upgrades pu join public.car_upgrades u on u.id = pu.upgrade_id
    where pu.player_car_id = p_player_car and u.slot = v_up.slot and u.level = v_up.level - 1) then
    raise exception 'PREVIOUS_LEVEL_REQUIRED';
  end if;
  insert into public.player_upgrades (player_car_id, upgrade_id) values (p_player_car, p_upgrade);
  perform public.spend_coins(p_player, v_up.price, 'upgrade:' || p_upgrade);
  return public.car_loadout(p_player_car);
end $$;

-- Exposes only username and best time, so race_results itself can stay private.
create function public.get_leaderboard(p_race text)
returns table (rank bigint, username text, best_ms integer, is_me boolean)
language sql stable security definer set search_path = '' as $$
  select rank() over (order by b.best_ms), p.username, b.best_ms, p.id = (select auth.uid())
  from (select player_id, min(total_ms) as best_ms from public.race_results
        where race_id = p_race group by player_id) b
  join public.profiles p on p.id = b.player_id
  order by b.best_ms, p.username limit 100
$$;

do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace
    and p.proname in ('handle_new_user', 'car_loadout', 'start_race', 'submit_race', 'spend_coins',
                      'purchase_car', 'purchase_upgrade', 'get_leaderboard') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end $$;
grant execute on function public.get_leaderboard(text) to authenticated;
