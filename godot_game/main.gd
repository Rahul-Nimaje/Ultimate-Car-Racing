extends Node3D
## Runs one race: input, cameras, sound and the flow from grid to result.

const RIVALS := [
	{"paint": Color("ffb020"), "power": 1.0, "skill": 0.93, "lane": -3.0,
		"name": "Mara Voss", "crew": "Night Shift crew", "about": "Never lifts early. Leads from the first corner.", "person": "Female_Adult_08"},
	{"paint": Color("1c6dd0"), "power": 0.98, "skill": 0.90, "lane": 0.0,
		"name": "Dex Okafor", "crew": "Tidewater crew", "about": "Learned to drive on the harbour docks.", "person": "Male_Adult_12"},
	{"paint": Color("1e7a4c"), "power": 0.96, "skill": 0.88, "lane": 3.0,
		"name": "Ines Moreau", "crew": "Old Town Racing", "about": "Patient. Waits for your mistake.", "person": "Female_Adult_05"},
]
const DRIVERS := ["Female_Adult_03", "Male_Adult_06", "Female_Adult_15", "Male_Adult_17"]  ## On the podium, by place on the grid.
const HOLD := 1.5  ## Extra grip of the player's car, so that it can still be steered in the middle of a bend.
const FINISH_SHOW := 3.0  ## Seconds that the car rolls out before the podium or the result.
const TRAFFIC_EVERY := 220.0  ## Metres of road for each ordinary car.
const HURRY := 4.0  ## How much faster the rivals' last metres pass while the podium waits for them.
const BEST_FILE := "user://best.cfg"

var bridge := Bridge.new()
var race: Race
var net: Net  ## The other phones, or null when racing the computer.
var city: City
var hud: Hud
var audio := CarAudio.new()
var camera := Camera3D.new()
var views: Array[CarView] = []
var _place := 99
var _coats: Array[ShaderMaterial] = []
var cockpit := false
var finished := false
var _wheel := 0.0  ## Smoothed steering, so keys and pads are not all-or-nothing.
var _follow := 0.0
var _shake := 0.0
var _count := 4
var _gear := 0
var _pressed := 0.0
var _frames := 0
var quality: Quality
var rain: Rain
var blur := ColorRect.new()  ## Streaks the picture at speed.
var start_line: StartLine
var _since := 0.0  ## Seconds since the player finished.
var intro: Intro
var podium: Podium
var fireworks: Fireworks
var traffic: TrafficView
var _shown := false  ## The result is on screen.
var _wanted := PackedStringArray()  ## Files for the ceremony that still have to be loaded.
var _asked := false
var _cast: Array[Resource] = []  ## Keeps them until the ceremony.
var _known := 0  ## Voices calling the racer's name that were loaded.


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = true
	get_tree().quit_on_go_back = false
	race = Race.new(maxi(1, int(bridge.launch.laps)), maxi(1, int(bridge.launch.checkpointsPerLap)),
			str(bridge.launch.get("raceId", Track.USUAL)))
	var spec: Dictionary = bridge.launch.car
	if bridge.launch.get("online") is Dictionary:
		_meet(bridge.launch.online)
	else:
		for rival: Dictionary in RIVALS:
			var r := _racer(spec, rival.power, rival.paint)
			r.driver = Driver.new(rival.skill, rival.lane)
			r.name = rival.name
			r.crew = rival.crew
			r.about = rival.about
			r.person = rival.person
		race.add_traffic(int(race.track.length / TRAFFIC_EVERY))
	race.player = _racer(spec, 1.0, Color.html(spec.paintHex), net.me if net else race.racers.size())
	race.player.car.hold = HOLD
	race.player.name = bridge.racer()

	Mood.pick(str(bridge.controls.scene))
	city = City.new(race)
	add_child(city)
	for r in race.racers:
		var view := CarView.new(r.paint, r == race.player)
		views.append(view)
		add_child(view)
		_coats.append_array(view.coats)
	views[-1].add_headlights()
	if race.traffic:
		traffic = TrafficView.new(race)
		add_child(traffic)
	add_child(audio)
	camera.far = 2200
	camera.near = 0.3
	add_child(camera)
	_follow = race.player.car.yaw
	quality = Quality.new(city, get_viewport())

	if Mood.now.rain:
		rain = Rain.new()
		add_child(rain)
	var speed_layer := CanvasLayer.new()
	speed_layer.layer = 0
	add_child(speed_layer)
	blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var streaks := ShaderMaterial.new()
	streaks.shader = preload("res://view/rush.gdshader")
	blur.material = streaks
	speed_layer.add_child(blur)
	quality.apply_to(blur)

	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new(race)
	layer.add_child(hud)
	hud.pads.use(bridge.controls)
	start_line = StartLine.new(race.track, bridge.cheered())
	add_child(start_line)
	if bridge.cheered():
		city.crowd.cheer_for(bridge.cheered())
	views[-1].add_cockpit(race, hud.racing_font)
	hud.camera_pressed.connect(_toggle_camera)
	hud.pause_pressed.connect(_pause)
	hud.resume_pressed.connect(_resume)
	hud.restart_pressed.connect(_restart)
	hud.leave_pressed.connect(_leave)
	hud.steering_pressed.connect(_change_steering)
	hud.skip_pressed.connect(_skip)
	# Friends share one start, which cannot wait for anybody's introduction.
	if net == null and bridge.ceremony() != "never":
		intro = Intro.new(race, bridge.car_name(), bridge.prize())
		hud.stage(true, bridge.ceremony() == "skip")
	if net:
		for i in race.racers.size() - 1:
			views[i].add_name(race.racers[i].name, hud.racing_font)


## Puts the other players on the grid. The player's own car is added after them.
func _meet(online: Dictionary) -> void:
	net = Net.new(online)
	var others := {}
	for player: Dictionary in net.players:
		if int(player.slot) == net.me:
			continue
		var r := _racer(player.car, 1.0, Color.html(player.car.paintHex), int(player.slot))
		r.remote = true
		r.name = player.username
		others[int(player.slot)] = r
	net.heard.connect(func(slot: int, news: Dictionary) -> void: others[slot].heard(race.track, news))
	net.left.connect(func(slot: int) -> void: others[slot].gone = true)
	add_child(net)


## Keeps this phone on the clock that all players share.
func _keep_time() -> void:
	for r in race.racers:
		if r.remote:
			r.gone = net.gone(r.slot)
	var now := net.clock()
	if race.countdown > 0:
		race.countdown = maxf(-now, 0)
	# A phone that slept, or loaded late, does not get its clock held.
	var behind := now - race.time - race.leftover
	if behind > 0.02 and race.countdown <= 0 and not race.is_done(race.player):
		race.time += behind


func _racer(spec: Dictionary, power: float, paint: Color, slot := race.racers.size()) -> Racer:
	var r := Racer.new()
	r.paint = paint
	r.person = DRIVERS[slot % DRIVERS.size()]
	r.car.top_speed = float(spec.topSpeedKph) / 3.6 * power
	r.car.acceleration = float(spec.accelerationMps2) * power
	r.car.braking = float(spec.brakingMps2)
	r.car.grip_g = float(spec.gripG)
	race.add(r, slot)
	return r


func _process(delta: float) -> void:
	# By the third frame, two have been drawn and all shaders are ready.
	_frames += 1
	if _frames == 3:
		bridge.shown()
		if net:
			net.loaded()
		# The phone may have forgotten touches that ended while loading. A thumb still down counts again
		# as soon as it moves.
		hud.pads.release()
	if _frames % 40 == 0 and _known < 4 and bridge.cheered():
		_learn_name()
	_prepare_podium()
	var me := race.player
	if not get_tree().paused:
		if me.driver == null and not hud.staged:
			_read_input(me.car, delta)
		if intro:
			pass  # the race waits
		elif net == null:
			race.advance(delta * HURRY if podium else delta, 0.1 * HURRY if podium else 0.1)
		elif net.running:
			race.advance(delta, 0.5)
			_keep_time()
		if net:
			net.report(me.news(race.track))
		views[-1].hands = _wheel if me.driver == null else me.car.steer
		for i in 0 if podium else views.size():
			views[i].visible = not race.racers[i].gone
			views[i].show_state(race.racers[i].car, race.leftover if race.countdown <= 0 else 0.0, delta)
		if traffic:
			traffic.follow(race.leftover if race.countdown <= 0 else 0.0)
		_announce()
		city.highlight(race.next_gate(me))
		city.light_around(podium.position if podium else views[-1].position, _coats)
		_shake = maxf(_shake * exp(-delta * 7), minf(me.impact * 0.03, 0.4))
		audio.update(me.car, me.impact, delta)
		# The crowd roars when the player gains a place.
		var place := race.place_of(me)
		if place < _place and race.time > 3:
			audio.cheer()
		_place = place
		me.impact = 0
		views[-1].gauges.revs = audio.revs
		hud.revs = audio.revs
		views[-1].gauges.gear = "R" if me.car.forward < -0.5 else "N" if race.countdown > 0 else str(audio.gear + 1)
		if race.time > 0.5:  # not while the first pictures are still being prepared
			quality.measure(delta, StartLine.covers(race.track, me.distance, 90))
		_place_camera(delta)
		city.rush(me.car.speed())
		blur.material.set_shader_parameter("amount", clampf((me.car.speed() - 8) / 50, 0, 1) * 0.10)
		blur.material.set_shader_parameter("inside", 1.0 if cockpit else 0.0)
		if rain:
			rain.follow(camera.position, delta)
		if audio.gear > _gear and me.car.throttle > 0.5 or _pressed > 0.5 and me.car.throttle < 0.5 and audio.revs > 0.7:
			views[-1].pop()
		_gear = audio.gear
		_pressed = me.car.throttle
	if not get_tree().paused:
		audio.hear_crowd(1.0 if podium else city.crowd.density(me.distance), cockpit, delta)
		if podium:
			audio.hear_ceremony(delta)
	if race.state() == Race.State.FINISHED and not finished:
		finished = true
		_celebrate()
	if finished:
		_since += delta
		if me.driver:
			me.driver.stop = true
		# The crowd stays wild while the winner stands there.
		if race.place_of(me) == 1 and not podium and fmod(_since, 3.0) < delta:
			audio.cheer()
		if _since > FINISH_SHOW and not podium and not _shown:
			if _on_podium():
				_award()
			else:
				_show_result()


## Loads the people of the ceremony in the background during the race, one file after the other, so that
## neither the race nor the finish has to wait for them.
func _prepare_podium() -> void:
	if not _asked and race.time > 6 and bridge.ceremony() != "never":
		_asked = true
		_wanted = Podium.files(race)
		ResourceLoader.load_threaded_request(_wanted[0])
	if _wanted and _frames % 15 == 0 and ResourceLoader.load_threaded_get_status(_wanted[0]) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_cast.append(ResourceLoader.load_threaded_get(_wanted[0]))
		_wanted.remove_at(0)
		if _wanted:
			ResourceLoader.load_threaded_request(_wanted[0])


func _on_podium() -> bool:
	return bridge.ceremony() != "never" and race.place_of(race.player) <= 3 \
			and race.racers.any(func(r: Racer) -> bool: return r != race.player and not r.gone)


## The award ceremony. The race goes on unseen until the rivals have their times too.
func _award() -> void:
	race.clear_traffic()
	if traffic:
		traffic.queue_free()
		traffic = null
	if fireworks:
		fireworks.queue_free()
		fireworks = null
	podium = Podium.new(race, [bridge.car_name()] + (["Prize: " + bridge.prize()] if bridge.prize() else []), bridge.championship())
	podium.revealed.connect(func(place: int) -> void:
		audio.cheer()
		audio.applaud(4.5)
		if place == 1:
			audio.fanfare())
	podium.medal_given.connect(func(_place: int) -> void: audio.applaud(3.5))
	podium.announced.connect(bridge.announce)
	podium.raised.connect(func() -> void:
		audio.cheer()
		audio.applaud(9.0)
		_light_up(Podium.AT, 1.0))
	audio.start_ceremony()
	add_child(podium)
	hud.stage(true, true)


func _light_up(s: float, way := -1.0) -> void:
	fireworks = Fireworks.new(race.track, s, way)
	fireworks.burst.connect(audio.bang)
	add_child(fireworks)


## The introduction gives way to the countdown, the podium to the results. Neither touches the race.
func _skip() -> void:
	if intro:
		intro = null
		hud.stage(false)
		_follow = race.player.car.yaw
	elif podium:
		_show_result()


## The car stops among the crowd. A win also gets fireworks.
func _celebrate() -> void:
	bridge.keep(race.player.splits_ms)
	audio.cheer()
	if net:
		# Someone who was just ahead may not have been heard of yet.
		await get_tree().create_timer(0.4).timeout
	if cockpit:
		_toggle_camera()
	hud.finale()
	if race.place_of(race.player) > 1:
		return
	var car := race.player.car
	if net and race.racers.all(func(r: Racer) -> bool: return r == race.player or r.gone):
		return  # nobody left to beat
	_light_up(race.player.distance + car.forward * car.forward / (2 * car.braking))


## Takes over the voices the phone has finished making.
func _learn_name() -> void:
	var ready := bridge.cheers()
	while _known < ready.size():
		var call := AudioStreamWAV.load_from_file(ready[_known])
		_known += 1
		if call:
			audio.learn(call)


func _read_input(car: Vehicle, delta: float) -> void:
	var key := func(a: Key, b: Key) -> float: return float(Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b))
	var pad := func(id: String) -> float: return float(hud.pads.held.has(id))
	car.throttle = maxf(maxf(key.call(KEY_W, KEY_UP), pad.call("gas")), Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT))
	car.brake = maxf(maxf(key.call(KEY_S, KEY_DOWN), pad.call("brake")), Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
	car.handbrake = Input.is_physical_key_pressed(KEY_SPACE) or hud.pads.held.has("drift") or Input.is_joy_button_pressed(0, JOY_BUTTON_A)

	if hud.pads.shown and hud.pads.auto_gas and car.brake == 0 and not hud.has_panel():
		car.throttle = 1.0

	# With steering help on, the car also slows down by itself for a bend it could not take.
	if bridge.controls.assist and not car.handbrake and car.forward > 8:
		var too_fast := car.forward - Driver.safe_speed(car, race.track, race.player.distance, race.player.offset, 0.96)
		if too_fast > 0.5:
			car.throttle = 0.0
			car.brake = maxf(car.brake, clampf(too_fast / 3.0, 0.0, 1.0))

	# Facing back down the road, it stays slow enough to turn round between the barriers.
	if absf(angle_difference(car.yaw, race.track.at(race.player.distance).z)) > 1.2 and car.forward > 6 and not car.handbrake:
		car.throttle = 0.0
		car.brake = maxf(car.brake, clampf((car.forward - 6) / 3.0, 0.0, 1.0))

	var digital: float = key.call(KEY_D, KEY_RIGHT) - key.call(KEY_A, KEY_LEFT) + hud.pads.steer()
	var stick := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	var target := clampf(digital + (stick if absf(stick) > 0.12 else 0.0), -1, 1)
	# Quicker to straighten than to turn in. A sliding thumb or a tilted phone is already gradual.
	var rate := 8.0 * hud.pads.sensitivity if absf(target) > absf(_wheel) and target * _wheel >= 0 else 12.0
	if hud.pads.smooth():
		rate = 14.0
	_wheel = move_toward(_wheel, target, rate * delta)
	# At speed the useful steering range shrinks to a few degrees; scale so the full range stays useful.
	var useful := atan(1.1 * car.hold * car.grip_g * Vehicle.GRAVITY * Vehicle.WHEEL_BASE / maxf(car.forward * car.forward, 1)) / Vehicle.MAX_STEER
	if car.handbrake:
		useful *= 1.8
	car.steer = _off_the_edge(car, clampf(_wheel + _help(car) * (1 - smoothstep(0.0, 0.5, absf(_wheel))), -1, 1) * minf(useful, 1.0))


## Steering help for a turn held too long: close to the edge it is steered at, the car follows the road.
func _off_the_edge(car: Vehicle, steer: float) -> float:
	if not bridge.controls.assist or car.handbrake or car.forward < 4 or steer == 0:
		return steer
	var me := race.player
	var off := angle_difference(car.yaw, race.track.at(me.distance).z)
	if absf(off) > 1.2:
		return steer  # turning round
	var side := signf(steer)
	var soon := (me.offset - sin(off) * car.forward * 0.5) * side
	var follow := atan((race.track.curvature(me.distance) + off * 2.5 / car.forward) * Vehicle.WHEEL_BASE) / Vehicle.MAX_STEER
	return lerpf(steer, minf(follow * side, steer * side) * side, smoothstep(4.5, 7.0, soon))


## With hands off, a little steering that lines the car up with the road again.
func _help(car: Vehicle) -> float:
	if not bridge.controls.assist or car.handbrake or car.forward < 4:
		return 0.0
	var off := angle_difference(car.yaw, race.track.at(race.player.distance + car.forward * 0.2).z)
	return 0.0 if absf(off) > 1.2 else clampf(off * 2.5, -0.45, 0.45)


## Goes round the ways to steer from the pause menu. The app remembers the choice.
func _change_steering() -> void:
	bridge.controls.steering = Pads.MODES[(Pads.MODES.find(hud.pads.mode) + 1) % Pads.MODES.size()]
	hud.pads.use(bridge.controls)
	_show_pause()


func _announce() -> void:
	if intro or podium:
		return
	hud.lights = 0
	hud.notice = "" if net == null or net.connected or finished else "Connection lost. Trying again."
	var now := ceili(race.countdown)
	if now != _count:
		_count = now
		audio.beep(now <= 0)
		if now <= 0:
			audio.cheer()
	start_line.last_lap(race.lap(race.player) == race.laps and (race.laps > 1 or race.time > 8))
	if finished:
		hud.message = ["YOU WON!", "SECOND PLACE", "THIRD PLACE", "FOURTH PLACE"][race.place_of(race.player) - 1]
	elif net and not net.running:
		hud.message = ""
		hud.notice = "Connecting to the race" if not net.connected else "Waiting for %d more" % net.missing() if net.missing() else "Get ready"
		return
	elif race.countdown > 0:
		hud.message = str(now)
		hud.lights = 4 - now
	elif race.time < 1:
		hud.message = "GO"
		hud.lights = -1
	elif _wrong_way():
		hud.message = "WRONG WAY"
	else:
		hud.message = ""


func _wrong_way() -> bool:
	var me := race.player
	return me.car.forward > 4 and absf(angle_difference(me.car.yaw, race.track.at(me.distance).z)) > 2.0


func _place_camera(delta: float) -> void:
	if intro:
		if _frames <= 3:
			delta = 0  # nobody has seen anything yet
		hud.card = intro.card
		if not intro.step(delta, camera):
			return
		_skip()
	elif podium:
		var over := podium.step(delta, camera, views)
		hud.card = podium.card
		if over:
			_show_result()
		return
	var car := race.player.car
	var view := views[-1]
	var speed := car.speed()
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake
	if finished:
		# Swings round to the front, to look back at the line, the crowd and the sky over them.
		var round := smoothstep(0.3, 3.8, _since)
		var arm := Vector2.from_angle(car.yaw + lerpf(PI, 0.38, round)) * 7.4
		var spot := race.track.locate(Vector2(view.position.x, view.position.z) + arm, race.player.distance)
		var at := race.track.point(spot.x, clampf(spot.y, -7.8, 7.8))
		camera.position = Vector3(at.x, lerpf(2.05, 1.25, round), at.y)
		camera.look_at(view.position + Vector3(0, lerpf(0.75, 3.1, round), 0))
	elif cockpit:
		_follow = car.yaw
		camera.position = view.transform * CarView.EYES + jitter * 0.2
		camera.look_at(view.transform * Vector3(20, -1.3, CarView.EYES.z))
	else:
		# Lags behind the car, so drifts are visible.
		_follow += angle_difference(_follow, car.yaw) * (1 - exp(-delta * 5.5))
		var back := Vector2.from_angle(_follow)
		var distance := 5.6 + speed * 0.018
		camera.position = view.position + Vector3(-back.x * distance, 2.05, -back.y * distance) + jitter
		camera.look_at(view.position + Vector3(back.x * 6, 0.75, back.y * 6))
	camera.fov = lerpf(camera.fov, (62.0 if cockpit else 58.0) + speed * 0.3, minf(1, delta * 4))


func _toggle_camera() -> void:
	if hud.staged:
		return
	cockpit = not cockpit
	views[-1].set_cockpit(cockpit)
	hud.pads.behind = 0.2 if cockpit else 1.0
	hud.show_speed = not cockpit  # the dashboard has its own
	camera.near = 0.08 if cockpit else 0.3


func _unhandled_input(event: InputEvent) -> void:
	var joy := event as InputEventJoypadButton
	var key := event as InputEventKey
	if (key and key.pressed and not key.echo and key.physical_keycode == KEY_C) or (joy and joy.pressed and joy.button_index == JOY_BUTTON_Y):
		_toggle_camera()
	elif (key and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE) or (joy and joy.pressed and joy.button_index == JOY_BUTTON_START):
		_resume() if hud.has_panel() else _pause()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and hud:
		_pause()


func _pause() -> void:
	if finished:
		_show_result()  # no need to watch the celebration to the end
	if finished or get_tree().paused or hud.has_panel():
		return
	if net:
		_show_pause()  # the others drive on, so this race does too
		return
	get_tree().paused = true
	AudioServer.set_bus_mute(0, true)
	_show_pause()


func _show_pause() -> void:
	var actions := [["Resume", hud.resume_pressed]]
	if not bridge.in_app():
		actions.append(["Restart", hud.restart_pressed])
	if hud.pads.shown:
		actions.append(["Steering: %s" % Pads.NAMES[hud.pads.mode], hud.steering_pressed])
	actions.append(["Quit race", hud.leave_pressed])
	var help := ("The race goes on while this is open.\n" if net else "") + "Quitting gives up this race.\n%d frames a second, picture level %d of %d" % [roundi(quality.fps), Quality.LEVELS.size() - quality.level, Quality.LEVELS.size()]
	hud.show_panel("Menu" if net else "Paused", help if hud.pads.shown else "W A S D or arrows to drive, Space to drift,\nC to change camera.", actions)


func _resume() -> void:
	if finished:
		return
	get_tree().paused = false
	AudioServer.set_bus_mute(0, false)
	hud.hide_panel()


func _restart() -> void:
	get_tree().paused = false
	AudioServer.set_bus_mute(0, false)
	get_tree().reload_current_scene()


func _show_result() -> void:
	if _shown:
		return
	_shown = true
	hud.card = {}
	var place := race.place_of(race.player)
	var total := race.player.splits_ms[-1]
	var detail := ""
	var order := race.standings()
	for i in order.size():
		var r := order[i]
		detail += "%d   %s   %s\n" % [i + 1, r.name, Hud.clock(r.splits_ms[-1]) if race.is_done(r) else "gave up" if r.gone else "still racing"]
	detail = detail.strip_edges()
	if bridge.in_app():
		hud.show_panel(["You won", "Second", "Third", "Fourth"][place - 1], detail, [["Continue", hud.leave_pressed]])
		return
	var saved := ConfigFile.new()
	saved.load(BEST_FILE)
	var best: int = saved.get_value(race.track.id, "best_ms", 0)
	if best == 0 or total < best:
		saved.set_value(race.track.id, "best_ms", total)
		saved.save(BEST_FILE)
		detail += "\nNew personal best"
	else:
		detail += "\nPersonal best: %s" % Hud.clock(best)
	hud.show_panel(["You won", "Second", "Third", "Fourth"][place - 1], detail,
			[["Race again", hud.restart_pressed], ["Quit", hud.leave_pressed]])


func _leave() -> void:
	if net:
		net.leave()
	if bridge.in_app():
		bridge.finish(race.player.splits_ms if race.is_done(race.player) else PackedInt32Array())
	else:
		get_tree().quit()
