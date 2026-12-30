class_name Medal
extends MeshInstance3D
## A medal on a ribbon. The ribbon is drawn through four places: the disc, where it runs over the left and the
## right (seen by the driver), and its back. Whoever moves those moves the medal; it is never put anywhere at once.

const RADIUS := 0.042
const WIDE := 0.034

var disc := Vector3.ZERO  ## Upper edge of the disc.
var left := Vector3.ZERO
var right := Vector3.ZERO
var back := Vector3.ZERO
var ahead := Vector3.BACK  ## Where the face of the disc looks.
var up := Vector3.UP  ## Upper edge of the disc from its middle; lies flat on the tray.
var bulge := Vector3.ZERO  ## Holds the ribbon off a chest.
var _plate := Node3D.new()
var _drawn := ArrayMesh.new()


func _init(metal: Color, place: int) -> void:
	mesh = _drawn
	var cloth := MeshKit.material([Color("c8102e"), Color("1f4fa3"), Color("1e7a4c")][place], 0.8)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = cloth
	add_child(_plate)
	var gold := MeshKit.material(metal, 0.25, 0.75, 0.1)
	MeshKit.add(_plate, MeshKit.cylinder(RADIUS, 0.006, 28), gold, Vector3(0, -RADIUS, 0), Vector3(PI / 2, 0, 0))
	MeshKit.add(_plate, MeshKit.cylinder(RADIUS * 0.8, 0.009, 28), MeshKit.material(metal.darkened(0.25), 0.4, 0.7), Vector3(0, -RADIUS, 0), Vector3(PI / 2, 0, 0))
	for face: float in [0.0, PI]:
		var number := Label3D.new()
		number.text = str(place + 1)
		number.font = Hud.RACING
		number.font_size = 48
		number.pixel_size = 0.0011
		number.outline_size = 0
		number.modulate = metal.lightened(0.45)
		number.position = Vector3(0, -RADIUS, 0.0062 * (1 if face == 0 else -1))
		number.rotation.y = face
		number.double_sided = false
		_plate.add_child(number)


## Draws it where its places are now.
func hang() -> void:
	var z := (ahead - up * ahead.dot(up)).normalized()
	_plate.transform = Transform3D(Basis(up.cross(z), up, z), disc)
	var line := PackedVector3Array()
	var middle := (left + right) / 2
	for k in 7:
		line.append(_curve(disc, (disc + left) / 2 + bulge, left, k / 7.0))
	for k in 12:
		# Half a loop round the back.
		var turn := PI * k / 12.0
		line.append(middle + (left - middle) * cos(turn) + (back - middle) * sin(turn))
	for k in 8:
		line.append(_curve(right, (disc + right) / 2 + bulge, disc, k / 7.0))
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	for i in line.size():
		var along := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var out := line[i] - (middle + disc * 0.0)
		out = (out - along * out.dot(along)).normalized() if i > 6 and i < 19 else z
		var across := along.cross(out).normalized() * WIDE / 2
		# Both ends run together in the ring of the disc.
		across *= clampf(minf(i, line.size() - 1 - i) / 2.0, 0.35, 1.0)
		points.append_array([line[i] - across, line[i] + across])
		normals.append_array([out, out])
		if i > 0:
			var n := points.size()
			index.append_array([n - 4, n - 3, n - 2, n - 3, n - 1, n - 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	_drawn.clear_surfaces()
	_drawn.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## A line from a to c that passes through b.
static func _curve(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	var pull := b * 2 - (a + c) / 2
	return a.lerp(pull, t).lerp(pull.lerp(c, t), t)
