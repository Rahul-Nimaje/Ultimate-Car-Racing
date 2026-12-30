class_name Crowd
extends Node3D
## Cheering spectators. Collects places first, then draws people in small groups per stretch of road,
## so groups that are far away or out of view cost nothing.

const PEOPLE := ["Female_Adult_03", "Male_Adult_06", "Female_Adult_05", "Male_Adult_12", "Female_Child_01", "Male_Adult_17",
	"Female_Adult_08", "Male_Adult_13", "Female_Adult_06", "Male_Child_01", "Male_Adult_04", "Female_Adult_15"]
const STRETCH := 40.0  ## Metres of road per group.
const CLOSE := 42.0  ## Nearer than this, people are drawn in more detail.
const PACKED := 24.0  ## The same in a full stand.
const STEP := 10.0
const EARSHOT := 40.0

const SIGN_EVERY := 5  ## One in this many adults holds up the racer's name.
const CAST := 4  ## Different people per stretch; each costs a draw command.

var _random := RandomNumberGenerator.new()
var _groups := {}  ## Vector3i(stretch, person, row) to transforms
var _next := 0
var _adults := 0
var _holders: Array[Transform3D] = []  ## Adults who could hold a sign.
var _far: Array[GeometryInstance3D] = []
var _behind: Array[GeometryInstance3D] = []  ## Back rows that slow phones do without.
var _density := PackedFloat32Array()  ## People within earshot, per STEP metres of road.


func _init() -> void:
	_random.seed = 11


## `pose` stands on the ground with +Z facing the road; `s` is the distance along the track; `row` counts
## from the front of a stand and is -1 on the pavement.
func stand(pose: Transform3D, s: float, row := -1) -> void:
	# Going round the cast keeps neighbours different.
	_next = (_next + _random.randi_range(1, CAST - 1)) % CAST
	var stretch := int(s / STRETCH)
	var key := Vector3i(stretch, (stretch * CAST + _next + maxi(row, 0) * 5) % PEOPLE.size(), row)
	if not _groups.has(key):
		_groups[key] = [] as Array[Transform3D]
	var person := pose.rotated_local(Vector3.UP, _random.randf_range(-0.45, 0.45)).scaled_local(Vector3.ONE * _random.randf_range(0.95, 1.05))
	_groups[key].append(person)
	if not PEOPLE[key.y].contains("Child"):
		_adults += 1
		if _adults % SIGN_EVERY == 0:
			_holders.append(person)


func size() -> int:
	var total := 0
	for group: Array in _groups.values():
		total += group.size()
	return total


## How much crowd there is around a point on the road, 0..1.
func density(s: float) -> float:
	var at := s / STEP
	var i := int(at)
	return lerpf(_density[i % _density.size()], _density[(i + 1) % _density.size()], at - i)


func _measure(track: Track) -> void:
	_density.resize(int(track.length / STEP))
	for i in _density.size():
		var p := track.point(i * STEP)
		var near := 0.0
		if StartLine.covers(track, i * STEP):
			_density[i] = 1
			continue
		for key: Vector3i in _groups:
			if key.z >= 0:
				continue  # the stands are full anyway
			for pose: Transform3D in _groups[key]:
				near += maxf(0, 1 - Vector2(pose.origin.x, pose.origin.z).distance_to(p) / EARSHOT)
		_density[i] = minf(near / 16, 1)


func gather(track: Track) -> void:
	_measure(track)
	var looks := {}
	for key: Vector3i in _groups:
		var person: String = PEOPLE[key.y]
		var mesh: ArrayMesh = load("res://assets/people/%s.res" % person)
		if not looks.has(person):
			looks[person] = look(person, mesh)
		var group: Array[Transform3D] = _groups[key]
		# Centre each group on itself, because the drawing distance is measured from there.
		var middle := Vector3.ZERO
		for pose in group:
			middle += pose.origin / group.size()
		var node := Node3D.new()
		node.position = middle
		add_child(node)
		var moods := PackedColorArray()
		for i in group.size():
			group[i].origin -= middle
			moods.append(Color(_random.randf(), _random.randf_range(0.9, 1.15), _random.randf_range(0.32, 0.48)))
		for label: String in ["near", "far"]:
			MeshKit.instances(node, mesh.get_meta(label), looks[person], group, moods)
		if key.z > 0:
			# Half hidden behind the front row, so the simple shape will do.
			node.get_child(0).free()
			_behind.append(node.get_child(0))
		else:
			(node.get_child(0) as GeometryInstance3D).visibility_range_end = CLOSE if key.z < 0 else PACKED
			(node.get_child(1) as GeometryInstance3D).visibility_range_begin = CLOSE if key.z < 0 else PACKED
		_far.append(node.get_child(-1))


## The material that dresses and moves a person.
static func look(person: String, mesh: ArrayMesh) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://view/person.gdshader")
	Mood.tune(mat)
	mat.set_shader_parameter("motion", mesh.get_meta("motion"))
	mat.set_shader_parameter("fps", mesh.get_meta("fps"))
	mat.set_shader_parameter("skin", load("res://assets/people/%s.webp" % person))
	return mat


## Lets some of the crowd hold up signs with this name.
func cheer_for(racer: String) -> void:
	add_child(FanSigns.new(racer, _holders))


## How far away people are still drawn, and how empty the back rows are: 0 full, 1 half, 2 nobody.
func see_from(distance: float, thin: int) -> void:
	for i in _behind.size():
		_behind[i].visible = thin == 0 or thin == 1 and i % 2 == 0
	for group in _far:
		group.visibility_range_end = distance
