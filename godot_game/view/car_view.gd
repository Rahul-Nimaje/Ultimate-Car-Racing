class_name CarView
extends Node3D
## Shows one car: the baked model (see tools/bake_car.gd), suspension, wheels, lights and tyre smoke.

const MODEL := preload("res://assets/car/car.scn")
const PAINT := preload("res://view/car_paint.gdshader")
const WHEEL_RADIUS := 0.384
const HINGE := Vector3(1.0, 0.0, 0.93)  ## Of the left door, in the model's space.

var _car: Node3D = MODEL.instantiate()
var _shell := Node3D.new()  ## Body parts, which lean on the suspension.
var _glass: MeshInstance3D
var _body: MeshInstance3D
var _paint: Color
var _clear: Material
var _outside: Array[Node3D] = []  ## Hidden when looking from the driver's seat.
var _seats: Node3D
var _cockpit: Node3D
var _wheel: Node3D
var hands := 0.0  ## How far the driver turns the steering wheel, -1..1.
var gauges: Gauges
var coats: Array[ShaderMaterial] = []  ## Paint, which mirrors the street lamps.
var _fronts: Array[Node3D] = []
var _spinners: Array[Node3D] = []
var _brakes: StandardMaterial3D
var _smoke: Array[CPUParticles3D] = []
var _exhaust: Array[CPUParticles3D] = []
var show_smoke := true
var _tail_light: Color  ## Ice blue for the player, red while braking.
var _flames: Array[MeshInstance3D] = []
var _sparks: Array[CPUParticles3D] = []
var _flash := 0.0
var _puff := 0.0  ## Extra smoke just after the throttle opens.
var _throttle := 0.0
var _last_forward := 0.0
var _squat := 0.0


## Rivals skip the interior, which nobody sees through their dark glass. `fine` keeps every separate
## part and its surface for the showroom; in a race the joined parts of tools/flatten.gd are drawn.
func _init(paint: Color, detailed: bool, fine := false) -> void:
	add_child(_car)
	var model: Node3D = _car.get_node("Model")
	add_child(_shell)
	var body: MeshInstance3D = model.get_node("Body")
	_glass = model.get_node("Glass")
	var inside: Array[Node3D] = [model.get_node("Interior"), model.get_node("Console"), model.get_node("Steering")]
	for part: Node3D in [body, _glass] + inside:
		part.owner = null
		var place := model.transform * part.transform
		model.remove_child(part)
		if part in inside and (not detailed or not fine and part != inside[0]):
			part.free()
			continue
		_shell.add_child(part)
		part.transform = place
	_outside.append(_glass)
	var clear: Material = _glass.mesh.surface_get_material(0)
	if fine:
		if detailed:
			dress(inside[0])
		_outside.append_array(inside.slice(1))
	else:
		body.mesh = ModelKit.flat("body")
		body.transform = model.transform
		if detailed:
			# Seen through the glass from outside; the finer one is for the driver's seat.
			_seats = inside[0]
			dress(_seats)
			_seats.visible = false
			var simple := MeshKit.add(_shell, ModelKit.flat("inside"), null)
			simple.transform = model.transform
			simple.lod_bias = 0.5
			_outside.append(simple)

	if detailed:
		body.lod_bias = 2.0
	_body = body
	_paint = paint
	_clear = clear
	_coat(body)

	if fine:
		var trim := MeshInstance3D.new()
		trim.mesh = ModelKit.mesh("car_trim", "Trim")
		for i in trim.mesh.get_surface_count():
			if trim.mesh.surface_get_material(i) == ModelKit.material("Brakelight"):
				trim.set_surface_override_material(i, _brakes)
		_shell.add_child(trim)
		trim.transform = body.transform

	for spot: String in ["FrontL", "FrontR", "RearL", "RearR"]:
		var pivot: Node3D = model.get_node(spot)
		_spinners.append(pivot.get_node("Facing/Spin"))
		if not fine:
			(_spinners[-1] as MeshInstance3D).mesh = ModelKit.flat("wheel")
		if spot.begins_with("Front"):
			_fronts.append(pivot)
		else:
			_add_smoke(model.transform * pivot.position * Vector3(1, 0.4, 1))
	for side: float in [-1.0, 1.0]:
		_add_exhaust(Vector3(-2.34, 0.29, side * 0.53), 22 if detailed else 9)
	var kit := MeshKit.add(_shell, BodyKit.mesh(), BodyKit.material())
	kit.visibility_range_end = 90
	_outside.append(kit)
	_tail_light = Color(0.10, 0.85, 1.0) if detailed else Color(1.0, 0.05, 0.02)
	if detailed:
		_add_flames()
	_add_contact_shadow()


## Gives the surfaces of a body part this car's paint and lamps.
func _coat(part: MeshInstance3D) -> void:
	for i in part.mesh.get_surface_count():
		var mat: Material = part.mesh.surface_get_material(i)
		if mat.resource_name == "Paint" or mat.resource_name == "Trim":
			var coat := ShaderMaterial.new()
			coats.append(coat)
			coat.shader = PAINT
			coat.set_shader_parameter("daylight", Mood.now.daylight)
			coat.set_shader_parameter("paint", _paint.darkened(0.15) if mat.resource_name == "Paint" else Color(0.03, 0.03, 0.035))
			coat.set_shader_parameter("bumpers", 1.0 if mat.resource_name == "Paint" else 0.0)
			part.set_surface_override_material(i, coat)
		elif mat.resource_name == "Brakelight" or mat == ModelKit.material("Brakelight"):
			if _brakes == null:
				_brakes = mat.duplicate()
			part.set_surface_override_material(i, _brakes)
		elif mat.resource_name == "Glass":
			part.set_surface_override_material(i, _clear)


## Exchanges the body for one whose left door can open, with the seats behind it. Returns the hinge.
func with_door() -> Node3D:
	var place := _body.transform
	for part in _outside + [_seats, _cockpit]:
		if part:
			part.visible = false
	_body.mesh = ModelKit.flat("open_body")
	for i in _body.mesh.get_surface_count():
		_body.set_surface_override_material(i, null)
	_coat(_body)
	var inside := MeshKit.add(_shell, ModelKit.flat("open_inside"), null)
	inside.transform = place
	var hinge := Node3D.new()
	hinge.position = place * HINGE
	_shell.add_child(hinge)
	var door := MeshInstance3D.new()
	door.mesh = ModelKit.flat("open_door")
	hinge.add_child(door)
	door.transform = Transform3D(place.basis, place.basis * -HINGE)
	_coat(door)
	return hinge


func _add_contact_shadow() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(5.6, 3.2)
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_color = Color(0, 0, 0, 0.85)
	shade.albedo_texture = glow_texture()
	MeshKit.add(self, quad, shade, Vector3(0.1, 0.03, 0))


## White disc fading to transparent.
static func glow_texture() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


## Ragged puff of smoke, white on transparent.
static func puff_texture() -> ImageTexture:
	if _puff_picture:
		return _puff_picture
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.045
	var image := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var out := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var thick := smoothstep(1.0, 0.15, out + noise.get_noise_2d(x, y) * 0.55)
			image.set_pixel(x, y, Color(1, 1, 1, thick * smoothstep(1.0, 0.8, out)))
	image.generate_mipmaps()
	_puff_picture = ImageTexture.create_from_image(image)
	return _puff_picture


static var _puff_picture: ImageTexture


## Short blue flames for gear changes, with a few sparks.
func _add_flames() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = glow_texture()
	mat.albedo_color = Color(0.10, 0.30, 1.0) * 1.7
	for side: float in [-1.0, 1.0]:
		for turn: float in [0.0, PI / 2]:
			var quad := QuadMesh.new()
			quad.size = Vector2(0.46, 0.13)
			quad.center_offset = Vector3(-0.17, 0, 0)
			var part := MeshKit.add(self, quad, mat, Vector3(-2.38, 0.29, side * 0.53), Vector3(turn, 0, 0))
			part.visible = false
			_flames.append(part)
		var p := CPUParticles3D.new()
		var spark := QuadMesh.new()
		spark.size = Vector2(0.035, 0.035)
		var hot := StandardMaterial3D.new()
		hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hot.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		hot.vertex_color_use_as_albedo = true
		spark.material = hot
		p.mesh = spark
		p.amount = 10
		p.lifetime = 0.45
		p.one_shot = true
		p.explosiveness = 0.9
		p.emitting = false
		p.local_coords = false
		p.direction = Vector3(-1, 0.25, 0)
		p.spread = 22
		p.gravity = Vector3(0, -7, 0)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.6, 0.8, 1.0) * 3.0)
		ramp.set_color(1, Color(1.0, 0.35, 0.08) * 2.0)
		p.color_ramp = ramp
		p.position = Vector3(-2.4, 0.29, side * 0.53)
		add_child(p)
		_sparks.append(p)


## A burst from the tail pipes.
func pop() -> void:
	_flash = 1.0
	for p in _sparks:
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 5.0
		p.restart()


## Smoke from a pair of tail pipes.
func _add_exhaust(at: Vector3, amount: int) -> void:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.42, 0.42)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = puff_texture()
	quad.material = mat
	p.mesh = quad
	p.amount = amount
	p.lifetime = 0.8
	p.local_coords = false
	p.direction = Vector3.LEFT
	p.gravity = Vector3(0, 0.9, 0)
	p.angle_min = -180
	p.angle_max = 180
	p.angular_velocity_min = -50
	p.angular_velocity_max = 50
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 2.6))
	p.scale_amount_curve = grow
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.add_point(0.3, Color(1, 1, 1, 0.55))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	p.color = Color(0.62, 0.63, 0.70, 0.13)
	# The first round of puffs would come out black, so it is over before anyone sees it.
	p.preprocess = 1.0
	p.emitting = false
	p.position = at
	add_child(p)
	_exhaust.append(p)


## The smoke leaves with most of the car's speed, so it hangs behind the car and never reaches the camera.
func _breathe(car: Vehicle, delta: float) -> void:
	if car.throttle > 0.5 and _throttle <= 0.5:
		_puff = 1.0
	_throttle = car.throttle
	_puff = move_toward(_puff, 0, delta * 1.1)
	var speed := car.speed()
	var pace := car.forward - (1.3 + speed * 0.07)
	var thick := (0.13 + 0.12 * car.throttle + 0.30 * _puff) * lerpf(1.0, 0.6, clampf(speed / 50, 0, 1))
	for p in _exhaust:
		p.emitting = true
		p.direction = Vector3.RIGHT if pace > 0 else Vector3.LEFT
		p.initial_velocity_min = absf(pace) * 0.985
		p.initial_velocity_max = absf(pace) * 1.015 + 0.1
		p.spread = rad_to_deg(atan2(0.3, maxf(absf(pace), 1.0)))
		p.color = Color(0.62, 0.63, 0.70, thick)


func _add_smoke(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = glow_texture()
	quad.material = mat
	p.mesh = quad
	p.amount = 24
	p.lifetime = 0.9
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3.UP
	p.spread = 40
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.8
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.75, 0.75, 0.8, 0.30))
	ramp.set_color(1, Color(0.7, 0.7, 0.75, 0.0))
	p.color_ramp = ramp
	p.position = at
	add_child(p)
	_smoke.append(p)


## Where the driver's eyes are, in the car's own space.
const EYES := Vector3(0.03, 0.995, -0.36)


func add_cockpit(race: Race, font: Font) -> void:
	gauges = Gauges.new(race, font)
	add_child(gauges)
	_cockpit = Node3D.new()
	_cockpit.transform = _glass.transform
	_cockpit.visible = false
	_shell.add_child(_cockpit)
	var dash := MeshInstance3D.new()
	dash.mesh = ModelKit.mesh("cockpit", "Dash", {"Cluster": "Black", "Screen": "Satin", "Accent": "Walnut"})
	_cockpit.add_child(dash)
	# The two screens are the surfaces that were given the live pictures' names in the model.
	var source: Node = preload("res://assets/models/cockpit.glb").instantiate()
	var named: Mesh = (source.find_child("Dash", true, false) as MeshInstance3D).mesh
	for i in named.get_surface_count():
		match named.surface_get_material(i).resource_name:
			"Cluster": dash.set_surface_override_material(i, gauges.material(Gauges.CLUSTER))
			"Screen": dash.set_surface_override_material(i, gauges.material(Gauges.SCREEN))
	source.free()
	_wheel = MeshInstance3D.new()
	(_wheel as MeshInstance3D).mesh = ModelKit.mesh("cockpit", "Wheel")
	_wheel.position = Vector3(0.36, 0.622, 0.545)
	_cockpit.add_child(_wheel)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.1, 1.06, 0.15)
	lamp.omni_range = 1.7
	# By day the light that falls in through the glass.
	var day: bool = Mood.label == "day"
	lamp.light_energy = 1.5 if day else 0.55
	lamp.light_color = Color(0.96, 0.98, 1.0) if day else Color(1.0, 0.86, 0.72)
	if day:
		lamp.position.y = 0.96
		lamp.omni_range = 2.4
		lamp.omni_attenuation = 0.6
	_cockpit.add_child(lamp)


func set_cockpit(on: bool) -> void:
	for part in _outside:
		part.visible = not on
	_cockpit.visible = on
	if _seats:
		_seats.visible = on


## Tan leather on the seats and doors of the model.
static func dress(seats: MeshInstance3D) -> void:
	for i in seats.mesh.get_surface_count():
		if seats.mesh.surface_get_material(i).resource_name in ["Interior 3 Carmine", "Interior 1"]:
			seats.set_surface_override_material(i, ModelKit.material("Tan"))


## Real headlights are costly on phones, so only the player's car gets them.
func add_headlights() -> void:
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(2.3, 0.7, 0)
	lamp.rotation = Vector3(-0.06, -PI / 2, 0)
	lamp.spot_range = 60
	lamp.spot_angle = 34
	lamp.light_energy = 10
	lamp.light_color = Color(0.9, 0.95, 1.0)
	add_child(lamp)


## The driver's name over the car, for races against other people.
func add_name(driver: String, font: Font) -> void:
	var label := Label3D.new()
	label.text = driver
	label.font = font
	label.font_size = 64
	label.outline_size = 14
	label.modulate = Color("ffb020")
	label.outline_modulate = Color(0.02, 0.02, 0.06, 0.8)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# The same size near and far, like the other writing on the screen.
	label.fixed_size = true
	label.pixel_size = 0.00055
	label.position = Vector3(0, 1.8, 0)
	label.visibility_range_end = 160
	add_child(label)


func show_state(car: Vehicle, ahead: float, delta: float) -> void:
	var at := car.position + car.velocity() * ahead
	position = Vector3(at.x, 0, at.y)
	rotation.y = -car.yaw

	var push := (car.forward - _last_forward) / maxf(delta, 0.001)
	_last_forward = car.forward
	_squat = lerpf(_squat, clampf(push * 0.002, -0.022, 0.016), minf(1, delta * 7))
	_shell.rotation.z = _squat
	var roll := clampf(car.steer * car.forward * 0.0008, -0.03, 0.03)
	_shell.rotation.x = lerpf(_shell.rotation.x, -roll, minf(1, delta * 6))

	for i in _spinners.size():
		# Right wheels are mounted turned round, so they spin the other way.
		var way := 1.0 if i % 2 == 0 else -1.0
		_spinners[i].rotation.x = wrapf(_spinners[i].rotation.x + way * car.forward / WHEEL_RADIUS * delta, -PI, PI)
	for pivot in _fronts:
		pivot.rotation.y = lerpf(pivot.rotation.y, -car.steer * 0.45, minf(1, delta * 12))
	if _cockpit and _cockpit.visible:
		_wheel.basis = Basis(Vector3.RIGHT, 0.38) * Basis(Vector3.BACK, hands * Pads.FULL_TURN)
		gauges.speed = car.speed() * 3.6
		gauges.braking = car.brake > 0 or car.handbrake
		gauges.refresh()
	var braking := car.brake > 0 or car.handbrake
	_brakes.emission = Color(1.0, 0.05, 0.02) if braking else _tail_light
	_brakes.emission_energy_multiplier = 7.0 if braking else 2.6
	if _flames:
		_flash = move_toward(_flash, 0, delta * 7)
		for flame in _flames:
			flame.visible = _flash > 0
			flame.scale = Vector3(0.5 + 0.9 * _flash * randf_range(0.7, 1.2), 0.6 + 0.6 * _flash, 1)
	if show_smoke:
		_breathe(car, delta)
	var sliding := absf(car.slip_angle()) > 0.12 and car.speed() > 6
	for p in _smoke:
		p.emitting = sliding
