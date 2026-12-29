insert into auth.users (id, is_anonymous)
  select ('00000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid, true from generate_series(1, 30) i;
delete from auth.users where not is_anonymous;
select create_lobby('00000000-0000-4000-8000-000000000001', 'harbor_loop', 4) is null;
