class_name Rain
extends MeshInstance3D
## Rain around the camera. It slants with the speed of the camera.

const DROPS := 900

var _mat := ShaderMaterial.new()
var _passed := Vector3.ZERO
var _was := Vector3.INF


func _init() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in DROPS:
		var place := Color(random.randf(), random.randf(), random.randf())
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_color(place)
			st.set_uv(corner)
			st.add_vertex(Vector3((corner.x - 0.5) * 0.018, corner.y - 0.5, 0))
	mesh = st.commit()
	_mat.shader = preload("res://view/rain.gdshader")
	material_override = _mat
	extra_cull_margin = 16000
	custom_aabb = AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))


func follow(eye: Vector3, delta: float) -> void:
	if _was == Vector3.INF or delta <= 0:
		_was = eye
		return
	var moved := (eye - _was) / delta
	_was = eye
	if moved.length() > 120:
		return
	var drift := Vector3(0.8, -12.0, 0.4) - moved
	_passed += drift * delta
	_mat.set_shader_parameter("drift", drift)
	_mat.set_shader_parameter("passed", _passed)
