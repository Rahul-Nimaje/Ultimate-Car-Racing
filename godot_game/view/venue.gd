class_name Venue
extends Node3D
## Where the award ceremony takes place: stage with steps, blocks for the best three, a wall with the name of
## the series, screens, and guests and photographers. The stage looks along +Z.

const FLOOR := 0.36
const BLOCKS := [Vector3(0, 0.72, -0.4), Vector3(-1.05, 0.54, -0.4), Vector3(1.05, 0.54, -0.4)]  ## Middle of each top.
const METALS := [Color("e8b33a"), Color("c3c9d0"), Color("b8743a")]
const PLINTH := Vector3(-2.8, 0.36, 1.85)
const PLINTH_HIGH := 0.92
const HALF := 3.3  ## Of the stage.

var screens: Array[Label3D] = []
var _tops: Array = []  ## Rect2 on the ground and height, the highest last.
var _flashes: Array[MeshInstance3D] = []
var _dark := MeshKit.material(Color(0.045, 0.05, 0.075), 0.5, 0.2)


func _init(title: String) -> void:
	_block(Vector3(HALF * 2, FLOOR, 4.6), Vector3(0, 0, -0.1), Color(0.07, 0.08, 0.12))
	for side: float in [-1.0, 1.0]:
		_block(Vector3(0.36, FLOOR / 2, 1.4), Vector3(side * (HALF + 0.18), 0, 1.1), Color(0.13, 0.14, 0.2))
		MeshKit.add(self, MeshKit.box(Vector3(0.03, 0.02, 1.4)), MeshKit.material(Hud.AMBER, 0.4, 0, 0.6), Vector3(side * (HALF - 0.01), FLOOR, 1.1))
	_block(Vector3(1.04, 0.54, 0.34), Vector3(0, 0, -1.07), Color(0.13, 0.14, 0.2))
	for i in 3:
		var top: Vector3 = BLOCKS[i]
		_block(Vector3(1.04, top.y, 1.0), Vector3(top.x, 0, top.z), Color(0.1, 0.11, 0.16))
		MeshKit.add(self, MeshKit.box(Vector3(1.04, 0.035, 0.012)), MeshKit.material(METALS[i], 0.3, 0.7, 0.15), Vector3(top.x, top.y - 0.018, 0.105))
		_write(str(i + 1), Vector3(top.x, FLOOR + (top.y - FLOOR) / 2, 0.106), 60 if i == 0 else 34, METALS[i])
	# Carpet along the front edge, and lights in it.
	MeshKit.add(self, MeshKit.box(Vector3(HALF * 2, 0.05, 0.03)), MeshKit.material(Hud.AMBER, 0.4, 0, 0.8), Vector3(0, FLOOR - 0.06, 2.21))
	_wall(title)
	MeshKit.add(self, MeshKit.cylinder(0.2, PLINTH_HIGH, 28), _dark, PLINTH + Vector3(0, PLINTH_HIGH / 2, 0))
	MeshKit.add(self, MeshKit.cylinder(0.215, 0.025, 28), MeshKit.material(METALS[0], 0.3, 0.7), PLINTH + Vector3(0, PLINTH_HIGH - 0.02, 0))
	for i in 6:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.9
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_color = Color(2, 2, 2.2)
		mat.albedo_texture = CarView.glow_texture()
		_flashes.append(MeshKit.add(self, quad, mat))
		_flashes[-1].visible = false
	_audience()
	# Stage lamps; by day only a little, against the shadow on the faces.
	for side: float in [-1.0, 1.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(side * 3.2, 4.4, 4.2)
		lamp.omni_range = 10
		lamp.light_energy = lerpf(1.9, 0.9, Mood.now.daylight)
		lamp.light_color = Color(1.0, 0.95, 0.88)
		add_child(lamp)


func _block(size: Vector3, at: Vector3, color: Color) -> void:
	MeshKit.add(self, MeshKit.box(size), MeshKit.material(color, 0.45, 0.2), at + Vector3(0, size.y / 2, 0))
	_tops.append([Rect2(at.x - size.x / 2, at.z - size.z / 2, size.x, size.z), size.y])


## Height of the floor under a place.
func height(at: Vector3) -> float:
	var top := 0.0
	for block: Array in _tops:
		if (block[0] as Rect2).has_point(Vector2(at.x, at.z)):
			top = maxf(top, block[1])
	return top


func _write(text: String, at: Vector3, size: int, color: Color, width := 0.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = Hud.RACING
	label.font_size = size
	label.pixel_size = 0.005
	label.outline_size = 0
	label.modulate = color
	label.double_sided = false
	if width:
		label.width = width / label.pixel_size
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.position = at
	add_child(label)
	return label


func _wall(title: String) -> void:
	const BACK := -2.34
	MeshKit.add(self, MeshKit.box(Vector3(7.4, 3.5, 0.1)), _dark, Vector3(0, FLOOR + 1.75, BACK))
	MeshKit.add(self, MeshKit.box(Vector3(7.4, 0.06, 0.12)), MeshKit.material(METALS[0], 0.3, 0.6, 0.2), Vector3(0, FLOOR + 3.5, BACK))
	# The name again and again, as behind every podium, so that each picture shows it.
	for row in 4:
		for column in 4:
			_write("SHIFTLINE" if (row + column) % 2 == 0 else title.to_upper(), Vector3(-2.7 + column * 1.8, FLOOR + 0.45 + row * 0.52, BACK + 0.06),
					30 if (row + column) % 2 == 0 else 17, Color(Hud.LINE if (row + column) % 2 == 0 else Hud.AMBER, 0.75))
	_write("SHIFTLINE", Vector3(0, FLOOR + 2.92, BACK + 0.06), 150, Hud.LINE)
	# Screens on both sides tell what is happening.
	for side: float in [-1.0, 1.0]:
		var stand := Node3D.new()
		stand.position = Vector3(side * 4.75, 0, BACK + 0.5)
		stand.rotation.y = -side * 0.32
		add_child(stand)
		MeshKit.add(stand, MeshKit.box(Vector3(2.3, 1.5, 0.1)), _dark, Vector3(0, 2.75, 0))
		MeshKit.add(stand, MeshKit.box(Vector3(2.16, 1.36, 0.02)), MeshKit.material(Color(0.03, 0.07, 0.16), 0.3, 0, 1.2), Vector3(0, 2.75, 0.05))
		for leg: float in [-0.8, 0.8]:
			MeshKit.add(stand, MeshKit.box(Vector3(0.07, 2.0, 0.07)), _dark, Vector3(leg, 1.0, 0))
		var text := _write("", Vector3(0, 2.75, 0.07), 44, Hud.LINE, 2.05)
		text.reparent(stand, false)
		screens.append(text)


func show_text(text: String) -> void:
	for screen in screens:
		screen.text = text


## Invited guests behind a barrier, opposite the stage. They are drawn like the crowd, without a skeleton.
func _audience() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var people := ["Female_Adult_06", "Male_Adult_04", "Female_Adult_15", "Male_Adult_13", "Male_Adult_06"]
	for i in people.size():
		var mesh: ArrayMesh = load("res://assets/people/%s.res" % people[i])
		var here: Array[Transform3D] = []
		var moods := PackedColorArray()
		for k in 9:
			var spot := i + k * people.size()
			var row := spot % 3
			var x := (spot / 3 - 7) * 0.95 + random.randf_range(-0.2, 0.2) + row * 0.3
			here.append(Transform3D(Basis(Vector3.UP, PI - x * 0.05 + random.randf_range(-0.2, 0.2)), Vector3(x, 0, 11.4 + row * 0.85)))
			moods.append(Color(random.randf(), random.randf_range(0.9, 1.15), 0.42))
		MeshKit.instances(self, mesh.get_meta("far"), Crowd.look(people[i], mesh), here, moods)
	for x in range(-7, 8, 2):
		MeshKit.add(self, MeshKit.box(Vector3(1.96, 0.05, 0.05)), MeshKit.material(Color(0.6, 0.62, 0.66), 0.35, 0.8), Vector3(x, 1.05, 10.9))
		MeshKit.add(self, MeshKit.box(Vector3(1.9, 0.8, 0.02)), _dark, Vector3(x, 0.55, 10.9))
		_write("SHIFTLINE", Vector3(x, 0.55, 10.88), 34, Hud.AMBER).rotation.y = PI


## Cameras going off among photographers and guests; `often` in flashes a second.
func flash(delta: float, often: float, lenses: Array[Vector3]) -> void:
	for light in _flashes:
		light.visible = false
	if randf() < delta * often:
		var light: MeshInstance3D = _flashes.pick_random()
		light.position = lenses.pick_random() if lenses and randf() < 0.55 else Vector3(randf_range(-7, 7), randf_range(1.4, 1.8), randf_range(11.2, 13))
		light.visible = true


## The cup: turned from its outline, with two handles. It stands on its foot at 0.
static func cup() -> Node3D:
	var whole := Node3D.new()
	var gold := MeshKit.material(METALS[0], 0.18, 0.75, 0.12)
	gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(1)
	var outline := [Vector2(0.0, 0.0), Vector2(0.11, 0.0), Vector2(0.11, 0.05), Vector2(0.05, 0.1), Vector2(0.032, 0.18), Vector2(0.06, 0.23),
		Vector2(0.12, 0.3), Vector2(0.155, 0.41), Vector2(0.17, 0.53), Vector2(0.155, 0.53), Vector2(0.1, 0.32), Vector2(0.0, 0.27)]
	for i in outline.size() - 1:
		for k in 24:
			var ring := func(p: Vector2, turn: int) -> Vector3: return Vector3(cos(turn * TAU / 24) * p.x, p.y, sin(turn * TAU / 24) * p.x)
			var a: Vector3 = ring.call(outline[i], k)
			var b: Vector3 = ring.call(outline[i], k + 1)
			var c: Vector3 = ring.call(outline[i + 1], k + 1)
			var d: Vector3 = ring.call(outline[i + 1], k)
			for p: Vector3 in [a, b, c, a, c, d]:
				st.add_vertex(p)
	st.generate_normals()
	MeshKit.add(whole, st.commit(), gold)
	for side: float in [-1.0, 1.0]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.06
		ring.outer_radius = 0.08
		ring.rings = 18
		ring.ring_segments = 8
		MeshKit.add(whole, ring, gold, Vector3(side * 0.19, 0.40, 0), Vector3(PI / 2, 0, 0))
	MeshKit.add(whole, MeshKit.cylinder(0.112, 0.035, 28), MeshKit.material(Color(0.03, 0.03, 0.04), 0.3, 0.3), Vector3(0, 0.0175, 0))
	return whole


## A photographer's camera; looks along +Z.
static func lens() -> Node3D:
	var whole := Node3D.new()
	var black := MeshKit.material(Color(0.02, 0.02, 0.022), 0.45, 0.1)
	MeshKit.add(whole, MeshKit.box(Vector3(0.14, 0.095, 0.06)), black)
	MeshKit.add(whole, MeshKit.box(Vector3(0.05, 0.035, 0.05)), black, Vector3(0, 0.06, 0))
	MeshKit.add(whole, MeshKit.cylinder(0.036, 0.11, 18), black, Vector3(0, 0, 0.08), Vector3(PI / 2, 0, 0))
	return whole


## A television camera on its stand; looks along +Z.
static func television() -> Node3D:
	var whole := Node3D.new()
	var black := MeshKit.material(Color(0.03, 0.03, 0.035), 0.5, 0.1)
	MeshKit.add(whole, MeshKit.box(Vector3(0.2, 0.24, 0.5)), black, Vector3(0, 1.55, 0))
	MeshKit.add(whole, MeshKit.cylinder(0.07, 0.2, 18), black, Vector3(0, 1.55, 0.33), Vector3(PI / 2, 0, 0))
	MeshKit.add(whole, MeshKit.box(Vector3(0.02, 0.02, 0.01)), MeshKit.material(Color(1, 0.05, 0.03), 0.4, 0, 3.0), Vector3(0.06, 1.64, 0.255))
	MeshKit.add(whole, MeshKit.cylinder(0.03, 0.5, 10), black, Vector3(0, 1.2, 0))
	for k in 3:
		var turn := TAU * k / 3
		var leg := MeshKit.add(whole, MeshKit.cylinder(0.016, 1.16, 8), black)
		leg.transform = Transform3D(Basis(Vector3(cos(turn), 0, -sin(turn)), 0.42), Vector3(sin(turn) * 0.24, 0.53, cos(turn) * 0.24))
	return whole
