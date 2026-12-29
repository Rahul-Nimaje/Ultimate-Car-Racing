extends Node3D
## One car on a dark mirror floor: drag to turn it, pinch to zoom, or sit inside and look around.

const NEAREST := 3.6
const FURTHEST := 8.5
const MIDDLE := Vector3(0, 0.55, 0)

var bridge := Bridge.new()
var car: CarView
var camera := Camera3D.new()
var inside := false
var angle := 0.65  ## Where the camera stands around the car.
var height := 0.20
var distance := 6.2
var _speed := 0.18  ## The car turns by itself until it is touched.
var _touched := false
var _look := Vector2.ZERO
var _still := Vehicle.new()
var _fingers := {}
var _seat: Button
var _frames := 0


func _ready() -> void:
	get_tree().quit_on_go_back = false
	if OS.has_feature("mobile"):
		Engine.max_fps = 60
	var spec: Dictionary = bridge.launch.car
	var paint := Color.html(spec.paintHex)
	_room()
	var race := Race.new(1, 8)
	var racer := Racer.new()
	racer.paint = paint
	race.add(racer)
	race.player = racer
	car = CarView.new(paint, true, true)
	add_child(car)
	var font: Font = Hud.RACING
	car.add_cockpit(race, font)
	# The same car upside down under a see-through floor makes the reflection.
	var mirror := CarView.new(paint, false)
	mirror.scale.y = -1
	add_child(mirror)
	for view: CarView in [car, mirror]:
		view.show_smoke = false
		for i in view.coats.size():
			for k in 3:
				view.coats[i].set_shader_parameter(["lamp_a", "lamp_b", "lamp_c"][k], Vector4([-3.0, 0.0, 3.0][k], 4.0, [1.5, -1.8, 1.5][k], 0.8))
	car.show_state(_still, 0, 0.016)
	mirror.show_state(_still, 0, 0.016)
	mirror.scale.y = -1
	camera.fov = 38
	camera.near = 0.05
	add_child(camera)
	var view := get_viewport()
	view.scaling_3d_scale = clampf(1080.0 / view.get_window().size.y, 0.4, 1.0)
	view.mesh_lod_threshold = 1.0
	_display(str(spec.get("name", "Vento S")), font)


func _room() -> void:
	var look := PanoramaSkyMaterial.new()
	look.panorama = preload("res://assets/sky/night_capped.exr")
	var sky := Sky.new()
	sky.sky_material = look
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0b0d20")
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.85)
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var holder := WorldEnvironment.new()
	holder.environment = env
	add_child(holder)
	for lamp: Array in [[Vector3(-0.9, 0.7, 0), 1.5, Color(1, 0.93, 0.84)], [Vector3(-0.5, -2.2, 0), 0.9, Color(0.62, 0.74, 1.0)]]:
		var light := DirectionalLight3D.new()
		light.rotation = lamp[0]
		light.light_energy = lamp[1]
		light.light_color = lamp[2]
		add_child(light)
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = preload("res://view/floor.gdshader")
	var ground := PlaneMesh.new()
	ground.size = Vector2(60, 60)
	MeshKit.add(self, ground, floor_mat)
	var ring := TorusMesh.new()
	ring.inner_radius = 3.35
	ring.outer_radius = 3.39
	ring.rings = 96
	ring.ring_segments = 6
	MeshKit.add(self, ring, MeshKit.material(Color("ffb020"), 0.5, 0, 0.9), Vector3(0, 0.004, 0))


func _display(title: String, font: Font) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var board := Control.new()
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(board)
	for part: Array in [[title, font, 84, Vector2(36, 18)], ["Drag to turn, pinch to zoom", Hud.PLAIN, 24, Vector2(40, 122)]]:
		var label := Label.new()
		label.text = part[0]
		label.add_theme_font_override("font", part[1])
		label.add_theme_font_size_override("font_size", part[2])
		label.add_theme_color_override("font_color", Hud.LINE)
		label.position = part[3]
		board.add_child(label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	board.add_child(row)
	_seat = Hud.button("Sit inside", _change_seat)
	row.add_child(_seat)
	row.add_child(Hud.button("Close", _leave, true))
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 36)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _change_seat() -> void:
	inside = not inside
	_look = Vector2.ZERO
	car.set_cockpit(inside)
	_seat.text = "Step outside" if inside else "Sit inside"


func _leave() -> void:
	if bridge.in_app():
		bridge.close()
	else:
		get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_leave()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = event.position
		else:
			_fingers.erase(event.index)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		if _fingers.size() == 2:
			var before := _spread()
			_fingers[event.index] = event.position
			zoom(before / maxf(_spread(), 1.0))
		else:
			_fingers[event.index] = event.position
			turn(event.relative)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and _fingers.is_empty():
		turn(event.relative)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom(0.92 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.09)


func _spread() -> float:
	var spots: Array = _fingers.values()
	return (spots[0] as Vector2).distance_to(spots[1])


func turn(by: Vector2) -> void:
	_touched = true
	if inside:
		_look.x = clampf(_look.x - by.x * 0.004, -1.5, 1.5)
		_look.y = clampf(_look.y + by.y * 0.003, -0.7, 0.5)
		return
	angle += by.x * 0.007
	_speed = by.x * 0.007 * 60
	height = clampf(height + by.y * 0.005, 0.03, 1.1)


func zoom(factor: float) -> void:
	_touched = true
	if inside:
		camera.fov = clampf(camera.fov * factor, 35, 75)
	else:
		distance = clampf(distance * factor, NEAREST, FURTHEST)


func _process(delta: float) -> void:
	_frames += 1
	if _frames == 3:
		bridge.shown()
	car.show_state(_still, 0, delta)
	if inside:
		camera.fov = 62.0 if camera.fov < 39 else camera.fov
		camera.position = CarView.EYES
		camera.rotation = Vector3(-0.07 - _look.y, -PI / 2 + _look.x, 0)
		return
	camera.fov = 38
	if _fingers.is_empty():
		angle += _speed * delta
		if _touched:
			_speed *= exp(-delta * 3.5)
	camera.position = MIDDLE + Vector3(cos(angle) * cos(height), sin(height), sin(angle) * cos(height)) * distance
	camera.look_at(MIDDLE)
