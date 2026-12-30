class_name Podium
extends Node3D
## The award ceremony on the finishing straight: third, second and first place, the trophy, and the driver's
## own result. Only a show: the times it tells were fixed when the cars crossed the line.

signal revealed(place: int)

const AT := -30.0  ## On the road, in metres from the line; the stands are full there.
const PLACES := [Vector3(0, 1.25, 0), Vector3(-1.9, 0.85, 0), Vector3(1.9, 0.55, 0)]  ## Side, height of the step.
const METALS := [Color("e8b33a"), Color("b9c0c8"), Color("b3713a")]
const WORDS := ["Winner", "Second place", "Third place"]
const WIDE := 2.4  ## Seconds before the first name.
const EACH := 2.0
const PATIENCE := 6.0  ## Seconds more that it waits for rivals who are still driving.
const LAST := 7.0

var card := {}
var order: Array[Racer] = []  ## Best first, once it is settled.
var _race: Race
var _facts: Array  ## About the player's race, besides the margin.
var _time := 0.0
var _next := 0  ## Places still to be called, counted down.
var _since := 0.0
var _people: Array[Node3D] = []
var _cup := Node3D.new()
var _flashes: Array[MeshInstance3D] = []


func _init(race: Race, facts: Array) -> void:
	_race = race
	_facts = facts
	var middle := race.track.point(AT)
	# -Z leads down the road, so the drivers face those who come along it.
	transform = Transform3D(Basis(Vector3.UP, -race.track.at(AT).z - PI / 2), Vector3(middle.x, 0, middle.y))
	card = {"over": "%s Grand Prix" % race.track.name, "title": "Award ceremony", "lines": []}
	_stage()
	_trophy()
	for i in 7:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 1.3
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_color = Color(2, 2, 2.2)
		mat.albedo_texture = CarView.glow_texture()
		_flashes.append(MeshKit.add(self, quad, mat))
		_flashes[-1].visible = false


func _stage() -> void:
	var dark := MeshKit.material(Color(0.05, 0.055, 0.08), 0.5, 0.2)
	MeshKit.add(self, MeshKit.box(Vector3(8.4, 0.16, 3.6)), dark, Vector3(0, 0.08, 0.2))
	for i in 3:
		var step: Vector3 = PLACES[i]
		MeshKit.add(self, MeshKit.box(Vector3(1.8, step.y, 1.5)), MeshKit.material(Color(0.1, 0.11, 0.16), 0.45, 0.2), Vector3(step.x, step.y / 2 + 0.16, 0))
		MeshKit.add(self, MeshKit.box(Vector3(1.84, 0.06, 1.54)), MeshKit.material(METALS[i], 0.3, 0.7), Vector3(step.x, step.y + 0.16, 0))
		_write(str(i + 1), Vector3(step.x, step.y * 0.5 + 0.14, 0.77), 96, METALS[i])
	# A wall with the name of the series.
	MeshKit.add(self, MeshKit.box(Vector3(9.4, 1.3, 0.12)), dark, Vector3(0, 4.3, -1.7))
	for side: float in [-1.0, 1.0]:
		MeshKit.add(self, MeshKit.box(Vector3(0.14, 4.95, 0.14)), dark, Vector3(side * 4.6, 2.47, -1.7))
	MeshKit.add(self, MeshKit.box(Vector3(9.4, 0.07, 0.14)), MeshKit.material(METALS[0], 0.3, 0.6), Vector3(0, 3.62, -1.7))
	_write("SHIFTLINE", Vector3(0, 4.42, -1.62), 150, Hud.LINE)
	_write("EVERY RACE LEAVES A MARK", Vector3(0, 3.86, -1.62), 42, Hud.AMBER)


func _write(text: String, at: Vector3, height: int, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = Hud.RACING
	label.font_size = height
	label.pixel_size = 0.005
	label.outline_size = 0
	label.modulate = color
	label.position = at
	add_child(label)


## A cup turned from its outline, with two handles, on a stand in front of the winner.
func _trophy() -> void:
	var gold := MeshKit.material(METALS[0], 0.18, 0.75, 0.12)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outline := [Vector2(0.0, 0.0), Vector2(0.15, 0.0), Vector2(0.15, 0.05), Vector2(0.05, 0.1), Vector2(0.035, 0.2), Vector2(0.07, 0.25),
		Vector2(0.15, 0.34), Vector2(0.185, 0.48), Vector2(0.2, 0.62), Vector2(0.18, 0.62), Vector2(0.12, 0.36), Vector2(0.0, 0.3)]
	for i in outline.size() - 1:
		for k in 24:
			var ring := func(p: Vector2, turn: int) -> Vector3: return Vector3(cos(turn * TAU / 24) * p.x, p.y, sin(turn * TAU / 24) * p.x)
			var a: Vector3 = ring.call(outline[i], k)
			var b: Vector3 = ring.call(outline[i], k + 1)
			var c: Vector3 = ring.call(outline[i + 1], k + 1)
			var d: Vector3 = ring.call(outline[i + 1], k)
			for p: Vector3 in [a, b, c, a, c, d]:
				st.set_smooth_group(1)
				st.add_vertex(p)
	st.generate_normals()
	gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	MeshKit.add(_cup, st.commit(), gold)
	for side: float in [-1.0, 1.0]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.075
		ring.outer_radius = 0.1
		ring.rings = 16
		ring.ring_segments = 8
		MeshKit.add(_cup, ring, gold, Vector3(side * 0.22, 0.47, 0), Vector3(PI / 2, 0, 0))
	MeshKit.add(self, MeshKit.cylinder(0.24, 0.95), MeshKit.material(Color(0.03, 0.03, 0.04), 0.3, 0.3), Vector3(0, 0.63, 1.35))
	_cup.position = Vector3(0, 1.1, 1.35)
	_cup.visible = false
	add_child(_cup)


## Parks the cars of the best three beside the stage and hides the others.
func park(views: Array[CarView]) -> void:
	for i in views.size():
		var place := order.find(_race.racers[i])
		views[i].visible = place >= 0 and place < 3
		if place >= 0 and place < 3:
			var side: float = [5.4, -5.4, 6.0][place]
			var along: float = [2.6, 1.6, -4.2][place]
			views[i].show_smoke = false
			views[i].transform = transform * Transform3D(Basis(Vector3.UP, -PI / 2 - signf(side) * 0.5), Vector3(side, 0, along))


func _stand(place: int) -> void:
	var person: String = order[place].person
	var mesh: ArrayMesh = load("res://assets/people/%s.res" % person)
	var step: Vector3 = PLACES[place]
	var figure := Node3D.new()
	figure.position = Vector3(step.x, step.y + 0.19, 0)
	add_child(figure)
	var here: Array[Transform3D] = [Transform3D.IDENTITY]
	MeshKit.instances(figure, mesh.get_meta("near"), Crowd.look(person, mesh), here, PackedColorArray([Color(place * 0.3, 1.0, 0.5)]))
	_people.append(figure)


## Moves on and places the camera. True when it is over.
func step(delta: float, camera: Camera3D, views: Array[CarView]) -> bool:
	_time += delta
	_since += delta
	for flash in _flashes:
		flash.visible = false
	if randf() < delta * 9:
		var flash: MeshInstance3D = _flashes.pick_random()
		flash.position = Vector3((1 if randf() < 0.5 else -1) * randf_range(11.2, 13), randf_range(1.5, 2.8), randf_range(-14, 9))
		flash.visible = true
	if order.is_empty():
		for view in views:
			view.visible = false
		var settled := _race.racers.all(func(r: Racer) -> bool: return r.gone or _race.is_done(r))
		if _time > WIDE and (settled or _time > WIDE + PATIENCE):
			for r in _race.standings():
				if not r.gone or _race.is_done(r):
					order.append(r)
			_next = mini(order.size(), 3)
			_since = EACH
			park(views)
	elif _next > 0 and _since >= EACH:
		_next -= 1
		_since = 0
		_stand(_next)
		var r := order[_next]
		card = {"over": WORDS[_next], "title": r.name, "lines": [_clock(r)]}
		_cup.visible = _next == 0
		revealed.emit(_next + 1)
	elif _next == 0 and _since > 2.6:
		card = _own()
	_cup.rotation.y += delta * 0.7
	_cup.scale = Vector3.ONE * lerpf(0.2, 1.25, smoothstep(0, 0.7, _since)) if _cup.visible and _next == 0 and _people.size() == mini(order.size(), 3) and _since < 0.7 else Vector3.ONE * 1.25
	_look(camera)
	return _next == 0 and not order.is_empty() and _since > LAST


func _clock(r: Racer) -> String:
	return Hud.clock(r.splits_ms[-1]) if _race.is_done(r) else "Still on the road"


## The player's result. The winner's margin, or how much was missing.
func _own() -> Dictionary:
	var me := _race.player
	var place := order.find(me)
	var lines := [_clock(me)]
	if place == 0 and order.size() > 1 and _race.is_done(order[1]):
		lines[0] += ", %.3f s ahead of %s" % [(order[1].splits_ms[-1] - me.splits_ms[-1]) / 1000.0, order[1].name]
	elif place > 0:
		lines[0] += ", %.3f s behind %s" % [(me.splits_ms[-1] - order[0].splits_ms[-1]) / 1000.0, order[0].name]
	return {"over": WORDS[clampi(place, 0, 2)], "title": me.name, "lines": lines + _facts}


func _look(camera: Camera3D) -> void:
	# From the open side of the stage, slowly closer, then to the player's step.
	var near := smoothstep(0, WIDE + 2, _time)
	var from := Vector3(lerpf(-5, 0.8, near), lerpf(4.2, 2.1, near), lerpf(15, 8.6, near))
	var to := Vector3(0, lerpf(2.4, 2.25, near), 0)
	if _next == 0 and not order.is_empty():
		var step: Vector3 = PLACES[clampi(order.find(_race.player), 0, 2)]
		var close := smoothstep(2.0, 4.4, _since)
		from = from.lerp(Vector3(step.x + 1.3, step.y + 1.3, 5.2), close)
		to = to.lerp(Vector3(step.x - 0.9, step.y + 0.85, 0), close)
	camera.fov = 52
	camera.position = transform * from
	camera.look_at(transform * to)
