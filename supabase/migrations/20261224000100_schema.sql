-- Core schema. Clients never write economy or result tables directly; see 0200 and 0300.

create table public.cars (
  id text primary key,
  name text not null,
  class text not null check (class in ('street', 'sport', 'super')),
  price integer not null check (price >= 0),
  top_speed_kph numeric not null check (top_speed_kph > 0),
  acceleration_mps2 numeric not null check (acceleration_mps2 > 0),
  braking_mps2 numeric not null check (braking_mps2 > 0),
  grip_g numeric not null check (grip_g > 0),
  is_starter boolean not null default false,
  sort_order integer not null default 0
);
create unique index cars_single_starter on public.cars (is_starter) where is_starter;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null unique check (username ~ '^[A-Za-z0-9_]{3,20}$'),
  selected_player_car_id uuid,
  created_at timestamptz not null default now()
);

create table public.player_stats (
  player_id uuid primary key references public.profiles (id) on delete cascade,
  xp integer not null default 0 check (xp >= 0),
  level integer generated always as (1 + floor(sqrt(xp / 100.0))::integer) stored,
  races_finished integer not null default 0 check (races_finished >= 0)
);

create table public.currencies (
  player_id uuid primary key references public.profiles (id) on delete cascade,
  coins integer not null default 0 check (coins >= 0),
  premium integer not null default 0 check (premium >= 0)
);

-- Append-only audit trail for every balance change.
create table public.currency_ledger (
  id bigint generated always as identity primary key,
  player_id uuid not null references public.profiles (id) on delete cascade,
  coins_delta integer not null,
  reason text not null,
  created_at timestamptz not null default now()
);
create index currency_ledger_player on public.currency_ledger (player_id, created_at desc);

create table public.player_cars (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.profiles (id) on delete cascade,
  car_id text not null references public.cars (id),
  paint_hex text not null default '#D7263D' check (paint_hex ~ '^#[0-9A-F]{6}$'),
  acquired_at timestamptz not null default now(),
  unique (player_id, car_id),
  unique (player_id, id)
);

-- The composite key means a player can only ever select a car they own.
alter table public.profiles add constraint profiles_selected_car_owned
  foreign key (id, selected_player_car_id) references public.player_cars (player_id, id);

create table public.car_upgrades (
  id text primary key,
  slot text not null check (slot in ('engine', 'turbo', 'brakes', 'suspension')),
  level integer not null check (level between 1 and 3),
  price integer not null check (price >= 0),
  top_speed_pct numeric not null default 0,
  acceleration_pct numeric not null default 0,
  braking_pct numeric not null default 0,
  grip_pct numeric not null default 0,
  unique (slot, level)
);

create table public.player_upgrades (
  player_car_id uuid not null references public.player_cars (id) on delete cascade,
  upgrade_id text not null references public.car_upgrades (id),
  purchased_at timestamptz not null default now(),
  primary key (player_car_id, upgrade_id)
);

create table public.races (
  id text primary key,
  name text not null,
  mode text not null check (mode in ('time_trial', 'circuit', 'street', 'drift')),
  laps integer not null check (laps > 0),
  checkpoints_per_lap integer not null check (checkpoints_per_lap > 0),
  min_time_ms integer not null check (min_time_ms > 0),
  reward_coins integer not null check (reward_coins >= 0),
  reward_xp integer not null check (reward_xp >= 0),
  is_active boolean not null default true
);

-- A session is issued by the server before each race; results must redeem one.
create table public.race_sessions (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.profiles (id) on delete cascade,
  race_id text not null references public.races (id),
  player_car_id uuid not null references public.player_cars (id),
  status text not null default 'open' check (status in ('open', 'accepted', 'rejected')),
  reject_reason text,
  started_at timestamptz not null default clock_timestamp()
);
create index race_sessions_player on public.race_sessions (player_id, started_at desc);

create table public.race_results (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null unique references public.race_sessions (id) on delete cascade,
  player_id uuid not null references public.profiles (id) on delete cascade,
  race_id text not null references public.races (id),
  player_car_id uuid not null references public.player_cars (id),
  total_ms integer not null check (total_ms > 0),
  splits_ms integer[] not null,
  coins_awarded integer not null,
  xp_awarded integer not null,
  created_at timestamptz not null default now()
);
create index race_results_board on public.race_results (race_id, total_ms);
create index race_results_player on public.race_results (player_id, created_at desc);

create table public.player_inventory (
  player_id uuid not null references public.profiles (id) on delete cascade,
  item_id text not null,
  quantity integer not null default 0 check (quantity >= 0),
  primary key (player_id, item_id)
);

create table public.achievements (
  id text primary key,
  name text not null,
  description text not null
);

create table public.player_achievements (
  player_id uuid not null references public.profiles (id) on delete cascade,
  achievement_id text not null references public.achievements (id),
  unlocked_at timestamptz not null default now(),
  primary key (player_id, achievement_id)
);

create table public.friends (
  requester_id uuid not null references public.profiles (id) on delete cascade,
  addressee_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  primary key (requester_id, addressee_id),
  check (requester_id <> addressee_id)
);

create table public.race_lobbies (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references public.profiles (id) on delete cascade,
  race_id text not null references public.races (id),
  status text not null default 'open' check (status in ('open', 'racing', 'closed')),
  max_players integer not null default 4 check (max_players between 2 and 8),
  created_at timestamptz not null default now()
);
