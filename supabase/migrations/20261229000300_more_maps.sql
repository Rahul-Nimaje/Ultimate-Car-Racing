-- More maps. Their shapes live in godot_game/core/track.gd and flutter_app/lib/services/tracks.dart;
-- godot_game/tests/maps_test.gd checks these rows against them and that min_time_ms refuses no honest race.
insert into public.races (id, name, mode, laps, checkpoints_per_lap, min_time_ms, reward_coins, reward_xp) values
  ('old_town',     'Old Town',     'circuit', 2, 8, 84000, 275, 65),
  ('skyline_ring', 'Skyline Ring', 'circuit', 3, 8, 100000, 300, 70),
  ('riverside',    'Riverside',    'circuit', 2, 8, 117000, 350, 85);
