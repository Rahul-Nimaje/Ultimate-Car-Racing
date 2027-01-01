# SHIFTLINE

*Every race leaves a mark.* Street racing for Android; the first milestone of [the plan](docs/shiftline_plan.md).
It grew out of Ultimate Street Racing, whose name is still in folders, links and package names.

**Play now on this computer:** `./play.sh`

| Action | Keyboard | Gamepad | Phone |
| --- | --- | --- | --- |
| Drive | WASD or arrows | Triggers and left stick | On-screen pads |
| Drift | Space | A / Cross | DRIFT |
| Camera | C | Y / Triangle | Camera |
| Pause | Escape | Menu | Pause or back |

| Folder | Contents |
| --- | --- |
| `godot_game/` | The race: driving, AI rivals, city, cameras, sound, touch controls |
| `flutter_app/` | Sign-in, home, garage and shop, tuning, results, leaderboard, profile |
| `supabase/` | Schema, row level security, game functions, Edge Functions |
| `docs/bridge.md` | How Flutter and Godot talk |
| `docs/shiftline_plan.md` | What is done and what comes next |
| `docs/release.md` | What a release on Google Play needs |

The original plan named Unreal Engine 5. This project uses Godot 4.8 instead.

## Test

```bash
supabase/tests/run.sh          # database rules, needs Docker
godot_game/tests/run.sh        # driving, AI, traffic, ceremonies, and a full race through the touch pads
(cd supabase/functions && deno test --allow-env)
(cd flutter_app && flutter test)
godot_game/tests/friends.py    # four copies of the game race each other; one loads late, one loses
                               # the connection, one leaves
tools/online_test.sh           # guests, rooms and a race for three on a real Supabase; see its first lines
```

Run them from the project folder. Without Deno or Flutter on the computer, Docker can run those two:

```bash
docker run --rm -v "$PWD/supabase/functions:/src:ro" -w /src denoland/deno:latest deno test --allow-env --no-lock
docker run --rm -v "$PWD/flutter_app:/src:ro" ghcr.io/cirruslabs/flutter:stable sh -c 'cp -r /src /app && cd /app && flutter test'
```

"ObjectDB instances were leaked" and "resources still in use" after a passed game test are harmless; they only
say that the test closed the game at once.

## Build the Android app

Export the game first; without it the app opens but cannot race.

```bash
tools/export_game.sh
cd flutter_app
flutter build apk --release --dart-define=DEMO=true      # made-up account data, real race
```

With a server on the internet, so that friends can join from any network (its first lines say what you need):

```bash
cp .env.example .env           # then fill in SUPABASE_URL
tools/deploy_server.sh         # also fills in the publishable key
tools/build_apk.sh             # makes shiftline.apk
```

When starting Flutter yourself, add `--dart-define-from-file=../.env`.

The script also sends the settings in `supabase/config.toml` and shows the changes first. Instead, you
can switch on "Allow anonymous sign-ins" in the dashboard under Authentication. There, also add
`ultimateracing://auth` to the redirect addresses, so that confirmation emails lead back to the app.

Only the publishable (anon) key belongs in the app. The service-role key stays in Supabase.

To try guests and friends races on phones at home without a Supabase account, run `tools/local_server.sh` and
build the app with the command it prints; its settings go to `.env.local`. The phones must be on the same WiFi as this computer. This server
is for testing only.

## Guests and races between friends

**Guests** are Supabase anonymous users with a profile named `guest_<12 characters>`, the guest id. They have
everything other players have. "Keep my progress" in the profile adds an email address and password to the
same user, so nothing has to be moved. A guest who signs out or removes the app cannot come back.
Supabase allows 30 new guests an hour from one network (`anonymous_users` in `config.toml`). Guests who
never return stay in the database until you delete them.

**Rooms.** "Race friends" creates a room for 2 to 4 players and a link:
`https://<ref>.supabase.co/functions/v1/race-invite/<code>`. On Android it opens the app; elsewhere it shows
the code to type in. To use an own web address, let it forward to that function and set
`INVITE_URL=https://race.example.com` in `.env`. The rules are in
`supabase/migrations/20261229000200_race_rooms.sql`: a link works for one hour and until the race starts, one
player takes one place however often they join, the last place goes to one player only, and the next player
becomes the host when the host leaves.

**The race.** Each phone drives its own car and sends its position six times a second over a private Supabase
Realtime channel that only players of that race can enter; see `godot_game/net.gd`. Results are checked and paid
by the same server functions as other races. Four players send about 24 messages a second and receive 72;
check the Realtime limits of your Supabase plan before many races run at once.

## Change the game

- Track shape: `LAYOUT` in `core/track.gd`. The tests check that it closes. Update `races.min_time_ms` with it.
- Rivals: `RIVALS` in `main.gd`, with the names and lines of the introduction.
- Traffic: `core/traffic.gd`; how much of it is `TRAFFIC_EVERY` in `main.gd`. The same cars start in the same places every time, so lap times compare. Races between friends have none.
- Ceremonies: `view/intro.gd` before the race and `view/podium.gd` after it. They only show what is already settled. `tests/ceremony_test.gd` checks every setting, and saves pictures.
- Award ceremony: `view/podium.gd` tells what happens, one step after the other, with `await`. `view/actor.gd` moves the people: recorded clips for the body, planned footprints for the feet, and arms bent so that hands stay on what they hold. Things move along unbroken paths and are never swapped or placed at once; `tests/podium_test.gd` checks this in every picture, and `tests/overlap_test.gd` that nobody is inside a thing or another person. People and clips come from `tools/fetch_cast.py` and `godot_game/tools/bake_cast.gd`, music and applause from `tools/make_ceremony_sound.py`, the car whose door opens from `bake_car.gd -- open` and `flatten.gd -- open`.
- Licences: `flutter_app/assets/licences/credits.md` is the list that players see. Add a row for everything new that others made.
- Car model: `tools/bake_car.gd` turns the source model into `assets/car/car.scn`. After changing the car or paints, refresh the garage pictures with `tools/render_cars.py`; its first lines say how. Every screen is landscape; `Panes` in `lib/core/ui.dart` puts two columns side by side. All cars share one model for now.
- Speed: `godot_game/view/quality.gd` starts phones at level 1 of 0 to 4 and steps down when frames come too slowly. The pause menu shows the frame rate. `godot_game/tools/flatten.gd` joins the parts of cars and houses into few pieces; run it after changing `car.scn`, `car_trim.glb` or `houses.glb`. `tools/thin_people.gd` makes the simpler spectators.
- Steering: `godot_game/view/pads.gd` draws and reads the four ways to steer; the player's choice is in `flutter_app/lib/services/controls.dart`.
- 3D car view: `godot_game/showroom.gd`, opened by `start.gd` when the app sends `"mode":"view"`.
- Day and night: `godot_game/view/mood.gd` holds the light, sky, wetness and rain of both looks.
- Demo key: `flutter_app/android/demo.keystore` signs the demo, so a new one installs over the old one. Git ignores it; keep a copy. A shop release needs its own key.
- App look: colours, lettering and shapes are in `flutter_app/lib/core/theme.dart`, shared pieces (scene, glass panel, bars, track map) in `lib/core/ui.dart`. The accent colour follows the selected car's paint. The track map repeats `LAYOUT` from `godot_game/core/track.gd`; change both together.
- App backgrounds: pictures of the game world, rendered by `godot_game/tools/render_scenes.gd`; its first lines say how.
- Bumper parts, cockpit, houses and trees: modelled by `tools/build_models.py` (`blender -b -P tools/build_models.py`, made with Blender 5.3). Their materials are in `godot_game/view/model_kit.gd`. The grille and duct openings are cut by `view/car_paint.gdshader`; keep its shapes equal to those in the script.
- Cockpit screens: `godot_game/view/gauges.gd`.
- Homes and park: `HOME_STREETS` and `PARK` in `godot_game/view/city.gd`.
- Spectators: `godot_game/view/crowd.gd`. To add people, extend `CAST` in `tools/bake_people.py`, run it, then `godot_game/tools/bake_people.gd` and `tools/thin_people.gd`, make the skin picture (body top left, head top right, hair bottom left), and add the name to `PEOPLE`.
- Buildings: `godot_game/view/city.gd` places them, and `view/building.gdshader` draws the facades and the shop interiors. Shop names are invented; the list is `SHOP_NAMES`.
- City: `view/city.gd`.

## How results are protected

The server issues a session before each race and pays it at most once. It rejects results with the wrong
number of checkpoints, times out of order, times faster than the course allows, or races longer than the
real time since the session began. This stops simple forgery. A patched client can still send plausible
times, so treat the leaderboard as casual until replays are verified server-side.

Asset licences are in [CREDITS.md](CREDITS.md).
