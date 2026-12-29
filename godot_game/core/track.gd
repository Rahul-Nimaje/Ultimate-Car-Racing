class_name Track
extends RefCounted
## Harbor Loop: a closed city circuit of straights and 90 degree corners.
## Everything about its shape derives from LAYOUT. Lap and checkpoint counts come from the backend.

const HALF_WIDTH := 9.0

## Positive: straight length. Vector2(radius, side): corner, side +1 right or -1 left.
const LAYOUT: Array = [
	320.0, Vector2(50, 1),
	60.0, Vector2(35, -1),
	80.0, Vector2(40, 1),
	140.0, Vector2(60, 1),
	160.0, Vector2(30, 1),
	50.0, Vector2(30, -1),
	320.0, Vector2(70, 1),
	160.0, Vector2(45, 1),
	100.0,
]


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


var length := 0.0
var segments: Array[Segment] = []


func _init() -> void:
	var at_pose := Vector3.ZERO
	for piece: Variant in LAYOUT:
		var s := Segment.new()
		s.start = length
		s.origin = Vector2(at_pose.x, at_pose.y)
		s.yaw = at_pose.z
		if piece is Vector2:
			s.curvature = piece.y / piece.x
			s.length = piece.x * PI / 2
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
