class_name Neon
extends Node3D
## Upright neon boards on the house fronts, drawn once into one picture.

const CELL := Vector2i(128, 512)
const BOARD := Vector2(1.7, 6.8)  ## Metres.
const WORDS := ["HOTEL", "RAMEN", "ARCADE", "KARAOKE", "CINEMA", "OPEN", "BAR", "24H"]
const INK := [Color("ffffff"), Color("ffe9b0"), Color("ffffff"), Color("fff2f8"), Color("ff3b5c"), Color("ffffff"), Color("5ff2ff"), Color("ffffff")]
const BACK := [Color("0a6cff"), Color("e01f2f"), Color("7a2bff"), Color("ff2f92"), Color("fff3df"), Color("00a889"), Color("131a3a"), Color("ff7a00")]


class Sheet extends Control:
	func _draw() -> void:
		var font: Font = Hud.RACING
		for i in WORDS.size():
			var cell := Rect2(Vector2(i * CELL.x, 0), CELL)
			draw_rect(cell, BACK[i])
			draw_rect(cell.grow(-7), Color(INK[i], 0.9), false, 5)
			var word: String = WORDS[i]
			var step := minf((CELL.y - 50.0) / word.length(), 104)
			var big := int(minf(step * 1.12, 108))
			var top := (CELL.y - step * word.length()) / 2
			for k in word.length():
				var wide := font.get_string_size(word[k], HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
				draw_string(font, cell.position + Vector2((CELL.x - wide) / 2 - 3, top + step * (k + 0.5) + big * 0.35), word[k], HORIZONTAL_ALIGNMENT_LEFT, -1, big, INK[i])


## `places` face along the road. The design of number i is i % 8.
func _init(places: Array[Transform3D]) -> void:
	var paper := SubViewport.new()
	paper.size = Vector2i(CELL.x * WORDS.size(), CELL.y)
	paper.disable_3d = true
	paper.render_target_update_mode = SubViewport.UPDATE_ONCE
	paper.add_child(Sheet.new())
	add_child(paper)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://view/neon.gdshader")
	mat.set_shader_parameter("designs", paper.get_texture())
	Mood.tune(mat)
	var looks := PackedColorArray()
	for i in places.size():
		looks.append(Color(float(i % WORDS.size()), 0, 0))
	MeshKit.instances(self, MeshKit.box(Vector3(BOARD.x, BOARD.y, 0.22)), mat, places, looks)
	if DisplayServer.get_name() != "headless":
		_soften(paper, mat)


func _soften(paper: SubViewport, mat: ShaderMaterial) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var picture := paper.get_texture().get_image()
	picture.generate_mipmaps()
	mat.set_shader_parameter("designs", ImageTexture.create_from_image(picture))
	paper.queue_free()
