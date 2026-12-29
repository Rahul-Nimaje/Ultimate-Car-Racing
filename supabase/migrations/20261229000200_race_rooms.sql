-- Races between friends. A room has a secret code, which is what an invitation link carries.
-- Phases: 'open' while players gather, 'racing' once the host starts, 'closed' when everyone left.

alter table public.race_lobbies
  add column code text not null unique check (code ~ '^[A-HJKMNP-Z2-9]{8}$'),
  add column expires_at timestamptz not null default clock_timestamp() + interval '1 hour',
  add column started_at timestamptz;
create index race_lobbies_host on public.race_lobbies (host_id, created_at desc);

create table public.race_lobby_players (
  lobby_id uuid not null references public.race_lobbies (id) on delete cascade,
  player_id uuid not null references public.profiles (id) on delete cascade,
  slot integer not null check (slot >= 0),  -- place on the starting grid
  session_id uuid unique references public.race_sessions (id) on delete set null,
  gave_up boolean not null default false,
  seen_at timestamptz not null default clock_timestamp(),
  primary key (lobby_id, player_id)
);
create index race_lobby_players_player on public.race_lobby_players (player_id);

-- Rooms are by invitation, so nobody can list them. Everything goes through the functions below.
drop policy read_open on public.race_lobbies;
revoke all on public.race_lobbies from anon, authenticated;
alter table public.race_lobby_players enable row level security;
revoke all on public.race_lobby_players from anon, authenticated;
grant all on public.race_lobby_players to service_role;

-- Without letters and digits that look alike.
create function public.new_lobby_code() returns text
language sql volatile set search_path = '' as $$
  select string_agg(substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789',
    1 + get_byte(r.bytes, i) % 31, 1), '')
  from (select decode(md5(gen_random_uuid()::text), 'hex') as bytes) r, generate_series(0, 7) i
$$;

-- Drops players who have been away for minutes, and hands an open room on when its host is gone.
-- The caller must hold the lock on the lobby row.
create function public.tidy_lobby(p_lobby uuid) returns void
language plpgsql set search_path = '' as $$
declare v_next uuid;
begin
  if not exists (select 1 from public.race_lobbies where id = p_lobby and status = 'open') then return; end if;
  -- Long enough to send the invitation from another app.
  delete from public.race_lobby_players
    where lobby_id = p_lobby and seen_at < clock_timestamp() - interval '5 minutes';
  select player_id into v_next from public.race_lobby_players where lobby_id = p_lobby order by slot limit 1;
  if v_next is null then
    update public.race_lobbies set status = 'closed' where id = p_lobby;
  else
    update public.race_lobbies l set host_id = v_next
      where l.id = p_lobby and not exists (
        select 1 from public.race_lobby_players m where m.lobby_id = p_lobby and m.player_id = l.host_id);
  end if;
end $$;

-- What one member sees: who is here, and after the start their own launch payload and the times so far.
create function public.lobby_view(p_player uuid, p_lobby uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'lobbyId', l.id,
    'code', l.code,
    'raceId', l.race_id,
    'status', l.status,
    'maxPlayers', l.max_players,
    'expiresInMs', greatest(0, floor(extract(epoch from l.expires_at - clock_timestamp()) * 1000))::bigint,
    'startedMsAgo', floor(extract(epoch from clock_timestamp() - l.started_at) * 1000)::bigint,
    'players', (
      select jsonb_agg(jsonb_build_object(
        'username', p.username,
        'slot', m.slot,
        'isHost', m.player_id = l.host_id,
        'isMe', m.player_id = p_player,
        'away', l.status = 'open' and m.seen_at < clock_timestamp() - interval '15 seconds',
        'gaveUp', m.gave_up or s.status = 'rejected',
        'totalMs', r.total_ms,
        'car', public.car_loadout(coalesce(s.player_car_id, p.selected_player_car_id))) order by m.slot)
      from public.race_lobby_players m
      join public.profiles p on p.id = m.player_id
      left join public.race_sessions s on s.id = m.session_id
      left join public.race_results r on r.session_id = m.session_id
      where m.lobby_id = l.id),
    'launch', (
      select jsonb_build_object(
        'protocol', 1, 'sessionId', s.id, 'raceId', c.id, 'laps', c.laps,
        'checkpointsPerLap', c.checkpoints_per_lap, 'car', public.car_loadout(s.player_car_id))
      from public.race_lobby_players m
      join public.race_sessions s on s.id = m.session_id and s.status = 'open'
      join public.races c on c.id = l.race_id
      where m.lobby_id = l.id and m.player_id = p_player and not m.gave_up))
  from public.race_lobbies l where l.id = p_lobby
$$;

-- A player is in one waiting room at a time.
create function public.leave_other_lobbies(p_player uuid, p_keep uuid) returns void
language plpgsql set search_path = '' as $$
declare v_id uuid;
begin
  for v_id in
    select l.id from public.race_lobbies l join public.race_lobby_players m on m.lobby_id = l.id
    where m.player_id = p_player and l.status = 'open' and l.id is distinct from p_keep
    order by l.id for update of l
  loop
    delete from public.race_lobby_players where lobby_id = v_id and player_id = p_player;
    perform public.tidy_lobby(v_id);
  end loop;
end $$;

create function public.create_lobby(p_player uuid, p_race text, p_max integer) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  -- Row lock serialises concurrent calls, as in start_race.
  perform 1 from public.profiles where id = p_player for no key update;
  perform 1 from public.races where id = p_race and is_active;
  if not found then raise exception 'RACE_NOT_FOUND'; end if;
  if p_max not between 2 and 8 then raise exception 'BAD_PLAYER_LIMIT'; end if;
  if (select count(*) from public.race_lobbies
      where host_id = p_player and created_at > clock_timestamp() - interval '10 minutes') >= 10 then
    raise exception 'TOO_MANY_ROOMS';
  end if;
  perform public.leave_other_lobbies(p_player, null);
  loop
    insert into public.race_lobbies (host_id, race_id, max_players, code)
      values (p_player, p_race, p_max, public.new_lobby_code())
      on conflict (code) do nothing returning id into v_id;
    exit when v_id is not null;
  end loop;
  insert into public.race_lobby_players (lobby_id, player_id, slot) values (v_id, p_player, 0);
  return public.lobby_view(p_player, v_id);
end $$;

-- Safe to repeat: opening the link twice returns the same place in the room.
create function public.join_lobby(p_player uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_lobby public.race_lobbies;
begin
  -- The weaker lock lets a room start meanwhile, which refers to its players' profiles.
  perform 1 from public.profiles where id = p_player for no key update;
  select * into v_lobby from public.race_lobbies where code = upper(p_code);
  if not found then raise exception 'INVITE_INVALID'; end if;
  -- Players who arrive together take turns, so the limit holds. Every room involved is locked in one
  -- order, so that two players swapping rooms cannot block each other.
  perform 1 from public.race_lobbies l
    where l.id = v_lobby.id or l.status = 'open' and exists (
      select 1 from public.race_lobby_players m where m.lobby_id = l.id and m.player_id = p_player)
    order by l.id for update;
  perform public.leave_other_lobbies(p_player, v_lobby.id);
  update public.race_lobby_players set seen_at = clock_timestamp()
    where lobby_id = v_lobby.id and player_id = p_player;
  perform public.tidy_lobby(v_lobby.id);
  select * into v_lobby from public.race_lobbies where id = v_lobby.id;

  if exists (select 1 from public.race_lobby_players
             where lobby_id = v_lobby.id and player_id = p_player)
     and (v_lobby.status = 'racing' or v_lobby.expires_at > clock_timestamp()) then
    return public.lobby_view(p_player, v_lobby.id);
  end if;
  if v_lobby.status = 'racing' then raise exception 'RACE_STARTED'; end if;
  if v_lobby.status = 'closed' or v_lobby.expires_at <= clock_timestamp() then
    raise exception 'INVITE_EXPIRED';
  end if;
  if (select count(*) from public.race_lobby_players where lobby_id = v_lobby.id) >= v_lobby.max_players then
    raise exception 'LOBBY_FULL';
  end if;
  insert into public.race_lobby_players (lobby_id, player_id, slot)
    select v_lobby.id, p_player, coalesce(max(slot) + 1, 0)
    from public.race_lobby_players where lobby_id = v_lobby.id;
  return public.lobby_view(p_player, v_lobby.id);
end $$;

-- Before the start this frees the place. Afterwards it tells the others not to wait for a time.
create function public.leave_lobby(p_player uuid, p_lobby uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_status text;
begin
  select status into v_status from public.race_lobbies where id = p_lobby for update;
  if v_status = 'open' then
    delete from public.race_lobby_players where lobby_id = p_lobby and player_id = p_player;
    perform public.tidy_lobby(p_lobby);
  elsif v_status = 'racing' then
    update public.race_lobby_players m set gave_up = true
      where m.lobby_id = p_lobby and m.player_id = p_player
        and not exists (select 1 from public.race_results r where r.session_id = m.session_id);
  end if;
  return jsonb_build_object('left', true);
end $$;

-- Gives everyone a race session at the same moment; results are then checked as in any other race.
create function public.start_lobby(p_player uuid, p_lobby uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_lobby public.race_lobbies;
  v_member record;
  v_session uuid;
  v_slot integer := 0;
begin
  select * into v_lobby from public.race_lobbies where id = p_lobby for update;
  if not found or not exists (select 1 from public.race_lobby_players
                              where lobby_id = p_lobby and player_id = p_player) then
    raise exception 'LOBBY_NOT_FOUND';
  end if;
  if v_lobby.status = 'racing' then return public.lobby_view(p_player, p_lobby); end if;
  update public.race_lobby_players set seen_at = clock_timestamp()
    where lobby_id = p_lobby and player_id = p_player;
  perform public.tidy_lobby(p_lobby);
  select * into v_lobby from public.race_lobbies where id = p_lobby;
  if v_lobby.expires_at <= clock_timestamp() then raise exception 'INVITE_EXPIRED'; end if;
  if v_lobby.host_id <> p_player then raise exception 'NOT_HOST'; end if;
  if (select count(*) from public.race_lobby_players where lobby_id = p_lobby) < 2 then
    raise exception 'NEED_MORE_PLAYERS';
  end if;

  for v_member in
    select m.player_id, p.selected_player_car_id as car
    from public.race_lobby_players m join public.profiles p on p.id = m.player_id
    where m.lobby_id = p_lobby order by m.slot
  loop
    insert into public.race_sessions (player_id, race_id, player_car_id)
      values (v_member.player_id, v_lobby.race_id, v_member.car) returning id into v_session;
    -- Renumbered, so that players who left leave no gap on the grid.
    update public.race_lobby_players set session_id = v_session, slot = v_slot
      where lobby_id = p_lobby and player_id = v_member.player_id;
    v_slot := v_slot + 1;
  end loop;
  update public.race_lobbies set status = 'racing', started_at = clock_timestamp() where id = p_lobby;
  return public.lobby_view(p_player, p_lobby);
end $$;

-- Called every second or two by the waiting room, straight from the app. Also shows that the player is there.
create function public.watch_lobby(p_lobby uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_me uuid := (select auth.uid());
begin
  perform 1 from public.race_lobbies where id = p_lobby for update;
  update public.race_lobby_players set seen_at = clock_timestamp()
    where lobby_id = p_lobby and player_id = v_me;
  if not found then raise exception 'LOBBY_NOT_FOUND'; end if;
  perform public.tidy_lobby(p_lobby);
  return public.lobby_view(v_me, p_lobby);
end $$;

do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace
    and p.proname in ('new_lobby_code', 'tidy_lobby', 'lobby_view', 'leave_other_lobbies', 'create_lobby',
                      'join_lobby', 'leave_lobby', 'start_lobby', 'watch_lobby') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end $$;
grant execute on function public.watch_lobby(uuid) to authenticated;

-- During the race the cars' positions go through a private Realtime channel, 'race:<lobby id>'.
create function public.in_race_channel(p_topic text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.race_lobby_players m join public.race_lobbies l on l.id = m.lobby_id
    where p_topic = 'race:' || m.lobby_id and m.player_id = (select auth.uid()) and l.status = 'racing')
$$;
revoke all on function public.in_race_channel(text) from public, anon;
grant execute on function public.in_race_channel(text) to authenticated, service_role;

create policy racers_receive on realtime.messages for select to authenticated
  using (extension = 'broadcast' and public.in_race_channel((select realtime.topic())));
create policy racers_send on realtime.messages for insert to authenticated
  with check (extension = 'broadcast' and public.in_race_channel((select realtime.topic())));
