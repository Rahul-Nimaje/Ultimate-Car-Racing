class_name MeshKit
## Small helpers for building meshes in code.


static func material(color: Color, roughness := 0.7, metallic := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


static func add(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO, turn := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.rotation = turn
	parent.add_child(node)
	return node


static func box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func cylinder(radius: float, height: float, sides := 20) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return mesh


static func instances(parent: Node3D, mesh: Mesh, mat: Material, transforms: Array[Transform3D], custom := PackedColorArray(), middle := Vector3.ZERO) -> void:
	if transforms.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = not custom.is_empty()
	multi.use_colors = multi.use_custom_data  # without them, the colours in the mesh itself read as black
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, Transform3D(transforms[i].basis, transforms[i].origin - middle))
		if custom:
			multi.set_instance_custom_data(i, custom[i])
			multi.set_instance_color(i, Color.WHITE)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = mat
	node.position = middle
	parent.add_child(node)


## Like instances(), but split into squares of ground. Squares out of view are skipped, and nearer ones
## are drawn first, so what they hide costs nothing.
static func spread(parent: Node3D, mesh: Mesh, mat: Material, transforms: Array[Transform3D], custom := PackedColorArray(), cell := 260.0) -> void:
	var squares := {}
	for i in transforms.size():
		var key := Vector2i((Vector2(transforms[i].origin.x, transforms[i].origin.z) / cell).floor())
		if not squares.has(key):
			squares[key] = [[] as Array[Transform3D], PackedColorArray()]
		squares[key][0].append(transforms[i])
		if custom:
			squares[key][1].append(custom[i])
	for square: Array in squares.values():
		# Centred on itself, because the drawing distance is measured from there.
		var middle := Vector3.ZERO
		for place: Transform3D in square[0]:
			middle += place.origin / square[0].size()
		instances(parent, mesh, mat, square[0], square[1], middle)


## Skins rings of points placed along X. Rings run clockwise seen from the front of the car.
static func loft(rings: Array[PackedVector3Array]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := rings[0].size()
	for i in rings.size() - 1:
		for j in n:
			# One smoothing group per lengthwise strip pair keeps body creases crisp.
			var k := (j + 1) % n
			for p: Vector3 in [rings[i][j], rings[i + 1][k], rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]:
				st.set_smooth_group(j)
				st.add_vertex(p)
	for end in 2:
		var ring := rings[0] if end == 0 else rings[-1]
		for j in range(1, n - 1):
			var a := ring[0]
			var b := ring[j] if end == 0 else ring[j + 1]
			var c := ring[j + 1] if end == 0 else ring[j]
			for p: Vector3 in [a, b, c]:
				st.set_smooth_group(n + end)
				st.add_vertex(p)
	st.generate_normals()
	return st.commit()
