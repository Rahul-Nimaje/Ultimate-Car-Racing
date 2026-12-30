extends SceneTree
## Turns the source model into a game-ready car: godot --headless --script res://tools/bake_car.gd
##
## Merges about 100 parts into one mesh per material, adds lower detail levels for distance, keeps
## wheels and steering wheel movable, and leaves out the Khronos logos, which are not licensed for use.
## Output faces +X with the ground at y = 0.
## With "-- open" it writes car_open.scn instead, whose left door is a part of its own; only tools/flatten.gd
## needs that file, so delete it afterwards.

const SOURCE := "res://assets/car/car_concept.glb"
const OUTPUT := "res://assets/car/car.scn"
const SKIP := ["License Plate", "InteriorSteeringEmblem", "BodyWindshieldWipers", "Engine"]

var _materials := {}


func _initialize() -> void:
	var source: Node3D = load(SOURCE).instantiate()
	root.add_child(source)
	await process_frame
	var hub: Node3D = source.find_child("WheelRearL", true, false)
	var steering_at := Vector3(0, 0.654, 0.945)
	var open := "open" in OS.get_cmdline_user_args()
	var parts := {"Door": [], "Body": [], "Glass": [], "Interior": [], "Console": [], "Steering": [], "Wheel": []}
	for m: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		var label := String(m.name)
		if label in SKIP:
			continue
		var wheel := m.get_parent()
		if open and label.contains("DoorL"):
			parts.Door.append([m, m.global_transform])
		elif String(wheel.name).begins_with("Wheel"):
			# One wheel is reused for all four; the front ones are modelled mid-turn.
			if wheel == hub and not label.contains("BrakePad"):
				parts.Wheel.append([m, hub.global_transform.affine_inverse() * m.global_transform])
			elif label == "WheelRearLBrakePad":
				parts.Body.append([m, m.global_transform])
		elif label.begins_with("InteriorSteeringWheel"):
			parts.Steering.append([m, m.global_transform.translated(-steering_at)])
		elif label.begins_with("InteriorDash") or label.begins_with("InteriorS"):
			parts.Console.append([m, m.global_transform])  # replaced by the cockpit when driving from inside
		elif label.begins_with("Interior"):
			parts.Interior.append([m, m.global_transform])
		elif label.contains("Wind") and not label.contains("Gasket"):
			parts.Glass.append([m, m.global_transform])
		else:
			parts.Body.append([m, m.global_transform])

	var car := Node3D.new()
	car.name = "Car"
	var model := Node3D.new()  # turns the model from +Z to +X
	model.name = "Model"
	model.rotation.y = PI / 2
	_adopt(car, model, car)
	for part: String in ["Body", "Glass", "Interior", "Console"] + (["Door"] if open else []):
		_adopt(model, _merge(part, parts[part]), car)
	var steering := _merge("Steering", parts.Steering)
	steering.position = steering_at
	_adopt(model, steering, car)

	var wheel := _merge("Wheel", parts.Wheel).mesh
	var radius := wheel.get_aabb().size.y / 2
	var spots := {
		"FrontL": Vector3(0.90, 0, 1.4857), "FrontR": Vector3(-0.90, 0, 1.4857),
		"RearL": Vector3(0.9, 0, -1.3141), "RearR": Vector3(-0.9, 0, -1.3141),
	}
	for spot: String in spots:
		var pivot := Node3D.new()
		pivot.name = spot
		pivot.position = spots[spot]
		pivot.position.x = signf(pivot.position.x) * absf(hub.global_position.x)
		pivot.position.y = hub.global_position.y
		_adopt(model, pivot, car)
		var spin := MeshInstance3D.new()
		spin.name = "Spin"
		spin.mesh = wheel
		var facing := Node3D.new()
		facing.name = "Facing"
		facing.rotation.y = 0.0 if spot.ends_with("L") else PI
		_adopt(pivot, facing, car)
		_adopt(facing, spin, car)
	model.position.y = radius - hub.global_position.y
	car.set_meta("wheel_radius", radius)

	var packed := PackedScene.new()
	packed.pack(car)
	print("saved: ", error_string(ResourceSaver.save(packed, OUTPUT.replace("car.scn", "car_open.scn") if open else OUTPUT, ResourceSaver.FLAG_COMPRESS)), ", wheel radius ", radius)
	quit()


func _adopt(parent: Node, child: Node, scene_root: Node) -> void:
	parent.add_child(child)
	child.owner = scene_root


func _merge(label: String, items: Array) -> MeshInstance3D:
	var by_material := {}
	for item: Array in items:
		var mesh: Mesh = item[0].mesh
		for i in mesh.get_surface_count():
			var mat := _material(mesh.surface_get_material(i))
			if not by_material.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_material[mat] = st
			by_material[mat].append_from(mesh, i, item[1])
	var out := ImporterMesh.new()
	for mat: Material in by_material:
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, by_material[mat].commit_to_arrays(), [], {}, mat, mat.resource_name)
	out.generate_lods(25, 60, [])
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = out.get_mesh()
	var triangles := 0
	for i in out.get_surface_count():
		triangles += out.get_surface_arrays(i)[Mesh.ARRAY_INDEX].size() / 3
	print("%s: %d surfaces, %d triangles" % [label, out.get_surface_count(), triangles])
	return node


## Adjusts the imported materials for a night scene. Names are what CarView looks up.
func _material(source: BaseMaterial3D) -> BaseMaterial3D:
	if _materials.has(source):
		return _materials[source]
	var m: StandardMaterial3D = source.duplicate()
	m.resource_name = source.resource_name
	# The import makes trim glow through a logo texture.
	if source.resource_name != "Dashboard":
		m.emission_enabled = false
		m.emission_texture = null
	match source.resource_name:
		"Paint 1 Carmine", "Paint 2 Carmine":
			var main := source.resource_name.begins_with("Paint 1")
			m.resource_name = "Paint" if main else "Trim"
			m.albedo_color = Color.WHITE if main else Color(0.025, 0.026, 0.03)
			m.metallic = 0.6 if main else 0.2
			m.roughness = 0.32
			m.clearcoat_enabled = true
			m.clearcoat = 1.0
			m.clearcoat_roughness = 0.04
			# The flake texture loses its fine tiling on import and looks like dents.
			m.normal_enabled = false
			m.normal_texture = null
			m.ao_enabled = false
		"Glass":
			m.albedo_color = Color(0.012, 0.015, 0.02, 0.62)
			m.metallic = 0.3
			m.roughness = 0.03
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"Headlight":
			m.emission_enabled = true
			m.emission = Color(0.85, 0.93, 1.0)
			m.emission_energy_multiplier = 5
		"Brakelight":
			m.emission_enabled = true
			m.emission = Color(1.0, 0.04, 0.02)
			m.emission_energy_multiplier = 2
		"Signallight":
			m.emission_enabled = true
			m.emission = Color(1.0, 0.3, 0.02)
			m.emission_energy_multiplier = 0.4
		"Tireside":
			m.albedo_texture = null
			m.normal_texture = null
			m.normal_enabled = false
			m.albedo_color = Color(0.022, 0.022, 0.024)
			m.roughness = 0.75
		"Rim2":
			m.albedo_color = Color(0.7, 0.71, 0.74)
			m.roughness = 0.22
		"Interior 3 Carmine":
			m.albedo_color = Color(0.09, 0.02, 0.02)
	_materials[source] = m
	return m
