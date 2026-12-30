class_name Race
extends RefCounted
## Rules and fixed-step simulation: countdown, ordered checkpoints, splits, contact, positions.

enum State { COUNTDOWN, RACING, FINISHED }

const DT := 1.0 / 120.0
const COUNTDOWN := 3.0
const GRID_GAP := 4.0  ## Metres between the middles of two cars at the start.

var track: Track
var laps: int
var per_lap: int
var racers: Array[Racer] = []
var traffic: Array[Traffic] = []  ## Cars that are not in the race.
var everyone: Array[Racer] = []  ## Both, for whoever must not hit them.
var player: Racer
var countdown := COUNTDOWN
var time := 0.0
var leftover := 0.0  ## Unsimulated time, for smooth drawing.
var _tick := 0


func _init(p_laps := 2, p_per_lap := 8, map := Track.USUAL) -> void:
	track = Track.new(map)
	laps = p_laps
	per_lap = p_per_lap


## Adds a car on the grid. All start in one row, side by side; slot 0 is on the left.
func add(racer: Racer, slot := racers.size()) -> void:
	racer.slot = slot
	racers.append(racer)
	everyone.append(racer)
	# The row stays in the middle of the road, however many cars there are.
	for r in racers:
		r.place(track, -8.0, (r.slot - (racers.size() - 1) / 2.0) * GRID_GAP)
		if r.driver:
			r.driver.lane = r.offset  # moves over to its own lane once it drives


## Puts ordinary cars along the course, away from the start. The same ones every time, so lap times compare.
func add_traffic(count: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for i in count:
		var other := Traffic.new(random.randf_range(11, 15), Traffic.LANE * (1 if random.randf() < 0.5 else -1))
		other.place(track, lerpf(170, track.length - 130, (i + random.randf_range(0.2, 0.8)) / count), other.lane)
		other.car.forward = other.cruise
		traffic.append(other)
		everyone.append(other)


func clear_traffic() -> void:
	traffic.clear()
	everyone = racers.duplicate()


## Everybody, best first.
func standings() -> Array[Racer]:
	var order := racers.duplicate()
	order.sort_custom(func(a: Racer, b: Racer) -> bool: return _rank(a) > _rank(b))
	return order


## FINISHED refers to the player; rivals may still be racing.
func state() -> State:
	if countdown > 0.0:
		return State.COUNTDOWN
	return State.FINISHED if is_done(player) else State.RACING


func is_done(r: Racer) -> bool:
	return r.splits_ms.size() == laps * per_lap


func lap(r: Racer) -> int:
	return mini(r.splits_ms.size() / per_lap + 1, laps)


## The last checkpoint of each lap is the start/finish line.
func gate_distance(index: int) -> float:
	return track.length * (index % per_lap + 1) / per_lap


func next_gate(r: Racer) -> int:
	return r.splits_ms.size() % per_lap


## 1 for the leader.
func place_of(r: Racer) -> int:
	var place := 1
	for other in racers:
		if other != r and _rank(other) > _rank(r):
			place += 1
	return place


func _rank(r: Racer) -> float:
	if is_done(r):
		return 1e9 - r.splits_ms[-1]
	var next := r.splits_ms.size()
	return (next + 1) * track.length / per_lap - track.gap(r.distance, gate_distance(next))


## Same result at any frame rate. Long hitches slow the race instead of skipping ahead, so race
## time never exceeds real time (the backend rejects results that do).
func advance(frame: float, longest := 0.1) -> void:
	leftover += minf(frame, longest)
	while leftover >= DT:
		leftover -= DT
		_step()


func _step() -> void:
	if countdown > 0.0:
		countdown -= DT
		return
	_tick += 1
	for r in racers:
		if is_done(r) and r.driver == null and not r.remote:
			r.driver = Driver.new(0.7, r.offset)
		if r.driver and _tick % 4 == 0:
			r.driver.drive(r, everyone, track, DT * 4)
		var before := r.distance
		r.step(track, DT)
		if not r.remote:  # its own phone counts
			_check_gate(r, before)
	for i in racers.size():
		for j in range(i + 1, racers.size()):
			_collide(racers[i], racers[j])
	for other in traffic:
		other.roll(track, everyone, DT)
		for r in racers:
			_collide(r, other)
	time += DT


func _check_gate(r: Racer, before: float) -> void:
	if is_done(r):
		return
	var gate := gate_distance(next_gate(r))
	var a := track.gap(gate, before)
	var b := track.gap(gate, r.distance)
	if a < 0.0 and b >= 0.0 and b - a < 5.0:
		# Interpolated crossing, so times do not depend on step alignment.
		r.splits_ms.append(roundi((time + DT * a / (a - b)) * 1000.0))


## Each car is three circles along its length; the deepest overlap is resolved.
func _collide(a: Racer, b: Racer) -> void:
	if a.gone or b.gone or a.remote and b.remote or a.car.position.distance_squared_to(b.car.position) > 25.0:
		return
	var deepest := 0.0
	var normal := Vector2.ZERO
	for i in range(-1, 2):
		for j in range(-1, 2):
			var gap := b.car.position + b.car.heading() * j * 1.35 \
					- a.car.position - a.car.heading() * i * 1.35
			var depth := 2.0 - gap.length()
			if depth > deepest and gap != Vector2.ZERO:
				deepest = depth
				normal = gap.normalized()
	if deepest == 0.0:
		return
	# A car driven on another phone gives way there, not here.
	var give := 1.0 if b.remote else 0.0 if a.remote else 0.5
	a.car.position -= normal * deepest * give
	b.car.position += normal * deepest * (1 - give)
	var va := a.car.velocity()
	var vb := b.car.velocity()
	var closing := (va - vb).dot(normal)
	if closing > 0.0:
		if not a.remote:
			a.car.set_velocity(va - normal * closing * 0.6)
		if not b.remote:
			b.car.set_velocity(vb + normal * closing * 0.6)
		a.impact = maxf(a.impact, closing)
		b.impact = maxf(b.impact, closing)
