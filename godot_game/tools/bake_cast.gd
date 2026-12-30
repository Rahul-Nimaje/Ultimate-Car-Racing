extends SceneTree
## Second half of making the people of the award ceremony, after tools/fetch_cast.py:
## godot --headless --script res://tools/bake_cast.gd -- <library>
## Writes a scene per person, with skeleton, detail levels and the facial shapes in FACES, and all clips in
## one library. Bones lose the "Bip01" in front of their names, so every clip fits everybody.

const OUT := "res://assets/cast/"
const LONGEST := 4.0  ## Seconds kept of an idle clip.
const TRUNK := ["Root", "Pelvis", "Spine", "Spine1", "Spine2", "Neck", "Head"]
const FACES := {"smile_l": "MouthSmileLeft", "smile_r": "MouthSmileRight", "jaw": "JawOpen", "blink_l": "EyeBlinkLeft",
	"blink_r": "EyeBlinkRight", "brows": "BrowInnerUp", "squint_l": "CheekSquintLeft", "squint_r": "CheekSquintRight"}


func _read(path: String) -> Node:
	var state := FBXState.new()
	state.handle_binary_image_mode = FBXState.HANDLE_BINARY_IMAGE_MODE_DISCARD_TEXTURES
	var reader := FBXDocument.new()
	assert(reader.append_from_file(path, state) == OK, path)
	return reader.generate_scene(state)


static func plain(bone: String) -> String:
	return bone.split(" ", true, 1)[1] if " " in bone else "Root"


func _person(library: String, who: String) -> void:
	var source := _read("%s/who/%s/%s_facial.fbx" % [library, who, who])
	var from: Skeleton3D = source.find_children("*", "Skeleton3D", true, false)[0]
	var actor := Node3D.new()
	actor.name = "Person"
	var bones := Skeleton3D.new()
	bones.name = "Bones"
	actor.add_child(bones)
	bones.owner = actor
	for i in from.get_bone_count():
		bones.add_bone(plain(from.get_bone_name(i)))
	for i in from.get_bone_count():
		bones.set_bone_parent(i, from.get_bone_parent(i))
		bones.set_bone_rest(i, from.get_bone_rest(i))
	bones.reset_bone_poses()
	var triangles := 0
	for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		var mesh: ArrayMesh = part.mesh
		var made := ImporterMesh.new()
		var wanted := []
		for label: String in FACES:
			for k in mesh.get_blend_shape_count():
				if mesh.get_blend_shape_name(k).ends_with("_" + FACES[label]):
					wanted.append(k)
					made.add_blend_shape(label)
		assert(wanted.size() == FACES.size(), "%s has %d faces" % [who, wanted.size()])
		made.set_blend_shape_mode(mesh.blend_shape_mode)
		for i in mesh.get_surface_count():
			var shapes := mesh.surface_get_blend_shape_arrays(i)
			var label := mesh.surface_get_material(i).resource_name.to_lower()
			var kind := "glasses_opacity" if "glasses" in label else "opacity" if "opacity" in label else "head" if "head" in label else "body"
			var skin := StandardMaterial3D.new()
			skin.resource_name = kind
			skin.albedo_texture = load(OUT + "%s_%s.webp" % [who, kind])
			assert(skin.albedo_texture, label)
			skin.roughness = 0.75
			skin.metallic_specular = 0.3
			if "opacity" in kind:
				skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				skin.alpha_scissor_threshold = 0.45
				skin.cull_mode = BaseMaterial3D.CULL_DISABLED
			var arrays := mesh.surface_get_arrays(i)
			for extra in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM3 + 1):  # some have one, nobody needs it
				arrays[extra] = null
				for shape: Array in shapes:
					if shape.size() > extra:
						shape[extra] = null
			triangles += arrays[Mesh.ARRAY_INDEX].size() / 3
			made.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, wanted.map(func(k: int) -> Array: return shapes[k]), {}, skin, kind,
					mesh.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		made.generate_lods(25, 60, [])
		var bind := Skin.new()
		for i in part.skin.get_bind_count():
			var bone := part.skin.get_bind_bone(i)
			var label := String(part.skin.get_bind_name(i))
			bind.add_named_bind(plain(label if label else from.get_bone_name(bone)), part.skin.get_bind_pose(i))
		var body := MeshInstance3D.new()
		body.name = "Body"
		body.mesh = made.get_mesh()
		body.skin = bind
		body.transform = part.transform
		bones.add_child(body)
		body.owner = actor
		body.skeleton = NodePath("..")
	var packed := PackedScene.new()
	packed.pack(actor)
	print("%s: %d triangles, %s" % [who, triangles, error_string(ResourceSaver.save(packed, OUT + who + ".scn", ResourceSaver.FLAG_COMPRESS))])
	source.free()
	actor.free()


## Takes the way out of a clip: people are moved by their steps, the clip only sways around that.
func _stay(clip: Animation) -> void:
	var t := clip.find_track("Bones:Root", Animation.TYPE_POSITION_3D)
	var count := clip.track_get_key_count(t)
	var first: Vector3 = clip.track_get_key_value(t, 0)
	var way: Vector3 = clip.track_get_key_value(t, count - 1) - first
	var far := Vector2(way.x, way.z).length() > 0.5
	clip.set_meta("way", Vector2(way.x, way.z).length() if far else 0.0)
	var middle := Vector3.ZERO
	for i in count:
		if far:
			var part := clip.track_get_key_time(t, i) / clip.track_get_key_time(t, count - 1)
			clip.track_set_key_value(t, i, clip.track_get_key_value(t, i) - Vector3(way.x, 0, way.z) * part)
		middle += clip.track_get_key_value(t, i) / count
	for i in count:
		clip.track_set_key_value(t, i, clip.track_get_key_value(t, i) - Vector3(middle.x, 0, middle.z))


func _clips(library: String) -> void:
	var all := AnimationLibrary.new()
	for file in DirAccess.get_files_at(library + "/anim"):
		if not file.ends_with(".fbx"):
			continue
		var source := _read(library + "/anim/" + file)
		var player: AnimationPlayer = source.find_children("*", "AnimationPlayer", true, false)[0]
		var from := player.get_animation(player.get_animation_list()[0])
		var clip := Animation.new()
		clip.length = from.length
		clip.loop_mode = Animation.LOOP_LINEAR
		if from.length > LONGEST and not "cheer" in file:
			clip.length = LONGEST  # calm ones simply go there and back
			clip.loop_mode = Animation.LOOP_PINGPONG
		for t in from.get_track_count():
			var path := from.track_get_path(t)
			if path.get_subname_count() == 0 or not String(path).begins_with("Skeleton3D"):
				continue
			var bone := plain(String(path).get_slice(":", 1))
			var turn := from.track_get_type(t) == Animation.TYPE_ROTATION_3D
			# Only the root moves; everything else keeps the lengths of its own body.
			if not turn and (bone != "Root" or from.track_get_type(t) != Animation.TYPE_POSITION_3D):
				continue
			var k := clip.add_track(from.track_get_type(t))
			clip.track_set_path(k, "Bones:" + bone)
			for i in range(0, from.track_get_key_count(t), 2):  # 15 a second are plenty
				if from.track_get_key_time(t, i) > clip.length:
					break
				clip.track_insert_key(k, from.track_get_key_time(t, i), from.track_get_key_value(t, i))
		_stay(clip)
		# Bones that never move in a clip are left out of the file; without them, fading between clips would jump.
		var rig: Skeleton3D = source.find_children("*", "Skeleton3D", true, false)[0]
		for i in rig.get_bone_count():
			var bone := plain(rig.get_bone_name(i))
			if (bone in TRUNK or bone.begins_with("L ") or bone.begins_with("R ")) and clip.find_track("Bones:" + bone, Animation.TYPE_ROTATION_3D) < 0:
				var k := clip.add_track(Animation.TYPE_ROTATION_3D)
				clip.track_set_path(k, "Bones:" + bone)
				clip.rotation_track_insert_key(k, 0, rig.get_bone_pose_rotation(i))
		clip.optimize(0.002, 0.004, 4)
		all.add_animation(file.get_basename(), clip)
		print("%s: %.2f s, %d tracks" % [file, clip.length, clip.get_track_count()])
		source.free()
	print("clips: ", error_string(ResourceSaver.save(all, OUT + "clips.res", ResourceSaver.FLAG_COMPRESS)))


func _initialize() -> void:
	var library := OS.get_cmdline_user_args()[0]
	for who in DirAccess.get_directories_at(library + "/who"):
		if OS.get_cmdline_user_args().size() > 1 and who not in OS.get_cmdline_user_args():
			continue
		_person(library, who)
	_clips(library)
	quit()
