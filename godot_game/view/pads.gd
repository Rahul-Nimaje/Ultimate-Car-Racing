class_name Pads
extends Control
## Touch controls: pedals on the right and one of four ways to steer on the left.

const MODES := ["buttons", "swipe", "wheel", "tilt"]
const NAMES := {"buttons": "Buttons", "swipe": "Swipe", "wheel": "Wheel", "tilt": "Tilt"}
const LABELS := {"left": "‹", "right": "›", "brake": "Brake", "gas": "Gas", "drift": "Drift"}
const WHEEL := preload("res://assets/car/steering.png")  ## Made by tools/render_wheel.gd.
const FULL_TURN := 1.4  ## Radians of the drawn wheel for full steering.
const FULL_TILT := 0.42  ## Radians of phone tilt for full steering.
const GLASS := Color("20264a")
const LINE := Color("f1efe9")
const AMBER := Color("ffb020")

var mode := "wheel"
var sensitivity := 1.0
var auto_gas := false
var shown := DisplayServer.is_touchscreen_available()
var held := {}  ## Pad name to true while touched.
var font: Font
var behind := 1.0  ## How solid the drawn wheel is; less when the car's own wheel is in view.

var _touches := {}  ## Finger to position.
var _steering := -1  ## The finger that steers, or -1.
var _from := Vector2.ZERO  ## Where that finger's swipe is measured from.
var _turn := 0.0  ## Angle of the drawn wheel.
var _swipe := 0.0
var _round := 0.0  ## Radians the thumb has gone round the middle of the wheel without a break.
var _enough := 1.35  ## Radians after which that counts as going round and not as sliding.
var _sides := {}  ## Finger to "steer", "pedal" or "gas": the job it got where it came down.
var _calm := StyleBoxFlat.new()
var _lit := StyleBoxFlat.new()


func _init(p_font: Font) -> void:
	font = p_font
	mouse_filter = MOUSE_FILTER_IGNORE
	for box: StyleBoxFlat in [_calm, _lit]:
		box.skew.x = 0.12
		box.set_border_width_all(2)
		box.set_corner_radius_all(12)
	_calm.bg_color = Color(GLASS, 0.5)
	_calm.border_color = Color(LINE, 0.22)
	_lit.bg_color = Color(AMBER, 0.5)
	_lit.border_color = Color(LINE, 0.7)


func use(controls: Dictionary) -> void:
	mode = controls.steering if controls.steering in MODES else "wheel"
	sensitivity = clampf(float(controls.sensitivity), 0.5, 2.0)
	auto_gas = bool(controls.autoGas)
	release()


## Lets go of everything, for example when the race pauses under the player's fingers.
func release() -> void:
	_touches.clear()
	_sides.clear()
	held.clear()
	_steering = -1
	_swipe = 0
	_turn = 0


## The way to steer now: a phone without a tilt sensor gets the wheel instead.
func way() -> String:
	return "wheel" if mode == "tilt" and Input.get_accelerometer().length() < 1.0 else mode


## True when steering has in-between positions.
func smooth() -> bool:
	return mode != "buttons"


## -1 (left) to 1 (right).
func steer() -> float:
	match way():
		"swipe": return _swipe
		"wheel": return _turn / FULL_TURN
		"tilt": return tilt(Input.get_accelerometer(), sensitivity)
	return float(held.has("right")) - float(held.has("left"))


## Steering for a pull of gravity (x to the right of the screen, y up).
static func tilt(pull: Vector3, strength: float) -> float:
	if pull.length() < 1.0:
		return 0.0  # no sensor
	var roll := atan2(pull.x, Vector2(pull.y, pull.z).length())
	# A still hand should hold the car straight.
	return clampf(signf(roll) * maxf(absf(roll) - 0.03, 0) / FULL_TILT * strength, -1, 1)


func _visible_pads() -> Array[String]:
	var pads: Array[String] = ["brake", "drift"]
	if not auto_gas:
		pads.append("gas")
	if mode == "buttons":
		pads.append_array(["left", "right"])
	return pads


func _pad(pad: String) -> Rect2:
	var u := size.y * 0.2
	var y := size.y - u * 1.3
	if auto_gas and pad == "brake":
		pad = "gas"  # takes the free corner
	var x: float = {"left": u * 0.55, "right": u * 1.85, "brake": size.x - u * 2.55, "gas": size.x - u * 1.4, "drift": size.x - u * 1.4}[pad]
	if pad == "left" or pad == "right":
		return Rect2(x, y - u * 0.1, u * 1.2, u * 1.2)
	return Rect2(x, y - (u * 1.15 if pad == "drift" else 0.0), u * 1.05, u * 1.05)


func _wheel_middle() -> Vector2:
	return Vector2(size.y * 0.35, size.y * 0.69)


## What a finger that comes down here is for: the left half steers, the right side is pedals.
func _job(at: Vector2) -> String:
	if at.x < size.x * 0.5:
		return "steer" if at.y > size.y * 0.2 else ""
	return "pedal" if at.x > size.x * 0.6 and at.y > size.y * 0.3 else ""


## The pad for a finger. It keeps its job wherever it slides, so a thumb never falls in a gap.
func _pad_at(at: Vector2, job: String) -> String:
	if job == "steer":
		if mode != "buttons":
			return ""
		return "left" if at.x < (_pad("left").end.x + _pad("right").position.x) / 2 else "right"
	if job == "":
		return ""
	var best := ""
	for pad in _visible_pads():
		if pad in ["left", "right"]:
			continue
		if best == "" or _pad(pad).get_center().distance_to(at) < _pad(best).get_center().distance_to(at):
			best = pad
	return best


func _input(event: InputEvent) -> void:
	if get_tree().paused or not visible:
		return
	if event is InputEventScreenTouch:
		shown = true
		if event.pressed and not event.canceled:
			_press(event.index, event.position)
		else:
			_touches.erase(event.index)
			_sides.erase(event.index)
			if event.index == _steering:
				_steering = -1
				_swipe = 0
				# Another thumb that is still on the steering side takes over.
				for finger: int in _touches:
					if _sides[finger] == "steer":
						_take(finger)
	elif event is InputEventScreenDrag:
		if not _touches.has(event.index):
			# Still down after a pause, or after the phone took the touch away: it counts again.
			_press(event.index, event.position)
		if event.index == _steering:
			_drag(_touches[event.index], event.position)
		_touches[event.index] = event.position
	else:
		return
	held.clear()
	for finger: int in _touches:
		if finger == _steering:
			continue
		var pad := _pad_at(_touches[finger], _sides[finger])
		if pad:
			# The last finger wins between left and right.
			held.erase({"left": "right", "right": "left"}.get(pad, ""))
			held[pad] = true
			if pad == "drift" and _sides[finger] == "gas":
				held["gas"] = true  # slid up from the gas


func _press(finger: int, at: Vector2) -> void:
	_touches.erase(finger)  # so that the newest is last
	_touches[finger] = at
	_sides[finger] = _job(at)
	if _sides[finger] == "pedal" and not auto_gas and _pad_at(at, "pedal") == "gas":
		_sides[finger] = "gas"
	if _sides[finger] == "steer":
		_take(finger)


## The newest thumb steers, so one the phone forgot to report as lifted cannot block the steering.
func _take(finger: int) -> void:
	if mode == "buttons":
		return
	_steering = finger
	_from = _touches[finger] - Vector2(_swipe * _reach(), 0)
	_round = 0


## How far a thumb slides for full steering.
func _reach() -> float:
	return size.y * (0.17 if mode == "swipe" else 0.24) / sensitivity


func _drag(was: Vector2, now: Vector2) -> void:
	if mode != "swipe":
		# Sliding right always steers right, wherever the thumb rests. At the sides of the wheel, pulling
		# the rim down or pushing it up turns it as well.
		var moved := now - was
		var arm := was - _wheel_middle()
		var beside := clampf(arm.x / (size.y * 0.24), -1, 1) * (1 - smoothstep(size.y * 0.3, size.y * 0.4, arm.length()))
		var slid := moved.x + moved.y * beside
		# A thumb that goes round the wheel, as on a real one, keeps turning it the same way past the side.
		var along := moved.dot(arm.normalized().orthogonal()) * -1
		if arm.length() > size.y * 0.1 and absf(along) > moved.length() * 0.8:
			if _round == 0:
				# Pulling the rim down or up from the side cannot be meant as a slide.
				_enough = 0.7 if absf(arm.y) < arm.length() * 0.6 else 1.35
			_round += arm.angle_to(now - _wheel_middle())
			if absf(_round) > _enough and _round * _turn > 0:
				slid = along
		else:
			_round = move_toward(_round, 0, moved.length() / (size.y * 0.1))
		_turn = clampf(_turn + slid / _reach() * FULL_TURN, -FULL_TURN, FULL_TURN)
		return
	var reach := _reach()
	_swipe = clampf((now.x - _from.x) / reach, -1, 1)
	# Past full lock the start point follows the thumb, so steering back works at once.
	_from.x = clampf(_from.x, now.x - reach, now.x + reach)


func _process(delta: float) -> void:
	if _steering < 0:
		_turn = move_toward(_turn, 0, delta * 12)
	queue_redraw()


func _write(text: String, at: Vector2, font_size: int) -> void:
	at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, LINE)


func _draw() -> void:
	if not shown:
		return
	for pad in _visible_pads():
		var r := _pad(pad)
		var big := pad == "left" or pad == "right"
		draw_style_box(_lit if held.has(pad) else _calm, r)
		_write(LABELS[pad], r.get_center() + Vector2(0, 28 if big else 12), 104 if big else 34)
	match way():
		"swipe": _draw_swipe()
		"wheel": _draw_wheel()
		"tilt": _draw_gauge(Vector2(size.y * 0.32, size.y * 0.86), size.y * 0.22, steer())


func _draw_gauge(middle: Vector2, half: float, value: float) -> void:
	draw_line(middle - Vector2(half, 0), middle + Vector2(half, 0), Color(LINE, 0.3), 6, true)
	draw_line(middle - Vector2(0, 12), middle + Vector2(0, 12), Color(LINE, 0.6), 3, true)
	draw_circle(middle + Vector2(value * half, 0), 15, AMBER)


func _draw_swipe() -> void:
	var reach := _reach()
	if _steering < 0:
		var rest := Vector2(size.y * 0.36, size.y * 0.80)
		_draw_gauge(rest, reach, 0)
		_write("Slide your thumb to steer", rest + Vector2(0, 58), 26)
		return
	_draw_gauge(Vector2(_from.x, _touches[_steering].y), reach, _swipe)


func _draw_wheel() -> void:
	var half := Vector2.ONE * size.y * 0.29
	# A soft dark copy behind it lifts the wheel off a bright road.
	for step in 3:
		var grown := half * (1.012 + step * 0.012)
		draw_set_transform(_wheel_middle() + Vector2(0, half.y * 0.02), _turn)
		draw_texture_rect(WHEEL, Rect2(-grown, grown * 2), false, Color(0, 0, 0, 0.22 * behind))
	draw_set_transform(_wheel_middle(), _turn)
	draw_texture_rect(WHEEL, Rect2(-half, half * 2), false, Color(1, 1, 1, 0.96 * behind))
	draw_set_transform(Vector2.ZERO)
