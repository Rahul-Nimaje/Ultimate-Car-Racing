class_name Track
extends RefCounted
## A closed city circuit of straights and corners. Everything about its shape derives from its layout in ALL.
## Lap and checkpoint counts come from the backend. To add a track: ALL here, City.PLACES, the `races` table,
## and tracks.dart in the app; tests/maps_test.gd checks that they fit together.

const HALF_WIDTH := 9.0

const USUAL := "harbor_loop"
## By race id. Number: straight length. Vector2(radius, turn): corner in quarter turns, positive right.
## The first 90 m and the last 55 m are straight, because the start stands there.
const ALL := {
	"harbor_loop": {"name": "Harbor Loop", "layout": [
		320.0, Vector2(50, 1),
		60.0, Vector2(35, -1),
		80.0, Vector2(40, 1),
		140.0, Vector2(60, 1),
		160.0, Vector2(30, 1),
		50.0, Vector2(30, -1),
		320.0, Vector2(70, 1),
		160.0, Vector2(45, 1),
		100.0,
	]},
	# Fast: wide bends between towers.
	"skyline_ring": {"name": "Skyline Ring", "layout": [
		330.0, Vector2(90, 1),
		120.0, Vector2(110, 0.5),
		150.0, Vector2(110, 0.5),
		32.157, Vector2(80, 0.5),
		90.0, Vector2(80, -0.5),
		120.0, Vector2(75, 1),
		150.563, Vector2(90, 1),
		110.0,
	]},
	# Short and tight, between low houses.
	"old_town": {"name": "Old Town", "layout": [
		190.0, Vector2(28, 1),
		95.0, Vector2(28, -1),
		40.0, Vector2(28, 1),
		70.0, Vector2(26, 1),
		316.494, Vector2(26, -1),
		50.0, Vector2(26, 1),
		60.0, Vector2(28, 1),
		205.0, Vector2(32, 0.5),
		35.0, Vector2(32, -0.5),
		43.996, Vector2(30, 1),
		95.0,
	]},
	# Long, with a bit of everything and a river on one side.
	"riverside": {"name": "Riverside", "layout": [
		400.0, Vector2(80, 1),
		90.0, Vector2(45, -1),
		120.0, Vector2(45, 1),
		130.0, Vector2(70, 1),
		150.0, Vector2(35, 1),
		90.0, Vector2(35, -1),
		60.0, Vector2(35, -1),
		90.0, Vector2(35, 1),
		351.716, Vector2(40, 0.5),
		60.0, Vector2(60, 0.5),
		303.431, Vector2(60, 1),
		110.0,
	]},
}


class Segment:
	var start: float
	var length: float
	var origin: Vector2
	var yaw: float
	var curvature: float  ## Signed 1/radius, positive right.

	## Centre line pose at a distance into the segment, as (x, y, yaw).
	func pose(d: float) -> Vector3:
		if curvature == 0.0:
			var p := origin + Vector2.from_angle(yaw) * d
			return Vector3(p.x, p.y, yaw)
		var angle := yaw + d * curvature
		var q := _centre() - Vector2.from_angle(angle + PI / 2) / curvature
		return Vector3(q.x, q.y, angle)

	## Distance into the segment nearest to a point.
	func nearest(q: Vector2) -> float:
		if curvature == 0.0:
			return clampf((q - origin).dot(Vector2.from_angle(yaw)), 0.0, length)
		var radial := (_centre() - q) * signf(curvature)
		var turned := angle_difference(yaw + PI / 2, radial.angle())
		return clampf(turned / curvature, 0.0, length)

	func _centre() -> Vector2:
		return origin + Vector2.from_angle(yaw + PI / 2) / curvature


var id: String
var name: String
var length := 0.0
var segments: Array[Segment] = []


func _init(p_id := USUAL) -> void:
	id = p_id if ALL.has(p_id) else USUAL
	name = ALL[id].name
	var at_pose := Vector3.ZERO
	for piece: Variant in ALL[id].layout:
		var s := Segment.new()
		s.start = length
		s.origin = Vector2(at_pose.x, at_pose.y)
		s.yaw = at_pose.z
		if piece is Vector2:
			s.curvature = signf(piece.y) / piece.x
			s.length = piece.x * PI / 2 * absf(piece.y)
		else:
			s.length = piece
		at_pose = s.pose(s.length)
		length += s.length
		segments.append(s)


func index_at(s: float) -> int:
	s = fposmod(s, length)
	for i in segments.size():
		if s < segments[i].start + segments[i].length:
			return i
	return segments.size() - 1


## Centre line pose as (x, y, yaw); distances wrap round the loop.
func at(s: float) -> Vector3:
	var seg := segments[index_at(s)]
	return seg.pose(fposmod(s, length) - seg.start)


## World-plane point `side` metres right of the centre line.
func point(s: float, side := 0.0) -> Vector2:
	var p := at(s)
	return Vector2(p.x, p.y) + Vector2.from_angle(p.z + PI / 2) * side


func curvature(s: float) -> float:
	return segments[index_at(s)].curvature


## Finds (distance, offset to the right) for a point, looking only near a known distance.
func locate(q: Vector2, near: float) -> Vector2:
	var middle := index_at(near)
	var best := Vector2.ZERO
	var best_gap := INF
	for i in range(middle - 1, middle + 2):
		var seg := segments[posmod(i, segments.size())]
		var d := seg.nearest(q)
		var p := seg.pose(d)
		var offset := q - Vector2(p.x, p.y)
		if offset.length_squared() < best_gap:
			best_gap = offset.length_squared()
			best = Vector2(fposmod(seg.start + d, length), offset.dot(Vector2.from_angle(p.z + PI / 2)))
	return best


## Signed shortest way round the loop from one distance to another.
func gap(from: float, to: float) -> float:
	return wrapf(to - from, -length / 2, length / 2)
