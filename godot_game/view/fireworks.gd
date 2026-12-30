class_name Fireworks
extends Node3D
## The winner's celebration: rockets over the road, fountains of sparks along it, and paper confetti.

signal burst(far: float)  ## A rocket went off this many metres from the camera.

const COLORS := [Color(1, 0.25, 0.2), Color(1, 0.75, 0.2), Color(0.35, 0.7, 1), Color(0.45, 1, 0.45), Color(1, 0.4, 0.9), Color(1, 0.95, 0.8)]
const SHELLS := 7
const RISE := 0.75  ## Seconds a rocket climbs.
const GRAND := 9.0  ## Seconds of quick fire; afterwards single rockets go on.

var _random := RandomNumberGenerator.new()
var _track: Track
var _shells: Array[Dictionary] = []
var _next := 0
var _time := 0.0
var _until := 0.0
var _middle := 0.0
var _way := -1.0  ## Rockets rise behind this place, or ahead of it with 1.
var _day: bool = Mood.now.daylight > 0.5


## Starts it around a place on the road, `s` metres along it.
func _init(track: Track, s: float, way := -1.0) -> void:
	_way = way
	_track = track
	_middle = s


func _ready() -> void:
	for i in SHELLS:
		var trail := _sparks(26, 0.45, 0.32)
		trail.one_shot = false
		trail.emitting = false
		trail.spread = 12
		trail.direction = Vector3.DOWN
		trail.initial_velocity_min = 1
		trail.initial_velocity_max = 4
		trail.color = Color(1, 0.8, 0.45)
		var flower := _sparks(170, 1.9, 0.5)
		flower.explosiveness = 0.97
		flower.spread = 180
		flower.initial_velocity_min = 13
		flower.initial_velocity_max = 17
		flower.damping_min = 7
		flower.damping_max = 9
		flower.gravity = Vector3(0, -4, 0)
		_shells.append({"trail": trail, "flower": flower, "left": -1.0, "from": Vector3.ZERO, "to": Vector3.ZERO})
	for along: float in [-16.0, -5.0, 6.0]:
		for side: float in [-1.0, 1.0]:
			var fountain := _sparks(150, 0.95, 0.11)
			fountain.one_shot = false
			fountain.spread = 13
			fountain.direction = Vector3.UP
			fountain.initial_velocity_min = 7
			fountain.initial_velocity_max = 10.5
			fountain.gravity = Vector3(0, -9, 0)
			fountain.color = Color(1, 0.78, 0.36)
			fountain.position = _over(_middle + along, side * (Track.HALF_WIDTH - 0.7), 0.1)
			fountain.emitting = true
			fountain.set_meta("fountain", true)
	_confetti()


func _over(s: float, offset: float, y: float) -> Vector3:
	var p := _track.point(s, offset)
	return Vector3(p.x, y, p.y)


## Glowing dots that fade; not started yet.
func _sparks(amount: int, seconds: float, size: float) -> CPUParticles3D:
	var dots := CPUParticles3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Added light would vanish against a bright sky.
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if _day else BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.5, 1.5, 1.5) if _day else Color(2.6, 2.6, 2.6)
	mat.albedo_texture = CarView.glow_texture()
	mat.disable_fog = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size * (1.5 if _day else 1.0)
	quad.material = mat
	dots.mesh = quad
	dots.amount = amount
	dots.lifetime = seconds
	dots.one_shot = true
	dots.emitting = false
	dots.local_coords = false
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.add_point(0.6, Color(1, 1, 1, 0.9))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	dots.color_ramp = fade
	add_child(dots)
	return dots


func _confetti() -> void:
	var paper := _sparks(220, 7.0, 0.14)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE * (0.95 if _day else 0.75)
	var bit := QuadMesh.new()
	bit.size = Vector2(0.15, 0.09)
	bit.material = mat
	paper.mesh = bit
	paper.color_ramp = null
	var paints := Gradient.new()
	paints.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	paints.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	paints.colors = PackedColorArray([StartLine.RED, StartLine.GOLD, StartLine.BLUE, StartLine.CREAM, Color("1f9d55")])
	paper.color_initial_ramp = paints
	paper.one_shot = false
	paper.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	paper.emission_box_extents = Vector3(13, 1, 13)
	paper.position = _over(_middle, 0, 11)
	paper.direction = Vector3.DOWN
	paper.spread = 40
	paper.initial_velocity_min = 0.6
	paper.initial_velocity_max = 1.8
	paper.gravity = Vector3(0.25, -0.25, 0.1)
	paper.angle_max = 360
	paper.angular_velocity_min = -260
	paper.angular_velocity_max = 260
	paper.emitting = true


func _process(delta: float) -> void:
	_time += delta
	_until -= delta
	if _until <= 0:
		_launch()
		if _time < GRAND:
			_until = _random.randf_range(0.18, 0.55)
		else:
			_until = _random.randf_range(1.2, 2.4)
	if _time > GRAND + 4:
		for dots in get_children():
			if dots.has_meta("fountain"):
				dots.emitting = false
	for shell in _shells:
		if shell.left <= 0:
			continue
		shell.left -= delta
		var done: float = 1 - maxf(shell.left, 0) / RISE
		shell.trail.position = shell.from.lerp(shell.to, 1 - pow(1 - done, 2))
		if shell.left <= 0:
			shell.trail.emitting = false
			shell.flower.position = shell.to
			shell.flower.color = COLORS[_random.randi() % COLORS.size()]
			shell.flower.restart()
			var eye := get_viewport().get_camera_3d()
			burst.emit(eye.global_position.distance_to(shell.to) if eye else 60.0)


func _launch() -> void:
	var shell := _shells[_next]
	if shell.left > 0:
		return
	_next = (_next + 1) % SHELLS
	var s := _middle + _way * _random.randf_range(25, 75)
	var side := _random.randf_range(-7, 7)
	shell.from = _over(s, signf(side) * (Track.HALF_WIDTH - 0.5), 1)
	shell.to = _over(s, side, _random.randf_range(19, 38))
	shell.left = RISE
	shell.trail.position = shell.from
	shell.trail.emitting = true
