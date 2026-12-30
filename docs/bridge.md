# Flutter and Godot bridge

Flutter owns the app. Godot owns one race at a time. They exchange two JSON strings.

## Flutter to Android

`MethodChannel('ultimate_racing/engine')`

| Method | Argument | Returns |
| --- | --- | --- |
| `isAvailable` | none | `true` when the exported game is in the app's assets |
| `race` | launch JSON | result JSON, or null when the engine died |
| `share` | text | null; opens the phone's share sheet |
| `takeUndelivered` | none | result JSON that arrived after the app process was recreated, or null |

`MainActivity` opens `RaceActivity`, which hosts Godot from the official `org.godotengine:godot` library.
It runs in its own process, `:race`: memory is freed after each race, and an engine crash comes back to
Flutter as an abandoned race.

## Android to the game

`RaceActivity` registers the singleton `RaceBridge` with `getPayload()`, `shown()` (the first pictures are drawn, so the loading screen can go) `keep(json)` (the same result as for `finish`, given as soon as the car crosses the line; the app uses it when the
race ends in any other way than `finish`), and `finish(json)`, and `getCheers()` (paths of recordings
of the racer's name, one per line, which `FanVoices.kt` makes with a voice that works offline), and `announce(words)` (speaks once with the same offline voice, or stays silent), used by
`godot_game/bridge.gd`. When the singleton is missing (on a computer), the game runs a practice race that
can be restarted. Inside the app a race cannot be restarted, because each session pays once.

## Messages

Launch, produced by the `race-start` Edge Function and passed through unchanged:

```json
{"protocol":1,"sessionId":"uuid","raceId":"harbor_loop","laps":2,"checkpointsPerLap":8,
 "car":{"carId":"vento_s","paintHex":"#D7263D","topSpeedKph":215,"accelerationMps2":6,"brakingMps2":9.5,"gripG":1}}
```

`raceId` also picks the map: `harbor_loop`, `old_town`, `skyline_ring` or `riverside`. An unknown one is raced on Harbor Loop.
To add a map, follow the note at the top of `godot_game/core/track.gd`. On a computer, `./play.sh -- riverside` races on that map.

The app adds the player's settings: `"controls":{"steering":"wheel","sensitivity":1,"autoGas":false,"assist":true,"cheerName":true,"scene":"day","ceremony":"skip"}`
and `"racerName":"night_fox"` for the crowd to cheer. `scene` is `day` or `night`.
`steering` is `buttons`, `swipe`, `wheel` or `tilt`. `ceremony` is `always`, `skip` or `never`. The introduction has a Skip button only with `skip`; the award ceremony always has one.
`"championship":true` marks the last race of a championship: the award ceremony then runs under that name and celebrates longer. No mode sends it yet.
It also adds `"prize":{"coins":250,"xp":60}`, which the ceremonies show; the server decides what is really paid.

To show a car instead of racing, the app sends `"mode":"view"` with an empty `sessionId` and
`"car":{"name":"Vento S","paintHex":"#D7263D"}`. The reply is empty.

For a race between friends the app adds `online`. The game then connects to the private Realtime channel
`race:<lobbyId>` itself, because the app is in the background during a race. There are no AI rivals, and the
menu does not stop the race.

```json
"online":{"lobbyId":"uuid","url":"https://<ref>.supabase.co","key":"publishable key","token":"the player's access token",
 "slot":0,"players":[{"slot":0,"username":"night_fox","car":{…}},{"slot":1,"username":"guest_1f…","car":{…}}]}
```

`slot` is the place on the grid, counted from the left; all cars start in one row. The first ready player gives the start signal when everyone is there, or after
45 seconds without the missing ones.

Result. `splitsMs` holds cumulative times, one per checkpoint, the last being the total:

```json
{"protocol":1,"sessionId":"uuid","status":"finished","splitsMs":[9350,18700]}
```

`status` is `finished` or `abandoned`. `steering` is also returned, because it can be changed in the pause menu. Change `protocol` whenever either shape changes incompatibly.

## iOS

Not implemented; the app says the 3D game is missing. It needs a Mac and Godot built as an iOS library,
running in the same process as Flutter because iOS has no second process to offer.
