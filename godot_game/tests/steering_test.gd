extends SceneTree
## Every way to steer in every situation. One way per run, so they can run side by side:
## godot --headless --fixed-fps 60 --script res://tests/steering_test.gd -- wheel

const SCREENS := [Vector2(1600, 720), Vector2(1280, 720), Vector2(1280, 960)]  ## Long phone, old phone, tablet.

var failed := 0
var main: Node3D
var me: Racer
var pads: Pads
var track: Track
var mode := "wheel"


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		printerr("FAILED: %s: %s" % [mode, what])


func touch(finger: int, at := Vector2.ZERO, down := true) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = at
	e.pressed = down
	pads._input(e)


func drag(finger: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = finger
	e.position = at
	pads._input(e)


## Steers as a person would: -1 is all the way left, 1 all the way right, 0 lets go.
func steer(amount: float) -> void:
	var h := pads.size.y
	if mode == "tilt":
		Input.set_accelerometer(Vector3(sin(amount * 0.8), -cos(amount * 0.8) * 0.7, -cos(amount * 0.8) * 0.7) * 9.8)
		return
	touch(0, Vector2.ZERO, false)
	if amount == 0:
		return
	var from := Vector2(h * 0.35, h * 0.8)
	if mode == "buttons":
		touch(0, Vector2(h * (0.2 if amount < 0 else 0.55), h * 0.85))
	else:
		touch(0, from)
		drag(0, from + Vector2(h * 0.45 * amount, 0))


func setup(s: float, side: float, speed: float, turned := 0.0) -> void:
	steer(0)
	pads.release()
	me.place(track, s, side)
	me.car.yaw += turned
	me.car.forward = speed
	me.car.lateral = 0
	me._leaning = 0
	me.splits_ms.clear()
	main._wheel = 0
	for i in 3:
		main.race.racers[i].driver = null
		main.race.racers[i].place(track, s + 600 + i * 20, 0)


func frames(seconds: float) -> void:
	var until: float = main.race.time + seconds
	while main.race.time < until:
		await process_frame


func off_road() -> float:
	return angle_difference(track.at(me.distance).z, me.car.yaw)


func use(sensitivity := 1.0, auto := true) -> void:
	pads.use({"steering": mode, "sensitivity": sensitivity, "autoGas": auto})


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args:
		mode = args[0]
	main = load("res://main.tscn").instantiate()
	main.bridge.controls.ceremony = "never"
	root.add_child(main)
	for i in 4:  # until the race is on screen
		await process_frame
	me = main.race.player
	track = main.race.track
	main.race.countdown = 0
	main.race.clear_traffic()  # only the steering counts here
	main.traffic.queue_free()
	main.traffic = null
	pads = main.hud.pads
	pads.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pads.shown = true
	pads.size = SCREENS[0]

	for assist: bool in [true, false]:
		main.bridge.controls.assist = assist
		var helped := "with help" if assist else "without help"
		for sensitivity: float in [0.6, 1.0, 1.6]:
			use(sensitivity)
			for side: float in [-1, 1]:
				for speed: float in [6, 25, 55]:
					setup(30, 0, speed)
					steer(side)
					await frames(1)
					check(me.offset * side > 2.5, "%s, sensitivity %.1f, %d m/s: steering %d moved %.1f m" % [helped, sensitivity, speed, side, me.offset])
		use()
		# In the middle of every bend, both ways, at the speed the bend is taken at.
		for bend in track.segments:
			if bend.curvature == 0:
				continue
			var inside := signf(bend.curvature)
			for way: float in [1, -1]:
				setup(bend.start + 5, 0, Driver.safe_speed(me.car, track, bend.start + 5, 0, 0.9))
				steer(way * inside)
				await frames(1)
				check(me.offset * inside * way > 1.5, "%s, bend of %d m, steering %s: %.1f m" % [helped, 1 / absf(bend.curvature), "in" if way > 0 else "out", me.offset * inside * way])
		# Facing back down the road, from anywhere on it, in a straight and in a bend.
		for s: float in [150, 370]:
			for side: float in [-6, 0, 6]:
				for way: float in [-1, 1]:
					for speed: float in [0, 8, 30]:
						setup(s, side, speed, PI)
						steer(way)
						var waited := 0.0
						while absf(off_road()) > 0.8 and waited < 8:
							await frames(0.1)
							waited += 0.1
						check(waited < 6, "%s: turns round at %d, offset %d, steering %d, %d m/s" % [helped, s, side, way, speed])
		# From the barrier, nose in it at any angle, both ways.
		for side: float in [-1, 1]:
			for angle: float in [0.3, 0.8, 1.5]:
				setup(100, 6.5 * side, 12, angle * side)
				await frames(0.4)
				steer(-side)
				var waited := 0.0
				while waited < 4 and not (me.offset * side < 4 and me.car.forward > 3):
					await frames(0.1)
					waited += 0.1
				check(waited < 2.5, "%s: leaves the barrier it hit at %.1f (after %.1f s at %.1f, %.1f m/s)" % [helped, angle, waited, me.offset * side, me.car.forward])
		# From a standstill, and in a drift.
		for side: float in [-1, 1]:
			setup(60, 0, 0)
			steer(side)
			await frames(2.2)
			check(me.offset * side > 1.5, "%s: pulls away steering %d: %.1f m" % [helped, side, me.offset])
			setup(60, 0, 25)
			steer(side)
			touch(5, pads._pad("drift").get_center())
			await frames(0.8)
			check(off_road() * side > 0.35, "%s: drifts %d: %.2f" % [helped, side, off_road()])
			touch(5, Vector2.ZERO, false)
			steer(0)
			await frames(2.5)
			check(me.car.forward > 3, "%s: drives on after a drift" % helped)
		# Straight after steering one way, the other way works.
		setup(30, 0, 25)
		steer(1)
		await frames(0.5)
		steer(-1)
		await frames(1.4)
		check(me.offset < 1.5 and off_road() < 0, "%s: from right to left at once: %.1f m" % [helped, me.offset])
	main.bridge.controls.assist = true

	# Reversing: the nose goes the other way, as in a real car.
	use(1.0, false)
	setup(100, 0, 0)
	steer(1)
	touch(5, pads._pad("brake").get_center())
	await frames(2)
	check(me.car.forward < -2 and off_road() < -0.2, "steers in reverse: %.1f m/s, %.2f" % [me.car.forward, off_road()])
	touch(5, Vector2.ZERO, false)
	# Without automatic gas, and with a thumb on the gas that wanders off its button.
	setup(60, 0, 15)
	touch(5, pads._pad("gas").get_center())
	drag(5, Vector2(pads.size.x * 0.8, pads.size.y * 0.25))
	await frames(0.1)
	check(me.car.throttle > 0, "the gas stays on when the thumb wanders")
	drag(5, Vector2(pads.size.x * 0.98, pads.size.y * 0.98))
	steer(1)
	await frames(1)
	check(me.offset > 2.5, "steers with the gas held")
	touch(5, Vector2.ZERO, false)

	# After a pause.
	setup(60, 0, 20)
	steer(1)
	main._pause()
	main._resume()
	steer(-1)
	await frames(1)
	check(me.offset < -2.5, "steers after a pause: %.1f m" % me.offset)
	steer(0)

	if mode != "tilt":
		await _thumbs()
	else:
		# A phone without the sensor gets the wheel.
		Input.set_accelerometer(Vector3.ZERO)
		check(pads.way() == "wheel", "no sensor gives the wheel")
		touch(0, pads._wheel_middle())
		drag(0, pads._wheel_middle() + Vector2(pads.size.y * 0.3, 0))
		check(pads.steer() > 0.9, "the wheel steers when there is no sensor")
		touch(0, Vector2.ZERO, false)
	await _lap()
	print("%s: %s" % [mode, "ALL STEERING TESTS PASSED" if failed == 0 else "%d STEERING TESTS FAILED" % failed])
	quit(1 if failed else 0)


## Awkward thumbs, on every shape of screen.
func _thumbs() -> void:
	for screen: Vector2 in SCREENS:
		pads.size = screen
		use()
		var h := screen.y
		var w := screen.x
		var right := Vector2(h * 0.55, h * 0.85)
		var left := Vector2(h * 0.15, h * 0.85)
		var press := func(finger: int, way: float) -> void:
			touch(finger, right if way > 0 else left)
			if mode != "buttons":
				drag(finger, (right if way > 0 else left) + Vector2(way * h * 0.3, 0))
		press.call(0, 1)
		check(pads.steer() > 0.9, "full right on %s: %.2f" % [screen, pads.steer()])
		# It slides far out of its place and still steers.
		drag(0, Vector2(w * 0.58, h * 0.85))
		drag(0, Vector2(w * 0.58, h * 0.1))
		check(pads.steer() > 0.5, "a thumb that slid away keeps steering on %s: %.2f" % [screen, pads.steer()])
		touch(0, Vector2.ZERO, false)
		# The phone never said that the first thumb was lifted.
		press.call(0, 1)
		press.call(3, -1)
		if mode == "wheel":
			drag(3, left - Vector2(h * 0.6, 0))  # it takes the wheel as it stands, turned right
		check(pads.steer() < -0.5, "a new thumb steers when an old one is stuck on %s: %.2f" % [screen, pads.steer()])
		touch(3, Vector2.ZERO, false)
		pads.release()
		# A second thumb takes over from the first.
		press.call(0, 1)
		touch(1, left)
		touch(0, Vector2.ZERO, false)
		if mode != "buttons":
			drag(1, left - Vector2(h * 0.6, 0))
		check(pads.steer() < -0.5, "the thumb that is left takes over on %s: %.2f" % [screen, pads.steer()])
		touch(1, Vector2.ZERO, false)
		pads.release()
		# Both hands at once, the pedal first.
		touch(1, pads._pad("brake").get_center())
		press.call(0, -1)
		check(pads.steer() < -0.9 and pads.held.has("brake"), "steers while braking on %s" % screen)
		touch(1, Vector2.ZERO, false)
		check(pads.steer() < -0.9, "letting go of a pedal does not touch the steering")
		touch(0, Vector2.ZERO, false)
		pads.release()
		if mode == "wheel":
			_round_the_wheel(h)
	pads.size = SCREENS[0]


## The wheel turned like a real one, from every place on the rim, and slid sideways.
func _round_the_wheel(h: float) -> void:
	var middle := pads._wheel_middle()
	for way: float in [-1, 1]:
		# From the top or the side the thumb goes on round, past the bottom.
		for start: float in [-PI / 2, -PI / 2 - 0.6 * way, 0.0 if way > 0 else PI]:
			pads.release()
			var at := func(a: float) -> Vector2: return middle + Vector2.from_angle(a) * h * 0.22
			touch(0, at.call(start))
			var least := 1.0
			for i in range(1, 41):
				drag(0, at.call(start + way * i * 0.08))
				if i > 20:
					least = minf(least, pads.steer() * way)
			check(least > 0.8, "going round %d from %.1f holds the turn: %.2f" % [way, start, least])
			# And back again.
			for i in range(40, 0, -1):
				drag(0, at.call(start + way * i * 0.08))
			check(pads.steer() * way < 0.3, "going back round %d from %.1f undoes it: %.2f" % [way, start, pads.steer() * way])
			touch(0, Vector2.ZERO, false)
		# Sideways, in small steps, at every height, there and back.
		for y: float in [-0.25, -0.1, 0.0, 0.1, 0.25]:
			pads.release()
			var from := middle + Vector2(-0.14 * way, y) * h
			touch(0, from)
			for i in range(1, 31):
				drag(0, from + Vector2(way * i * 0.01 * h, 0))
			check(pads.steer() * way > 0.8, "sliding %d at height %.2f steers: %.2f" % [way, y, pads.steer() * way])
			for i in range(30, -31, -1):
				drag(0, from + Vector2(way * i * 0.01 * h, 0))
			check(pads.steer() * way < -0.5, "sliding back past the middle at height %.2f steers the other way: %.2f" % [y, pads.steer() * way])
			touch(0, Vector2.ZERO, false)
	pads.release()


## Someone who keeps the gas on and only steers one way or the other in the bends.
func _lap() -> void:
	use()
	setup(20, 0, 0)
	var holding := 0.0
	var gone := 0.0
	var was := me.distance
	var began: float = main.race.time
	var scraped := 0.0
	while gone < track.length and main.race.time < began + 120:
		var bend := signf(track.curvature(me.distance + 5))
		if bend != holding:
			holding = bend
			steer(bend)
		var before: float = main.race.time
		await process_frame
		for i in 3:
			main.race.racers[i].place(track, me.distance + 600 + i * 20, 0)
		gone += wrapf(me.distance - was, -100, 100)
		was = me.distance
		if absf(me.offset) > 7.7:
			scraped += main.race.time - before
	print("%s: a beginner's lap takes %.1f s, %.1f s at the barrier" % [mode, main.race.time - began, scraped])
	check(gone >= track.length and main.race.time - began < 90 and scraped < 1, "a beginner gets round")
	steer(0)
