class_name StartLine
extends Node3D
## Everything that dresses the start and finish: stands, banners, flags and pennants.

const FROM := -50.0  ## The dressed stretch of road, in metres from the line.
const TO := 85.0
const EDGE := Track.HALF_WIDTH
const ROWS := [Vector2(2.2, 0.12), Vector2(3.25, 0.55), Vector2(4.3, 1.0)]  ## Behind the barrier, and height.
const SHEET := Vector2i(2048, 1280)
const RED := Color("c8142c")
const BLUE := Color("1746a8")
const GOLD := Color("ffc21f")
const DARK := Color("12131c")
const CREAM := Color("f6f3ec")
const PENNANTS := [RED, GOLD, BLUE, CREAM]

var _track: Track
var _start: MeshInstance3D
var _finish: MeshInstance3D


## All prints on one sheet.
class Sheet extends FanSigns.Sheet:
	var place := ""
	func _draw() -> void:
		var font: Font = Hud.RACING
		draw_rect(Rect2(Vector2.ZERO, SHEET), CREAM)
		for row: Array in [[0, "START", RED], [256, "FINISH", DARK]]:
			var cell := Rect2(0, row[0], 2048, 256)
			draw_rect(cell, row[2])
			for x in 48:
				for y in 8:
					if x < 12 or x >= 36:
						draw_rect(Rect2(x * 42.667, row[0] + y * 32, 42.667, 32), CREAM if (x + y) % 2 else DARK)
			_line(font, row[1], Rect2(530, row[0] + 14, 988, 228), CREAM)
		draw_rect(Rect2(0, 512, 2048, 256), BLUE)
		draw_rect(Rect2(0, 512, 2048, 22), GOLD)
		draw_rect(Rect2(0, 746, 2048, 22), GOLD)
		_line(font, "ULTIMATE STREET RACING", Rect2(60, 544, 1928, 192), CREAM)
		var cheer := "GO %s!" % racer if racer else "FULL THROTTLE"
		var prints := [["%s GRAND PRIX" % place, RED, CREAM], [cheer, GOLD, DARK], ["ULTIMATE STREET RACING", DARK, GOLD], ["NOVA TYRES", BLUE, CREAM]]
		for i in 4:
			var cell := Rect2((i % 2) * 1024, 768 + (i / 2) * 128, 1024, 128)
			draw_rect(cell, prints[i][1])
			_line(font, prints[i][0], cell.grow_individual(-30, -10, -30, -10), prints[i][2])
		for i in 2:
			var cell := Rect2(i * 1024, 1024, 1024, 256)
			draw_rect(cell, [RED, BLUE][i])
			draw_rect(Rect2(cell.position, Vector2(90, 256)), GOLD)
			_line(font, [place, "RACE DAY"][i], Rect2(cell.position + Vector2(120, 20), Vector2(870, 216)), CREAM)


## True for a place on the road, in metres from the line, that belongs to the start.
static func covers(track: Track, s: float, more := 0.0) -> bool:
	var from_line := track.gap(0, s)
	return from_line > FROM - more and from_line < TO + more


## Fills the stands on both sides, shoulder to shoulder.
static func fill(crowd: Crowd, track: Track, random: RandomNumberGenerator) -> void:
	for side: float in [-1.0, 1.0]:
		for row in ROWS.size():
			var s := FROM + 0.6
			while s < TO - 0.5:
				crowd.stand(_beside(track, s, side * (EDGE + ROWS[row].x + random.randf_range(-0.15, 0.15)), ROWS[row].y), fposmod(s, track.length), row)
				s += random.randf_range(0.68, 0.9)


static func _beside(track: Track, s: float, offset: float, y: float) -> Transform3D:
	var p := track.point(s, offset)
	return Transform3D(Basis(Vector3.UP, -track.at(s).z + (PI if offset > 0 else 0.0)), Vector3(p.x, y, p.y))


## `racer` is the name to print on some banners, or nothing.
func _init(track: Track, racer: String) -> void:
	_track = track
	var paper := SubViewport.new()
	paper.size = SHEET
	paper.disable_3d = true
	paper.render_target_update_mode = SubViewport.UPDATE_ONCE
	var sheet := Sheet.new()
	sheet.racer = racer.to_upper()
	sheet.place = track.name.to_upper()
	paper.add_child(sheet)
	add_child(paper)
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://view/banner.gdshader")
	Mood.tune(cloth)
	cloth.set_shader_parameter("print", paper.get_texture())
	_stands()
	_gantry(cloth)
	_banners(cloth)
	_pennants()
	if DisplayServer.get_name() != "headless":
		FanSigns.soften(paper, cloth, "print")


## The banner over the line says START until the last lap begins.
func last_lap(on: bool) -> void:
	_start.visible = not on
	_finish.visible = on


func _stands() -> void:
	var steel: Array[Transform3D] = []
	var steps: Array[Transform3D] = []
	var long := TO - FROM
	var middle := (FROM + TO) / 2
	for side: float in [-1.0, 1.0]:
		for step: Array in [[3.25, 1.05, 0.55], [4.35, 1.15, 1.0]]:
			steps.append(_beside(_track, middle, side * (EDGE + step[0]), step[2] / 2) * Transform3D(Basis.from_scale(Vector3(long, step[2], step[1]))))
		for y: float in [1.5, 2.0]:
			steel.append(_beside(_track, middle, side * (EDGE + 4.95), y) * Transform3D(Basis.from_scale(Vector3(long, 0.06, 0.06))))
		for k in int(long / 5) + 1:
			steel.append(_beside(_track, FROM + k * 5, side * (EDGE + 4.95), 1.0) * Transform3D(Basis.from_scale(Vector3(0.07, 2.0, 0.07))))
	var cube := MeshKit.box(Vector3.ONE)
	MeshKit.instances(self, cube, MeshKit.material(Color(0.2, 0.21, 0.24), 0.8), steps)
	MeshKit.instances(self, cube, MeshKit.material(Color(0.5, 0.5, 0.54), 0.4, 0.6), steel)


## Cloth in one mesh. Corners run clockwise from the top left as seen by the reader.
class Cloth:
	var st := SurfaceTool.new()

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	## `pose` is the middle, with +Z towards the reader; `print` is in pixels of the sheet.
	func hang(pose: Transform3D, size: Vector2, cell: Rect2, loose := 0.0, upright := false, back := false, free_left := false) -> void:
		var parts := maxi(1, roundi(maxf(size.x, size.y) / 1.2)) if loose > 0 else 1
		for k in parts:
			var a := float(k) / parts
			var b := float(k + 1) / parts
			for c: Vector2 in [Vector2(a, 0), Vector2(b, 0), Vector2(b, 1), Vector2(a, 0), Vector2(b, 1), Vector2(a, 1)]:
				# Along the writing, and across it from the top of the letters down.
				var at := Vector3((c.x - 0.5) * size.x, (0.5 - c.y) * size.y, 0)
				if upright:  # reads from the bottom up
					at = Vector3((c.y - 0.5) * size.x, (c.x - 0.5) * size.y, 0)
				st.set_color(Color(loose * ((1 - c.y if free_left else c.y) if upright else sin(c.x * PI)), float(back), 0))
				st.set_normal(pose.basis.z)
				st.set_uv((cell.position + c * cell.size) / Vector2(SHEET))
				st.add_vertex(pose * at)


func _hang(cloth: Cloth, mat: Material) -> MeshInstance3D:
	return MeshKit.add(self, cloth.st.commit(), mat)


## Pose above the road; the reader comes along the road, or against it.
func _across(s: float, y: float, coming := false) -> Transform3D:
	var pose := _track.at(s)
	return Transform3D(Basis(Vector3.UP, -pose.z + (PI / 2 if coming else -PI / 2)), Vector3(pose.x, y, pose.y))


func _gantry(mat: Material) -> void:
	var size := Vector2(15.2, 1.9)
	for finish: bool in [false, true]:
		var cloth := Cloth.new()
		cloth.hang(_across(-0.45, 7.95), size, Rect2(0, 256 if finish else 0, 2048, 256))
		if finish:
			_finish = _hang(cloth, mat)
		else:
			_start = _hang(cloth, mat)
	var back := Cloth.new()
	back.hang(_across(0.45, 7.95, true), size, Rect2(0, 256, 2048, 256))
	_hang(back, mat)
	last_lap(false)
	var frame: Array[Transform3D] = []
	for y: float in [6.95, 8.95]:
		frame.append(_across(0, y) * Transform3D(Basis.from_scale(Vector3(EDGE * 2 + 2, 0.12, 0.5)), Vector3.ZERO))
	for x: float in [-7.7, 7.7]:
		frame.append(_across(0, 7.95) * Transform3D(Basis.from_scale(Vector3(0.12, 2.0, 0.5)), Vector3(x, 0, 0)))
	MeshKit.instances(self, MeshKit.box(Vector3.ONE), MeshKit.material(Color(0.12, 0.12, 0.14), 0.5, 0.5), frame)


func _banners(mat: Material) -> void:
	var cloth := Cloth.new()
	# On the barriers, facing the road.
	for side: float in [-1.0, 1.0]:
		var k := 0 if side < 0 else 2
		var s := FROM + 3.0
		while s < TO - 3:
			cloth.hang(_beside(_track, s, side * (EDGE - 0.03), 0.45), Vector2(5.6, 0.7), Rect2((k % 2) * 1024, 768 + (k / 2 % 2) * 128, 1024, 128))
			k += 1
			s += 6.0
	# Over the road.
	for s: float in [-32.0, 52.0]:
		cloth.hang(_across(s, 8.6), Vector2(13.6, 1.7), Rect2(0, 512, 2048, 256), 0.6)
		cloth.hang(_across(s + 0.03, 8.6, true), Vector2(13.6, 1.7), Rect2(0, 512, 2048, 256), 0.6, false, true)
	# Tall flags between the barrier and the crowd.
	var poles: Array[Transform3D] = []
	var i := 0
	var s := FROM + 1.0
	while s < TO:
		for side: float in [-1.0, 1.0]:
			var foot := _beside(_track, s, side * (EDGE + 0.85), 0)
			poles.append(foot * Transform3D(Basis.from_scale(Vector3(1, 4.6, 1)), Vector3(0, 2.3, 0)))
			# Turned towards the drivers.
			var face := _across(s, 3.2)
			face.origin = Vector3(foot.origin.x, 3.2, foot.origin.z) + face.basis.x * 0.42 * side
			var print := Rect2((i % 2) * 1024, 1024, 1024, 256)
			cloth.hang(face, Vector2(0.8, 2.7), print, 0.8, true, false, side < 0)
			cloth.hang(face.rotated_local(Vector3.UP, PI), Vector2(0.8, 2.7), print, 0.8, true, true, side > 0)
		i += 1
		s += 13.5
	_hang(cloth, mat)
	MeshKit.instances(self, MeshKit.cylinder(0.035, 1, 6), MeshKit.material(Color(0.8, 0.8, 0.82), 0.4, 0.5), poles)


## Strings of small flags from side to side.
func _pennants() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var posts: Array[Transform3D] = []
	for s: float in [-46.0, -39.0, -32.0, -25.0, -18.0, 14.0, 26.0, 52.0, 64.0, 78.0]:
		for side: float in [-1.0, 1.0]:
			posts.append(_beside(_track, s, side * (EDGE + 1.1), 4.9))
		if s == -32.0 or s == 52.0:
			continue  # a banner hangs there
		var ahead := Vector3(cos(_track.at(s).z), 0, sin(_track.at(s).z))
		var last := Vector3.ZERO
		for k in 27:
			var x := (k / 26.0 - 0.5) * 2 * (EDGE + 1.1)
			var p := _track.point(s, x)
			var at := Vector3(p.x, 9.7 - 1.5 * (1 - pow(x / (EDGE + 1.1), 2)), p.y)
			if k:
				var drop := (last + at) / 2 + Vector3.DOWN * 0.6 + ahead * 0.12
				for part: Array in [[last, at, drop, PENNANTS[k % 4]], [last + Vector3.UP * 0.03, at + Vector3.UP * 0.03, at, DARK]]:
					st.set_color(part[3])
					st.set_normal(-ahead)
					for corner in 3:
						st.add_vertex(part[corner])
			last = at
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.WHITE * lerpf(0.6, 0.9, Mood.now.daylight)
	mat.albedo_color.a = 1
	MeshKit.add(self, st.commit(), mat)
	MeshKit.instances(self, MeshKit.cylinder(0.05, 9.8, 6), MeshKit.material(Color(0.15, 0.15, 0.17), 0.5, 0.5), posts)
