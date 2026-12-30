class_name Driver
extends RefCounted
## AI: follows a lane, brakes for corners, moves over for slower cars.

var skill := 0.95  ## Share of the available corner speed it uses.
var home_lane := 0.0
var lane := 0.0
var stop := false  ## Brakes to a halt and stays there.


func _init(p_skill := 0.95, p_lane := 0.0) -> void:
	skill = p_skill
	home_lane = p_lane
	lane = p_lane


func drive(me: Racer, everyone: Array[Racer], track: Track, dt: float) -> void:
	var car := me.car
	var speed := car.speed()
	var wanted := home_lane
	var blocked := false
	for other in everyone:
		if other == me:
			continue
		var ahead := track.gap(me.distance, other.distance)
		if ahead > 0.0 and ahead < 8.0 + speed * 0.3 + maxf(0.0, speed - other.car.forward) * 0.8 and absf(other.offset - me.offset) < 2.8 \
				and other.car.forward < speed + 1.0:
			# Pass on the side with more road.
			wanted = other.offset + (-3.4 if other.offset > 0.0 else 3.4)
			blocked = blocked or (ahead < 6.0 and other.car.forward < speed - 1.0)
	lane = move_toward(lane, clampf(wanted, -6.5, 6.5), 5.0 * dt)

	var to := track.point(me.distance + 8.0 + speed * 0.35, lane) - car.position
	car.steer = clampf(angle_difference(car.yaw, to.angle()) * 2.5, -1.0, 1.0)

	var allowed := safe_speed(car, track, me.distance, lane, skill)
	car.brake = 1.0 if speed > allowed + 0.5 else (0.4 if blocked else 0.0)
	car.throttle = 1.0 if speed < allowed and car.brake == 0.0 else 0.0
	car.handbrake = false
	if stop:
		car.throttle = 0.0
		car.brake = 1.0 if car.forward > 1.5 else 0.0
		car.handbrake = car.forward <= 1.5


## The highest speed now from which the coming bends can still be taken.
static func safe_speed(car: Vehicle, track: Track, distance: float, side: float, share: float) -> float:
	var speed := car.speed()
	var allowed := INF
	var reach := speed * speed / (2.0 * car.braking * 0.85) + 12.0
	var d := 0.0
	while d < reach:
		var bend := track.curvature(distance + d)
		if bend != 0.0:
			var radius := absf(1.0 / bend - side)
			var corner := car.grip_g * Vehicle.GRAVITY * radius * share * share
			allowed = minf(allowed, sqrt(corner + 2.0 * car.braking * 0.85 * d))
		d += 6.0
	return allowed
