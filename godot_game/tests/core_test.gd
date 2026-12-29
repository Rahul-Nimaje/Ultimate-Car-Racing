extends SceneTree
## Run: godot_game/tests/run.sh

var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAILED: ", what)


func drive(car: Vehicle, seconds: float, throttle := 0.0, brake := 0.0, steer := 0.0, handbrake := false) -> void:
	car.throttle = throttle
	car.brake = brake
	car.steer = steer
	car.handbrake = handbrake
	for i in roundi(seconds * 120):
		car.step(Race.DT)


func solo_time(tune: Callable, fps: float) -> int:
	var race := Race.new()
	var r := Racer.new()
	tune.call(r.car)
	r.driver = Driver.new(0.98)
	race.add(r)
	race.player = r
	for i in roundi(300 * fps):
		race.advance(1.0 / fps)
		if race.is_done(r):
			break
	check(r.splits_ms.size() == 16, "bot finishes")
	for i in range(1, r.splits_ms.size()):
		check(r.splits_ms[i] > r.splits_ms[i - 1], "splits increase")
	return r.splits_ms[-1] if r.splits_ms else 0


func _initialize() -> void:
	var car := Vehicle.new()
	drive(car, 90, 1)
	check(car.forward > car.top_speed * 0.98 and car.forward <= car.top_speed, "top speed")

	car = Vehicle.new()
	car.forward = 30
	drive(car, 30 / car.braking + 0.2, 0, 1)
	check(absf(car.forward) < 1, "brakes to a stop")
	drive(car, 10, 0, 1)
	check(car.forward < -4 and car.forward > -8.1, "reverses slowly")

	car = Vehicle.new()
	drive(car, 2, 0, 0, 1, true)
	check(car.speed() == 0, "parked car stays")

	var grip := Vehicle.new()
	var slide := Vehicle.new()
	grip.forward = 25
	slide.forward = 25
	drive(grip, 1, 0.5, 0, 0.6)
	drive(slide, 1, 0.5, 0, 0.6, true)
	check(grip.yaw > 0.2 and absf(grip.slip_angle()) < 0.03, "normal cornering grips and goes right")
	check(absf(slide.slip_angle()) > 0.25, "handbrake drifts")
	drive(slide, 1.5, 0.5)
	check(absf(slide.slip_angle()) < 0.03, "drift recovers")

	var track := Track.new()
	var last := track.segments[-1]
	var end := last.pose(last.length)
	check(Vector2(end.x, end.y).length() < 0.01 and absf(end.z - TAU) < 0.001, "track closes: %s" % end)
	var s := 0.0
	while s < track.length:
		for side: float in [-8.0, 0.0, 8.0]:
			var found := track.locate(track.point(s, side), s + 3)
			check(absf(track.gap(s, found.x)) < 0.02 and absf(found.y - side) < 0.02, "locate %.0f %.0f" % [s, side])
		for angle in range(-3, 4):
			var r := Racer.new()
			r.place(track, s, 0)
			r.car.yaw += angle
			r.car.forward = 60
			r.car.throttle = 1
			r.car.steer = 0.1
			for i in 240:
				var fastest := maxf(r.car.speed(), 0) + 0.2
				r.step(track, Race.DT)
				check(absf(r.offset) <= 8.001 and r.car.speed() <= fastest, "barrier holds at %.0f" % s)
		s += 41.0

	var wrong := Race.new()
	var backwards := Racer.new()
	wrong.add(backwards)
	wrong.player = backwards
	backwards.car.yaw += PI
	backwards.driver = null
	for i in 60 * 2:
		wrong.advance(1.0 / 60)
	check(backwards.car.speed() == 0 and wrong.state() == Race.State.COUNTDOWN, "held on the grid")
	backwards.car.throttle = 1
	var turned := false
	for i in 60 * 30:
		var facing := absf(angle_difference(backwards.car.yaw, wrong.track.at(backwards.distance).z))
		turned = turned or facing < 0.5
		check(turned or backwards.splits_ms.is_empty(), "wrong way scores nothing")
		wrong.advance(1.0 / 60)
	check(turned, "the barrier turns a car the right way round")

	var stock := func(_c: Vehicle) -> void: pass
	var best := func(c: Vehicle) -> void:  # Apex V12 with every upgrade
		c.top_speed = 330 * 1.09 / 3.6
		c.acceleration = 10 * 1.29
		c.braking = 12.5 * 1.16
		c.grip_g = 1.32 * 1.10
	var at60: int = solo_time(stock, 60)
	var at24: int = solo_time(stock, 24)
	var fastest: int = solo_time(best, 60)
	print("solo times: starter %d ms (24 fps: %d), best car %d ms" % [at60, at24, fastest])
	check(absi(at60 - at24) < 1500, "frame rate does not matter")
	check(fastest > 90000 * 1.1, "races.min_time_ms leaves margin")

	# However a car hits the barrier, no corner of it goes through.
	var circuit := Track.new()
	var deepest := 0.0
	for angle: float in [-1.4, -0.9, -0.4, 0.4, 0.9, 1.4]:
		for from: float in [60, 330, 700, 1100]:
			var r := Racer.new()
			r.place(circuit, from, 6.0 * signf(angle))
			r.car.yaw += angle
			r.car.forward = 30
			r.car.throttle = 1
			for i in 120:
				r.step(circuit, Race.DT)
				for corner: Vector2 in [Racer.CORNER, Racer.CORNER * Vector2(1, -1), -Racer.CORNER, Racer.CORNER * Vector2(-1, 1)]:
					var spot := circuit.locate(r.car.position + corner.rotated(r.car.yaw), r.distance)
					deepest = maxf(deepest, absf(spot.y) - Track.HALF_WIDTH)
	print("deepest corner in a barrier: %.2f m" % deepest)
	check(deepest < 0.1, "cars stay out of the barriers")

	# Whatever way it hits and is steered, a car with the gas on gets away again.
	for steer: float in [-1, 0, 1]:
		for angle: float in [-2.0, -1.5, -0.8, 0.8, 1.5, 2.0]:
			var r := Racer.new()
			r.place(circuit, 100, 6.0 * signf(angle))
			r.car.yaw += angle
			r.car.forward = 10
			r.car.throttle = 1
			r.car.steer = steer
			var quickest := 0.0
			for i in 360:
				r.step(circuit, Race.DT)
				if i > 60:
					quickest = maxf(quickest, r.car.forward)
			check(quickest > 4, "a car steered %d leaves the barrier it hit at %.1f" % [steer, angle])

	var bridge := Bridge.new()
	bridge.launch = {"racerName": "night_fox"}
	check(bridge.cheered() == "night fox", "the crowd knows the name")
	bridge.controls.cheerName = false
	check(bridge.cheered() == "", "the crowd can be told not to use the name")
	Mood.pick("night")
	check(Mood.label == "night", "night can be chosen")
	Mood.pick("something else")
	check(Mood.label == "day", "day is the usual look")

	# All cars start in one row, clear of each other and of the barriers, and pull away without touching.
	for count: int in [2, 3, 4]:
		var line := Race.new()
		for i in count:
			var r := Racer.new()
			r.driver = Driver.new([0.93, 0.90, 0.88, 0.95][i], [-3.0, 0.0, 3.0, 6.0][i])
			line.add(r)
		line.player = line.racers[-1]
		for i in count:
			var r := line.racers[i]
			check(r.distance == line.racers[0].distance, "%d cars start level" % count)
			check(absf(r.offset) + Racer.HALF_WIDTH < Track.HALF_WIDTH - 1, "%d cars fit on the road" % count)
			check(i == 0 or r.offset - line.racers[i - 1].offset >= 3.5, "%d cars have room between them" % count)
		check(is_zero_approx(line.racers[0].offset + line.racers[-1].offset), "%d cars stand in the middle" % count)
		var touch := 0.0
		for i in 60 * 7:
			line.advance(1.0 / 60)
			for r in line.racers:
				touch = maxf(touch, r.impact)
		check(line.racers.all(func(r: Racer) -> bool: return r.car.forward > 10), "%d cars get away" % count)
		check(touch == 0, "%d cars leave the row without touching: %.2f" % [count, touch])

	# A full grid: everyone finishes, nobody overlaps for long.
	var race := Race.new()
	for i in 4:
		var r := Racer.new()
		r.driver = Driver.new([0.9, 0.93, 0.87, 0.96][i], [-3.0, 3.0, 0.0, 0.0][i])
		race.add(r)
	race.player = race.racers[3]
	var overlaps := 0
	var passes := 0
	var place := race.place_of(race.player)
	for i in 60 * 200:
		race.advance(1.0 / 60)
		for a in 4:
			for b in a:
				if race.racers[a].car.position.distance_to(race.racers[b].car.position) < 1.8:
					overlaps += 1
		if race.place_of(race.player) != place:
			place = race.place_of(race.player)
			passes += 1
	print("grid finish: ", race.racers.map(func(r: Racer) -> int: return r.splits_ms[-1]), " player place ", place, " changes ", passes)
	check(race.racers.all(race.is_done), "whole grid finishes")
	check(overlaps == 0, "cars do not pass through each other")
	check(passes > 0, "overtaking happens")

	if failures == 0:
		print("ALL CORE TESTS PASSED")
	quit(mini(failures, 1))
