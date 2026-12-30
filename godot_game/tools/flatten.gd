extends SceneTree
## Joins the many small parts of cars and houses, so a phone needs few draw commands for them:
## godot --headless --script res://tools/flatten.gd
## Run after changing assets/car/car.scn, car_trim.glb or houses.glb. Writes assets/flat.

const APART := ["Paint", "Trim", "Brakelight", "Glass", "Wall", "Roof", "Stone", "Paving", "Hedge", "Lit"]


class Pile:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var looks := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()


var _piles := {}


## `label` names the material; those in APART keep a surface of their own.
func _add(mesh: Mesh, surface: int, label: String, look: Material, place: Transform3D) -> void:
	var key := label if label in APART else "Flat"
	if key == "Paving":
		key = "Stone"  # looks the same
	if not _piles.has(key):
		_piles[key] = Pile.new()
	var pile: Pile = _piles[key]
	var arrays := mesh.surface_get_arrays(surface)
	var first := pile.points.size()
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var turn := place.basis.inverse().transposed()
	for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		pile.points.append(place * p)
	for n: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
		pile.normals.append((turn * n).normalized())
	if arrays[Mesh.ARRAY_TEX_UV]:
		pile.uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
	pile.uvs.resize(first + count)
	var color := Color(0.05, 0.05, 0.05)
	var finish := Vector2(0.5, 0)
	var glow := 0.0
	if look is BaseMaterial3D:
		color = look.albedo_color.srgb_to_linear()
		if look.albedo_texture:  # the average of the pictures used on cars: carbon and brake discs
			color = Color(0.03, 0.03, 0.035) if label == "Carbon" else Color(0.45, 0.45, 0.46)
		finish = Vector2(look.roughness, look.metallic)
		if look.emission_enabled:
			color = look.emission.srgb_to_linear()
			glow = clampf(look.emission_energy_multiplier / 8.0, 0, 1)
	elif label == "Dark":
		color = Color(0.012, 0.014, 0.02)
		finish = Vector2(0.06, 0)
	for i in count:
		pile.colors.append(Color(sqrt(color.r), sqrt(color.g), sqrt(color.b), glow))
		pile.looks.append(finish)
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		pile.indices.append(first + i)


func _save(file: String) -> void:
	var made := ImporterMesh.new()
	var names := []
	for key: String in _piles:
		var pile: Pile = _piles[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pile.points
		arrays[Mesh.ARRAY_NORMAL] = pile.normals
		arrays[Mesh.ARRAY_INDEX] = pile.indices
		if key == "Flat":
			arrays[Mesh.ARRAY_COLOR] = pile.colors
			arrays[Mesh.ARRAY_TEX_UV2] = pile.looks
		else:
			arrays[Mesh.ARRAY_TEX_UV] = pile.uvs
			if key in ["Wall", "Roof", "Stone", "Hedge"]:
				var st := SurfaceTool.new()  # bumps need tangents
				st.create_from_arrays(arrays)
				st.generate_tangents()
				arrays = st.commit_to_arrays()
		var tag := StandardMaterial3D.new()
		tag.resource_name = key
		made.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, tag, key)
		names.append("%s %d" % [key, pile.indices.size() / 3])
	made.generate_lods(60, 25, [])
	print(file, ": ", ", ".join(names), "  ", error_string(ResourceSaver.save(made.get_mesh(), "res://assets/flat/%s.res" % file, ResourceSaver.FLAG_COMPRESS)))
	_piles = {}


func _add_node(node: MeshInstance3D, place: Transform3D) -> void:
	for i in node.mesh.get_surface_count():
		var look := node.mesh.surface_get_material(i)
		_add(node.mesh, i, look.resource_name, look, place)


## A part of a model made by tools/build_models.py, whose materials are only names.
func _add_part(model: String, part: String, place: Transform3D) -> void:
	var scene: Node = (load("res://assets/models/%s.glb" % model) as PackedScene).instantiate()
	var mesh := (scene.find_child(part, true, false) as MeshInstance3D).mesh
	for i in mesh.get_surface_count():
		var label := mesh.surface_get_material(i).resource_name
		_add(mesh, i, label, null if label in ["Wall", "Roof", "Lit", "Dark"] else ModelKit.material(label), place)
	scene.free()


## The car whose door opens, for the award ceremony: bake_car.gd -- open, then this with -- open.
func _open_car() -> void:
	var model: Node3D = (load("res://assets/car/car_open.scn") as PackedScene).instantiate().get_node("Model")
	var body: MeshInstance3D = model.get_node("Body")
	_add_node(body, body.transform)
	_add_part("car_trim", "Trim", body.transform)
	_add_node(model.get_node("Glass"), (model.get_node("Glass") as Node3D).transform)
	_save("open_body")
	for part: String in ["Interior", "Console", "Steering"]:
		_add_node(model.get_node(part), (model.get_node(part) as Node3D).transform)
	_save("open_inside")
	_add_node(model.get_node("Door"), Transform3D.IDENTITY)
	_save("open_door")


func _initialize() -> void:
	if "open" in OS.get_cmdline_user_args():
		_open_car()
		quit()
		return
	var model: Node3D = (load("res://assets/car/car.scn") as PackedScene).instantiate().get_node("Model")
	var body: MeshInstance3D = model.get_node("Body")
	_add_node(body, body.transform)
	_add_part("car_trim", "Trim", body.transform)
	_save("body")
	for part: String in ["Interior", "Console", "Steering"]:
		_add_node(model.get_node(part), (model.get_node(part) as Node3D).transform)
	_save("inside")
	_add_node(model.get_node("FrontL/Facing/Spin"), Transform3D.IDENTITY)
	_save("wheel")
	for house: String in ["HouseA", "HouseB", "HouseC"]:
		_add_part("houses", house, Transform3D.IDENTITY)
		_save(house)
	quit()
