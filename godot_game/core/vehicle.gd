class_name Vehicle
extends RefCounted
## Driving model on a flat plane. SI units. Plane X/Y map to world X/Z; yaw is clockwise from above.

const GRAVITY := 9.81
const WHEEL_BASE := 2.6
const MAX_STEER := 0.6
const REVERSE_SPEED := 8.0
const COAST_DRAG := 1.2

var top_speed := 215.0 / 3.6
var acceleration := 6.0
var braking := 9.5
var grip_g := 1.0
var hold := 1.0  ## Extra grip for turning only. A person's car has some to spare, so it still answers in a bend.

var throttle := 0.0  ## 0..1
var brake := 0.0  ## 0..1, reverses when stopped
var steer := 0.0  ## -1..1, positive right
var handbrake := false

var position := Vector2.ZERO
var yaw := 0.0
var forward := 0.0  ## Body-frame velocity.
var lateral := 0.0


func heading() -> Vector2:
	return Vector2.from_angle(yaw)


func velocity() -> Vector2:
	return Vector2(forward, lateral).rotated(yaw)


func set_velocity(v: Vector2) -> void:
	var body := v.rotated(-yaw)
	forward = body.x
	lateral = body.y


func speed() -> float:
	return Vector2(forward, lateral).length()


## Angle between where the car points and where it travels.
func slip_angle() -> float:
	return 0.0 if speed() < 3.0 else atan2(lateral, absf(forward))


## Call with a small fixed step.
func step(dt: float) -> void:
	var grip := grip_g * GRAVITY

	# Drive force fades to zero at top speed, so top speed is exact.
	var ratio := forward / top_speed
	var accel := throttle * acceleration * (1.0 - ratio * absf(ratio))
	if brake > 0.0 and forward <= 0.5:
		accel -= brake * acceleration * 0.5 * maxf(0.0, 1.0 + forward / REVERSE_SPEED)
	var resist := 0.0
	if forward > 0.5:
		resist += brake * braking
	if handbrake:
		resist += 0.35 * grip
	if throttle == 0.0 and brake == 0.0:
		resist += COAST_DRAG
	# Resistance may stop the car but never push it backwards.
	forward = move_toward(forward + accel * dt, 0.0, resist * dt)

	# Bicycle model, capped by what the tyres can hold. The handbrake frees the rear.
	var limit := grip * (1.7 if handbrake else hold) / maxf(absf(forward), 1.0)
	var yaw_rate := clampf(forward / WHEEL_BASE * tan(steer * MAX_STEER), -limit, limit)

	# Turn the body while momentum keeps its direction, then let the tyres remove side slip.
	var v := velocity()
	yaw = wrapf(yaw + yaw_rate * dt, -PI, PI)
	set_velocity(v)
	lateral = move_toward(lateral, 0.0, grip * (0.45 if handbrake else 1.02 * hold) * dt)
	position += velocity() * dt


## Removes speed into a surface. `normal` points into it. Returns the impact speed.
func hit(normal: Vector2) -> float:
	var v := velocity()
	var impact := v.dot(normal)
	if impact <= 0.0:
		return 0.0
	# Leaning on it only slides along. Without this, a car pushing against a barrier could never leave.
	if impact < 0.6:
		set_velocity(v - normal * impact)
		return impact
	# Small bounce, plus scrape loss proportional to how square the hit was.
	var keep := 1.0 - 0.5 * impact / v.length()
	set_velocity((v - normal * impact) * keep - normal * impact * 0.2)
	return impact
