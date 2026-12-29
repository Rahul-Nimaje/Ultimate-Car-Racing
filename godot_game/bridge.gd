class_name Bridge
## The contract with the Flutter app; see docs/bridge.md. Without the app, a practice race is used.

const PROTOCOL := 1
## How the player steers; see lib/services/controls.dart in the app.
const CONTROLS := {"steering": "wheel", "sensitivity": 1.0, "autoGas": false, "assist": true, "cheerName": true, "scene": "day"}

const PRACTICE := {
	"sessionId": "", "racerName": "Racer One", "laps": 2, "checkpointsPerLap": 8,
	"car": {"paintHex": "#D7263D", "topSpeedKph": 215.0, "accelerationMps2": 6.0, "brakingMps2": 9.5, "gripG": 1.0},
}

var _android: Object = Engine.get_singleton("RaceBridge") if Engine.has_singleton("RaceBridge") else null
var launch := PRACTICE
var controls := CONTROLS.duplicate()


func _init() -> void:
	if not _android:
		# On a computer: play.sh -- old_town
		for word in OS.get_cmdline_user_args():
			if Track.ALL.has(word):
				launch = PRACTICE.merged({"raceId": word})
		return
	var data: Variant = JSON.parse_string(_android.getPayload())
	if data is Dictionary and data.get("protocol") == PROTOCOL and data.get("car") is Dictionary:
		launch = data
		if data.get("controls") is Dictionary:
			controls.merge(data.controls, true)
	else:
		push_error("Unreadable launch payload")
		finish(PackedInt32Array())


## True when launched by the app, which allows one attempt per session.
func in_app() -> bool:
	return _android != null


## The name the crowd cheers, as it is spoken, or nothing when the player turned that off.
func cheered() -> String:
	return str(launch.get("racerName", "")).replace("_", " ").strip_edges() if controls.cheerName else ""


## Sound files of a voice calling the name that are ready so far. The phone makes them during the race.
func cheers() -> PackedStringArray:
	return str(_android.getCheers()).split("\n", false) if _android else PackedStringArray()


## Tells the app to take its loading screen away.
func shown() -> void:
	if _android:
		_android.shown()


## True when the app only wants to show a car.
func showing() -> bool:
	return launch.get("mode") == "view"


## Leaves the showroom.
func close() -> void:
	_android.finish("")


## Reports the race and returns to the app. Empty splits mean it was abandoned.
func finish(splits_ms: PackedInt32Array) -> void:
	_android.finish(JSON.stringify({
		"protocol": PROTOCOL,
		"sessionId": launch.sessionId,
		"status": "finished" if splits_ms else "abandoned",
		"splitsMs": Array(splits_ms),
		"steering": controls.steering,
	}))
