-- Two rooms, each kept open by its own host.
insert into race_lobbies (id, host_id, race_id, max_players, code) values
  ('00000000-0000-4000-9000-000000000001', '00000000-0000-4000-8000-000000000028', 'harbor_loop', 4, 'AAAAAAAA'),
  ('00000000-0000-4000-9000-000000000002', '00000000-0000-4000-8000-000000000029', 'harbor_loop', 4, 'BBBBBBBB');
insert into race_lobby_players (lobby_id, player_id, slot) values
  ('00000000-0000-4000-9000-000000000001', '00000000-0000-4000-8000-000000000028', 0),
  ('00000000-0000-4000-9000-000000000002', '00000000-0000-4000-8000-000000000029', 0);
