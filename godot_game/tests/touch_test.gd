extends SceneTree
## Drives with real touch events in every steering mode: godot --headless --script res://tests/touch_test.gd

var _failed := 0
var main: Node3D


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAILED: ", what)


func _touch(finger: int, at: Vector2, down := true) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = at
	e.pressed = down
	main.hud.pads._input(e)


func _drag(finger: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = finger
	e.position = at
	main.hud.pads._input(e)


## Metres moved to the right after steering for a second at 90 km/h, and the heading left over a second later.
func _drive(steer: Callable, let_go: Callable) -> Vector2:
	var me: Racer = main.race.player
	me.place(main.race.track, 60, 0)
	me.car.forward = 25
	me.car.lateral = 0
	main._wheel = 0
	steer.call()
	for i in 60:
		await process_frame
	var moved := me.offset
	let_go.call()
	for i in 90:
		await process_frame
	return Vector2(moved, rad_to_deg(angle_difference(main.race.track.at(me.distance).z, me.car.yaw)))


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	main.bridge.controls.ceremony = "never"
	root.add_child(main)
	for i in 4:  # until the race is on screen
		await process_frame
	main.race.countdown = 0
	main.race.clear_traffic()  # only the steering counts here
	main.traffic.queue_free()
	main.traffic = null
	for r: Racer in main.race.racers.slice(0, 3):
		r.place(main.race.track, 900, 0)
	var pads: Pads = main.hud.pads
	pads.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pads.size = Vector2(1560, 720)  # a phone
	var w: float = pads.size.x
	var h: float = pads.size.y
	pads.shown = true
	pads.use({"steering": "buttons", "sensitivity": 1.0, "autoGas": false})

	# Anywhere in the lower left steers, also between and beside the drawn buttons.
	for spot: Array in [[Vector2(4, h * 0.5), "left"], [Vector2(h * 0.2, h * 0.98), "left"], [Vector2(w * 0.4, h * 0.6), "right"], [Vector2(h * 0.45, h * 0.8), "right"]]:
		_touch(0, spot[0])
		_check(pads.held.has(spot[1]) and pads.held.size() == 1, "touch at %s gives %s, wanted %s" % [spot[0], pads.held.keys(), spot[1]])
		_touch(0, spot[0], false)
		_check(pads.held.is_empty(), "letting go stops steering")
	# Gas and steering together, then the thumb slides across.
	_touch(1, Vector2(w * 0.97, h * 0.9))
	_touch(0, Vector2(h * 0.2, h * 0.85))
	_check(pads.held.has("gas") and pads.held.has("left"), "gas and left together")
	_drag(0, Vector2(h * 0.6, h * 0.85))
	_check(pads.held.has("right") and not pads.held.has("left"), "sliding from left to right")
	main._pause()
	_check(pads.held.is_empty(), "pausing lets go")
	main._resume()

	for mode: String in ["buttons", "swipe", "wheel"]:
		pads.use({"steering": mode, "sensitivity": 1.0, "autoGas": false})
		for side: float in [-1.0, 1.0]:
			var start := Vector2(w * 0.2, h * 0.75)
			var steer := func() -> void:
				if mode == "buttons":
					_touch(0, Vector2(h * (0.2 if side < 0 else 0.5), h * 0.85))
				elif mode == "swipe":
					_touch(0, start)
					_drag(0, start + Vector2(side * h * 0.2, 0))
				else:
					var middle := pads._wheel_middle()
					_touch(0, middle + Vector2(0, -h * 0.2))
					for step in range(1, 9):
						_drag(0, middle + Vector2(0, -h * 0.2).rotated(side * step * 0.25))
			var result: Vector2 = await _drive(steer, func() -> void: _touch(0, start, false))
			print("%s %s: moved %.1f m in a second, %.0f degrees off a moment after letting go" % [mode, "left" if side < 0 else "right", result.x, result.y])
			_check(result.x * side > 2.0, "%s moves the car to the right side" % mode)
			_check(absf(result.y) < 6, "%s: the car straightens" % mode)

	# Sliding right on the drawn wheel steers right from every spot on it.
	pads.use({"steering": "wheel", "sensitivity": 1.0, "autoGas": false})
	for from: Vector2 in [Vector2(0, -0.2), Vector2.ZERO, Vector2(0, 0.2), Vector2(-0.22, 0), Vector2(0.22, 0)]:
		pads._turn = 0
		var at := pads._wheel_middle() + from * h
		_touch(0, at)
		_drag(0, at + Vector2(h * 0.2, 0))
		_check(pads.steer() > 0.5, "wheel held at %s steers right" % from)
		_touch(0, at, false)
	pads.release()
	_drag(0, pads._wheel_middle())
	_drag(0, pads._wheel_middle() + Vector2(h * 0.2, 0))
	_check(pads.steer() > 0.5, "a thumb that stayed down through a pause still steers")
	_touch(0, Vector2.ZERO, false)

	# A car with its nose in the barrier can be steered out of it, with the gas held.
	var me: Racer = main.race.player
	for mode: String in ["buttons", "wheel"]:
		for angle: float in [0.5, 1.0, 1.5]:
			pads.use({"steering": mode, "sensitivity": 1.0, "autoGas": true})
			me.place(main.race.track, 100, 6)
			me.car.yaw += angle
			me.car.forward = 8
			main._wheel = 0
			_touch(0, Vector2(h * 0.2, h * 0.85))
			if mode == "wheel":
				_drag(0, Vector2(0, h * 0.85))
			var quickest := 0.0
			for i in 200:
				await process_frame
				quickest = maxf(quickest, me.car.forward)
			_touch(0, Vector2.ZERO, false)
			_check(me.offset < 6 and quickest > 5, "%s: leaves the barrier after hitting it at %.1f" % [mode, angle])

	# A beginner who never lets go of the gas and only holds left or right through the bends.
	for mode: String in ["buttons", "swipe", "wheel"]:
		pads.use({"steering": mode, "sensitivity": 1.0, "autoGas": true})
		for r: Racer in main.race.racers.slice(0, 3):
			r.place(main.race.track, 1200, 0)
			r.driver = null
		me.place(main.race.track, 20, 0)
		me.car.forward = 0
		me.car.lateral = 0
		me.impact = 0
		me.splits_ms.clear()  # or the race ends after the second lap
		var holding := 0.0
		var hardest := 0.0
		var bumps := 0
		var gone := 0.0
		var was := me.distance
		var frames := 0
		while gone < main.race.track.length and frames < 60 * 150:
			for r: Racer in main.race.racers.slice(0, 3):
				r.place(main.race.track, me.distance + 700, 0)
			var bend := signf(main.race.track.curvature(me.distance + 5))
			if bend != holding:
				_touch(0, Vector2.ZERO, false)
				holding = bend
				if bend:
					var from := Vector2(h * 0.35, h * 0.85)
					_touch(0, from + (Vector2(bend * h * 0.15, 0) if mode == "buttons" else Vector2.ZERO))
					if mode != "buttons":
						_drag(0, from + Vector2(bend * h * 0.3, 0))
			await process_frame
			frames += 1
			gone += wrapf(me.distance - was, -100, 100)
			was = me.distance
			if absf(me.offset) > 7.7:
				bumps += 1
			hardest = maxf(hardest, absf(me.offset))
		_touch(0, Vector2.ZERO, false)
		print("%s: a beginner's lap takes %.1f s, at the barrier for %.1f s" % [mode, frames / 60.0, bumps / 60.0])
		_check(frames < 60 * 90, "%s: a beginner gets round" % mode)
		_check(bumps < 60, "%s: a beginner stays off the barriers" % mode)

	# A phone held level like a steering wheel: gravity points down the screen.
	_check(Pads.tilt(Vector3(0, -7, -7), 1.0) == 0, "level phone drives straight")
	_check(Pads.tilt(Vector3(4, -6, -6), 1.0) > 0.5, "right side down steers right")
	_check(Pads.tilt(Vector3(-4, -6, -6), 1.0) < -0.5, "left side down steers left")
	_check(Pads.tilt(Vector3.ZERO, 1.0) == 0, "no sensor drives straight")
	pads.use({"steering": "tilt", "sensitivity": 1.0, "autoGas": true})
	main._read_input(main.race.player.car, 0.016)
	_check(main.race.player.car.throttle == 1.0, "automatic gas")

	# The showroom opens, turns and shows the inside.
	main.queue_free()
	var room: Node3D = load("res://showroom.tscn").instantiate()
	root.add_child(room)
	await process_frame
	var before: float = room.angle
	room.turn(Vector2(100, 0))
	_check(room.angle > before, "dragging turns the car")
	room.zoom(0.1)
	_check(room.distance == room.NEAREST, "zoom has a limit")
	room._change_seat()
	await process_frame
	_check(room.inside and room.car._cockpit.visible, "sitting inside")
	print("TOUCH TEST PASSED" if _failed == 0 else "TOUCH TEST FAILED")
	quit(1 if _failed else 0)
