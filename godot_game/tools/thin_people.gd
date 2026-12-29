extends SceneTree
## Last step of making the spectators: godot --headless --script res://tools/thin_people.gd
## Adds two simpler versions of each person for the distance. They pick from the same vertices, because
## the motion picture is looked up by vertex number.

const TRIANGLES := {"near": 1100, "far": 320}


func _initialize() -> void:
	for file in DirAccess.get_files_at("res://assets/people"):
		if not file.ends_with(".res"):
			continue
		var path := "res://assets/people/" + file
		var mesh: ArrayMesh = load(path)
		var arrays := mesh.surface_get_arrays(0)
		var steps := ImporterMesh.new()
		steps.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		steps.generate_lods(60, 25, [])
		var report := file
		for label: String in TRIANGLES:
			var best: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i in steps.get_surface_lod_count(0):
				var option := steps.get_surface_lod_indices(0, i)
				if absi(option.size() / 3 - TRIANGLES[label]) < absi(best.size() / 3 - TRIANGLES[label]):
					best = option
			var simple := arrays.duplicate()
			simple[Mesh.ARRAY_INDEX] = best
			var thin := ArrayMesh.new()
			thin.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, simple)
			thin.custom_aabb = mesh.custom_aabb
			mesh.set_meta(label, thin)
			report += "  %s %d" % [label, best.size() / 3]
		print(report, "  ", error_string(ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)))
	quit()
