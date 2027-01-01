class_name Overlap
extends RefCounted
## Finds how deep the people of the ceremony are inside things or each other. Uses the skin itself, thinned out,
## so sleeves, skirts and hair count too. Everything in the space of the podium.

const EVERY := 6  ## Takes one of so many points of the skin.

var found := {}  ## "who in what" -> {depth, time, part, seconds}
var cars: Array[CarView] = []  ## The winner's first.
var _podium: Podium
var _skins := {}  ## Actor -> Array of [bone, points in its space]
var _thick := {}  ## Actor -> Array of [bone, from, to, radius]


func _init(podium: Podium) -> void:
	_podium = podium


func _skin(person: Actor) -> Array:
	if _skins.has(person):
		return _skins[person]
	var by_bone := {}
	var mesh := person.body.mesh as ArrayMesh
	var skin := person.body.skin
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var each := joints.size() / points.size()
		for i in range(0, points.size(), EVERY):
			var best := 0
			for k in each:
				if weights[i * each + k] > weights[i * each + best]:
					best = k
			var bind := joints[i * each + best]
			var bone := skin.get_bind_bone(bind)
			if bone < 0:
				bone = person.bones.find_bone(skin.get_bind_name(bind))
			if not by_bone.has(bone):
				by_bone[bone] = PackedVector3Array()
			by_bone[bone].append(skin.get_bind_pose(bind) * points[i])
	var all := []
	var limbs := []
	for bone: int in by_bone:
		all.append([bone, by_bone[bone]])
		# For other people's points this part is a capsule, a little thinner than it is.
		if by_bone[bone].size() > 12 and not "Finger" in person.bones.get_bone_name(bone) and not "Toe" in person.bones.get_bone_name(bone):
			var low := INF
			var high := -INF
			var middle := Vector3.ZERO
			for p: Vector3 in by_bone[bone]:
				low = minf(low, p.x)
				high = maxf(high, p.x)
				middle += p / by_bone[bone].size()
			var far := []
			for p: Vector3 in by_bone[bone]:
				far.append(Vector2(p.y - middle.y, p.z - middle.z).length())
			far.sort()
			var radius: float = minf(far[far.size() * 2 / 5], (high - low) / 2)
			limbs.append([bone, Vector3(low + radius, middle.y, middle.z), Vector3(high - radius, middle.y, middle.z), radius])
	_thick[person] = limbs
	_skins[person] = all
	return all


func _note(who: String, what: String, depth: float, part: String, seconds: float) -> void:
	var kind := "hand" if "Hand" in part.get_slice(" >", 0) or "Finger" in part.get_slice(" >", 0) else "leg" if "Thigh" in part.get_slice(" >", 0) or "Calf" in part.get_slice(" >", 0) or "Foot" in part.get_slice(" >", 0) or "Toe" in part.get_slice(" >", 0) else "arm" if "arm" in part.get_slice(" >", 0).to_lower() else "body"
	var key := "%s %s in %s" % [who, kind, what]
	if not found.has(key):
		found[key] = {"depth": 0.0, "time": 0.0, "part": "", "seconds": 0.0, "first": _podium._time, "last": -1.0}
	if found[key].last != _podium._time:
		found[key].seconds += seconds
		found[key].last = _podium._time
	if depth > found[key].depth:
		found[key].merge({"depth": depth, "time": _podium._time, "part": part}, true)


static func _in_box(p: Vector3, half: Vector3) -> float:
	return minf(minf(half.x - absf(p.x), half.y - absf(p.y)), half.z - absf(p.z))


static func _in_round(p: Vector3, radius: float, low: float, high: float) -> float:
	return minf(radius - Vector2(p.x, p.z).length(), minf(p.y - low, high - p.y))


static func _in_cup(p: Vector3) -> float:
	const OUTLINE := [Vector2(0.11, 0.0), Vector2(0.11, 0.05), Vector2(0.05, 0.1), Vector2(0.032, 0.18), Vector2(0.06, 0.23), Vector2(0.12, 0.3), Vector2(0.155, 0.41), Vector2(0.17, 0.53)]
	if p.y < 0 or p.y > 0.53:
		return -1.0
	var k := 1
	while OUTLINE[k].y < p.y:
		k += 1
	var wide := lerpf(OUTLINE[k - 1].x, OUTLINE[k].x, inverse_lerp(OUTLINE[k - 1].y, OUTLINE[k].y, p.y))
	return wide - Vector2(p.x, p.z).length()


## The outline of the car from above, and its height along the way.
static func _in_car(p: Vector3) -> float:
	var wide := 0.93 - maxf(absf(p.x) - 1.7, 0) * 0.5
	return minf(minf(2.2 - absf(p.x), wide - absf(p.z)), (1.15 if absf(p.x) < 1.0 else 0.75) - p.y)


## Looks at this moment. `seconds` is how long it stands for.
func look(seconds: float) -> void:
	var crew := {"guest": _podium.guest, "official": _podium.official}
	for i in _podium.drivers.size():
		crew["driver %d" % (i + 1)] = _podium.drivers[i]
	for i in _podium._press.size():
		crew["press %d" % (i + 1)] = _podium._press[i]
	# name -> [inverse place, how deep a point is]
	var things := {
		"plinth": [Transform3D(Basis(), -Venue.PLINTH), func(p: Vector3) -> float: return _in_round(p, 0.215, 0, Venue.PLINTH_HIGH)],
		"cup": [_podium.cup.transform.affine_inverse(), _in_cup],
		"tray": [_podium._tray.transform.affine_inverse(), func(p: Vector3) -> float: return _in_box(p, Vector3(0.235, 0.014, 0.166))],
		# The tray is thin: how far something reaches over its edge at its height. Hands may, to take a medal.
		"tray's edge": [_podium._tray.transform.affine_inverse(), func(p: Vector3) -> float: return minf(0.235 - absf(p.x), 0.166 - absf(p.z)) if absf(p.y) < 0.014 else -1.0],
		"wall": [Transform3D(Basis(), Vector3(0, -2.1, 2.34)), func(p: Vector3) -> float: return _in_box(p, Vector3(3.7, 1.75, 0.05))],
	}
	for i in _podium.stage._tops.size():
		var area: Rect2 = _podium.stage._tops[i][0]
		var high: float = _podium.stage._tops[i][1]
		var middle := area.get_center()
		things["block %d" % i] = [Transform3D(Basis(), -Vector3(middle.x, high / 2, middle.y)), func(p: Vector3) -> float: return _in_box(p, Vector3(area.size.x / 2, high / 2, area.size.y / 2))]
	# Cars only for those on foot; the winner climbs out of one.
	for i in cars.size():
		things["car %d" % (i + 1)] = [(_podium.transform.affine_inverse() * cars[i].transform).affine_inverse(), _in_car]
	if _podium._hinge:
		for piece: MeshInstance3D in _podium._hinge.find_children("*", "MeshInstance3D", true, false):
			var box := piece.get_aabb()
			things["door"] = [(_podium.global_transform.affine_inverse() * piece.global_transform * Transform3D(Basis(), box.get_center())).affine_inverse(), func(p: Vector3) -> float: return _in_box(p, box.size / 2)]
	for side: float in [-1.0, 1.0]:
		var stand := Transform3D(Basis(Vector3.UP, -side * 0.32), Vector3(side * 4.75, 0, -1.84))
		for leg: float in [-0.8, 0.8]:
			things["screen leg %d %d" % [side, signf(leg)]] = [(stand * Transform3D(Basis(), Vector3(leg, 1, 0))).affine_inverse(), func(p: Vector3) -> float: return _in_box(p, Vector3(0.035, 1, 0.035))]
	for at: Vector3 in Podium.TELEVISIONS:
		things["television %.1f" % at.x] = [Transform3D(Basis(), at).affine_inverse(), func(p: Vector3) -> float: return _in_round(p, 0.36, 0, 1.75)]
	for i in _podium._lenses.size():
		things["lens %d" % (i + 1)] = [_podium._lenses[i].transform.affine_inverse(), func(p: Vector3) -> float: return maxf(_in_box(p, Vector3(0.07, 0.0475, 0.03)), _in_box(p - Vector3(0, 0.06, 0), Vector3(0.025, 0.0175, 0.025)))]
	for who: String in crew:
		var person: Actor = crew[who]
		for piece: Array in _skin(person):
			var pose := person.transform * person.bones.get_bone_global_pose(piece[0])
			var part := person.bones.get_bone_name(piece[0])
			for what: String in things:
				if "block" in what and ("Foot" in part or "Toe" in part):
					continue  # soles; the walk has its own test
				if what == "tray's edge" and (person == _podium.official or "Hand" in part or "Finger" in part):
					continue
				if ("car" in what or what == "door") and person.seat:
					continue
				if "block" in what:
					var area: Rect2 = (_podium.stage._tops[int(what)][0] as Rect2).grow(0.3)
					if pose.origin.y > _podium.stage._tops[int(what)][1] + 0.5 or not area.has_point(Vector2(pose.origin.x, pose.origin.z)):
						continue
				var local: Transform3D = (things[what][0] as Transform3D) * pose
				if not "block" in what and not "wall" in what and Vector2(local.origin.x, local.origin.z).length() > (3.2 if "car" in what or what == "door" else 1.0):
					continue
				var deepest := 0.0
				for p: Vector3 in local * (piece[1] as PackedVector3Array):
					deepest = maxf(deepest, things[what][1].call(p))
				if deepest > 0.004:
					_note(who, what, deepest, part, seconds)
			for whom: String in crew:
				var other: Actor = crew[whom]
				if other == person or other.position.distance_to(person.position) > 1.4:
					continue
				_skin(other)
				var points := pose * (piece[1] as PackedVector3Array)
				for limb: Array in _thick[other]:
					var place := other.transform * other.bones.get_bone_global_pose(limb[0])
					var a: Vector3 = place * limb[1]
					var b: Vector3 = place * limb[2]
					if points[0].distance_to((a + b) / 2) > 0.5:
						continue
					var deepest := 0.0
					for p in points:
						deepest = maxf(deepest, limb[3] - Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p))
					if deepest > 0.01:
						_note(who, whom, deepest, "%s > %s" % [part, other.bones.get_bone_name(limb[0])], seconds)
	# Things in things.
	for k in 40:
		var rim := _podium._tray.transform * Vector3(lerpf(-0.235, 0.235, (k % 8) / 7.0), 0, lerpf(-0.166, 0.166, (k / 8) / 4.0))
		for what: String in things:
			if not "tray" in what:
				var deep: float = things[what][1].call((things[what][0] as Transform3D) * rim)
				if deep > 0.004:
					_note("tray", what, deep, "", seconds)
