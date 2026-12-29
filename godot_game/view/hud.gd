class_name Hud
extends Control
## Race read-outs, touch pads, pause and result panels.

signal resume_pressed
signal restart_pressed
signal leave_pressed
signal pause_pressed
signal camera_pressed
signal steering_pressed

const LINE := Color("f1efe9")
const AMBER := Color("ffb020")
const NIGHT := Color("090a1c")
const GLASS := Color("20264a")
const LEAN := 0.2  ## Horizontal shift per unit of height, as in the app's buttons.
const RACING := preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
const PLAIN := preload("res://assets/fonts/Barlow-Medium.ttf")

var race: Race
var racing_font: Font = RACING
var message := ""
var notice := ""  ## A smaller line, about the connection.
var show_speed := true
var revs := 0.0  ## Engine speed, 0 to 1.
var pads: Pads
var _panel: PanelContainer
var _map := PackedVector2Array()
var _buttons: HBoxContainer


func _init(p_race: Race) -> void:
	race = p_race
	pads = Pads.new(racing_font)
	for i in 160:
		_map.append(race.track.point(race.track.length * i / 160))


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(pads)
	pads.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 12)
	_buttons.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_MINSIZE, 24)
	_buttons.grow_horizontal = GROW_DIRECTION_BEGIN
	add_child(_buttons)
	_buttons.add_child(button("Camera", camera_pressed.emit))
	_buttons.add_child(button("Pause", pause_pressed.emit))


static func button(text: String, pressed: Callable, strong := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = FOCUS_ALL if strong else FOCUS_NONE
	b.custom_minimum_size = Vector2(110, 56)
	b.add_theme_font_override("font", RACING)
	b.add_theme_font_size_override("font_size", 30 if strong else 26)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.skew.x = LEAN
		box.set_corner_radius_all(4)
		box.set_content_margin_all(12)
		box.content_margin_left = 24
		box.content_margin_right = 24
		box.bg_color = AMBER if strong else Color(GLASS, 0.72)
		if state == "hover" or state == "pressed":
			box.bg_color = box.bg_color.lightened(0.15)
		if state == "focus":
			box.draw_center = false
			box.set_border_width_all(2)
			box.border_color = LINE
		b.add_theme_stylebox_override(state, box)
	for item: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(item, NIGHT if strong else LINE)
	b.pressed.connect(pressed)
	return b


func show_panel(title: String, detail: String, actions: Array) -> void:
	hide_panel()
	_panel = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(NIGHT.lerp(GLASS, 0.45), 0.94)
	box.border_color = Color(LINE, 0.16)
	box.set_border_width_all(1)
	box.set_corner_radius_all(16)
	box.set_content_margin_all(36)
	_panel.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	column.custom_minimum_size.x = 380
	_panel.add_child(column)
	for part: Array in [[title, 64, racing_font], [detail, 24, PLAIN]]:
		var label := Label.new()
		label.text = part[0]
		label.add_theme_font_size_override("font_size", part[1])
		label.add_theme_font_override("font", part[2])
		label.add_theme_color_override("font_color", LINE)
		column.add_child(label)
	for i in actions.size():
		column.add_child(button(actions[i][0], actions[i][1].emit, i == 0))
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(PRESET_CENTER)
	_panel.grow_horizontal = GROW_DIRECTION_BOTH
	_panel.grow_vertical = GROW_DIRECTION_BOTH
	(column.get_child(2) as Button).grab_focus()
	_buttons.visible = false
	pads.visible = false
	pads.release()


func has_panel() -> bool:
	return _panel != null


## After the finish only the time and the place stay.
func finale() -> void:
	_buttons.visible = false
	pads.visible = false
	pads.release()
	show_speed = false


func hide_panel() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	_buttons.visible = true
	pads.visible = true


static func clock(ms: int) -> String:
	return "%d:%02d.%03d" % [ms / 60000, ms / 1000 % 60, ms % 1000]


func _process(_delta: float) -> void:
	queue_redraw()


func _text(text: String, at: Vector2, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = racing_font) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= width / 2
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		at.x -= width
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 12, Color(0.02, 0.02, 0.06, 0.6))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw() -> void:
	var me := race.player
	_text("%d" % race.place_of(me), Vector2(28, 92), 92, AMBER)
	_text("of %d" % race.racers.size(), Vector2(84, 90), 32, LINE)
	_text("Lap %d of %d" % [race.lap(me), race.laps], Vector2(30, 122), 24, LINE, HORIZONTAL_ALIGNMENT_LEFT, PLAIN)
	var done := race.is_done(me)
	_text(clock(me.splits_ms[-1] if done else int(race.time * 1000)), Vector2(size.x / 2, 62), 54, LINE, HORIZONTAL_ALIGNMENT_CENTER)
	if _panel:
		return
	if show_speed:
		_draw_speed(Vector2(size.x * 0.5, size.y - 74), roundi(me.car.speed() * 3.6))
	if notice:
		_text(notice, Vector2(size.x / 2, size.y * 0.27), 44, LINE, HORIZONTAL_ALIGNMENT_CENTER)
	if message:
		_text(message, Vector2(size.x / 2, size.y * 0.47), 150, AMBER, HORIZONTAL_ALIGNMENT_CENTER)

	_draw_map(Vector2(34, 160), 170)


## Speed inside an arc that fills with the engine's revs.
func _draw_speed(middle: Vector2, speed: int) -> void:
	var from := PI * 0.86
	var sweep := PI * 1.28
	var r := 104.0
	draw_arc(middle, r, from, from + sweep, 64, Color(0, 0, 0, 0.35), 16, true)
	draw_arc(middle, r, from, from + sweep, 64, Color(LINE, 0.22), 7, true)
	draw_arc(middle, r, from + sweep * 0.84, from + sweep, 20, Color(1.0, 0.25, 0.18, 0.75), 7, true)
	var hot := revs > 0.84
	var ink := Color(1.0, 0.35, 0.22) if hot else Color(0.78, 1.0, 0.82)
	var till := from + sweep * clampf(revs, 0.02, 1)
	for glow: Array in [[22, 0.10], [14, 0.18], [7, 1.0]]:
		draw_arc(middle, r, from, till, 64, Color(ink, glow[1]), glow[0], true)
	draw_circle(middle + Vector2.from_angle(till) * r, 7, LINE)
	_text("%03d" % speed, middle + Vector2(0, 30), 92, LINE, HORIZONTAL_ALIGNMENT_CENTER)
	_text("km/h", middle + Vector2(0, 58), 20, LINE, HORIZONTAL_ALIGNMENT_CENTER, PLAIN)


func _draw_map(at: Vector2, width: float) -> void:
	var bounds := Rect2(_map[0], Vector2.ZERO)
	for p in _map:
		bounds = bounds.expand(p)
	var zoom := width / bounds.size.x
	var points := PackedVector2Array()
	for p in _map:
		points.append(at + (p - bounds.position) * zoom)
	points.append(points[0])
	draw_polyline(points, Color(0, 0, 0, 0.5), 8, true)
	draw_polyline(points, Color(LINE, 0.75), 3, true)
	for r in race.racers:
		if r != race.player:
			draw_circle(at + (r.car.position - bounds.position) * zoom, 4.5, r.paint)
	draw_circle(at + (race.player.car.position - bounds.position) * zoom, 6.5, AMBER)
