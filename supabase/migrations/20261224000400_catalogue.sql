-- Game catalogue: reference data every environment needs (signup depends on the starter car).
insert into public.cars (id, name, class, price, top_speed_kph, acceleration_mps2, braking_mps2, grip_g, is_starter, sort_order) values
  ('vento_s',   'Vento S',    'street', 0,     215, 6.0,  9.5,  1.00, true,  1),
  ('kaido_rs',  'Kaido RS',   'street', 2500,  240, 6.8,  10.0, 1.08, false, 2),
  ('strada_gt', 'Strada GT',  'sport',  6000,  270, 7.8,  10.8, 1.15, false, 3),
  ('nocturne',  'Nocturne',   'sport',  12000, 295, 8.8,  11.5, 1.22, false, 4),
  ('apex_v12',  'Apex V12',   'super',  25000, 330, 10.0, 12.5, 1.32, false, 5);

insert into public.car_upgrades (id, slot, level, price, top_speed_pct, acceleration_pct, braking_pct, grip_pct) values
  ('engine_1', 'engine', 1, 400, 2, 4, 0, 0),
  ('engine_2', 'engine', 2, 900, 2, 4, 0, 0),
  ('engine_3', 'engine', 3, 1800, 3, 5, 0, 0),
  ('turbo_1', 'turbo', 1, 350, 0, 5, 0, 0),
  ('turbo_2', 'turbo', 2, 800, 1, 5, 0, 0),
  ('turbo_3', 'turbo', 3, 1600, 1, 6, 0, 0),
  ('brakes_1', 'brakes', 1, 250, 0, 0, 5, 0),
  ('brakes_2', 'brakes', 2, 600, 0, 0, 5, 0),
  ('brakes_3', 'brakes', 3, 1200, 0, 0, 6, 0),
  ('suspension_1', 'suspension', 1, 300, 0, 0, 0, 3),
  ('suspension_2', 'suspension', 2, 700, 0, 0, 0, 3),
  ('suspension_3', 'suspension', 3, 1400, 0, 0, 0, 4);

-- Track geometry lives in godot_game/core/track.gd.
-- min_time_ms comes from godot_game/tests/core_test.gd: the fastest car, driven by the AI, with margin.
insert into public.races (id, name, mode, laps, checkpoints_per_lap, min_time_ms, reward_coins, reward_xp) values
  ('harbor_loop', 'Harbor Loop', 'circuit', 2, 8, 90000, 250, 60);

insert into public.achievements (id, name, description) values
  ('first_finish', 'First Finish', 'Complete your first race');
