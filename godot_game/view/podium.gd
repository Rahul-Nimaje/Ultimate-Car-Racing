class_name Podium
extends Node3D
## The award ceremony. The best three walk to the stage, the winner straight from the car; the guest of honour
## puts a medal round each neck and hands over the cup. Everything that changes hands is carried there: hands
## follow the things, and things only move along unbroken paths. Only a show: the times it tells were fixed
## when the cars crossed the line, and it can be left at any moment.

signal revealed(place: int)  ## This place is being called.
signal announced(words: String)  ## For a speaker's voice.
signal medal_given(place: int)
signal raised  ## The winner lifts the cup.
signal _tick

const AT := -30.0  ## On the road, in metres from the line; the stands are full there.
const WORDS := ["Winner", "Second place", "Third place"]
const GUEST := "Business_Female_02"
const OFFICIAL := "Business_Male_05"
const PRESS := ["Male_Adult_13", "Female_Adult_06"]
const OPENING := 3.6
const PATIENCE := 6.0  ## Seconds more that it waits for rivals who are still driving.
const STANDS := -0.16  ## Where drivers stand on their block.
const REACH := Vector2(0.36, 0.47)  ## From a driver to who honours them: to the side, and ahead.
const TRAY := 0.36  ## Ahead of the official.
const CUP_LOW := 0.045  ## Where the foot of the cup is held.
const CUP_HIGH := 0.40  ## Its handles.
const DISC := -0.02  ## Height of a worn medal, from the upper back bone.
const APART := 0.022  ## From the palm's middle to what it holds.

var card := {}
var order: Array[Racer] = []  ## Best first, once it is settled.
var over := false
var stage: Venue
var drivers: Array[Actor] = []  ## By place.
var guest: Actor
var official: Actor
var medals: Array[Medal] = []
var cup: Node3D
var champion := false  ## The last race of a championship: a longer celebration under its name.
var holders := {"guest": false, "winner": false}  ## Who has the cup.
var _worn: Array[bool] = [false, false, false]
var _shown: Array[float] = [0.0, 0.0, 0.0]  ## How far a medal is held up for the photographers.
var _gripped := 0.0  ## How firmly the guest holds the ribbon.
var _chests: Array[Vector2] = []  ## How far each driver's front stands out at the disc and halfway to the neck.
var _race: Race
var _facts: Array  ## About the player's race, besides the margin.
var _views: Array[CarView] = []
var _time := 0.0
var _begun := false
var _people: Array[Actor] = []
var _press: Array[Actor] = []
var _lenses: Array[Node3D] = []
var _tray := Node3D.new()
var _flashing := 1.2
var _spot := Transform3D.IDENTITY  ## The winner's car.
var _hinge: Node3D
var _shot := {}


## What has to be loaded for these drivers, so that it can happen during the race.
static func files(race: Race) -> PackedStringArray:
	var all := PackedStringArray([Actor.CLIPS])
	for person: String in [GUEST, OFFICIAL] + PRESS + race.racers.map(func(r: Racer) -> String: return r.person):
		if not "res://assets/cast/%s.scn" % person in all:
			all.append("res://assets/cast/%s.scn" % person)
	for part: String in ["open_body", "open_inside", "open_door"]:
		all.append("res://assets/flat/%s.res" % part)
	return all


func _init(race: Race, facts: Array, p_champion := false) -> void:
	_race = race
	_facts = facts
	champion = p_champion
	var middle := race.track.point(AT)
	# -Z leads down the road, so the drivers face those who come along it.
	transform = Transform3D(Basis(Vector3.UP, -race.track.at(AT).z - PI / 2), Vector3(middle.x, 0, middle.y))
	var title := "Championship final" if champion else "%s Grand Prix" % race.track.name
	stage = Venue.new(title)
	add_child(stage)
	stage.show_text(title.to_upper())
	card = {"over": title, "title": "Award ceremony", "lines": []}
	cup = Venue.cup()
	add_child(cup)
	cup.position = Venue.PLINTH + Vector3(0, Venue.PLINTH_HIGH, 0)
	guest = _person(GUEST, Vector3(1.9, 0, 1.0), -0.25)
	guest.act("idle_breathe_01", 0)
	official = _person(OFFICIAL, Vector3(1.1, 0, 1.25), 0.1)
	_carry_tray()
	for i in 2:
		var at := Vector3([-2.6, 0.75][i], 0, [4.3, 5.6][i])
		var shooter := _person(PRESS[i], at, Actor.yaw_to(at, Vector3.ZERO))
		_press.append(shooter)
		var lens := Venue.lens()
		add_child(lens)
		_lenses.append(lens)
	for at: Vector3 in [Vector3(-4.2, 0, 5.4), Vector3(2.9, 0, 7.3)]:
		var television := Venue.television()
		television.position = at
		television.rotation.y = Actor.yaw_to(at, Vector3(0, 0, -0.4))
		add_child(television)
	_look_from(Vector3(-6.5, 3.6, 12.5), Vector3(0, 1.7, 0), 48, Vector3(-2.2, 2.2, 8.6), OPENING + 3)


func _person(who: String, at: Vector3, yaw: float) -> Actor:
	var person := Actor.new(who)
	person.ground = stage.height
	add_child(person)
	person.stand(at, yaw)
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.95, 0.8)
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_color = Color(0, 0, 0, 0.55)
	shade.albedo_texture = CarView.glow_texture()
	MeshKit.add(person, quad, shade, Vector3(0, 0.012, 0))
	_people.append(person)
	return person


# ---------------------------------------------------------------- time

## Moves on and places the camera. True when it is over.
func step(delta: float, camera: Camera3D, views: Array[CarView]) -> bool:
	_time += delta
	_views = views
	if order.is_empty():
		for view in views:
			view.visible = false
		var settled := _race.racers.all(func(r: Racer) -> bool: return r.gone or _race.is_done(r))
		if _time > OPENING and (settled or _time > OPENING + PATIENCE):
			for r in _race.standings():
				if not r.gone or _race.is_done(r):
					order.append(r)
			park(views)
			_enter()
	if order and not _begun:
		_begun = true
		_run()
	_tick.emit()
	for person in _people:
		person.step(delta)
	_follow_things()
	stage.flash(delta, _flashing, _eyes())
	_film(delta, camera)
	return over


## Used with await: lets this much time of the ceremony pass.
func _wait(seconds: float) -> void:
	var until := _time + seconds
	while _time < until - 0.0001:
		await _tick


## Calls `move` with 0 to 1 during this time, slow at both ends.
func _over(seconds: float, move: Callable) -> void:
	var from := _time
	while true:
		var u := clampf((_time - from) / seconds, 0, 1)
		move.call(smoothstep(0, 1, u))
		if u >= 1:
			return
		await _tick


func _arrived(people: Array[Actor]) -> void:
	while people.any(func(p: Actor) -> bool: return p.is_walking()):
		await _tick


# ---------------------------------------------------------------- the course of events

func _run() -> void:
	await _come_in()
	for place in range(mini(order.size(), 3) - 1, -1, -1):
		await _honour(place)
	await _hand_over()
	await _celebrate()
	await _pictures()
	over = true


## The drivers. The winner still sits in the car.
func _enter() -> void:
	for place in mini(order.size(), 3):
		var person := _person(order[place].person, [Vector3.ZERO, Vector3(-4.9, 0, 3.4), Vector3(5.0, 0, -0.4)][place], [0.0, 2.2, -0.6][place])
		drivers.append(person)
		_chests.append(Vector2(maxf(person.depth(DISC), person.depth(DISC - 0.06)), person.depth(DISC + 0.09)))
		var medal := Medal.new(Venue.METALS[place], place)
		add_child(medal)
		medals.append(medal)
	_sit(0.0)
	drivers[0].act("sit_chair_idle_neutral_01", 0)


## Parks the cars of the best three beside the stage and hides the others.
func park(views: Array[CarView]) -> void:
	for i in views.size():
		var place := order.find(_race.racers[i])
		views[i].visible = place >= 0 and place < 3
		if place >= 0 and place < 3:
			var at: Vector3 = [Vector3(6.35, 0, 2.7), Vector3(-6.7, 0, 1.4), Vector3(7.0, 0, -3.6)][place]
			var ahead: Vector3 = [Vector3(-0.93, 0, 0.36), Vector3(0.9, 0, 0.41), Vector3(-0.93, 0, 0.36)][place]
			var spot := Transform3D(Basis(ahead, Vector3.UP, ahead.cross(Vector3.UP)).orthonormalized(), at)
			views[i].show_smoke = false
			views[i].transform = transform * spot
			if place == 0:
				_spot = spot
				_hinge = views[i].with_door()


## Out of the seat, `u` from 0 seated to 1 standing beside the car. In the car's own space +X is ahead, -Z left.
func _sit(u: float) -> void:
	var driver := drivers[0]
	# When, where the body is, its turn, how far it bows.
	const COURSE := [
		[0.0, Vector3(-0.30, -0.26, -0.37), PI / 2, -0.25],
		[0.3, Vector3(-0.26, -0.24, -0.46), 2.2, 0.15],
		[0.55, Vector3(-0.22, -0.2, -0.72), 2.85, 0.75],
		[0.78, Vector3(-0.2, -0.1, -1.02), PI, 0.75],
		[1.0, Vector3(-0.2, 0.0, -1.32), PI, 0.0]]
	var k := 1
	while k < COURSE.size() - 1 and u > COURSE[k][0]:
		k += 1
	var t := smoothstep(COURSE[k - 1][0], COURSE[k][0], u)
	var turn := lerpf(COURSE[k - 1][2], COURSE[k][2], t)
	driver.lean = lerpf(COURSE[k - 1][3], COURSE[k][3], t)
	var feet := []
	for side in 2:
		# First the left foot goes over the sill, then the right one.
		var move := smoothstep([0.08, 0.32][side], [0.34, 0.58][side], u)
		var from := Vector3(0.36, 0.13, [-0.46, -0.27][side])
		var to := Vector3([-0.105, -0.295][side] , 0, -1.32)
		to.x = -0.2 + [0.095, -0.095][side] * -cos(PI)
		var at := from.lerp(to, move) + Vector3(0, sin(move * PI) * 0.3, 0)
		feet.append({"at": _spot * at, "yaw": _turned(lerpf(PI / 2, PI, move)), "pitch": lerpf(-0.5, 0.0, move)})
	driver.seat = {"at": _spot * (COURSE[k - 1][1] as Vector3).lerp(COURSE[k][1], t), "yaw": _turned(turn), "feet": feet}


## A direction in the car's space, as a heading in this one.
func _turned(yaw: float) -> float:
	return yaw + atan2(_spot.basis.x.x, _spot.basis.x.z) - PI / 2


func _door(to: float, seconds: float) -> void:
	var from := _hinge.rotation.y
	await _over(seconds, func(u: float) -> void: _hinge.rotation.y = lerpf(from, to, u))


func _come_in() -> void:
	card.lines = _results()
	stage.show_text("RESULTS\n\n" + "\n".join(_results()))
	var others: Array[Actor] = drivers.slice(1)
	for i in others.size():
		others[i].smile = 0.5
	if others.size() > 1:
		others[1].walk([Vector3(4.6, 0, 1.0), Vector3(3.3, 0, 1.1), Vector3(2.3, 0, -0.2), Vector3(1.9, 0, -1.45), Vector3(1.05, 0, -1.5), Vector3(1.05, 0, STANDS)] as Array[Vector3], 0.0)
	_look_from(Vector3(3.6, 2.0, 7.2), Vector3(3.0, 1.1, 0), 44, Vector3(1.2, 1.9, 6.4), 4.5)
	await _wait(1.3)
	if others:
		others[0].walk([Vector3(-4.3, 0, 1.3), Vector3(-3.3, 0, 1.1), Vector3(-2.3, 0, -0.2), Vector3(-1.9, 0, -1.45), Vector3(-1.05, 0, -1.5), Vector3(-1.05, 0, STANDS)] as Array[Vector3], 0.0)
	guest.act("claphands_01")
	await _wait(2.4)
	# The winner's car.
	var winner := drivers[0]
	var r := order[0]
	card = {"over": "Winner's car", "title": r.name, "lines": [_facts[0]] if r == _race.player else []}
	var seat := _spot * Vector3(-0.2, 0.9, -1.2)
	_look_from(_spot * Vector3(1.7, 1.5, -5.2), seat, 40, _spot * Vector3(0.5, 1.35, -4.6), 5.0)
	winner.gaze = _spot * Vector3(-0.2, 1.3, -5)
	await _wait(0.4)
	await _door(-1.1, 0.8)
	_out_of_seat(winner)
	await _wait(3.0)
	winner.smile = 1.0
	winner.act("cheer_03", 0.3)
	await _wait(1.5)
	winner.act("idle_neutral_01")
	winner.gaze = Vector3.INF
	winner.walk([_spot * Vector3(-0.1, 0, -2.0), _spot * Vector3(1.5, 0, -2.3), Vector3(3.9, 0, 1.9), Vector3(3.3, 0, 1.3), Vector3(2.3, 0, 0.0), Vector3(2.1, 0, -1.45),
			Vector3(0.0, 0, -1.6), Vector3(0, 0, STANDS)] as Array[Vector3], 0.0, 0.42)
	_door(0.0, 1.6)
	_look_from(Vector3(2.4, 1.6, 6.4), winner, 42, Vector3(0.2, 1.9, 4.6), 9.0)
	guest.gaze = Vector3(0, 2.2, STANDS)
	await _wait(0.5)
	card = {}
	await _wait(3.2)
	guest.act("idle_breathe_01")
	_approach(mini(order.size(), 3) - 1)
	await _arrived(drivers)


func _out_of_seat(winner: Actor) -> void:
	await _over_steady(2.7, func(u: float) -> void:
		_sit(u)
		if u > 0.5 and winner._calm != "idle_neutral_01":
			winner.act("idle_neutral_01", 1.0))
	var yaw: float = winner.seat.yaw
	winner.seat = {}
	winner.stand(_spot * Vector3(-0.2, 0, -1.32), yaw)


func _over_steady(seconds: float, move: Callable) -> void:
	var from := _time
	while true:
		var u := clampf((_time - from) / seconds, 0, 1)
		move.call(u)
		if u >= 1:
			return
		await _tick


## Which side the guest of honour stands on, seen from the audience: -1 left.
static func _side(place: int) -> float:
	return 1.0 if place == 1 else -1.0


func _before(place: int) -> Vector3:
	return Vector3(Venue.BLOCKS[place].x + _side(place) * REACH.x, 0, STANDS + REACH.y)


## Guest and official walk to this driver.
func _approach(place: int) -> void:
	var here := _before(place)
	var helper := here + Vector3(_side(place) * 0.84, 0, 0.16)
	official.walk([Vector3((official.position.x + helper.x) / 2, 0, 0.95), helper] as Array[Vector3], Actor.yaw_to(helper, here), 0.41)
	guest.walk([Vector3((guest.position.x + here.x) / 2, 0, 1.15), here] as Array[Vector3], Actor.yaw_to(here, helper) + _side(place) * -0.6, 0.41)


func _honour(place: int) -> void:
	var driver := drivers[place]
	var r := order[place]
	var side := _side(place)
	var medal := medals[place]
	var here := _before(place)
	var block := Vector3(Venue.BLOCKS[place].x, 0, STANDS)
	revealed.emit(place + 1)
	announced.emit("%s, %s" % [["The winner", "In second place", "In third place"][place], r.name])
	card = {"over": WORDS[place], "title": r.name, "lines": [_clock(r)]}
	stage.show_text("%s\n%s\n%s" % [["1ST", "2ND", "3RD"][place], r.name.to_upper(), _clock(r)])
	driver.act("cheer_03", 0.3)
	driver.smile = 1.0
	_everyone_looks_at(driver)
	_look_from(Vector3(block.x - side * 1.9, 2.2, 4.3), Vector3(block.x + side * 0.12, 1.55, 0.1), 34, Vector3(block.x - side * 1.5, 2.1, 3.5), 8.5)
	if guest.position.distance_to(here + Vector3(0, Venue.FLOOR, 0)) > 0.1 and not guest.is_walking():
		_approach(place)
	await _wait(1.5)
	driver.act("idle_neutral_01", 0.6)
	await _arrived([guest, official] as Array[Actor])
	# Off the tray.
	guest.gaze = _tray.position
	var pinch := func(weight: float) -> void:
		# Two hands on the ribbon, where it runs over the sides. The driver's left is on the guest's right.
		var ahead := Actor.ahead(guest.heading)
		guest.hold(Actor.RIGHT, medal.left - Vector3(0, 0.01, 0), (ahead + Vector3(0, 0.35, 0)), -Actor.aside(guest.heading) * -1.0, 0.75, weight)
		guest.hold(Actor.LEFT, medal.right - Vector3(0, 0.01, 0), (ahead + Vector3(0, 0.35, 0)), -Actor.aside(guest.heading), 0.75, weight)
	var turn := clampf(angle_difference(guest.heading, Actor.yaw_to(guest.position, _tray.position)), -0.9, 0.9)
	await _over(0.6, func(u: float) -> void:
		guest.twist = turn * u
		guest.lean = 0.45 * u
		pinch.call(u))
	_worn[place] = false
	var flat := _on_tray(place)
	var ease := {"value": 0.0}
	driver.gaze = guest.part("Head")
	var go := func(from: Dictionary, to: Callable, seconds: float, with: Callable) -> void:
		await _over(seconds, func(u: float) -> void:
			_lay(medal, _between(from, to.call(), u))
			with.call(u)
			pinch.call(1.0))
	medal.set_meta("held", true)
	_gripped = 1
	var open := func() -> Dictionary: return _open(medal, guest, driver, 0)
	await go.call(flat, open, 0.7, func(u: float) -> void:
		guest.twist = turn * (1 - u)
		guest.lean = 0.45 * (1 - u))
	guest.gaze = driver.part("Spine2")
	guest.walk([here] as Array[Vector3], Actor.yaw_to(here, block))
	var bow := 0.98 if place == 0 else 0.62
	_over(1.0, func(u: float) -> void: driver.lean = bow * u)
	while guest.is_walking():
		_lay(medal, open.call())
		pinch.call(1.0)
		await _tick
	guest.gaze = driver.part("Head")
	driver.gaze = guest.part("Spine2")
	await go.call(open.call(), func() -> Dictionary: return _open(medal, guest, driver, 1), 0.7, func(u: float) -> void: guest.lean = 0.24 * u)
	await go.call(_open(medal, guest, driver, 1), func() -> Dictionary: return _open(medal, guest, driver, 2), 0.55, func(_u: float) -> void: pass)
	await go.call(_open(medal, guest, driver, 2), func() -> Dictionary: return _neck(place), 0.7, func(u: float) -> void:
		guest.lean = lerpf(0.24, 0.45, u)
		_gripped = 1 - u)
	medal.set_meta("held", false)
	_worn[place] = true
	medal_given.emit(place + 1)
	_flashing = 5.0
	await _over(0.8, func(u: float) -> void:
		pinch.call(1 - u)
		guest.lean = 0.45 * (1 - u)
		driver.lean = bow * (1 - u))
	guest.let_go()
	driver.gaze = guest.part("Head")
	guest.smile = 0.9
	guest.gaze = driver.part("Head")
	await _shake(driver)
	_flashing = 2.0
	if place == 0:
		official.walk([Vector3(-2.2, 0, 1.5), Vector3(-2.7, 0, 0.7)] as Array[Vector3], 0.35)


func _everyone_looks_at(who: Actor) -> void:
	for person in drivers + [guest, official]:
		person.gaze = Vector3.INF if person == who else who.position + Vector3(0, 1.5, 0)


## Right hands meet halfway and go up and down a few times.
func _shake(driver: Actor) -> void:
	var from := (driver.position + guest.position) / 2
	var ahead := (driver.position - guest.position) * Vector3(1, 0, 1)
	ahead = ahead.normalized()
	from.y += 1.05
	guest.jaw = 0.35  # a word of congratulation
	var both := func(weight: float, pump: float) -> void:
		var at := from + Vector3(0, pump, 0)
		var side := ahead.cross(Vector3.UP)  # the guest's right
		guest.hold(Actor.RIGHT, at + side * 0.012, ahead, -side, 0.55, weight)
		driver.hold(Actor.RIGHT, at - side * 0.012, -ahead, side, 0.55, weight)
	await _over(0.55, func(u: float) -> void: both.call(u, 0.0))
	await _over_steady(1.1, func(u: float) -> void:
		guest.jaw = 0.25 + 0.2 * sin(u * 19)
		both.call(1.0, sin(u * TAU * 2.5) * 0.035 * sin(u * PI)))
	guest.jaw = 0
	await _over(0.45, func(u: float) -> void: both.call(1 - u, 0.0))
	guest.let_go()
	driver.let_go()


# ---------------------------------------------------------------- medals

static func _between(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	var c := {}
	for key: String in a:
		c[key] = (a[key] as Vector3).lerp(b[key], u)
	c.up = c.up.normalized()
	c.ahead = c.ahead.normalized()
	return c


static func _lay(medal: Medal, state: Dictionary) -> void:
	for key: String in state:
		medal.set(key, state[key])


## Lying on the tray, the ribbon in a loop towards whoever takes it.
func _on_tray(place: int) -> Dictionary:
	var at := _tray.transform * Vector3((place - 1) * 0.13, 0.018, -0.075)
	var side := _tray.basis.x
	var ahead := _tray.basis.z
	return {"disc": at, "left": at + side * 0.05 + ahead * 0.13, "right": at - side * 0.05 + ahead * 0.13, "back": at + ahead * 0.19,
		"ahead": Vector3.UP, "up": ahead, "bulge": Vector3(0, 0.004, 0)}


## The open loop between the guest's hands: 0 held up in front, 1 before the driver's head, 2 over it.
func _open(_medal: Medal, giver: Actor, driver: Actor, stage_of_it: int) -> Dictionary:
	var ahead := Actor.ahead(giver.heading)
	var left := -Actor.aside(giver.heading)  # the driver's, who looks back at the giver
	var middle := giver.position + ahead * 0.36 + Vector3(0, 1.32, 0)
	var back := ahead * 0.05
	if stage_of_it > 0:
		var head := driver.frame("Head")
		var crown := head * Vector3(0, 0.2, 0.02)
		middle = crown + (-ahead * 0.17 + Vector3(0, 0.0, 0) if stage_of_it == 1 else ahead * 0.03 + Vector3(0, 0.03, 0))
		back = ahead * (0.06 if stage_of_it == 1 else 0.13) + Vector3(0, 0.03 if stage_of_it == 1 else -0.03, 0)
	return {"disc": middle - ahead * (0.02 if stage_of_it < 2 else 0.17) - Vector3(0, 0.27, 0), "left": middle + left * 0.125, "right": middle - left * 0.125,
		"back": middle + back, "ahead": -ahead, "up": Vector3.UP, "bulge": Vector3.ZERO}


## Round the driver's neck.
func _neck(place: int) -> Dictionary:
	var driver := drivers[place]
	var neck := driver.frame("Neck")
	var chest := driver.frame("Spine2")
	var forward := chest.basis.z
	var deep: Vector2 = _chests[place]
	var disc := chest * Vector3(0, DISC, deep.x + 0.012)
	# Held up for the photographers.
	disc = disc.lerp(driver.palms[Actor.LEFT].origin + Vector3(0, 0.115, 0) + forward * 0.02, _shown[place])
	return {"disc": disc, "left": neck * Vector3(0.078, 0.0, -0.005), "right": neck * Vector3(-0.078, 0.0, -0.005), "back": neck * Vector3(0, 0.03, -0.085),
		"ahead": forward, "up": Vector3.UP.lerp(chest.basis.y, 0.5).normalized(), "bulge": forward * lerpf(maxf(deep.y + 0.02 - deep.x / 2, 0.02), 0.03, _shown[place])}


## Puts tray, medals and cameras where the hands are now.
func _follow_things() -> void:
	_tray.transform = Transform3D(Basis(Vector3.UP, official.heading), official.position + Actor.ahead(official.heading) * TRAY + Vector3(0, 1.04, 0))
	var side := _tray.basis.x
	for hand in 2:
		official.hold(hand, _tray.position + side * 0.215 * Actor._sign(hand) - Vector3(0, 0.02, 0), _tray.basis.z - side * 0.25 * Actor._sign(hand), Vector3.UP, 0.25)
	for place in medals.size():
		if _worn[place]:
			_lay(medals[place], _neck(place))
		elif not medals[place].get_meta("held", false):
			_lay(medals[place], _on_tray(place))
		if medals[place].get_meta("held", false):
			# It hangs from the hands, wherever the arms could bring them, until it lies round the neck.
			medals[place].left = medals[place].left.lerp(guest.palms[Actor.RIGHT].origin, _gripped)
			medals[place].right = medals[place].right.lerp(guest.palms[Actor.LEFT].origin, _gripped)
		medals[place].hang()
	for i in _press.size():
		var shooter := _press[i]
		var target := Vector3(0, 1.8, 0)
		var eye := shooter.part("Head", Vector3(0, 0.075, 0.2))
		var ahead := (target - eye).normalized()
		_lenses[i].transform = Transform3D(Basis.looking_at(-ahead), eye)
		var across := _lenses[i].basis.x
		shooter.gaze = target
		for hand in 2:
			shooter.hold(hand, eye + across * 0.085 * Actor._sign(hand) - Vector3(0, 0.02, 0), ahead + Vector3(0, 0.5, 0), -across * Actor._sign(hand), 0.5)


func _eyes() -> Array[Vector3]:
	var all: Array[Vector3] = []
	for lens in _lenses:
		all.append(lens.position + lens.basis.z * 0.12)
	return all


func _carry_tray() -> void:
	add_child(_tray)
	MeshKit.add(_tray, MeshKit.box(Vector3(0.46, 0.016, 0.32)), MeshKit.material(Color(0.16, 0.02, 0.05), 0.9))
	for edge: float in [-1.0, 1.0]:
		var rim := MeshKit.material(Venue.METALS[1], 0.3, 0.8)
		MeshKit.add(_tray, MeshKit.box(Vector3(0.47, 0.024, 0.012)), rim, Vector3(0, 0.004, edge * 0.16))
		MeshKit.add(_tray, MeshKit.box(Vector3(0.012, 0.024, 0.32)), rim, Vector3(edge * 0.23, 0.004, 0))


# ---------------------------------------------------------------- the cup

## Both hands of a person on the cup: at its handles, or round its foot.
func _grasp(person: Actor, high: bool, weight: float) -> void:
	var side := Actor.aside(person.heading)
	var ahead := Actor.ahead(person.heading)
	for hand in 2:
		var out := side * Actor._sign(hand)
		if high:
			person.hold(hand, cup.position + out * (0.27 + APART) + Vector3(0, CUP_HIGH, 0), ahead, -out, 0.8, weight)
		else:
			person.hold(hand, cup.position + out * (0.112 + APART) + Vector3(0, CUP_LOW, 0), ahead + Vector3(0, 0.25, 0), -out + Vector3(0, 0.25, 0), 0.45, weight)


func _hand_over() -> void:
	var winner := drivers[0]
	var r := order[0]
	card = {"over": "Championship trophy" if champion else "Winner's trophy", "title": r.name, "lines": []}
	stage.show_text("%s\n%s" % ["CHAMPION" if champion else "WINNER", r.name.to_upper()])
	_look_from(Vector3(2.4, 2.3, 4.6), Vector3(-0.35, 1.6, 0.4), 36, Vector3(1.9, 2.2, 3.6), 9.0)
	# To the plinth.
	var reach := Venue.PLINTH + Vector3(0.36, 0, -0.32)
	guest.gaze = Venue.PLINTH + Vector3(0, 1.3, 0)
	guest.walk([reach] as Array[Vector3], Actor.yaw_to(reach, Venue.PLINTH), 0.41)
	await _arrived([guest] as Array[Actor])
	await _over(0.6, func(u: float) -> void: _grasp(guest, true, u))
	holders.guest = true
	var stood := cup.position
	var before := func() -> Vector3: return guest.position + Actor.ahead(guest.heading) * 0.36 + Vector3(0, 0.98, 0)
	await _over(0.7, func(u: float) -> void:
		cup.position = stood.lerp(before.call(), u) + Vector3(0, sin(u * PI) * 0.06, 0)
		_grasp(guest, true, 1.0))
	# Back to the winner with it.
	var here := Vector3(-0.12, 0, STANDS + 0.62 + 0.1)
	guest.gaze = winner.part("Head")
	winner.gaze = cup.position
	guest.walk([here] as Array[Vector3], Actor.yaw_to(here, Vector3(0, 0, STANDS)), 0.41)
	while guest.is_walking():
		cup.position = before.call()
		cup.rotation.y = guest.heading
		winner.gaze = cup.position + Vector3(0, 0.3, 0)
		_grasp(guest, true, 1.0)
		await _tick
	_flashing = 7.0
	var from := cup.position
	var meet := winner.position + Vector3(0, winner.shoulders() - 0.44, winner.arm() * 0.52)
	await _over(0.8, func(u: float) -> void:
		cup.position = from.lerp(meet, u)
		_grasp(guest, true, 1.0)
		winner.lean = 0.2 * u
		_grasp(winner, false, smoothstep(0.35, 1.0, u)))
	holders.winner = true
	guest.smile = 1.0
	guest.gaze = winner.part("Head")
	# For a moment both have it.
	await _over(0.9, func(_u: float) -> void:
		_grasp(guest, true, 1.0)
		_grasp(winner, false, 1.0))
	holders.guest = false
	await _over(1.0, func(u: float) -> void:
		winner.lean = 0.2 * (1 - u)
		cup.position = meet.lerp(_at_chest(), u)
		_grasp(guest, true, 1 - u)
		_grasp(winner, false, 1.0))
	guest.let_go()
	guest.walk([Vector3(0.7, 0, 1.0), Vector3(1.95, 0, 0.5)] as Array[Vector3], -0.75, 0.41)
	winner.gaze = Vector3(0, 2.0, 9)
	await _over(1.9, func(_u: float) -> void: _grasp(winner, false, 1.0))


func _at_chest() -> Vector3:
	return drivers[0].position + Actor.ahead(drivers[0].heading) * drivers[0].arm() * 0.46 + Vector3(0, drivers[0].shoulders() - 0.48, 0)


func _aloft() -> Vector3:
	return drivers[0].position + Actor.ahead(drivers[0].heading) * 0.13 + Vector3(0, drivers[0].shoulders() + drivers[0].arm() * 0.74, 0)


func _celebrate() -> void:
	var winner := drivers[0]
	card = {"over": "Champion" if champion else "Winner", "title": order[0].name, "lines": [_clock(order[0])]}
	announced.emit("%s, %s!" % ["Your champion" if champion else "Your winner", order[0].name])
	_look_from(Vector3(-0.9, 1.5, 4.4), Vector3(0, 2.15, 0), 44, Vector3(0.9, 1.3, 5.4), 5.0)
	winner.jaw = 0.8
	winner.smile = 1.0
	_flashing = 10.0
	raised.emit()
	for person in drivers.slice(1) + [guest]:
		person.gaze = winner.position + Vector3(0, 2.1, 0)
		person.smile = 0.8
		person.act("claphands_01")
	for shot in 3 if champion else 2:
		await _over(0.75, func(u: float) -> void:
			cup.position = (_at_chest() if shot == 0 else _aloft() - Vector3(0, 0.22, 0)).lerp(_aloft(), u) + Vector3(0, 0, 0.16 * sin(u * PI))
			winner.lean = -0.1 * u
			_grasp(winner, false, 1.0))
		await _over_steady(1.5, func(u: float) -> void:
			cup.position = _aloft() + Vector3(sin(u * TAU) * 0.05, sin(u * TAU * 2) * 0.025, 0)
			_grasp(winner, false, 1.0))
		if shot == 0:
			_look_from(Vector3(-2.3, 3.1, -1.95), Vector3(0.7, 2.0, 5), 58, Vector3(-1.6, 3.2, -1.95), 3.5)
		else:
			_look_from(Vector3(5.5, 2.6, 8.4), Vector3(0, 2.0, 0), 40, Vector3(3.6, 3.0, 9.6), 4.0)
		await _over(0.5, func(u: float) -> void:
			cup.position = _aloft() - Vector3(0, 0.22 * u, 0)
			_grasp(winner, false, 1.0))
	if champion:
		card = {"over": "SHIFTLINE", "title": "CHAMPION", "lines": [order[0].name]}
		_look_from(Vector3(-2.4, 1.2, 3.8), Vector3(0, 2.2, 0), 40, Vector3(2.4, 1.6, 3.8), 5.0)
		await _over_steady(4.0, func(u: float) -> void:
			cup.position = _aloft() - Vector3(0, 0.11 + 0.11 * cos(u * TAU * 3), 0)
			_grasp(winner, false, 1.0))
	winner.jaw = 0.1
	var high := cup.position
	await _over(0.8, func(u: float) -> void:
		winner.lean = -0.1 * (1 - u)
		cup.position = high.lerp(_at_chest(), u) + Vector3(0, 0, 0.16 * sin(u * PI))
		_grasp(winner, false, 1.0))


## All together, with the guest of honour.
func _pictures() -> void:
	var winner := drivers[0]
	var place := order.find(_race.player)
	card = _own() if place < 3 else {}
	stage.show_text("SHIFTLINE\n\n" + "\n".join(_results()))
	var beside := drivers.size() > 2
	var spot := Vector3([1.0, 1.0, 1.85][drivers.size() - 1], 0, -0.05)
	guest.act("idle_breathe_01")
	guest.walk([spot] as Array[Vector3], -0.12, 0.41)
	for i in range(1, drivers.size()):
		var person := drivers[i]
		person.act("idle_neutral_01")
		person.gaze = Vector3.INF
		person.walk([Vector3(Venue.BLOCKS[i].x * 0.72, 0, STANDS)] as Array[Vector3], 0.0)
	var holding := func(seconds: float) -> void:
		await _over(seconds, func(_u: float) -> void:
			cup.position = _at_chest()
			_grasp(winner, false, 1.0))
	_look_from(Vector3(0.5, 2.0, 5.0), Vector3(0.2, 1.62, 0), 38, Vector3(0.45, 1.95, 4.1), 7.0)
	await holding.call(2.2)
	# They hold up their medals and look into the lens.
	for person in drivers + [guest, official]:
		person.gaze = Vector3(0.45, 1.9, 4.6)
		person.smile = 1.0
	_flashing = 12.0
	await _over(1.2, func(u: float) -> void:
		for i in range(1, drivers.size()):
			_shown[i] = u
			_show_medal(drivers[i], u)
		cup.position = _at_chest()
		_grasp(winner, false, 1.0))
	await _over(3.4 if beside else 2.6, func(_u: float) -> void:
		for i in range(1, drivers.size()):
			_show_medal(drivers[i], 1.0)
		_grasp(winner, false, 1.0))


func _show_medal(person: Actor, weight: float) -> void:
	# The medal stands on the fingers, so that nothing covers it.
	var ahead := Actor.ahead(person.heading)
	var side := Actor.aside(person.heading)
	var at := person.position + ahead * 0.3 + side * 0.07 + Vector3(0, 1.2, 0)
	person.hold(Actor.LEFT, at, ahead * 0.35 - side + Vector3(0, 0.25, 0), Vector3.UP - ahead * 0.3, 0.35, weight)


# ---------------------------------------------------------------- words

func _results() -> Array:
	var lines := []
	for i in mini(order.size(), 4):
		lines.append("%d  %s  %s" % [i + 1, order[i].name, _clock(order[i])])
	return lines


func _clock(r: Racer) -> String:
	return Hud.clock(r.splits_ms[-1]) if _race.is_done(r) else "Still on the road"


## The player's result. The winner's margin, or how much was missing.
func _own() -> Dictionary:
	var me := _race.player
	var place := order.find(me)
	var lines := [_clock(me)]
	if place == 0 and order.size() > 1 and _race.is_done(order[1]):
		lines[0] += ", %.3f s ahead of %s" % [(order[1].splits_ms[-1] - me.splits_ms[-1]) / 1000.0, order[1].name]
	elif place > 0:
		lines[0] += ", %.3f s behind %s" % [(me.splits_ms[-1] - order[0].splits_ms[-1]) / 1000.0, order[0].name]
	return {"over": WORDS[clampi(place, 0, 2)], "title": me.name, "lines": lines + _facts}


# ---------------------------------------------------------------- the camera

## A new shot: from here, looking at a place or following a person, moving to `to` meanwhile.
func _look_from(from: Vector3, at: Variant, fov: float, to := Vector3.INF, seconds := 5.0) -> void:
	_shot = {"from": from, "to": to if to.is_finite() else from, "at": at, "fov": fov, "seconds": seconds, "time": 0.0}


func _film(delta: float, camera: Camera3D) -> void:
	_shot.time += delta
	var u: float = _shot.time / _shot.seconds
	# Slowing down towards the end, but never quite still.
	var from: Vector3 = (_shot.from as Vector3).lerp(_shot.to, 1 - exp(-2.2 * u))
	var at: Vector3 = _shot.at.position + Vector3(0, 1.25, 0) if _shot.at is Actor else _shot.at
	if _shot.at is Actor:
		var last: Vector3 = _shot.get("last", at)
		at = last.lerp(at, 1 - exp(-delta * 6))
		_shot.last = at
	camera.fov = _shot.fov
	camera.position = transform * from
	camera.look_at(transform * at)
