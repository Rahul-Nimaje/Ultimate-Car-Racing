class_name Quality
extends RefCounted
## Picks how much to draw. Starts at a level that suits phones, steps down as soon as frames come too
## slowly, and remembers the level for a day, so the next race is smooth from its first second.

## Lines of 3D picture (the display on top always stays sharp), glow, how far people are drawn, how far lettering and parked cars are, detail of shapes, simple light, road mirroring the picture, speed blur.
const LEVELS := [
	{"lines": 1080, "glow": true, "people": 120.0, "detail": 260.0, "coarse": 2.0, "simple": false, "mirror": true, "blur": true},
	{"lines": 720, "glow": true, "people": 100.0, "detail": 240.0, "coarse": 3.0, "simple": false, "mirror": true, "blur": true},
	{"lines": 600, "glow": true, "people": 80.0, "detail": 190.0, "coarse": 4.0, "simple": true, "mirror": false, "blur": true},
	{"lines": 500, "glow": false, "people": 65.0, "detail": 140.0, "coarse": 6.0, "simple": true, "mirror": false, "blur": false},
	{"lines": 400, "glow": false, "people": 45.0, "detail": 95.0, "coarse": 8.0, "simple": true, "mirror": false, "blur": false},
]
const FILE := "user://quality.cfg"
const WINDOW := 1.2  ## Seconds measured before each decision.

var level := 0
var fps := 60.0
var thin := 0  ## How empty the back rows at the start are, see Crowd.see_from.
var _city: City
var _view: Viewport
var _blur: CanvasItem
var _time := 0.0
var _frames := 0
var _skip := 20  ## Frames to ignore after a change, which itself takes a moment.


func _init(city: City, view: Viewport) -> void:
	_city = city
	_view = view
	if OS.has_feature("mobile"):
		# Steadier than a display's full 90 or 120, and the phone stays cooler.
		Engine.max_fps = 60
		level = 1
		var saved := ConfigFile.new()
		if saved.load(FILE) == OK and Time.get_unix_time_from_system() - float(saved.get_value("quality", "at", 0)) < 86400:
			thin = clampi(int(saved.get_value("quality", "thin", 0)), 0, 2)
			level = clampi(int(saved.get_value("quality", "level", 1)), 1, LEVELS.size() - 1)
	apply()


## Also switches this layer, which streaks the picture at speed.
func apply_to(blur: CanvasItem) -> void:
	_blur = blur
	_blur.visible = LEVELS[level].blur


func apply() -> void:
	var now: Dictionary = LEVELS[level]
	var lines := float(_view.get_window().size.y) if _view.get_window() else 720.0
	_view.scaling_3d_scale = clampf(now.lines / maxf(lines, 1), 0.3, 1.0)
	_view.mesh_lod_threshold = now.coarse
	if level > 1 or OS.has_feature("mobile"):
		_view.msaa_3d = Viewport.MSAA_DISABLED
	_city.world.glow_enabled = now.glow
	_city.light_simply(now.simple)
	_city.mirror(now.mirror)
	if _blur:
		_blur.visible = now.blur
	_city.crowd.see_from(now.people, maxi(thin, 1 if level > 2 else 0))
	_city.detail_to(now.detail)
	_skip = 20
	_time = 0
	_frames = 0


## Call once per drawn frame while the race is running. `packed` is true among the stands at the start,
## where a smaller crowd helps more than a poorer picture for the whole race.
func measure(delta: float, packed := false) -> void:
	if _skip > 0:
		_skip -= 1
		return
	_time += delta
	_frames += 1
	if _time < WINDOW:
		return
	fps = _frames / _time
	_time = 0
	_frames = 0
	if fps >= 50:
		return
	if packed and thin < 1:
		thin = 1
	elif level < LEVELS.size() - 1:
		level = mini(level + (2 if fps < 32 else 1), LEVELS.size() - 1)
	elif packed and thin < 2:
		thin = 2
	else:
		return
	apply()
	if OS.has_feature("mobile"):
		var saved := ConfigFile.new()
		saved.set_value("quality", "level", level)
		saved.set_value("quality", "thin", thin)
		saved.set_value("quality", "at", Time.get_unix_time_from_system())
		saved.save(FILE)
