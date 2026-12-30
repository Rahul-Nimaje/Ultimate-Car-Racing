extends SceneTree
## Plays a whole race through the touch pads (all-or-nothing input, human-like reaction time),
## then checks the result panel and restart.

func _initialize() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	var race: Race = main.race
	var brain := Driver.new(0.92)
	var ghost := Racer.new()  # the plan is made on a copy, then turned into button presses
	var frame := 0
	while not main.finished and frame < 60 * 260:
		if frame % 9 == 0 and race.player.driver == null:
			var me := race.player
			for field: String in ["position", "yaw", "forward", "lateral", "braking", "grip_g"]:
				ghost.car.set(field, me.car.get(field))
			ghost.distance = me.distance
			ghost.offset = me.offset
			var others: Array[Racer] = race.everyone.filter(func(r: Racer) -> bool: return r != me)
			brain.drive(ghost, others, race.track, 0.15)
			main.hud.pads.held.clear()
			if absf(ghost.car.steer) > 0.06:
				main.hud.pads.held["right" if ghost.car.steer > 0 else "left"] = true
			if ghost.car.throttle > 0:
				main.hud.pads.held["gas"] = true
			if ghost.car.brake > 0.5:
				main.hud.pads.held["brake"] = true
		await process_frame
		frame += 1
	var won: bool = race.is_done(race.player) and race.place_of(race.player) == 1
	while main.finished and not main.hud._panel and frame < 60 * 275:
		await process_frame
		frame += 1
	var lit := main.get_children().any(func(n: Node) -> bool: return n is Fireworks)
	if main.finished and (lit != won or race.player.car.speed() > 15):
		printerr("FAILED: fireworks only for a win, and the car stops")
		main.finished = false
	var ok: bool = main.finished and main.hud._panel != null
	print("pads: finished=%s place=%d time=%s" % [main.finished, race.place_of(race.player),
			Hud.clock(race.player.splits_ms[-1]) if race.player.splits_ms else "-"])
	main.hud.restart_pressed.emit()
	await process_frame
	await process_frame
	ok = ok and current_scene != main and current_scene.race.countdown > 0
	print("PLAY TEST PASSED" if ok else "PLAY TEST FAILED")
	quit(0 if ok else 1)
