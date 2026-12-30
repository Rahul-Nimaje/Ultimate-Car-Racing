class_name CarAudio
extends Node
## Engine, tyre and impact sounds, synthesised at startup, and the recorded crowd.

const RATE := 22050
const GEARS := 6
const VOICES := 7  ## People who call the name together.

var _engine := AudioStreamPlayer.new()
var _tyres := AudioStreamPlayer.new()
var _thud := AudioStreamPlayer.new()
var _beep := AudioStreamPlayer.new()
var _crowd := AudioStreamPlayer.new()
var _fanfare := AudioStreamPlayer.new()
var _music := AudioStreamPlayer.new()
var _applause := AudioStreamPlayer.new()
var _clapping := 0.0
var _ceremony := false
var _bangs: Array[AudioStreamPlayer] = []
var _excitement := 0.0
var _calls: Array[AudioStreamWAV] = []  ## A voice calling the racer's name, in several ways.
var _voices: Array[AudioStreamPlayer] = []
var _until_call := 0.0
var revs := 0.2  ## 0..1
var gear := 0  ## Counted from 0.


func _ready() -> void:
	# A quarter second at 80 Hz: 20 firing cycles, so the loop is seamless.
	_setup(_engine, _wave(0.25, func(t: float) -> float:
		var p := t * 80.0 * TAU
		return tanh(1.6 * (sin(p) + 0.6 * sin(p * 2 + 0.4) + 0.4 * sin(p * 3) + 0.35 * sin(p * 0.5) + 0.2 * sin(p * 5))) * 0.6, true))
	var noise := RandomNumberGenerator.new()
	noise.seed = 1
	_setup(_tyres, _wave(1.0, func(t: float) -> float:
		return 0.35 * sin(t * TAU * 900 + 5 * sin(t * TAU * 31)) + noise.randf_range(-0.25, 0.25), true))
	_setup(_thud, _wave(0.3, func(t: float) -> float:
		return (sin(t * TAU * 60) + noise.randf_range(-0.7, 0.7)) * exp(-t * 16) * 0.8, false))
	_setup(_beep, _wave(0.25, func(t: float) -> float:
		return sin(t * TAU * 660) * 0.4 * minf(1, (0.25 - t) * 30), false))
	# A thump, then the crackle of the sparks.
	var crackle := [0.0]
	var bang := _wave(1.3, func(t: float) -> float:
		if noise.randf() < 0.006 and t > 0.25:
			crackle[0] = noise.randf_range(0.25, 0.6)
		crackle[0] *= 0.93
		var thump := (sin(TAU * (70 * t - 22 * t * t)) + noise.randf_range(-0.6, 0.6)) * exp(-t * 9)
		return thump * 0.85 + noise.randf_range(-1, 1) * crackle[0] * (1.3 - t), false)
	for i in 5:
		var player := AudioStreamPlayer.new()
		_setup(player, bang)
		_bangs.append(player)
	_engine.volume_db = -60
	_tyres.volume_db = -60
	var cheering: AudioStreamOggVorbis = preload("res://assets/sound/crowd.ogg")
	cheering.loop = true
	_crowd.stream = cheering
	_crowd.volume_db = -60
	add_child(_crowd)
	_crowd.play(randf() * cheering.get_length())
	_engine.play()
	_tyres.play()


func _setup(player: AudioStreamPlayer, stream: AudioStreamWAV) -> void:
	player.stream = stream
	add_child(player)


func _wave(seconds: float, sample: Callable, loop: bool) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var value: float = sample.call(float(i) / RATE)
		data.encode_s16(i * 2, int(clampf(value, -1, 1) * 32000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = count
	return wav


func beep(high: bool) -> void:
	_beep.pitch_scale = 2.0 if high else 1.0
	_beep.play()


## Brass for the podium: three short notes and a long chord.
func fanfare() -> void:
	if _fanfare.stream == null:
		var notes := [[0.0, 0.16, [392.0]], [0.18, 0.16, [392.0]], [0.36, 0.16, [392.0]], [0.54, 1.5, [523.25, 659.25, 783.99]]]
		_setup(_fanfare, _wave(2.1, func(t: float) -> float:
			var sum := 0.0
			for note: Array in notes:
				var at: float = t - note[0]
				if at < 0 or at > note[1]:
					continue
				for pitch: float in note[2]:
					var p := at * pitch * TAU
					sum += (sin(p) + 0.5 * sin(p * 2) + 0.35 * sin(p * 3) + 0.2 * sin(p * 4)) * minf(1, at * 40) * minf(1, (note[1] - at) * 9) / note[2].size()
			return tanh(sum) * 0.4, false))
		_fanfare.volume_db = -6
	_fanfare.play()


## Engines off; music, and applause when there is a reason.
func start_ceremony() -> void:
	_ceremony = true
	_thud.stop()
	for player: AudioStreamPlayer in [_engine, _tyres]:
		player.stop()
	for part: Array in [[_music, preload("res://assets/sound/ceremony.ogg"), -30.0], [_applause, preload("res://assets/sound/applause.ogg"), -60.0]]:
		var player: AudioStreamPlayer = part[0]
		var sound: AudioStreamOggVorbis = part[1]
		sound.loop = true
		player.stream = sound
		player.volume_db = part[2]
		add_child(player)
		player.play()


## People clap for so many seconds.
func applaud(seconds: float) -> void:
	_clapping = maxf(_clapping, seconds)


## The music comes up slowly and makes room for the crowd.
func hear_ceremony(delta: float) -> void:
	_clapping -= delta
	var pull := minf(1, delta * 2.5)
	_music.volume_db = lerpf(_music.volume_db, -13.0 if _excitement < 0.3 else -9.0, pull)
	_applause.volume_db = lerpf(_applause.volume_db, -8.0 if _clapping > 0 else -34.0, pull)


## Makes the crowd roar for a few seconds, and call the racer's name if it knows it.
func cheer() -> void:
	_excitement = 1.0
	_until_call = minf(_until_call, 0.5)


## A rocket goes off `far` metres away; its sound needs a moment to arrive.
func bang(far: float) -> void:
	await get_tree().create_timer(far / 340.0).timeout
	var player: AudioStreamPlayer = _bangs.pop_front()
	_bangs.append(player)
	player.pitch_scale = randf_range(0.75, 1.25)
	player.volume_db = -3.0 - far * 0.07
	player.play()


## Teaches the crowd another way to call the racer's name.
func learn(call: AudioStreamWAV) -> void:
	if _voices.is_empty():
		# An open-air stand: many voices, slightly apart, with an echo from the houses.
		var bus := AudioServer.get_bus_index("Stand")
		if bus < 0:
			bus = AudioServer.bus_count
			AudioServer.add_bus(bus)
			AudioServer.set_bus_name(bus, "Stand")
			var echo := AudioEffectReverb.new()
			echo.room_size = 0.62
			echo.damping = 0.6
			echo.wet = 0.28
			echo.dry = 0.8
			AudioServer.add_bus_effect(bus, echo)
		for i in VOICES:
			var voice := AudioStreamPlayer.new()
			voice.bus = "Stand"
			add_child(voice)
			_voices.append(voice)
	_calls.append(call)


func _call_name(loudness: float) -> void:
	var words: AudioStreamWAV = _calls.pick_random()
	for i in _voices.size():
		var voice := _voices[i]
		voice.stream = words
		voice.pitch_scale = lerpf(0.84, 1.26, float(i) / (_voices.size() - 1)) * randf_range(0.98, 1.02)
		voice.volume_db = linear_to_db(loudness * randf_range(0.55, 1.0))
		get_tree().create_timer(randf_range(0.0, 0.11), false).timeout.connect(voice.play)


## `density` 0..1 is how many spectators are near. Closed windows muffle them.
func hear_crowd(density: float, inside: bool, delta: float) -> void:
	_excitement = maxf(0, _excitement - delta / 4.5)
	var level := (0.10 + 0.45 * density) * (1 + 1.2 * _excitement) * (0.5 if inside else 1.0)
	if _calls:
		_until_call -= delta
		if _until_call <= 0 and (density > 0.25 or _excitement > 0):
			_call_name((0.30 + 0.30 * density + 0.25 * _excitement) * (0.6 if inside else 1.0))
			_until_call = randf_range(3.0, 4.5) if _excitement > 0.3 else randf_range(7, 12)
	_crowd.volume_db = lerpf(_crowd.volume_db, linear_to_db(level), minf(1, delta * 4))


func update(car: Vehicle, impact: float, delta: float) -> void:
	if _ceremony:
		return
	var ratio := clampf(absf(car.forward) / car.top_speed, 0, 1)
	gear = mini(int(sqrt(ratio) * GEARS), GEARS - 1)
	var low := pow(float(gear) / GEARS, 2)
	var high := pow(float(gear + 1) / GEARS, 2)
	var target := lerpf(0.45 if gear > 0 else 0.2, 1.0, (ratio - low) / (high - low))
	if car.forward < 1:
		target = 0.2 + 0.45 * car.throttle
	revs = lerpf(revs, target, minf(1, delta * 9))
	_engine.pitch_scale = 0.5 + revs * 1.7
	_engine.volume_db = lerpf(_engine.volume_db, -13.0 + 5.0 * car.throttle, minf(1, delta * 8))
	var slide := clampf((absf(car.slip_angle()) - 0.06) * 4, 0, 1) if car.speed() > 6 else 0.0
	_tyres.volume_db = linear_to_db(maxf(slide * 0.3, 0.001))
	_tyres.pitch_scale = 0.8 + car.speed() * 0.006
	if impact > 2:
		_thud.volume_db = clampf(-14 + impact, -14, 0)
		_thud.play()
