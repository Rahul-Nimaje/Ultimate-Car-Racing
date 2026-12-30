extends SceneTree
## Plays a race with the AI at the wheel and saves pictures: godot --script res://tests/shots.gd -- <folder>

const AT := [1.0, 4.5, 9.0, 16.0, 22.0, 40.0]


func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var main: Node3D = load("res://main.tscn").instantiate()
	main.bridge.controls.ceremony = "never"
	root.add_child(main)
	await process_frame
	main.race.player.driver = Driver.new(0.95)
	main.hud.pads.shown = true
	var clock := 0.0
	var frames := 0
	var started := 0
	for i in AT.size():
		if i == 4:
			main._toggle_camera()
		if i == 5:
			main._toggle_camera()
		while clock < AT[i]:
			if paused:  # the window lost focus
				main._resume()
			var t := Time.get_ticks_usec()
			await process_frame
			clock += minf((Time.get_ticks_usec() - t) / 1e6, 0.1)
			frames += 1
			if started == 0 and clock > 3:
				started = Time.get_ticks_msec()
				frames = 0
		root.get_texture().get_image().save_png("%s/%d.png" % [folder, i])
		print("%.0f s: crowd %.1f dB, density %.2f, engine %.1f dB, output peak %.1f dB" % [clock, main.audio._crowd.volume_db,
				main.city.crowd.density(main.race.player.distance), main.audio._engine.volume_db, AudioServer.get_bus_peak_volume_left_db(0, 0)])
	var fps := frames * 1000.0 / (Time.get_ticks_msec() - started)
	var shown: Node3D = main.views[-1]
	main.hud.visible = false
	paused = true
	for i in 2:
		main.camera.fov = 42
		main.camera.position = shown.transform * [Vector3(4.6, 1.1, 3.6), Vector3(-5.2, 1.5, -3.2)][i]
		main.camera.look_at(shown.position + Vector3(0, 0.5, 0))
		await process_frame
		await process_frame
		root.get_texture().get_image().save_png("%s/%d.png" % [folder, 6 + i])
	main.camera.fov = 58
	for spot: float in [30.0, 700.0, 1320.0]:
		var a: Vector2 = main.race.track.point(spot)
		var b: Vector2 = main.race.track.point(spot + 20)
		main.camera.position = Vector3(a.x, 2, a.y)
		main.camera.look_at(Vector3(b.x, 2, b.y))
		await process_frame
		var from := Time.get_ticks_usec()
		for n in 120:
			await process_frame
		print("at %d m: %.0f fps" % [spot, 120e6 / (Time.get_ticks_usec() - from)])
	print("average fps %.0f, render scale %.2f" % [fps, root.scaling_3d_scale])
	quit()
