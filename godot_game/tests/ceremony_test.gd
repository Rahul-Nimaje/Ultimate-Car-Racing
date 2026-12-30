extends SceneTree
## The introduction and the podium, watched to the end or skipped, for every place. One setting per run, so
## that they can run side by side: godot --headless --script res://tests/ceremony_test.gd -- always|skip|never
## Whatever is watched, the result that goes to the app has to be the same.
## With a folder instead, and a display, it saves pictures: -- <folder> [night]

const SPLITS := 16

var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAILED: ", what)


func _open(mode: String, scene := "day") -> Node3D:
	var main: Node3D = load("res://main.tscn").instantiate()
	main.bridge.launch = Bridge.PRACTICE.merged({"racerName": "night_fox", "prize": {"coins": 250, "xp": 60}}, true)
	main.bridge.controls.ceremony = mode
	main.bridge.controls.scene = scene
	main.bridge.controls.cheerName = false
	root.add_child(main)
	return main


## Puts everybody a few metres before the last line, so that the player comes in at this place.
func _near_the_end(main: Node3D, place: int) -> void:
	var race: Race = main.race
	race.countdown = 0
	race.time = 100
	race.clear_traffic()
	var others := race.racers.filter(func(r: Racer) -> bool: return r != race.player)
	others.insert(place - 1, race.player)
	for i in others.size():
		var r: Racer = others[i]
		r.place(race.track, -14.0 - i * 16, -4.5 + i * 3)
		r.car.forward = 25
		r.splits_ms.clear()
		for k in SPLITS - 1:
			r.splits_ms.append(6000 * (k + 1))
	race.player.driver = Driver.new(0.9, race.player.offset)


func _until(done: Callable, seconds: float) -> bool:
	for i in int(seconds * 60):
		if done.call():
			return true
		await process_frame
	return done.call()


func _initialize() -> void:
	var words := OS.get_cmdline_user_args()
	if not words[0] in ["always", "skip", "never"]:
		await _pictures(words[0], "night" if words.size() > 1 else "day")
		quit()
		return
	var mode := words[0]
	for place: int in [1, 2, 3, 4]:
		var what := "%s, place %d" % [mode, place]
		var main := _open(mode)
		for i in 5:
			await process_frame
		var hud: Hud = main.hud
		check((main.intro != null) == (mode != "never"), what + ": introduction shown")
		check(hud._skip.visible == (mode == "skip"), what + ": skip button at the start")
		if mode == "skip":
			check(main.race.countdown == Race.COUNTDOWN, what + ": the race waits for the introduction")
			main._pause()
			check(paused and not hud._skip.visible, what + ": the introduction can be paused")
			main._resume()
			check(hud._skip.visible and not hud.pads.visible, what + ": and goes on")
			hud.skip_pressed.emit()
		elif mode == "always":
			check(await _until(func() -> bool: return main.intro == null, 25), what + ": introduction ends")
		await process_frame
		check(not hud.staged and hud.pads.visible and main.race.countdown > 2.8, what + ": then the countdown")
		check(hud.lights == 1, what + ": first lamp")
		_near_the_end(main, place)
		check(await _until(func() -> bool: return main.finished, 10), what + ": finishes")
		var splits: PackedInt32Array = main.race.player.splits_ms.duplicate()
		check(splits.size() == SPLITS and main.race.place_of(main.race.player) == place, what + ": place is %d" % main.race.place_of(main.race.player))
		var expected: bool = mode != "never" and place < 4
		check(await _until(func() -> bool: return main.podium != null or main._shown, 5), what + ": goes on after the finish")
		check((main.podium != null) == expected, what + ": podium only for the best three")
		if expected:
			await process_frame
			check(hud._skip.visible, what + ": skip button on the podium")
			# Left at different moments: at once, on the way to the stage, and in the middle of a medal.
			var leave: float = 200.0 if mode == "always" and place == 1 else [0.0, 14.0, 31.0][place - 1]
			await _until(func() -> bool: return main._shown or main.podium._time > leave, 200)
			if leave < 200:
				check(not main._shown, what + ": still going on at %d s" % leave)
				hud.skip_pressed.emit()
				hud.skip_pressed.emit()  # twice does no harm
			else:
				check(main.podium.over, what + ": podium ends")
			check(main._shown, what + ": the results come at once")
			if leave > 0:
				check(main.podium.order == main.race.standings(), what + ": the podium agrees with the standings")
				check(main.podium.order.find(main.race.player) == place - 1, what + ": player on the right step")
		check(hud.has_panel(), what + ": results")
		check(main.race.player.splits_ms == splits and main.race.place_of(main.race.player) == place, what + ": the result is untouched")
		print("%s: %d ms" % [what, splits[-1]])
		main.queue_free()
		await process_frame
	print("%s: CEREMONY TEST %s" % [mode, "FAILED" if failures else "PASSED"])
	quit(mini(failures, 1))


func _pictures(folder: String, scene: String) -> void:
	var main := _open("skip", scene)
	var clock := 0.0
	var n := 0
	var wait := func(seconds: float) -> void:
		var until := clock + seconds
		while clock < until:
			if paused:
				main._resume()
			await process_frame
			clock += root.get_process_delta_time()
	for seconds: float in [2.0, 3.6, 2.3, 2.3, 3.0, 2.6, 2.2, 1.2, 2.3, 4.0]:
		await wait.call(seconds)
		root.get_texture().get_image().save_png("%s/%s_%02d.png" % [folder, scene, n])
		n += 1
	_near_the_end(main, 1)
	await _until(func() -> bool: return main.podium != null, 30)
	for seconds: float in [1.5, 2.2, 2.0, 2.0, 3.0, 4.0]:
		await wait.call(seconds)
		root.get_texture().get_image().save_png("%s/%s_%02d.png" % [folder, scene, n])
		n += 1
	await _until(func() -> bool: return main._shown, 30)
	await wait.call(0.5)
	root.get_texture().get_image().save_png("%s/%s_%02d.png" % [folder, scene, n])
