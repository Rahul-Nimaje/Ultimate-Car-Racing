extends SceneTree
## Second half of making the spectators: godot --headless --script res://tools/bake_people.gd -- <folder>
## <folder> is the output of tools/bake_people.py. Writes a mesh and a motion picture per person:
## one column per vertex, one row per frame, positions in the first half and normals in the second.


func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".json"):
			continue
		var person := file.get_basename()
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(file)))
		var data := FileAccess.get_file_as_bytes(folder.path_join(person + ".bin"))
		var count := int(info.vertices)
		var frames := int(info.frames)
		var a := int(info.triangles) * 12
		var b := a + count * 8
		var motion := Image.create_from_data(count, frames * 2, false, Image.FORMAT_RGBAH, data.slice(b))
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		for i in count:
			var p := motion.get_pixel(i, 0)
			var n := motion.get_pixel(i, frames)
			points.append(Vector3(p.r, p.g, p.b))
			normals.append(Vector3(n.r, n.g, n.b))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = data.slice(a, b).to_vector2_array()
		arrays[Mesh.ARRAY_INDEX] = data.slice(0, a).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.custom_aabb = AABB(Vector3(-0.8, -0.1, -0.8), Vector3(1.6, 2.4, 1.6))  # room for raised arms
		mesh.set_meta("fps", float(info.fps))
		mesh.set_meta("motion", ImageTexture.create_from_image(motion))
		var saved := ResourceSaver.save(mesh, "res://assets/people/%s.res" % person, ResourceSaver.FLAG_COMPRESS)
		print(person, ": ", error_string(saved))
	quit()
