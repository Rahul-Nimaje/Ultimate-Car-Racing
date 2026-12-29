class_name Gauges
extends SubViewport
## Live pictures for the cockpit: instrument cluster on top, navigation screen underneath.

const CLUSTER := Rect2(0, 0, 1024, 370)
const SCREEN := Rect2(0, 376, 512, 286)
const LINE := Color("f1efe9")
const DIM := Color(0.55, 0.57, 0.62)
const RED := Color(1.0, 0.16, 0.1)
const AMBER := Color("ffb020")

var speed := 0.0  ## km/h
var revs := 0.2  ## 0..1
var gear := "N"
var braking := false

var _race: Race
var _board := Control.new()
var _font: Font
var _road := PackedVector2Array()
var _tick := 0


func _init(race: Race, font: Font) -> void:
	_race = race
	_font = font
	size = Vector2i(1024, 662)
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_board.size = size
	_board.draw.connect(_draw_board)
	add_child(_board)
	for i in 241:
		_road.append(race.track.point(race.track.length * i / 240))


## Shows one of the two pictures on a surface whose UV runs 0..1.
func material(area: Rect2) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = get_texture()
	mat.uv1_scale = Vector3(area.size.x / size.x, area.size.y / size.y, 1)
	mat.uv1_offset = Vector3(area.position.x / size.x, area.position.y / size.y, 0)
	return mat


## Redraws on every second call, which is plenty for dials.
func refresh() -> void:
	_tick += 1
	if _tick % 2:
		_board.queue_redraw()
		render_target_update_mode = SubViewport.UPDATE_ONCE


func _write(text: String, at: Vector2, font_size: int, color: Color, middle := true, font: Font = null) -> void:
	font = font if font else _font
	if middle:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2
	_board.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_board() -> void:
	_board.draw_rect(Rect2(Vector2.ZERO, size), Color(0.008, 0.009, 0.013))
	_draw_cluster()
	_draw_screen()


func _draw_cluster() -> void:
	var plain := ThemeDB.fallback_font
	var hub := Vector2(512, 205)
	var from := PI * 0.80
	var sweep := PI * 1.40
	# Rev counter: numbers are thousands of revolutions.
	_board.draw_arc(hub, 158, from, from + sweep, 64, Color(0.16, 0.17, 0.2), 16, true)
	_board.draw_arc(hub, 158, from + sweep * 0.86, from + sweep, 16, Color(0.5, 0.06, 0.04), 16, true)
	_board.draw_arc(hub, 158, from, from + sweep * maxf(revs, 0.01), 64, RED if revs > 0.86 else AMBER, 16, true)
	for i in 46:
		var way := Vector2.from_angle(from + sweep * i / 45)
		var big := i % 5 == 0
		_board.draw_line(hub + way * 146, hub + way * (126 if big else 137), LINE if big else DIM, 4 if big else 2, true)
		if big:
			_write(str(i / 5), hub + way * 108 + Vector2(0, 9), 25, RED if i >= 40 else LINE, true, plain)
	var tip := Vector2.from_angle(from + sweep * revs)
	_board.draw_line(hub + tip * 78, hub + tip * 152, RED, 6, true)
	_write(gear, hub + Vector2(0, 34), 96, LINE)
	_write("x1000 rpm", hub + Vector2(0, 74), 17, DIM, true, plain)

	_write("%d" % roundi(speed), Vector2(190, 215), 128, LINE)
	_write("km/h", Vector2(190, 252), 24, DIM, true, plain)
	_write("SPORT", Vector2(190, 80), 26, AMBER)
	_bar(Vector2(90, 300), "FUEL", 0.72, LINE)

	var me := _race.player
	_write("LAP", Vector2(835, 80), 24, DIM, true, plain)
	_write("%d / %d" % [_race.lap(me), _race.laps], Vector2(835, 128), 48, LINE)
	_write(Hud.clock(int(_race.time * 1000)), Vector2(835, 192), 42, LINE)
	_write("P%d" % _race.place_of(me), Vector2(835, 252), 48, AMBER)
	_bar(Vector2(735, 300), "OIL", 0.45 + revs * 0.15, LINE)

	# Shift lights along the top.
	for i in 10:
		var on := revs > 0.55 + i * 0.043
		var color := (Color(0.2, 0.9, 0.3) if i < 4 else AMBER if i < 7 else RED) if on else Color(0.1, 0.1, 0.12)
		_board.draw_circle(Vector2(377 + i * 30, 18), 8, color)
	if braking:
		_write("(!)", Vector2(330, 340), 26, RED, true, plain)


func _bar(at: Vector2, label: String, value: float, color: Color) -> void:
	_write(label, at + Vector2(-8, 30), 18, DIM, false, ThemeDB.fallback_font)
	_board.draw_rect(Rect2(at + Vector2(48, 18), Vector2(150, 12)), Color(0.16, 0.17, 0.2))
	_board.draw_rect(Rect2(at + Vector2(48, 18), Vector2(150 * value, 12)), color)


## Map with the car in the middle and its heading upwards.
func _draw_screen() -> void:
	var plain := ThemeDB.fallback_font
	var car := _race.player.car
	_board.draw_rect(SCREEN, Color(0.035, 0.05, 0.075))
	var centre := SCREEN.position + Vector2(320, 185)
	var view := Transform2D(-car.yaw - PI / 2, Vector2(0.95, 0.95), 0, centre) * Transform2D(0, -car.position)
	var road := view * _road
	_board.draw_polyline(road, Color(0.22, 0.27, 0.36), 26, true)
	_board.draw_polyline(road, Color(0.25, 0.55, 1.0), 11, true)
	for r in _race.racers:
		if r != _race.player:
			_board.draw_circle(view * r.car.position, 7, r.paint.lightened(0.2))
	_board.draw_colored_polygon(PackedVector2Array([centre + Vector2(0, -16), centre + Vector2(12, 13), centre + Vector2(0, 6), centre + Vector2(-12, 13)]), LINE)

	# Panels cover whatever the map drew outside its part of the picture.
	_board.draw_rect(Rect2(0, 370, 1024, 6), Color(0.008, 0.009, 0.013))
	_board.draw_rect(Rect2(512, 370, 512, 292), Color(0.008, 0.009, 0.013))
	_board.draw_rect(CLUSTER, Color(0.008, 0.009, 0.013))
	_draw_cluster()
	_board.draw_rect(Rect2(SCREEN.position, Vector2(138, SCREEN.size.y)), Color(0.02, 0.025, 0.035, 0.94))
	var turn := _next_turn()
	var at := SCREEN.position + Vector2(69, 78)
	var side := signf(turn.y)
	_board.draw_polyline(PackedVector2Array([at + Vector2(-16 * side, 26), at + Vector2(-16 * side, -8), at + Vector2(16 * side, -8)]), LINE, 9, true)
	_board.draw_colored_polygon(PackedVector2Array([at + Vector2(14 * side, -24), at + Vector2(34 * side, -8), at + Vector2(14 * side, 8)]), LINE)
	_write("%d m" % (roundi(turn.x / 10) * 10), at + Vector2(0, 66), 30, LINE)
	_write(_race.track.name.to_upper(), at + Vector2(0, 100), 14, DIM, true, plain)
	_write("NAV", at + Vector2(0, 176), 22, AMBER)


## Distance to the next corner, and its side.
func _next_turn() -> Vector2:
	var track := _race.track
	var here := track.index_at(_race.player.distance)
	for k in range(1, 4):
		var part := track.segments[(here + k) % track.segments.size()]
		if part.curvature != 0.0:
			return Vector2(fposmod(part.start - _race.player.distance, track.length), part.curvature)
	return Vector2(0, 1)
