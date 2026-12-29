class_name ModelKit
## Supplies materials for the models made by tools/build_models.py, which carry material names only.

const SURFACES := "res://assets/surfaces/"

static var _cache := {}


## A mesh joined by tools/flatten.gd, with materials filled in.
static func flat(file: String, swap := {}) -> Mesh:
	var found: Mesh = (load("res://assets/flat/%s.res" % file) as Mesh).duplicate()
	for i in found.get_surface_count():
		var label: String = found.surface_get_material(i).resource_name
		if label not in ["Paint", "Trim", "Glass"]:  # those are set by CarView
			found.surface_set_material(i, material(swap.get(label, label)))
	return found


## The named mesh from a model file, with materials filled in. `swap` renames materials, for variants.
static func mesh(file: String, part: String, swap := {}) -> Mesh:
	var scene: Node = (load("res://assets/models/%s.glb" % file) as PackedScene).instantiate()
	var found: Mesh = (scene.find_child(part, true, false) as MeshInstance3D).mesh.duplicate()
	scene.free()
	for i in found.get_surface_count():
		var label: String = found.surface_get_material(i).resource_name
		found.surface_set_material(i, material(swap.get(label, label)))
	return found


static func material(label: String) -> Material:
	if not _cache.has(label):
		_cache[label] = _make(label)
	return _cache[label]


static func _make(label: String) -> Material:
	match label:
		"Flat":
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://view/flat.gdshader")
			return mat
		# Car
		"Gloss": return MeshKit.material(Color(0.012, 0.012, 0.014), 0.12, 0.2)
		"Black": return MeshKit.material(Color(0.018, 0.018, 0.02), 0.55)
		"Satin": return MeshKit.material(Color(0.05, 0.05, 0.055), 0.35, 0.3)
		"Chrome": return MeshKit.material(Color(0.62, 0.63, 0.66), 0.18, 1.0)
		"Plate": return MeshKit.material(Color(0.72, 0.72, 0.70), 0.4)
		"Headlight": return MeshKit.material(Color(0.85, 0.93, 1.0), 0.3, 0, 4.0)
		"Brakelight": return MeshKit.material(Color(1.0, 0.04, 0.02), 0.3, 0, 1.6)
		"Carbon": return _photo("carbon", 14.0, Color(0.4, 0.4, 0.43), 0.3)
		"Leather": return _photo("leather", 5.0, Color(1.1, 1.1, 1.15), 0.55)
		"Accent": return _photo("accent", 5.0, Color(0.75, 0.6, 0.6), 0.5)
		"Cloth": return MeshKit.material(Color(0.36, 0.34, 0.31), 0.95)
		"Walnut": return _photo("walnut", 2.2, Color(0.95, 0.85, 0.75), 0.32)
		"Tan":
			var tan := MeshKit.material(Color(0.60, 0.46, 0.33), 0.55)
			tan.normal_enabled = true
			tan.normal_texture = preload("res://assets/surfaces/leather_normal.jpg")
			tan.uv1_scale = Vector3.ONE * 5
			return tan
		"Thread": return MeshKit.material(Color(0.62, 0.08, 0.06), 0.8)
		"Ambient": return MeshKit.material(Color(1.0, 0.35, 0.16), 0.5, 0, 1.6)
		"Start": return MeshKit.material(Color(0.65, 0.03, 0.02), 0.3, 0, 0.7)
		"Mirror": return MeshKit.material(Color(0.8, 0.82, 0.88), 0.04, 1.0)
		# Houses
		"Brick": return _photo("brick", 0.5, Color(0.95, 0.9, 0.88), 0.9)
		"Stucco": return _photo("stucco", 0.4, Color(0.62, 0.57, 0.48), 0.9)
		"Blue stucco": return _photo("stucco", 0.4, Color(0.36, 0.42, 0.46), 0.9)
		"Clay": return _photo("tiles", 0.4, Color(0.9, 0.85, 0.82), 0.8)
		"Slate": return _photo("slates", 0.4, Color(0.75, 0.78, 0.85), 0.6)
		"Stone", "Paving": return _photo("stucco", 0.6, Color(0.42, 0.40, 0.37), 0.9)
		"Frame": return MeshKit.material(Color(0.50, 0.48, 0.44), 0.6)
		"Metal": return MeshKit.material(Color(0.06, 0.06, 0.07), 0.45, 0.5)
		"Door": return MeshKit.material(Color(0.16, 0.05, 0.035), 0.4)
		"Lamp": return MeshKit.material(Color(1.0, 0.72, 0.38), 0.5, 0, 4.5)
		"Hedge": return _photo("grass", 0.9, Color(0.45, 0.6, 0.4), 1.0)
		"Lit", "Dark":
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://view/window.gdshader")
			mat.set_shader_parameter("interiors", preload("res://assets/city/interiors.jpg"))
			mat.set_shader_parameter("lit", 1.0 if label == "Lit" else 0.0)
			Mood.tune(mat)
			return mat
		# Park
		"Grass": return _photo("grass", 0.33, Color(0.75, 0.85, 0.7), 1.0)
		"Gravel": return _photo("gravel", 0.4, Color(0.7, 0.66, 0.58), 0.95)
		"Bark": return _photo("bark", 0.7, Color(0.6, 0.55, 0.5), 0.95)
		"Wood": return MeshKit.material(Color(0.20, 0.10, 0.05), 0.6)
		"Leaves":
			var mat := StandardMaterial3D.new()
			mat.albedo_texture = preload("res://assets/surfaces/leaves.png")
			mat.albedo_color = Color(1.0, 1.0, 0.9)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.4
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.roughness = 0.8
			return mat
	return MeshKit.material(Color.MAGENTA)


static func _photo(file: String, per_metre: float, tint: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var mat := MeshKit.material(tint, roughness, metallic)
	mat.albedo_texture = load(SURFACES + file + "_color.jpg")
	if ResourceLoader.exists(SURFACES + file + "_normal.jpg"):
		mat.normal_enabled = true
		mat.normal_texture = load(SURFACES + file + "_normal.jpg")
	mat.uv1_scale = Vector3.ONE * per_metre
	return mat
