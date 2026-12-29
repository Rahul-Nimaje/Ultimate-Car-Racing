-- Deny by default: strip Supabase's broad default grants, then grant back the minimum.
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;

  -- Public catalogues.
  foreach t in array array['cars', 'car_upgrades', 'races', 'achievements'] loop
    execute format('create policy read_all on public.%I for select to authenticated using (true)', t);
  end loop;

  -- Rows owned through player_id.
  foreach t in array array['player_stats', 'currencies', 'currency_ledger', 'player_cars',
                           'race_sessions', 'race_results', 'player_inventory', 'player_achievements'] loop
    execute format('create policy read_own on public.%I for select to authenticated using (player_id = (select auth.uid()))', t);
  end loop;
end $$;

create policy read_own on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy update_own on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
grant update (username, selected_player_car_id) on public.profiles to authenticated;

create policy update_own on public.player_cars for update to authenticated
  using (player_id = (select auth.uid())) with check (player_id = (select auth.uid()));
grant update (paint_hex) on public.player_cars to authenticated;

create policy read_own on public.player_upgrades for select to authenticated
  using (exists (select 1 from public.player_cars pc
                 where pc.id = player_car_id and pc.player_id = (select auth.uid())));

create policy read_involved on public.friends for select to authenticated
  using ((select auth.uid()) in (requester_id, addressee_id));

create policy read_open on public.race_lobbies for select to authenticated
  using (status = 'open' or host_id = (select auth.uid()));
