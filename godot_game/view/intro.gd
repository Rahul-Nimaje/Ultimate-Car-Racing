class_name Intro
extends RefCounted
## The introduction before a race: the event, each rival, the player, the grid. It only moves the camera and
## fills the card on the screen; the race does not begin before it is over or skipped.

var card := {}  ## What the screen says now; see Hud.card.
var _race: Race
var _shots: Array[Dictionary] = []
var _shot := 0
var _time := 0.0


## `prize` may be empty. `car` is the name of the player's car.
func _init(race: Race, car: String, prize: String) -> void:
	_race = race
	var track := race.track
	var rivals: Array[Racer] = race.racers.filter(func(r: Racer) -> bool: return r != race.player)
	var facts := ["%d laps, %.1f km" % [race.laps, race.laps * track.length / 1000], Mood.now.weather,
			"%d rivals%s" % [rivals.size(), ", and traffic on the road" if race.traffic else ""]]
	if prize:
		facts.append("Prize: " + prize)
	_shots.append({"long": 4.2, "view": _arrive, "card": {"over": "SHIFTLINE street series", "title": "%s Grand Prix" % track.name, "lines": facts}})
	for r in rivals:
		_shots.append({"long": 2.3, "view": _pass_by.bind(r), "card": {"over": r.crew, "title": r.name, "lines": [r.about]}})
	_shots.append({"long": 3.2, "view": _circle.bind(race.player), "card": {"over": "You", "title": race.player.name, "lines": [car]}})
	_shots.append({"long": 2.4, "view": _grid, "card": {"over": track.name, "title": "Drivers ready", "lines": []}})
	card = _shots[0].card


## Moves on and places the camera. True when it is over.
func step(delta: float, camera: Camera3D) -> bool:
	_time += delta
	if _time >= _shots[_shot].long:
		_time = 0
		_shot += 1
		if _shot == _shots.size():
			return true
		card = _shots[_shot].card
	_shots[_shot].view.call(_time / _shots[_shot].long, camera)
	return false


func _spot(s: float, side: float, y: float) -> Vector3:
	var p := _race.track.point(s, side)
	return Vector3(p.x, y, p.y)


func _arrive(t: float, camera: Camera3D) -> void:
	var soft := smoothstep(0, 1, t)
	camera.fov = 58
	camera.position = _spot(lerpf(46, 13, soft), lerpf(-6.5, 2, soft), lerpf(7.5, 2.4, soft))
	camera.look_at(_spot(-9, 0, lerpf(3.5, 1.6, soft)))


func _pass_by(t: float, camera: Camera3D, r: Racer) -> void:
	camera.fov = 40
	camera.position = _spot(r.distance + 5.6, r.offset + lerpf(1.7, -0.5, t), lerpf(0.75, 1.15, t))
	camera.look_at(_spot(r.distance + 0.4, r.offset, 0.62))


func _circle(t: float, camera: Camera3D, r: Racer) -> void:
	var around := Vector2.from_angle(lerpf(-0.75, 0.75, smoothstep(0, 1, t))) * 5.4
	camera.fov = 46
	camera.position = _spot(r.distance + around.x, r.offset + around.y, lerpf(0.7, 1.5, t))
	camera.look_at(_spot(r.distance, r.offset, 0.6))


## Ends where the driving camera begins.
func _grid(t: float, camera: Camera3D) -> void:
	var me := _race.player
	var soft := smoothstep(0, 1, t)
	camera.fov = 58
	camera.position = _spot(me.distance - 5.6, me.offset, 2.05).lerp(_spot(-30, 0, 5.5), 1 - soft)
	camera.look_at(_spot(me.distance + 6, me.offset, 0.75).lerp(_spot(0, 0, 1.5), 1 - soft))
