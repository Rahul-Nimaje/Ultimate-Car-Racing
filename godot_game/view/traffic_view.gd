class_name TrafficView
extends Node3D
## Draws the ordinary cars that drive along the course, all of one shape in one go.

## Easy to see from far away, unlike most parked cars.
const COATS := [Color(0.62, 0.62, 0.60), Color(0.72, 0.42, 0.03), Color(0.10, 0.24, 0.50), Color(0.45, 0.05, 0.04), Color(0.42, 0.43, 0.45), Color(0.10, 0.33, 0.26)]

var _race: Race
var _groups: Array[MultiMesh] = []


func _init(race: Race) -> void:
	_race = race
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://view/parked.gdshader")
	Mood.tune(mat)
	var shapes := Parked.shapes()
	for kind in shapes.size():
		var group := MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.use_colors = true
		group.use_custom_data = true
		group.mesh = shapes[kind]
		group.instance_count = _cars(kind).size()
		for i in group.instance_count:
			group.set_instance_color(i, Color.WHITE)
			group.set_instance_custom_data(i, COATS[(i * 2 + kind) % COATS.size()])
		var node := MultiMeshInstance3D.new()
		node.multimesh = group
		node.material_override = mat
		# They move, so the box around them is the whole course.
		node.custom_aabb = AABB(Vector3(-4000, -1, -4000), Vector3(8000, 5, 8000))
		add_child(node)
		_groups.append(group)
	follow(0)


func _cars(kind: int) -> Array[Traffic]:
	var mine: Array[Traffic] = []
	for i in _race.traffic.size():
		if i % 2 == kind:
			mine.append(_race.traffic[i])
	return mine


## `ahead` is the time not simulated yet.
func follow(ahead: float) -> void:
	for kind in _groups.size():
		var cars := _cars(kind)
		for i in cars.size():
			var car := cars[i].car
			var at := car.position + car.velocity() * ahead
			_groups[kind].set_instance_transform(i, Transform3D(Basis(Vector3.UP, -car.yaw), Vector3(at.x, 0, at.y)))
