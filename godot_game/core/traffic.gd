class_name Traffic
extends Racer
## An ordinary car that happens to be on the road. It rolls along its lane on rails, which costs almost
## nothing; only after a knock does it move freely for a moment.

const LANE := 5.6  ## Metres from the middle: the middle always stays open to pass.
const LOOSE := 2.0  ## Seconds of free movement after a knock.

var cruise := 13.0
var lane := LANE
var _loose := 0.0
var _wanted := 0.0
var _until_look := 0.0


func _init(p_cruise := 13.0, p_lane := LANE) -> void:
	cruise = p_cruise
	lane = p_lane
	_wanted = cruise
	car.braking = 8.0


## Moves it on. `everyone` is all that it could run into.
func roll(track: Track, everyone: Array[Racer], dt: float) -> void:
	if impact > 0.5:
		_loose = LOOSE
	impact = 0
	var road := track.at(distance)
	if _loose > 0:
		_loose -= dt
		car.throttle = 0
		car.brake = 0.3 if car.forward > cruise * 0.5 else 0.0
		car.steer = clampf(angle_difference(car.yaw, road.z) * 1.5, -1, 1)
		step(track, dt)
		return
	_until_look -= dt
	if _until_look <= 0:
		_until_look = 0.1
		_wanted = _free_speed(track, everyone)
	var speed := move_toward(car.forward, _wanted, (car.braking if _wanted < car.forward else 2.5) * dt)
	distance = fposmod(distance + speed * dt / maxf(1 - offset * track.curvature(distance), 0.3), track.length)
	offset = move_toward(offset, lane, 1.5 * dt)
	road = track.at(distance)
	car.position = Vector2(road.x, road.y) + Vector2.from_angle(road.z + PI / 2) * offset
	car.yaw = wrapf(car.yaw + clampf(angle_difference(car.yaw, road.z), -2 * dt, 2 * dt), -PI, PI)
	car.forward = speed
	car.lateral = 0
	car.brake = float(_wanted < speed - 0.5)


## Keeps its distance from whatever is slower in the same lane.
func _free_speed(track: Track, everyone: Array[Racer]) -> float:
	var free := cruise
	for other in everyone:
		if other == self or other.gone or absf(other.offset - offset) > 2.4:
			continue
		var ahead := track.gap(distance, other.distance)
		if ahead > 0 and ahead < 8 + car.forward * 1.3:
			free = minf(free, maxf(0, other.car.forward if ahead > 8 else other.car.forward - 3))
	return free
