class_name Net
extends Node
## The link between the phones in one race: a private Supabase Realtime channel (see docs/bridge.md).
## Every phone drives only its own car and tells the others about it. A shared clock starts for all at
## the same moment and is never held, so finishing times can be compared.

signal went  ## The countdown begins.
signal heard(slot: int, news: Dictionary)
signal left(slot: int)

const RATE := 6.0  ## Reports a second. Four players then stay inside the free plan's 100 messages a second.
const WAIT := 45.0  ## Seconds to wait for players whose phone is still loading.
const SILENCE := 4.0  ## Seconds without news before a player counts as gone.
const COUNTDOWN := 3.0
const HEARTBEAT := 10.0

var me := 0  ## Own place on the grid, which is also the player's number here.
var players: Array = []  ## From the launch: slot, username, car.
var connected := false
var running := false  ## The clock has been started.

var _online: Dictionary
var _topic := ""
var _socket: WebSocketPeer
var _ref := 0
var _retry := 0.0
var _tries := 0
var _joining := false
var _next_report := 0.0
var _next_beat := 0.0
var _beat_ref := ""
var _beat_at := 0
var _delay := 0.06  ## Seconds a message takes, about: half the time a heartbeat needs there and back.
var _ready_players := {}  ## Slots that have finished loading.
var _out := {}  ## Slots that left for good.
var _news_at := {}  ## Slot to the time of its last message, in milliseconds.
var _loaded := false
var _loaded_at := 0
var _zero := 0.0  ## Local time in milliseconds at which the race clock shows zero.


func _init(online: Dictionary) -> void:
	_online = online
	players = online.players
	me = int(online.slot)
	_topic = "realtime:race:" + str(online.lobbyId)
	process_mode = PROCESS_MODE_ALWAYS


func _ready() -> void:
	_open()


## The game is on screen and may start.
func loaded() -> void:
	_loaded = true
	_loaded_at = Time.get_ticks_msec()
	_ready_players[me] = true
	_send("ready", {})


## Seconds on the race clock; negative during the countdown.
func clock() -> float:
	return (Time.get_ticks_msec() - _zero) / 1000.0


## Players who are not here yet.
func missing() -> int:
	return players.filter(func(p: Dictionary) -> bool: return not _ready_players.has(int(p.slot)) and not _out.has(int(p.slot))).size()


func gone(slot: int) -> bool:
	return not _news_at.has(slot) or Time.get_ticks_msec() - _news_at[slot] > SILENCE * 1000


## Tells the others about the own car, not more often than RATE.
func report(news: Dictionary) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _next_report:
		return
	_next_report = now + 1.0 / RATE
	if running:
		news["t"] = snappedf(clock(), 0.001)
	_send("car", news)


func leave() -> void:
	if connected:
		_send("bye", {})
		_push("phx_leave", {})
		_socket.poll()
	connected = false
	set_process(false)


func _open() -> void:
	_socket = WebSocketPeer.new()
	_joining = false
	connected = false
	var place := str(_online.url).trim_suffix("/").replace("https://", "wss://").replace("http://", "ws://")
	if _socket.connect_to_url("%s/realtime/v1/websocket?apikey=%s&vsn=1.0.0" % [place, str(_online.key).uri_encode()]) != OK:
		_socket = null
		_later()


## Tries again soon, and less often when it keeps failing.
func _later() -> void:
	connected = false
	_tries += 1
	_retry = minf(0.5 * pow(2, _tries - 1), 5.0)


func _process(delta: float) -> void:
	if _socket == null:
		_retry -= delta
		if _retry <= 0:
			_open()
		return
	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _joining:
				_joining = true
				_next_beat = HEARTBEAT
				_push("phx_join", {"config": {"private": true, "broadcast": {"ack": false, "self": false}, "presence": {"key": ""}},
						"access_token": _online.token})
			while _socket and _socket.get_available_packet_count():
				_read(_socket.get_packet().get_string_from_utf8())
			_beat(delta)
		WebSocketPeer.STATE_CLOSED:
			_socket = null
			_later()
	_maybe_go()


func _beat(delta: float) -> void:
	_next_beat -= delta
	if _next_beat > 0 or _socket == null:
		return
	if _beat_ref:  # the last one was never answered: the connection is dead
		_socket.close()
		_socket = null
		_beat_ref = ""
		_later()
		return
	_next_beat = HEARTBEAT
	_beat_ref = _push("heartbeat", {}, "phoenix")
	_beat_at = Time.get_ticks_msec()


func _push(event: String, payload: Dictionary, topic := _topic) -> String:
	_ref += 1
	_socket.send_text(JSON.stringify({"topic": topic, "event": event, "payload": payload, "ref": str(_ref)}))
	return str(_ref)


func _send(event: String, news: Dictionary) -> void:
	if not connected:
		return
	news["p"] = me
	_push("broadcast", {"type": "broadcast", "event": event, "payload": news})


func _read(text: String) -> void:
	var message: Variant = JSON.parse_string(text)
	if not message is Dictionary or not message.get("payload") is Dictionary:
		return
	var payload: Dictionary = message.payload
	match message.get("event"):
		"phx_reply":
			if message.get("topic") == "phoenix":
				if message.get("ref") == _beat_ref:
					_beat_ref = ""
					_delay = lerpf(_delay, minf((Time.get_ticks_msec() - _beat_at) / 2000.0, 0.5), 0.5)
			elif not connected and payload.get("status") == "ok":
				connected = true
				_tries = 0
				_next_beat = 0  # measures the delay
				if _loaded:
					_send("ready", {})
			elif not connected and payload.get("status") == "error":
				push_warning("Race channel refused: %s" % JSON.stringify(payload.get("response")))
				_socket.close()
				_socket = null
				_later()
		"phx_error", "phx_close":
			if message.get("topic") == _topic:
				_socket.close()
				_socket = null
				_later()
		"broadcast":
			if payload.get("payload") is Dictionary:
				_hear(str(payload.get("event")), payload.payload)


func _hear(event: String, news: Dictionary) -> void:
	var slot := int(news.get("p", -1))
	if slot == me or not players.any(func(p: Dictionary) -> bool: return int(p.slot) == slot):
		return
	_news_at[slot] = Time.get_ticks_msec()
	_out.erase(slot)  # came back
	match event:
		"ready":
			if not _ready_players.has(slot):
				_ready_players[slot] = true
				if _loaded:
					_send("ready", {})  # it may have missed the first one
			if running:
				_send("go", {"t": clock()})
		"go":
			_start(float(news.get("t", -COUNTDOWN)) + _delay)
		"car":
			_ready_players[slot] = true
			# Someone who lost the connection, or loaded late, picks the clock up from the others.
			if news.has("t"):
				_start(float(news.t) + _delay)
			news["age"] = _delay
			heard.emit(slot, news)
		"bye":
			_news_at.erase(slot)
			_ready_players.erase(slot)
			_out[slot] = true
			left.emit(slot)


## The first player on the grid who is ready gives the start: when all are ready, or after waiting long
## enough for the rest.
func _maybe_go() -> void:
	if running or not _loaded:
		return
	if _ready_players.keys().min() != me:
		# Unless that player vanished.
		if Time.get_ticks_msec() - _loaded_at < (WAIT + 5) * 1000:
			return
	if missing() == 0 or Time.get_ticks_msec() - _loaded_at > WAIT * 1000:
		_start(-COUNTDOWN)
		_send("go", {"t": -COUNTDOWN})


func _start(now: float) -> void:
	if running:
		return
	running = true
	_zero = Time.get_ticks_msec() - now * 1000.0
	went.emit()
