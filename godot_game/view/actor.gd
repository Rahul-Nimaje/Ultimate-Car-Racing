class_name Actor
extends Node3D
## A person who can really do things: walk on planned footprints, climb steps, reach for something, hold it
## and look at it. Recorded clips move the body; on top of that legs and arms are bent so that feet stay on
## their footprints and hands on what they hold. Places are given in the space of the parent; +Z is ahead.

const CLIPS := "res://assets/cast/clips.res"
const STRIDE := 0.62  ## Metres of an ordinary step.
const PACE := 0.5  ## Seconds of one.
const WIDTH := 0.095  ## Of a foot from the middle.
const LEFT := 0
const RIGHT := 1
const SIDES := ["L ", "R "]
const TRUNK := ["Root", "Pelvis", "Spine", "Spine1", "Spine2", "Neck", "Head"]
const PALM := Vector3(0.085, 0.035, 0)  ## The middle of the palm, from the wrist.
const BALL := 0.13  ## From below the ankle to where the foot bends.
const HEEL := 0.05
const BROAD := 2.4  ## The recorded smile is faint; from the stands it has to be broad.


## What a hand should do. `weight` 0 leaves it to the clip, 1 puts the palm exactly there.
class Grip:
	var weight := 0.0
	var at := Vector3.ZERO  ## Middle of the palm.
	var fingers := Vector3.FORWARD  ## Where the fingers point.
	var palm := Vector3.DOWN  ## Where the palm faces.
	var curl := 0.3  ## 0 flat, 1 a fist.


var who: String
var ground := Callable()  ## Height of the floor at a place; flat when missing.
var grips: Array[Grip] = [Grip.new(), Grip.new()]
var lean := 0.0  ## Bow, in radians.
var twist := 0.0  ## Turn of the upper body to the left, in radians.
var gaze := Vector3.INF  ## A place to look at, or INF to look ahead.
var smile := 0.0
var jaw := 0.0
var seat: Dictionary = {}  ## While getting out of a car: at, yaw, feet: [Transform2-like {at, yaw}] x2.
var heading := 0.0
var palms: Array[Transform3D] = [Transform3D(), Transform3D()]  ## Of the last picture: middle of the palms.
var soles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  ## Of the last picture: below the ankles.
var short := 0.0  ## How far a hand missed its place because the arm is too short.
var planted: Array[bool] = [true, true]
var bones: Skeleton3D
var body: MeshInstance3D

var _player := AnimationPlayer.new()
var _index := {}
var _rest: Array[Transform3D] = []  ## In the space of the body.
var _now := {}  ## Poses of this picture in the space of the body.
var _prefix: String
var _raise := 0.0  ## This body's hips compared with the clips'.
var _length := {}
var _roll := [0.0, 0.0]
var _contact := [0.0, 0.5]  ## When in the walking clip each foot lands.
var _feet: Array = [[], []]  ## Footprints: at, yaw, from, to.
var _way: Array = []  ## Where the body is after each step: time, at, yaw.
var _clock := 0.0
var _until := 0.0
var _walking := false
var _phase := 0.0
var _moving := PackedInt32Array()  ## Bones that the clips move.
var _last: Array[Quaternion] = []  ## What the clips made of them in the last picture.
var _last_hips := Vector3.ZERO
var _old: Array[Quaternion] = []  ## The same when the clip changed; the new one takes over from there.
var _old_hips := Vector3.ZERO
var _faded := 1.0
var _fade := 1.0
var _calm := "idle_neutral_01"
var _seen := Vector3(0, 0, 1)
var _blink := 1.0
var _shapes := {}


func _init(person: String) -> void:
	who = person
	_prefix = "f_" if "Female" in person else "m_"
	var scene: Node3D = (load("res://assets/cast/%s.scn" % person) as PackedScene).instantiate()
	add_child(scene)
	bones = scene.get_node("Bones")
	body = bones.get_node("Body")
	body.lod_bias = 1.5
	for i in bones.get_bone_count():
		_index[bones.get_bone_name(i)] = i
		_rest.append(bones.get_bone_global_rest(i))
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	scene.add_child(_player)
	var clips: AnimationLibrary = load(CLIPS)
	_player.add_animation_library("", clips)
	var idle := clips.get_animation(_prefix + _calm)
	var hips: Vector3 = idle.track_get_key_value(idle.find_track("Bones:Root", Animation.TYPE_POSITION_3D), 0)
	_raise = _rest[0].origin.y - hips.y
	for side in 2:
		for limb: Array in [["Thigh", "Calf", "Foot"], ["UpperArm", "Forearm", "Hand"]]:
			_length[SIDES[side] + limb[0]] = _at(side, limb[0]).origin.distance_to(_at(side, limb[1]).origin)
			_length[SIDES[side] + limb[1]] = _at(side, limb[1]).origin.distance_to(_at(side, limb[2]).origin)
		_roll[side] = _twist_of(_at(side, "Forearm").basis, _at(side, "Hand").basis)
	for i in body.mesh.get_blend_shape_count():
		_shapes[body.mesh.get_blend_shape_name(i)] = 0.0
	_player.play(_prefix + _calm)
	_player.advance(randf() * 3)
	for bone in bones.get_bone_count():
		if bones.get_bone_name(bone) in TRUNK or bones.get_bone_name(bone).substr(0, 2) in SIDES:
			_moving.append(bone)
	_keep()
	_find_contacts()


func _at(side: int, part: String) -> Transform3D:
	return _rest[_index[SIDES[side] + part]]


## The moment in the walking clip at which each foot is furthest ahead.
func _find_contacts() -> void:
	var clip := _player.get_animation(_prefix + "walk_neutral")
	var best := [-INF, -INF]
	for k in 40:
		var time := clip.length * k / 40.0
		for side in 2:
			# Only the thigh matters for this, and the bones above it hardly turn.
			var t := clip.find_track("Bones:%sThigh" % SIDES[side], Animation.TYPE_ROTATION_3D)
			var spine := _rest[_index["Spine"]].basis
			var down := spine * Basis(clip.rotation_track_interpolate(t, time)) * Vector3.RIGHT
			if down.z > best[side]:
				best[side] = down.z
				_contact[side] = time


## Height of the shoulders when standing.
func shoulders() -> float:
	return _at(LEFT, "UpperArm").origin.y


## From the shoulder to the middle of the palm.
func arm() -> float:
	return _length["L UpperArm"] + _length["L Forearm"] + PALM.x


## How far the front of the body stands out ahead of the upper back bone, `height` metres above that bone.
func depth(height: float) -> float:
	var back := _rest[_index["Spine2"]].origin
	var most := 0.08
	for i in body.mesh.get_surface_count():
		for p: Vector3 in _points(i):
			if absf(p.x) < 0.07 and absf(p.y - back.y - height) < 0.035:
				most = maxf(most, p.z - back.z)
	return most


## Corners of a surface as they are when the body stands straight.
func _points(surface: int) -> PackedVector3Array:
	var points: PackedVector3Array = body.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	var skin := body.skin
	# In the resting pose every bone moves the skin alike, so one of them tells how the mesh lies.
	var bone := bones.find_bone(skin.get_bind_name(0))
	return (_rest[bone] * skin.get_bind_pose(0)) * points


# ---------------------------------------------------------------- walking

static func ahead(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))


static func aside(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0, -sin(yaw))


static func yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)


func _floor(at: Vector3) -> Vector3:
	return Vector3(at.x, ground.call(at) if ground.is_valid() else 0.0, at.z)


func stand(at: Vector3, yaw: float) -> void:
	heading = yaw
	_clock = 0
	_until = 0
	_walking = false
	for side in 2:
		_feet[side] = [{"at": _floor(at + aside(yaw) * WIDTH * _sign(side)), "yaw": yaw, "from": -9.0, "to": -9.0}]
	position = (_feet[0][0].at + _feet[1][0].at) / 2
	rotation.y = yaw
	_way = [{"time": 0.0, "at": position, "yaw": yaw}]


static func _sign(side: int) -> float:
	return 1.0 if side == LEFT else -1.0


func is_walking() -> bool:
	return _walking


## Walks along these corners and ends looking towards `face`. Returns the seconds this takes.
func walk(corners: Array[Vector3], face: float, pace := PACE) -> float:
	seat = {}
	var from := position
	var start: Array = [_feet[0][-1], _feet[1][-1]]
	for side in 2:
		_feet[side] = [{"at": start[side].at, "yaw": start[side].yaw, "from": -9.0, "to": -9.0}]
	_clock = 0
	_way = [{"time": 0.0, "at": from, "yaw": heading}]
	var line := Curve2D.new()
	for p in _round_off([from] + corners):
		line.add_point(Vector2(p.x, p.z))
	var length := line.get_baked_length()
	var place := func(s: float) -> Vector3:
		var p := line.sample_baked(clampf(s, 0, length))
		return Vector3(p.x, 0, p.y)
	var towards := func(s: float) -> float: return yaw_to(place.call(s - 0.12), place.call(s + 0.12))
	var side := LEFT
	var yaw := heading
	if length > 0.25:
		var turn := angle_difference(yaw, towards.call(0.12))
		side = LEFT if turn > 0 else RIGHT
		if absf(turn) > 0.9:
			side = _pivot(from, yaw, turn * 0.8, side)
			yaw += turn * 0.8
		for s: float in _landings(length, place):
			yaw = towards.call(s)
			_step(side, place.call(s) + aside(yaw) * WIDTH * _sign(side), yaw, pace * (1.2 if _way.size() == 1 else 1.0))
			side = 1 - side
	elif length > 0.03:
		side = LEFT if (corners[-1] - from).dot(aside(yaw)) > 0 else RIGHT
	var rest := angle_difference(yaw, face)
	if length > 0.25 and rest * _sign(side) < 0 and absf(rest) > 0.9:
		pass  # crossing the feet for one step is what people do
	_pivot(corners[-1], yaw, rest, side)
	_until = _way[-1].time
	_walking = true
	_phase = _contact[1 - side]
	_change("walk_neutral", 0.3)
	_player.seek(_phase)
	return _until


## Turns on the spot, both feet one after the other. Returns the foot whose turn is next.
func _pivot(at: Vector3, yaw: float, turn: float, side: int) -> int:
	var rounds := maxi(1, ceili(absf(turn) / 1.25))
	for i in rounds:
		yaw += turn / rounds
		for k in 2:
			_step(side, at + aside(yaw) * WIDTH * _sign(side), yaw, 0.4)
			side = 1 - side
	return side


func _step(side: int, at: Vector3, yaw: float, seconds: float) -> void:
	var landing := _floor(at)
	var last: Dictionary = _feet[side][-1]
	if absf(landing.y - last.at.y) > 0.05:
		seconds = maxf(seconds, 0.56)
	var from: float = _way[-1].time
	_feet[side].append({"at": landing, "yaw": yaw, "from": from + 0.05, "to": from + seconds})
	var other: Dictionary = _feet[1 - side][-1]
	_way.append({"time": from + seconds, "at": (landing + other.at) / 2, "yaw": yaw + angle_difference(yaw, other.yaw) / 2})


func _round_off(corners: Array) -> Array:
	for turn in 3:
		var smooth := [corners[0]]
		for i in corners.size() - 1:
			var a: Vector3 = corners[i]
			var b: Vector3 = corners[i + 1]
			if i > 0:
				smooth.append(a.lerp(b, 0.25))
			if i < corners.size() - 2:
				smooth.append(a.lerp(b, 0.75))
		smooth.append(corners[-1])
		corners = smooth
	return corners


## Where along the way feet come down: in the middle of narrow steps, clear of every edge, evenly between.
func _landings(length: float, place: Callable) -> Array[float]:
	var edges: Array[float] = []
	var height := _floor(place.call(0.0)).y
	var s := 0.0
	while s < length:
		s += 0.02
		var here := _floor(place.call(s)).y
		if absf(here - height) > 0.03:
			edges.append(s - 0.01)
		height = here
	var fixed: Array[float] = [0.0]
	for i in edges.size():
		var before := edges[i] - (edges[i - 1] if i > 0 else 0.0)
		if before > 0.55:
			fixed.append(edges[i] - 0.2)
		var after := (edges[i + 1] if i < edges.size() - 1 else length) - edges[i]
		if after <= 0.55 and i < edges.size() - 1:
			fixed.append(edges[i] + after / 2)
		elif after > 0.4:
			fixed.append(edges[i] + 0.2)
	if length - fixed[-1] > 0.12:
		fixed.append(length)
	else:
		fixed[-1] = length
	var all: Array[float] = []
	for i in fixed.size() - 1:
		var parts := maxi(1, ceili((fixed[i + 1] - fixed[i]) / STRIDE - 0.12))
		for k in parts:
			all.append(lerpf(fixed[i], fixed[i + 1], float(k + 1) / parts))
	return all


# ---------------------------------------------------------------- one picture

## Fades to another clip.
func act(clip: String, fade := 0.8) -> void:
	_calm = clip
	if not _walking:
		_change(clip, fade)


## The next clip takes over from the pose of this moment, also in the middle of another change. (The player's own
## fading jumps when it is interrupted.)
func _change(clip: String, fade: float) -> void:
	_player.play(_prefix + clip, 0)
	_old = _last.duplicate()
	_old_hips = _last_hips
	_faded = 0
	_fade = maxf(fade, 0.001)


func _keep() -> void:
	_last.resize(_moving.size())
	for i in _moving.size():
		_last[i] = bones.get_bone_pose_rotation(_moving[i])
	_last_hips = bones.get_bone_pose_position(0)


func _blend(delta: float) -> void:
	_faded = minf(_faded + delta / _fade, 1)
	if _faded < 1:
		var u := smoothstep(0, 1, _faded)
		for i in _moving.size():
			bones.set_bone_pose_rotation(_moving[i], _old[i].slerp(bones.get_bone_pose_rotation(_moving[i]), u))
		bones.set_bone_pose_position(0, _old_hips.lerp(bones.get_bone_pose_position(0), u))
	_keep()


func hold(side: int, at: Vector3, fingers: Vector3, palm: Vector3, curl := 0.4, weight := 1.0) -> void:
	var grip := grips[side]
	grip.at = at
	grip.fingers = fingers
	grip.palm = palm
	grip.curl = curl
	grip.weight = weight


func let_go() -> void:
	for grip in grips:
		grip.weight = 0


func step(delta: float) -> void:
	_clock += delta
	var ankles: Array[Transform3D] = [Transform3D(), Transform3D()]
	if seat:
		position = seat.at
		heading = seat.yaw
	elif _walking:
		_move()
	rotation.y = heading
	var inverse := transform.affine_inverse()
	for side in 2:
		ankles[side] = inverse * _ankle(side)
	if _walking:
		var along := _along_clip()
		var clip := _player.get_animation(_prefix + "walk_neutral")
		_player.advance(fposmod(along - _phase, clip.length))
		_phase = along
		if _clock >= _until:
			_walking = false
			_change(_calm, 0.5)
	else:
		_player.advance(delta)
	_blend(delta)
	_bend(ankles, inverse, delta)
	_face(delta)


func _move() -> void:
	var k := 1
	while k < _way.size() - 1 and _way[k].time < _clock:
		k += 1
	var a: Dictionary = _way[k - 1]
	var b: Dictionary = _way[k]
	var before: Dictionary = _way[k - 2] if k > 1 else a
	var after: Dictionary = _way[k + 1] if k < _way.size() - 1 else b
	var span: float = b.time - a.time
	var u := clampf((_clock - a.time) / span, 0, 1)
	# Through every place with a steady speed, starting and ending at rest.
	var leave: Vector3 = (b.at - before.at) / (b.time - before.time) * span if k > 1 else Vector3.ZERO
	var arrive: Vector3 = (after.at - a.at) / (after.time - a.time) * span if k < _way.size() - 1 else Vector3.ZERO
	var u2 := u * u
	var u3 := u2 * u
	position = a.at * (2 * u3 - 3 * u2 + 1) + leave * (u3 - 2 * u2 + u) + b.at * (3 * u2 - 2 * u3) + arrive * (u3 - u2)
	heading = a.yaw + angle_difference(a.yaw, b.yaw) * smoothstep(0, 1, u)


## The time in the walking clip that fits the present step.
func _along_clip() -> float:
	var clip := _player.get_animation(_prefix + "walk_neutral")
	for side in 2:
		for i in range(1, _feet[side].size()):
			var stride: Dictionary = _feet[side][i]
			var start: float = stride.from - 0.05
			if _clock >= start and _clock <= stride.to:
				var from: float = _contact[1 - side]
				return fposmod(from + fposmod(_contact[side] - from, clip.length) * (_clock - start) / (stride.to - start), clip.length)
	return _phase


## Where this ankle belongs now, in the space of the parent.
func _ankle(side: int) -> Transform3D:
	var at: Vector3
	var yaw: float
	var pitch := 0.0  # heel up
	planted[side] = true
	if seat:
		at = seat.feet[side].at
		yaw = seat.feet[side].yaw
		pitch = seat.feet[side].get("pitch", 0.0)
	else:
		var i := 0
		while i < _feet[side].size() - 1 and _feet[side][i + 1].from <= _clock:
			i += 1
		var to: Dictionary = _feet[side][i]
		at = to.at
		yaw = to.yaw
		var toes := func(step_to: Dictionary, step_from: Dictionary) -> float:
			return clampf(step_from.at.distance_to(step_to.at) / 1.2, 0, 1)
		if _clock < to.to and i > 0:
			planted[side] = false
			var from: Dictionary = _feet[side][i - 1]
			var u: float = (_clock - to.from) / (to.to - to.from)
			var far: float = toes.call(to, from)
			var rise: float = to.at.y - from.at.y
			var flat := smoothstep(0.0, 1.0, u)
			at = from.at.lerp(to.at, flat)
			# Up before the edge of a step, and down only after it.
			var height := smoothstep(0.0, 0.55, u) if rise > 0 else smoothstep(0.45, 1.0, u)
			at.y = from.at.y + rise * height + sin(PI * u) * (0.035 + 0.05 * far + 0.25 * absf(rise))
			yaw = from.yaw + angle_difference(from.yaw, to.yaw) * flat
			pitch = lerpf(0.55 * far, -0.22 * far, smoothstep(0.0, 0.85, u))
		elif i > 0 and _clock < to.to + 0.14:
			pitch = -0.22 * toes.call(to, _feet[side][i - 1]) * (1 - (_clock - to.to) / 0.14)
		if i < _feet[side].size() - 1:
			var next: Dictionary = _feet[side][i + 1]
			if _clock > next.from - 0.2 and _clock <= next.from:
				pitch += 0.55 * toes.call(next, to) * smoothstep(next.from - 0.2, next.from, _clock)
	soles[side] = at
	var flat_ankle := _at(side, "Foot").origin.y
	var pivot := ahead(yaw) * (BALL if pitch > 0 else -HEEL)
	var turn := Basis(aside(yaw), pitch)
	return Transform3D(turn * Basis(Vector3.UP, yaw) * _at(side, "Foot").basis, at + pivot + turn * (Vector3(0, flat_ankle, 0) - pivot))


func _local(bone: int) -> Transform3D:
	return bones.get_bone_pose(bone)


## Turns a bone so that it points as given in the space of the body.
func _turn(bone: int, pose: Transform3D) -> void:
	_now[bone] = pose
	var parent := bones.get_bone_parent(bone)
	bones.set_bone_pose_rotation(bone, ((_now[parent] as Transform3D).basis.inverse() * pose.basis).get_rotation_quaternion())


func _follow(bone: int) -> Transform3D:
	var parent := bones.get_bone_parent(bone)
	var pose: Transform3D = _now[parent] * _local(bone) if parent >= 0 else _local(bone)
	_now[bone] = pose
	return pose


func _bend(ankles: Array[Transform3D], inverse: Transform3D, delta: float) -> void:
	_now.clear()
	var root := _local(0)
	root.origin.y += _raise
	_now[0] = root
	_follow(_index["Pelvis"])
	_follow(_index["Spine"])
	# The hips sink as far as the legs need.
	var drop := 0.0
	for side in 2:
		var hip := _follow(_index[SIDES[side] + "Thigh"]).origin
		var far := Vector2(hip.x - ankles[side].origin.x, hip.z - ankles[side].origin.z).length()
		var reach: float = (_length[SIDES[side] + "Thigh"] + _length[SIDES[side] + "Calf"]) * 0.992
		drop = maxf(drop, hip.y - ankles[side].origin.y - sqrt(maxf(reach * reach - far * far, 0.01)))
	if seat:
		drop = 0  # the seat carries the body
	for bone: int in _now:
		_now[bone].origin.y -= drop
	root.origin.y -= drop
	bones.set_bone_pose_position(0, root.origin)
	for side in 2:
		_limb(side, ["Thigh", "Calf", "Foot"], ankles[side], (ankles[side].basis * _at(side, "Foot").basis.inverse() * Vector3(0.12 * _sign(side), 0, 1)), 1.0)
		var toe: int = _index[SIDES[side] + "Toe0"]
		_now[_index[SIDES[side] + "Foot"]] = ankles[side]
		var level := ankles[side].basis * _at(side, "Foot").basis.inverse()
		var forward := level * Vector3.BACK
		var yaw := atan2(forward.x, forward.z)
		_turn(toe, Transform3D((Basis(Vector3.UP, yaw) if forward.y < 0 else level) * _rest[toe].basis, Vector3.ZERO))
	# Bowing and turning, shared by two parts of the back.
	for bone: String in ["Spine1", "Spine2"]:
		var pose := _follow(_index[bone])
		pose.basis = Basis(Vector3.UP, twist / 2) * Basis(Vector3.RIGHT, lean / 2) * pose.basis
		_turn(_index[bone], pose)
	_follow(_index["Neck"])
	_look(inverse, delta)
	short = 0
	for side in 2:
		_arm(side, inverse)


func _look(inverse: Transform3D, delta: float) -> void:
	var head: int = _index["Head"]
	var pose := _follow(head)
	var face := pose.basis * _rest[head].basis.inverse() * Vector3.BACK
	var want := face
	if gaze.is_finite():
		want = (inverse * gaze - pose.origin - Vector3(0, 0.08, 0)).normalized()
		var yaw := clampf(atan2(want.x, want.z), twist - 1.15, twist + 1.15)
		var pitch := clampf(asin(clampf(want.y, -1, 1)), -0.75, 0.6)
		want = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	_seen = _seen.slerp(want, 1 - exp(-delta * 5.5)).normalized() if _seen.dot(want) > -0.9 else want
	pose.basis = Basis(Quaternion(face, _seen)) * pose.basis
	_turn(head, pose)


func _arm(side: int, inverse: Transform3D) -> void:
	var grip := grips[side]
	var clavicle: int = _index[SIDES[side] + "Clavicle"]
	var shoulder := _follow(clavicle)
	var parts := ["UpperArm", "Forearm", "Hand"]
	var hand: int = _index[SIDES[side] + "Hand"]
	if grip.weight > 0:
		var x := (inverse.basis * grip.fingers).normalized()
		var y := inverse.basis * grip.palm
		y = (y - x * y.dot(x)).normalized()
		var turned := Basis(x, y, x.cross(y))
		var target := Transform3D(turned, inverse * grip.at - turned * PALM)
		# Reaching up lifts the shoulder too.
		var arm := (target.origin - shoulder.origin).normalized()
		var up := clampf(arm.y, 0, 1) * 0.45 * grip.weight
		if up > 0:
			shoulder.basis = Basis(Vector3.BACK, up * _sign(side)) * shoulder.basis
			_turn(clavicle, shoulder)
		for part: String in parts:
			_follow(_index[SIDES[side] + part])
		var recorded: Transform3D = _now[hand]
		var aim := Transform3D(Basis(recorded.basis.get_rotation_quaternion().slerp(turned.get_rotation_quaternion(), grip.weight)), recorded.origin.lerp(target.origin, grip.weight))
		var elbow: Vector3 = _now[_index[SIDES[side] + "Forearm"]].origin - _now[_index[SIDES[side] + "UpperArm"]].origin
		_limb(side, parts, aim, elbow.normalized().lerp(Vector3(0.55 * _sign(side), -1, -0.35), grip.weight), minf(grip.weight * 4, 1))
		_fingers(side, grip)
		if grip.weight >= 1:
			short = maxf(short, (_now[hand] as Transform3D).origin.distance_to(target.origin))
	else:
		for part: String in parts:
			_follow(_index[SIDES[side] + part])
	var wrist: Transform3D = _now[hand]
	palms[side] = transform * Transform3D(wrist.basis, wrist * PALM)


func _fingers(side: int, grip: Grip) -> void:
	for finger in 5:
		for joint in 3:
			var bone: int = _index["%sFinger%d%s" % [SIDES[side], finger, ["", "1", "2"][joint]]]
			var bent := bones.get_bone_rest(bone).basis.get_rotation_quaternion()
			if finger > 0:
				bent *= Quaternion(Vector3.BACK, grip.curl * [1.25, 1.35, 0.8][joint])
			elif joint == 0:
				bent *= Quaternion(Vector3.UP, grip.curl * 0.55 * _sign(side))
			else:
				bent *= Quaternion(Vector3.BACK, grip.curl * 0.6)
			bones.set_bone_pose_rotation(bone, bones.get_bone_pose_rotation(bone).slerp(bent, grip.weight))


## Roll of the second about the long axis of the first.
static func _twist_of(first: Basis, second: Basis) -> float:
	var q := (first.inverse() * second).get_rotation_quaternion()
	return wrapf(2 * atan2(q.x, q.w), -PI, PI)


## Bends one arm or leg so that its end comes to `target`, with the knee or elbow towards `pole`.
func _limb(side: int, parts: Array, target: Transform3D, pole: Vector3, weight: float) -> void:
	var upper: int = _index[SIDES[side] + parts[0]]
	var middle: int = _index[SIDES[side] + parts[1]]
	var end: int = _index[SIDES[side] + parts[2]]
	var a: float = _length[SIDES[side] + parts[0]]
	var b: float = _length[SIDES[side] + parts[1]]
	var origin: Vector3 = (_now[upper] as Transform3D).origin if _now.has(upper) else _follow(upper).origin
	var way := target.origin - origin
	var far := clampf(way.length(), absf(a - b) + 0.02, (a + b) * 0.998)
	way = way.normalized()
	pole = (pole - way * pole.dot(way)).normalized()
	var along := (a * a + far * far - b * b) / (2 * a * far)
	var joint := origin + (way * along + pole * sqrt(maxf(1 - along * along, 0))) * a
	var tip := origin + way * far
	var hinge := -(joint - origin).cross(tip - joint).normalized()  # local Z of both bones
	var x := (joint - origin).normalized()
	var first := Basis(x, hinge.cross(x), hinge)
	x = (tip - joint).normalized()
	var second := Basis(x, hinge.cross(x), hinge)
	if parts[2] == "Hand":
		# The forearm shares the turn of the wrist.
		second = Basis(x, wrapf(_twist_of(second, target.basis) - _roll[side], -PI, PI) * 0.6) * second
	if weight < 1:
		var was: Transform3D = _now[upper]
		var next: Transform3D = _now[middle]
		first = Basis(was.basis.get_rotation_quaternion().slerp(first.get_rotation_quaternion(), weight))
		second = Basis(next.basis.get_rotation_quaternion().slerp(second.get_rotation_quaternion(), weight))
		joint = origin + first.x * a
		tip = joint + second.x * b
	_turn(upper, Transform3D(first, origin))
	_turn(middle, Transform3D(second, joint))
	_turn(end, Transform3D(target.basis, tip))


# ---------------------------------------------------------------- face

func _face(delta: float) -> void:
	_blink -= delta
	if _blink < -0.16:
		_blink = randf_range(1.6, 4.5)
	var shut := sin(clampf(-_blink / 0.16, 0, 1) * PI)
	_shape("blink_l", shut)
	_shape("blink_r", shut)
	var pull := 1 - exp(-delta * 4)
	for side: String in ["l", "r"]:
		_shape("smile_" + side, lerpf(_shapes["smile_" + side], smile * BROAD, pull))
		_shape("squint_" + side, _shapes["smile_" + side] * 0.4)
	_shape("jaw", lerpf(_shapes.jaw, jaw, pull))
	_shape("brows", _shapes.jaw * 0.8)


func _shape(label: String, value: float) -> void:
	if absf(_shapes[label] - value) > 0.004:
		_shapes[label] = value
		body.set_blend_shape_value(body.find_blend_shape_by_name(label), value)


## How much the face smiles now.
func mood() -> float:
	return _shapes.smile_l / BROAD


## A place on the body, in the space of the parent. For a necklace or a hug.
func part(bone: String, offset := Vector3.ZERO) -> Vector3:
	var pose: Transform3D = _now[_index[bone]]
	return transform * (pose.origin + pose.basis * _rest[_index[bone]].basis.inverse() * offset)


## The same as a turned frame: X to the left, Y up, Z ahead when standing straight.
func frame(bone: String) -> Transform3D:
	var pose: Transform3D = _now[_index[bone]]
	return transform * Transform3D(pose.basis * _rest[_index[bone]].basis.inverse(), pose.origin)
