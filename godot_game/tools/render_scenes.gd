extends SceneTree
## Renders the app's background pictures from the game world:
## godot --script res://tools/render_scenes.gd -- <folder> <day|night>
## Then convert them to webp in flutter_app/assets/scenes.

## Name: distance along the track, offset and height of the camera; the same for its target; lens; show the player's car.
const SCENES := {
	"start": [Vector3(27.2, 3.6, 0.95), Vector3(20.0, -2.2, 0.9), 38.0, true],
	"street": [Vector3(60, 0.6, 1.5), Vector3(100, 0.4, 4.0), 46.0, false],
	"mall": [Vector3(100, 6.0, 1.5), Vector3(150, -11, 5.0), 50.0, false],
	"city": [Vector3(1510, 10, 40), Vector3(1380, 0, 14), 46.0, false],
	"homes": [Vector3(1236, -7.2, 1.7), Vector3(1262, -16, 2.6), 48.0, false],
	"finish": [Vector3(-24, 0, 1.6), Vector3(10, 0, 4.4), 46.0, false],
}


func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var main: Node3D = load("res://main.tscn").instantiate()
	main.bridge.controls.scene = OS.get_cmdline_user_args()[1]
	root.add_child(main)
	await create_timer(1.5).timeout
	paused = false
	main.set_process(false)
	main.hud.visible = false
	main.start_line.last_lap(false)
	var canvas := SubViewport.new()
	canvas.size = Vector2i(2340, 1080)
	canvas.msaa_3d = Viewport.MSAA_4X
	canvas.world_3d = main.get_world_3d()
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(canvas)
	var camera := Camera3D.new()
	camera.far = 2200
	canvas.add_child(camera)
	var track: Track = main.race.track
	for label: String in SCENES:
		var scene: Array = SCENES[label]
		var at := track.point(scene[0].x, scene[0].y)
		var to := track.point(scene[1].x, scene[1].y)
		camera.fov = scene[2]
		camera.position = Vector3(at.x, scene[0].z, at.y)
		camera.look_at(Vector3(to.x, scene[1].z, to.y))
		for view: CarView in main.views:
			view.visible = false
		if scene[3]:
			var pose := track.at(20)
			main.views[-1].visible = true
			main.views[-1].transform = Transform3D(Basis(Vector3.UP, -pose.z), Vector3(pose.x, 0, pose.y))
		main.city.light_around(Vector3(to.x, 0, to.y), main._coats)
		await create_timer(0.6).timeout
		canvas.get_texture().get_image().save_png("%s/%s.png" % [folder, label])
	quit()
