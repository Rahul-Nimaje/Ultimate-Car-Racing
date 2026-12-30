extends SceneTree
## Saves close pictures of the car, cockpit, homes and park: godot --script res://tests/closeups.gd -- <folder>

const VIEWS := {
	"front": [Vector3(5.0, 0.95, 1.7), Vector3(1.6, 0.45, 0)], "nose": [Vector3(4.2, 0.6, 0.0), Vector3(1.6, 0.45, 0)],
	"rear": [Vector3(-5.0, 1.05, 1.8), Vector3(-1.6, 0.5, 0)], "tail": [Vector3(-4.6, 0.75, 0.0), Vector3(-1.6, 0.5, 0)],
}


func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var main: Node3D = load("res://main.tscn").instantiate()
	main.bridge.controls.ceremony = "never"
	root.add_child(main)
	await create_timer(1.0).timeout
	main._toggle_camera()
	await create_timer(1.0).timeout
	if paused:  # the window lost focus
		main._resume()
		await create_timer(0.5, true).timeout
	root.get_texture().get_image().save_png("%s/c_cockpit.png" % folder)
	main._toggle_camera()
	main.hud.visible = false
	paused = true
	for i in main.views.size() - 1:
		main.views[i].visible = false
	var car: Node3D = main.views[-1]
	for label: String in VIEWS:
		main.camera.fov = 40
		main.camera.position = car.transform * VIEWS[label][0]
		main.camera.look_at(car.transform * VIEWS[label][1])
		for n in 3:
			await process_frame
		root.get_texture().get_image().save_png("%s/c_%s.png" % [folder, label])
	for spot: Array in [["park", 1330.0, 3.0, 28.0], ["homes", 1290.0, -1.0, -30.0], ["street", 690.0, 0.0, 6.0], ["pond", 1345.0, 24.0, 14.0], ["crowd", 24.0, 6.0, 26.0], ["balcony", 1240.0, -8.0, -20.0], ["rail", 1318.0, 8.0, 20.0]]:
		var at: Vector2 = main.race.track.point(spot[1], spot[2])
		var to: Vector2 = main.race.track.point(spot[1] + 22, spot[3])
		main.camera.fov = 60
		main.camera.position = Vector3(at.x, 2.0, at.y)
		main.camera.look_at(Vector3(to.x, 2.6, to.y))
		for n in 3:
			await process_frame
		root.get_texture().get_image().save_png("%s/c_%s.png" % [folder, spot[0]])
	print("spectators: ", main.city.crowd.size())
	quit()
