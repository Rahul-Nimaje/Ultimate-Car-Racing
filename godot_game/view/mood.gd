class_name Mood
## Day or night: which sky, how strong lamps and windows are, how wet the road is.

const ALL := {
	"day": {
		"sky": "res://assets/sky/day.exr", "dome": "res://assets/sky/day.jpg", "sky_energy": 0.95,
		"ambient": 1.0, "fog": Color(0.62, 0.66, 0.72), "fog_density": 0.0016, "glow": 0.35, "exposure": 0.92,
		"sun": Vector3(-0.85, -0.95, 0), "sun_color": Color(1.0, 0.95, 0.88), "sun_energy": 1.15,
		"daylight": 1.0, "lamplight": 0.22, "indoor": 0.75, "wet": 0.38, "rain": false, "weather": "Partly cloudy, dry road"},
	"night": {
		"sky": "res://assets/sky/night_capped.exr", "dome": "", "sky_energy": 0.6,
		"ambient": 0.5, "fog": Color(0.09, 0.085, 0.15), "fog_density": 0.0036, "glow": 0.75, "exposure": 1.0,
		"sun": Vector3(-0.85, 0.6, 0), "sun_color": Color(0.7, 0.78, 1.0), "sun_energy": 0.5,
		"daylight": 0.0, "lamplight": 1.0, "indoor": 1.0, "wet": 1.0, "rain": true, "weather": "Night rain, wet road"},
}

static var label := "day"
static var now: Dictionary = ALL.day


static func pick(wanted: String) -> void:
	label = wanted if ALL.has(wanted) else "day"
	now = ALL[label]


## Tells a material how light it is.
static func tune(mat: ShaderMaterial) -> ShaderMaterial:
	for key: String in ["daylight", "lamplight", "indoor", "wet"]:
		mat.set_shader_parameter(key, now[key])
	return mat
