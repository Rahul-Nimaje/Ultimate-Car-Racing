class_name BodyKit
## Racing parts for the car: rear wing, splitter blades, side skirts. The car faces +X.


static func mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Wing: a curved blade on two swan-neck posts, with end plates.
	var blade := [Vector2(0.17, -0.012), Vector2(0.10, 0.012), Vector2(0.0, 0.018), Vector2(-0.10, 0.034), Vector2(-0.17, 0.062), Vector2(-0.10, 0.010), Vector2(0.0, -0.012), Vector2(0.10, -0.020)]
	var at := Vector2(-2.02, 1.20)
	for i in 10:
		var z0 := -0.86 + i * 0.172
		var z1 := z0 + 0.172
		for k in blade.size():
			var a: Vector2 = blade[k] + at
			var b: Vector2 = blade[(k + 1) % blade.size()] + at
			_quad(st, Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0), Vector3(b.x, b.y, z1), Vector3(a.x, a.y, z1))
	for side: float in [-1.0, 1.0]:
		_slab(st, [Vector2(-1.80, 1.14), Vector2(-1.82, 1.27), Vector2(-2.24, 1.33), Vector2(-2.26, 1.10), Vector2(-2.05, 1.06)], side * 0.868, 0.014)
		_slab(st, [Vector2(-1.70, 0.86), Vector2(-1.94, 1.21), Vector2(-2.05, 1.215), Vector2(-1.86, 0.86)], side * 0.44, 0.018)
		# Skirt with an upturned end.
		_slab(st, [Vector2(0.95, 0.13), Vector2(0.95, 0.19), Vector2(-0.75, 0.23), Vector2(-1.02, 0.36), Vector2(-0.98, 0.13)], side * 0.985, 0.022)
		_box(st, Vector3(0.0, 0.135, side * 0.94), Vector3(1.9, 0.016, 0.13))
		# Two blades at each corner of the nose.
		for n in 2:
			_slab(st, [Vector2(1.98 - n * 0.17, 0.27 + n * 0.10), Vector2(1.98 - n * 0.17, 0.31 + n * 0.10), Vector2(1.70 - n * 0.17, 0.40 + n * 0.10), Vector2(1.72 - n * 0.17, 0.33 + n * 0.10)], side * (0.955 + n * 0.022), 0.012)
	st.generate_normals()
	return st.commit()


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.set_smooth_group(-1)
	for p: Vector3 in [a, b, c, a, c, d]:
		st.set_uv(Vector2(p.x + p.y, p.z + p.y) * 1.0)
		st.add_vertex(p)


## A flat plate with this outline (x, y), standing at z.
static func _slab(st: SurfaceTool, outline: Array, z: float, thick: float) -> void:
	for face: float in [-0.5, 0.5]:
		for k in range(1, outline.size() - 1):
			st.set_smooth_group(-1)
			for p: Vector2 in [outline[0], outline[k], outline[k + 1]]:
				st.set_uv(p)
				st.add_vertex(Vector3(p.x, p.y, z + face * thick))
	for k in outline.size():
		var a: Vector2 = outline[k]
		var b: Vector2 = outline[(k + 1) % outline.size()]
		_quad(st, Vector3(a.x, a.y, z - thick / 2), Vector3(b.x, b.y, z - thick / 2), Vector3(b.x, b.y, z + thick / 2), Vector3(a.x, a.y, z + thick / 2))


static func _box(st: SurfaceTool, at: Vector3, size: Vector3) -> void:
	var h := size / 2
	_slab(st, [Vector2(at.x - h.x, at.y - h.y), Vector2(at.x + h.x, at.y - h.y), Vector2(at.x + h.x, at.y + h.y), Vector2(at.x - h.x, at.y + h.y)], at.z, size.z)


static func material() -> StandardMaterial3D:
	var mat := MeshKit.material(Color(0.022, 0.022, 0.025), 0.22, 0.2)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat
