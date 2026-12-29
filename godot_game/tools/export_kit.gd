extends SceneTree
## Writes the body kit as .obj in Blender's axes, for tools/render_cars.py:
## godot --headless --script res://tools/export_kit.gd -- <file.obj>


func _initialize() -> void:
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	var points: PackedVector3Array = BodyKit.mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in points:
		file.store_line("v %f %f %f" % [-p.z, -p.x, p.y])
	for i in range(1, points.size() + 1, 3):
		file.store_line("f %d %d %d" % [i, i + 2, i + 1])
	quit()
