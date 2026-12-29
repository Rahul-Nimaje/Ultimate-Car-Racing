class_name FanSigns
extends Node3D
## Signs with the racer's name, held up by some of the crowd.

const CELL := Vector2i(512, 256)
const BOARD := Vector2(1.0, 0.5)  ## Metres.
const PAPER := [Color("f4efe2"), Color("ffcf3a"), Color("d8263c"), Color("1c57c0")]
const INK := [Color("c3172c"), Color("14151b"), Color("ffffff"), Color("ffffff")]
const WORDS := ["GO", "", "COME ON", ""]


## Draws the four designs side by side.
class Sheet extends Control:
	var racer := ""

	func _draw() -> void:
		var font: Font = Hud.RACING
		for i in 4:
			var cell := Rect2(Vector2(i * CELL.x, 0), CELL)
			draw_rect(cell, PAPER[i])
			draw_rect(cell.grow(-10), Color(INK[i], 0.85), false, 7)
			var room := cell.grow(-30)
			if WORDS[i]:
				_line(font, WORDS[i], Rect2(room.position, Vector2(room.size.x, room.size.y * 0.42)), INK[i])
				_line(font, racer + "!", Rect2(room.position + Vector2(0, room.size.y * 0.42), Vector2(room.size.x, room.size.y * 0.58)), INK[i])
			else:
				_line(font, racer, Rect2(room.position, Vector2(room.size.x, room.size.y * 0.68)), INK[i])
				for k in 5:
					_star(room.position + Vector2(room.size.x * (0.18 + k * 0.16), room.size.y * 0.86), 22, INK[i])

	## Text as large as fits, in the middle of `room`.
	func _line(font: Font, text: String, room: Rect2, ink: Color) -> void:
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
		var big := int(minf(room.size.x / wide * 100, room.size.y * 1.18))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		draw_string(font, room.position + Vector2((room.size.x - width) / 2, room.size.y / 2 + big * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, ink)

	func _star(at: Vector2, r: float, ink: Color) -> void:
		var points := PackedVector2Array()
		for k in 10:
			points.append(at + Vector2.from_angle(-PI / 2 + k * TAU / 10) * (r if k % 2 == 0 else r * 0.45))
		draw_colored_polygon(points, ink)


## `poses` are the people who hold a sign, with +Z facing the road.
func _init(racer: String, poses: Array[Transform3D]) -> void:
	var paper := SubViewport.new()
	paper.size = Vector2i(CELL.x * 4, CELL.y)
	paper.disable_3d = true
	paper.render_target_update_mode = SubViewport.UPDATE_ONCE
	var sheet := Sheet.new()
	sheet.racer = racer.to_upper()
	paper.add_child(sheet)
	add_child(paper)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://view/fan_sign.gdshader")
	Mood.tune(mat)
	mat.set_shader_parameter("designs", paper.get_texture())
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var looks := PackedColorArray()
	for i in poses.size():
		looks.append(Color((i % 4) / 4.0, random.randf(), random.randf_range(0.42, 0.60)))
	MeshKit.spread(self, _shape(), mat, poses, looks, 150.0)
	for part in get_children():
		if part is GeometryInstance3D:
			part.visibility_range_end = 150
	if DisplayServer.get_name() != "headless":
		soften(paper, mat, "designs")


## Keeps a copy with smaller sizes, so the writing does not flicker from far away.
static func soften(paper: SubViewport, mat: ShaderMaterial, parameter: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var picture := paper.get_texture().get_image()
	picture.generate_mipmaps()
	mat.set_shader_parameter(parameter, ImageTexture.create_from_image(picture))
	paper.queue_free()


static func _shape() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var middle := 2.32
	for part: Array in [
		[Rect2(-0.02, 1.15, 0.04, middle - 1.15), 0.36, Color.BLACK],
		[Rect2(-BOARD.x / 2, middle - BOARD.y / 2, BOARD.x, BOARD.y), 0.38, Color.RED]]:
		var r: Rect2 = part[0]
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)]:
			st.set_color(part[2])
			st.set_normal(Vector3.BACK)
			st.set_uv(Vector2(corner.x, 1 - corner.y))
			st.add_vertex(Vector3(r.position.x + corner.x * r.size.x, r.position.y + corner.y * r.size.y, part[1]))
	return st.commit()
