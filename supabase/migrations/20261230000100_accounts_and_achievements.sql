-- Players can delete their account, and a race result tells which achievements it brought.

insert into public.achievements (id, name, description) values
  ('ten_finishes', 'Regular', 'Finish ten races'),
  ('city_tour', 'City Tour', 'Finish a race on every map');

create or replace function public.submit_race(p_player uuid, p_session uuid, p_splits integer[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_session public.race_sessions;
  v_race public.races;
  v_result public.race_results;
  v_total integer;
  v_elapsed_ms numeric;
  v_reject text;
  v_new text[];
begin
  select * into v_session from public.race_sessions
    where id = p_session and player_id = p_player for update;
  if not found then raise exception 'SESSION_NOT_FOUND'; end if;

  if v_session.status = 'accepted' then
    select * into v_result from public.race_results where session_id = p_session;
    return jsonb_build_object('accepted', true, 'totalMs', v_result.total_ms,
      'coins', v_result.coins_awarded, 'xp', v_result.xp_awarded,
      -- Written in the same transaction as the result, so at the same now().
      'achievements', (select coalesce(jsonb_agg(a.name order by a.name), '[]')
        from public.player_achievements pa join public.achievements a on a.id = pa.achievement_id
        where pa.player_id = p_player and pa.unlocked_at = v_result.created_at));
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
  with earned as (
    insert into public.player_achievements (player_id, achievement_id)
      select p_player, a.id from public.achievements a
      where a.id = 'first_finish'
        or a.id = 'ten_finishes' and (select races_finished from public.player_stats where player_id = p_player) >= 10
        or a.id = 'city_tour' and not exists (
          select 1 from public.races r where r.is_active and not exists (
            select 1 from public.race_results x where x.player_id = p_player and x.race_id = r.id))
      on conflict do nothing returning achievement_id)
    select array_agg(a.name order by a.name) into v_new
      from earned join public.achievements a on a.id = earned.achievement_id;
  return jsonb_build_object('accepted', true, 'totalMs', v_total,
    'coins', v_race.reward_coins, 'xp', v_race.reward_xp, 'achievements', to_jsonb(coalesce(v_new, '{}')));
end $$;

-- Everything a player owns hangs on this row and goes with it.
create function public.delete_player(p_player uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  delete from auth.users where id = p_player;
  return jsonb_build_object('deleted', true);
end $$;
revoke all on function public.delete_player(uuid) from public, anon, authenticated;
grant execute on function public.delete_player(uuid) to service_role;
