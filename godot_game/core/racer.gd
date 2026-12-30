class_name Racer
extends RefCounted
## One car in a race: where it is on the track, its splits, and optionally the AI driving it.

const HALF_WIDTH := 1.0
const PIVOT := 2.6  ## Radians a second at which a barrier turns a car that pushes against it.
const CORNER := Vector2(2.25, 0.97)  ## From the middle of the car to a corner of its bumpers.

var car := Vehicle.new()
var paint := Color.WHITE
var driver: Driver  ## Null while a person drives.
var distance := 0.0
var offset := 0.0
var splits_ms := PackedInt32Array()
var _wall := Vector2.ZERO  ## Direction of the barrier last touched.
var _leaning := 0.0  ## Seconds for which that touch still counts.
var name := ""
var crew := ""  ## Told in the introduction, with a line about the driver.
var about := ""
var person := "Male_Adult_17"  ## Who stands on the podium; see Crowd.PEOPLE.
var slot := 0  ## Place on the grid.
var remote := false  ## Driven on another phone; see heard().
var gone := false  ## That phone has not been heard of for a while.
var _told := {}  ## The last news about a remote car, carried forward in time.
var impact := 0.0  ## Hardest hit since the view last reset it.


func place(track: Track, s: float, side: float) -> void:
	distance = fposmod(s, track.length)
	offset = side
	car.position = track.point(s, side)
	car.yaw = track.at(s).z


## News from the phone that drives this car. Places are given along the road, so that a car which is
## carried forward between two messages follows the bends.
func heard(track: Track, news: Dictionary) -> void:
	var age := clampf(float(news.get("age", 0)), 0, 0.5)
	var fresh := _told.is_empty() or gone
	_told = {
		"s": fposmod(float(news.get("s", distance)) + float(news.get("v", 0)) * age, track.length),
		"o": clampf(float(news.get("o", offset)), -Track.HALF_WIDTH, Track.HALF_WIDTH),
		"v": clampf(float(news.get("v", 0)), -20, 150), "w": clampf(float(news.get("w", 0)), -60, 60),
		"a": wrapf(float(news.get("a", 0)), -PI, PI), "age": 0.0}
	car.steer = clampf(float(news.get("k", 0)), -1, 1)
	car.brake = clampf(float(news.get("b", 0)), 0, 1)
	car.throttle = clampf(float(news.get("g", 0)), 0, 1)
	# Gates passed, and the time at the last one.
	var gates := clampi(int(news.get("n", 0)), 0, 1000)
	if gates > splits_ms.size():
		splits_ms.resize(gates)
		splits_ms.fill(int(news.get("m", 0)))
	# After a gap the car is simply where it is now.
	if fresh or absf(track.gap(distance, _told.s)) > 25:
		distance = _told.s
		offset = _told.o
		car.yaw = track.at(distance).z + _told.a


## What another phone needs to draw this car.
func news(track: Track) -> Dictionary:
	var road := track.at(distance).z
	var v := car.velocity().rotated(-road)
	# Along the middle of the road a car on the outside of a bend is slower than its wheels.
	var along := v.x / maxf(1 - offset * track.curvature(distance), 0.3)
	return {
		"s": snappedf(distance, 0.01), "o": snappedf(offset, 0.01), "v": snappedf(along, 0.01), "w": snappedf(v.y, 0.01),
		"a": snappedf(angle_difference(road, car.yaw), 0.001), "k": snappedf(car.steer, 0.01),
		"b": car.brake, "g": car.throttle, "n": splits_ms.size(), "m": splits_ms[-1] if splits_ms else 0}


## Moves a remote car: ahead at its last known speed, and gently towards where it should be.
func _follow(track: Track, dt: float) -> void:
	if _told.is_empty():
		return
	_told.age += dt
	# Without news for a moment it rolls out instead of driving on for ever.
	var trust := clampf(1.6 - _told.age, 0, 1)
	_told.s = fposmod(_told.s + _told.v * trust * dt, track.length)
	_told.o = clampf(_told.o + _told.w * clampf(1 - _told.age * 3, 0, 1) * dt, -Track.HALF_WIDTH + HALF_WIDTH, Track.HALF_WIDTH - HALF_WIDTH)
	var near := minf(1, dt * 6)
	distance = fposmod(distance + _told.v * trust * dt + track.gap(distance, _told.s) * near, track.length)
	offset += (_told.o - offset) * near
	var road := track.at(distance).z
	car.yaw = wrapf(car.yaw + angle_difference(car.yaw, road + _told.a) * minf(1, dt * 9), -PI, PI)
	car.position = track.point(distance, offset)
	car.set_velocity(Vector2(_told.v * trust, 0).rotated(road))


## Moves the car, then keeps it between the barriers.
func step(track: Track, dt: float) -> void:
	if remote:
		_follow(track, dt)
		return
	car.step(dt)
	var where := track.locate(car.position, distance)
	distance = where.x
	offset = where.y
	_leaning -= dt
	if _leaning > 0:
		_slide_off(track.at(distance).z, dt)
	if absf(offset) < Track.HALF_WIDTH - CORNER.length():
		return
	# Every corner has to stay inside, or the nose of a slanting car would stick through the barrier.
	var over := absf(offset) + HALF_WIDTH - Track.HALF_WIDTH
	var at := distance
	for corner: Vector2 in [CORNER, CORNER * Vector2(1, -1), -CORNER, CORNER * Vector2(-1, 1)]:
		var spot := track.locate(car.position + corner.rotated(car.yaw), distance)
		if spot.y * offset > 0 and absf(spot.y) - Track.HALF_WIDTH > over:
			over = absf(spot.y) - Track.HALF_WIDTH
			at = spot.x
	if over > 0:
		var side := signf(offset)
		var wall := Vector2.from_angle(track.at(at).z + PI / 2) * side
		car.position -= wall * over
		offset -= side * over
		impact = maxf(impact, car.hit(wall))
		_wall = wall
		_leaning = 0.3


## Turns a car with its nose in the barrier along it, the way the player steers or else down the road,
## so that it can always drive on.
func _slide_off(road: float, dt: float) -> void:
	var into := car.heading().dot(_wall)
	if into <= 0.02 or car.throttle <= 0.0:
		return
	# To the side the nose already leans to, unless it is about square on or faces back down the road.
	var way := signf(_wall.dot(car.heading().orthogonal()))
	if into > 0.9 or absf(angle_difference(car.yaw, road)) > PI / 2:
		way = signf(car.steer) if absf(car.steer) > 0.02 else signf(angle_difference(car.yaw, road))
	var v := car.velocity()
	car.yaw = wrapf(car.yaw + way * minf(PIVOT * dt, asin(minf(into, 1.0))), -PI, PI)
	car.set_velocity(v)
