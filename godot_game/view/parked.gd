class_name Parked
extends Node3D
## Ordinary cars left along the shops. Simple shapes, because they are only seen in passing.

const COATS := [Color(0.012, 0.012, 0.014), Color(0.05, 0.052, 0.058), Color(0.42, 0.43, 0.45), Color(0.62, 0.62, 0.60),
	Color(0.03, 0.06, 0.13), Color(0.20, 0.022, 0.022), Color(0.025, 0.06, 0.045), Color(0.13, 0.115, 0.095)]
const GLASS := Color(0.012, 0.014, 0.018, 0)
const BLACK := Color(0.014, 0.014, 0.015, 0)
const RIM := Color(0.32, 0.33, 0.35, 0)

var _st: SurfaceTool


func _init(places: Array[Transform3D]) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 21
	var kinds: Array = [_saloon(), _suv()]
	var lots: Array = [[] as Array[Transform3D], [] as Array[Transform3D]]
	var paints: Array = [PackedColorArray(), PackedColorArray()]
	for place in places:
		var kind := random.randi() % 2
		lots[kind].append(place)
		paints[kind].append(COATS[random.randi() % COATS.size()])
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://view/parked.gdshader")
	Mood.tune(mat)
	for kind in 2:
		MeshKit.spread(self, kinds[kind], mat, lots[kind], paints[kind], 110.0)


## The two shapes, for cars that drive as well.
static func shapes() -> Array[ArrayMesh]:
	var maker := Parked.new([])
	var both: Array[ArrayMesh] = [maker._saloon(), maker._suv()]
	maker.free()
	return both


func _look(color: Color, rough := 0.2, glow := 0.0) -> void:
	_st.set_color(color)
	_st.set_uv2(Vector2(rough, glow))


func _tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	for p: Vector3 in [a, b, c]:
		_st.add_vertex(p)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(a, b, c)
	_tri(a, c, d)


## Skin across the car through sections of [x, [[half width, height], ...]] from the sill to the middle.
func _skin(sections: Array, group: int) -> void:
	for i in sections.size() - 1:
		var a: Array = sections[i][1]
		var b: Array = sections[i + 1][1]
		for k in a.size() - 1:
			_st.set_smooth_group(group)
			for side: float in [-1.0, 1.0]:
				_quad(Vector3(sections[i][0], a[k][1], a[k][0] * side), Vector3(sections[i][0], a[k + 1][1], a[k + 1][0] * side),
						Vector3(sections[i + 1][0], b[k + 1][1], b[k + 1][0] * side), Vector3(sections[i + 1][0], b[k][1], b[k][0] * side))


func _box(at: Vector3, size: Vector3) -> void:
	_st.set_smooth_group(-1)
	var h := size / 2
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = h[axis] * way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			_quad(at + n - u - v, at + n + u - v, at + n + u + v, at + n - u + v)


func _wheels(front: float, rear: float, half: float, r: float) -> void:
	for x: float in [front, rear]:
		for side: float in [-1.0, 1.0]:
			var z := side * (half + 0.012)
			for ring: Array in [[r, BLACK, 0.8, 0.0], [r * 0.66, RIM, 0.3, 0.01], [r * 0.2, BLACK, 0.4, 0.02]]:
				_look(ring[1], ring[2])
				_st.set_smooth_group(-1)
				for k in 16:
					var a := k * TAU / 16
					var b := (k + 1) * TAU / 16
					_tri(Vector3(x, r, z + ring[3] * side), Vector3(x + cos(a) * ring[0], r + sin(a) * ring[0], z + ring[3] * side),
							Vector3(x + cos(b) * ring[0], r + sin(b) * ring[0], z + ring[3] * side))


## `line`: x, bonnet or boot height, half width. `cabin`: x, height, half width at the roof.
func _build(line: Array, cabin: Array, waist: float, roof_paint: Array, r: float, axles: Vector2) -> ArrayMesh:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sections := []
	for p: Array in line:
		var w: float = p[2]
		var top: float = p[1]
		sections.append([p[0], [[w - 0.10, 0.20], [w - 0.02, 0.34], [w, 0.56], [w - 0.02, top - 0.10], [w - 0.13, top], [0.0, top + 0.03]]])
	_look(Color(1, 1, 1, 1), 0.16)
	_skin(sections, 1)
	for end: Array in [sections[0], sections[-1]]:
		var ring: Array = end[1]
		_st.set_smooth_group(-1)
		for k in ring.size() - 1:
			_quad(Vector3(end[0], ring[k][1], ring[k][0]), Vector3(end[0], ring[k + 1][1], ring[k + 1][0]),
					Vector3(end[0], ring[k + 1][1], -ring[k + 1][0]), Vector3(end[0], ring[k][1], -ring[k][0]))
	var glass := []
	for p: Array in cabin:
		var t := clampf((p[1] - waist) / 0.5, 0, 1)
		var low: float = 0.80
		glass.append([p[0], [[low, waist - 0.04], [lerpf(low, p[2], t), p[1] - 0.05 * t], [p[2] * 0.86, p[1]], [0.0, p[1] + 0.015 * t]]])
	_look(GLASS, 0.05)
	_skin(glass, 2)
	# Painted roof and pillars lie just over the glass.
	_look(Color(1, 1, 1, 1), 0.16)
	var from: float = roof_paint[0]
	var to: float = roof_paint[1]
	var high: float = roof_paint[2]
	_box(Vector3((from + to) / 2, high + 0.012, 0), Vector3(absf(to - from), 0.035, 1.16))
	for x: float in roof_paint[3]:
		for side: float in [-1.0, 1.0]:
			var a := Vector3(x, waist - 0.03, side * 0.815)
			var b := Vector3(lerpf(x, (from + to) / 2, 0.12), high, side * 0.61)
			var d := Vector3(0.05, 0, 0)
			_quad(a - d, a + d, b + d, b - d)
	_look(BLACK, 0.8)
	_box(Vector3((axles.x + axles.y) / 2, 0.24, 0), Vector3(3.9, 0.14, 1.62))
	var nose: Array = line[0]
	var tail: Array = line[-1]
	_look(BLACK, 0.3)
	_box(Vector3(nose[0] + 0.01, 0.52, 0), Vector3(0.05, 0.22, 0.95))
	_look(Color(0.8, 0.86, 0.95, 0), 0.1, 0.35)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(nose[0] - 0.02, nose[1] - 0.12, side * (nose[2] - 0.26)), Vector3(0.10, 0.10, 0.36))
	_look(Color(0.45, 0.012, 0.01, 0), 0.2, 0.9)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(tail[0] + 0.02, tail[1] - 0.14, side * (tail[2] - 0.24)), Vector3(0.10, 0.13, 0.36))
	_look(Color(0.7, 0.7, 0.68, 0), 0.5)
	_box(Vector3(tail[0] - 0.02, 0.55, 0), Vector3(0.03, 0.11, 0.48))
	_wheels(axles.x, axles.y, 0.86, r)
	_st.generate_normals()
	return _st.commit()


func _saloon() -> ArrayMesh:
	return _build([[2.28, 0.66, 0.70], [2.12, 0.74, 0.83], [1.2, 0.88, 0.89], [0.4, 0.93, 0.90], [-1.3, 0.96, 0.90], [-2.0, 0.95, 0.86], [-2.26, 0.90, 0.78]],
			[[1.15, 0.92, 0.60], [0.35, 1.36, 0.60], [-0.5, 1.44, 0.61], [-1.0, 1.40, 0.60], [-1.75, 0.97, 0.60]], 0.92,
			[0.30, -1.0, 1.41, [0.30, -0.42, -1.25]], 0.33, Vector2(1.42, -1.38))


func _suv() -> ArrayMesh:
	return _build([[2.34, 0.86, 0.76], [2.2, 0.98, 0.88], [1.15, 1.10, 0.93], [0.4, 1.13, 0.94], [-1.8, 1.13, 0.94], [-2.25, 1.10, 0.90], [-2.36, 1.02, 0.84]],
			[[1.2, 1.10, 0.62], [0.55, 1.66, 0.64], [-0.6, 1.76, 0.65], [-1.95, 1.72, 0.64], [-2.27, 1.10, 0.62]], 1.10,
			[0.50, -2.0, 1.73, [0.42, -0.45, -1.35, -2.05]], 0.39, Vector2(1.48, -1.45))
