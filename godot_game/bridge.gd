class_name Bridge
## The contract with the Flutter app; see docs/bridge.md. Without the app, a practice race is used.

const PROTOCOL := 1
## How the player steers; see lib/services/controls.dart in the app.
const CONTROLS := {"steering": "wheel", "sensitivity": 1.0, "autoGas": false, "assist": true, "cheerName": true, "scene": "day", "ceremony": "skip"}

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


## How ceremonies are shown: "always", "skip" or "never". The introduction has a skip
## button only with "skip"; the award ceremony always has one.
func ceremony() -> String:
	return str(controls.ceremony)


## The player's name as the others see it.
func racer() -> String:
	return str(launch.get("racerName", "You"))


## The name of the player's car, from its id.
func car_name() -> String:
	return str(launch.car.get("carId", "vento_s")).replace("_", " ").to_upper()


## What the app says a finish earns. The server decides and pays; this is only for showing.
func prize() -> String:
	var prize: Variant = launch.get("prize")
	return "%d coins, %d XP" % [prize.get("coins", 0), prize.get("xp", 0)] if prize is Dictionary else ""


## True for the last race of a championship, which ends with a longer ceremony.
func championship() -> bool:
	return bool(launch.get("championship", false))


## Lets the phone's own voice say this over the loudspeakers. Silent without one, and on a computer.
func announce(words: String) -> void:
	if _android:
		_android.announce(words.replace("_", " "))


## Leaves the showroom.
func close() -> void:
	_android.finish("")


## Hands over a finished race at once, so that nothing that happens afterwards can lose it.
func keep(splits_ms: PackedInt32Array) -> void:
	if _android:
		_android.keep(_report(splits_ms))


## Reports the race and returns to the app. Empty splits mean it was abandoned.
func finish(splits_ms: PackedInt32Array) -> void:
	_android.finish(_report(splits_ms))


func _report(splits_ms: PackedInt32Array) -> String:
	return JSON.stringify({
		"protocol": PROTOCOL,
		"sessionId": launch.sessionId,
		"status": "finished" if splits_ms else "abandoned",
		"splitsMs": Array(splits_ms),
		"steering": controls.steering,
	})
