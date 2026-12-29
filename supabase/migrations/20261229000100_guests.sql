-- Playing without an account. A guest is an anonymous auth user, so everything they own hangs on the
-- same id when they add an email address and a password later.

alter table public.profiles add column is_guest boolean not null default false;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_guest boolean := coalesce(new.is_anonymous, false);
  v_name text := case when not v_guest then new.raw_user_meta_data ->> 'username' end;
  v_spare text := case when v_guest then 'guest_' else 'racer_' end || substr(md5(new.id::text), 1, 12);
  v_car uuid;
begin
  if v_name is null or v_name !~ '^[A-Za-z0-9_]{3,20}$' then v_name := v_spare; end if;
  insert into public.profiles (id, username, is_guest) values (new.id, v_name, v_guest)
    on conflict (username) do nothing;
  if not found then
    -- Someone may have registered the spare name by hand, so this one is random.
    if v_name = v_spare then v_spare := left(v_spare, 6) || substr(md5(gen_random_uuid()::text), 1, 12); end if;
    insert into public.profiles (id, username, is_guest) values (new.id, v_spare, v_guest);
  end if;
  insert into public.player_stats (player_id) values (new.id);
  insert into public.currencies (player_id, coins) values (new.id, 1000);
  insert into public.currency_ledger (player_id, coins_delta, reason) values (new.id, 1000, 'signup');
  insert into public.player_cars (player_id, car_id)
    select new.id, c.id from public.cars c where c.is_starter returning id into v_car;
  update public.profiles set selected_player_car_id = v_car where id = new.id;
  return new;
end $$;

-- Supabase clears is_anonymous once the guest's email address is confirmed.
create function public.handle_guest_registered() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.profiles set is_guest = false where id = new.id;
  return new;
end $$;

create trigger on_auth_guest_registered after update of is_anonymous on auth.users
  for each row when (old.is_anonymous and not new.is_anonymous)
  execute function public.handle_guest_registered();

revoke all on function public.handle_guest_registered() from public, anon, authenticated;
