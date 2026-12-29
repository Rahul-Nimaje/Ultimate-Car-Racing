extends SceneTree
## Photographs the car's own steering wheel from the driver's side, for the touch controls:
## godot --script res://tools/render_wheel.gd -- <file.png>

const SIZE := 1280


func _initialize() -> void:
	var stage := SubViewport.new()
	stage.size = Vector2i(SIZE, SIZE)
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	var look := PanoramaSkyMaterial.new()
	look.panorama = load("res://assets/sky/night_capped.exr")
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.sky = Sky.new()
	env.sky.sky_material = look
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 1.0)
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var holder := WorldEnvironment.new()
	holder.environment = env
	stage.add_child(holder)
	var mesh := ModelKit.mesh("cockpit", "Wheel")
	var wheel := MeshInstance3D.new()
	wheel.mesh = mesh
	stage.add_child(wheel)
	for lamp: Array in [[Vector3(-0.9, PI - 0.5, 0), 3.4, Color(1, 0.95, 0.88)], [Vector3(-0.5, PI + 0.9, 0), 1.3, Color(0.7, 0.82, 1.0)]]:
		var light := DirectionalLight3D.new()
		light.rotation = lamp[0]
		light.light_energy = lamp[1]
		light.light_color = lamp[2]
		stage.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.40  # the rim is 0.38 m wide and turns about the origin
	camera.position = Vector3(0, 0, -1)
	camera.rotation.y = PI
	stage.add_child(camera)
	for i in 5:
		await process_frame
	var picture := stage.get_texture().get_image()
	picture.convert(Image.FORMAT_RGBA8)
	picture.fix_alpha_edges()
	picture.resize(SIZE / 2, SIZE / 2, Image.INTERPOLATE_LANCZOS)
	picture.save_png(OS.get_cmdline_user_args()[0])
	quit()
