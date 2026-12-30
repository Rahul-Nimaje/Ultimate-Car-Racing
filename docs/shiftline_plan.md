# SHIFTLINE: plan

*Every race leaves a mark.* This turns the SHIFTLINE brief into phases, on top of the game that already exists.

## Decisions

- **Engine: Godot 4.8, not Unreal Engine 5.** The cars, four maps, online races, tests and Android build exist in
  Godot, and Unreal does not run on the computer this is developed on. What the brief asks of Chaos Vehicles,
  Sequencer and UMG is done by `core/vehicle.gd`, `view/intro.gd` with `view/podium.gd`, and `view/hud.gd`.
- **Closed courses first.** One large open city is a phase of its own; it needs streaming and far more scenery.
- **Results never depend on ceremonies.** A finished race is handed to Android as the car crosses the line. The
  server checks it and pays once, whatever is watched or skipped.

## Phase 1: playable prototype (done, version 2.0.0)

| Brief, section 11 | Where |
| --- | --- |
| City district | Four maps, `core/track.gd` and `view/city.gd` |
| Car and driving physics | `core/vehicle.gd` |
| Third-person camera | `main.gd`, also a cockpit view |
| AI opponents | `core/driver.gd`; Mara Voss, Dex Okafor and Ines Moreau in `main.gd` |
| Basic traffic | `core/traffic.gd`; not in races between friends |
| Competitive race | `core/race.gd` |
| Introduction | `view/intro.gd` |
| Award ceremony | `view/podium.gd` (course of events), `view/actor.gd` (people), `view/venue.gd`, `view/medal.gd`; fourth place goes straight to the results. The longer championship version works, but no championship mode exists yet to start it |
| Skipping | Skip button, always there in the award ceremony; Settings, Ceremonies: always, with a button, or never |
| Results and rewards | `submit_race` in `supabase/migrations` |

Also done: licences and privacy pages, account deletion, achievements in the result, release signing.

## Next phases

2. **Rivals that remember.** Store each meeting on the server: places, contact, margins. Rivals comment on it in the
   introduction, change how they defend, and offer rematches.
3. **Living courses.** Roadworks and closed lanes that follow from earlier races, shortcuts, fog and storms, weather
   that changes during a race.
4. **Modes.** Time attack with a ghost, championship with points over several maps, survival, story chapters.
5. **Garage.** Transmission and tyres, wheels, spoilers and body kits, and a different model for each car. All cars
   share one model today.
6. **Police and reputation.** Heat, pursuits, crews to join.
7. **Community.** A course editor, shared courses by link, challenges.
8. **Open city.** Free driving through one connected city, loaded in pieces.
9. **iOS**, which needs a Mac; see [bridge.md](bridge.md).
