extends SceneTree
## Stands in for Supabase Realtime in the tests: passes broadcasts on between the clients of a topic.
## godot --headless --script res://tests/relay.gd -- <port>

var _server := TCPServer.new()
var _peers: Array[WebSocketPeer] = []
var _topics := {}


func _initialize() -> void:
	Engine.max_fps = 200
	assert(_server.listen(int(OS.get_cmdline_user_args()[0]), "127.0.0.1") == OK)


func _process(_delta: float) -> bool:
	while _server.is_connection_available():
		var peer := WebSocketPeer.new()
		peer.accept_stream(_server.take_connection())
		_peers.append(peer)
	for peer in _peers:
		peer.poll()
		while peer.get_available_packet_count():
			var text := peer.get_packet().get_string_from_utf8()
			var message: Dictionary = JSON.parse_string(text)
			if message.event == "broadcast":
				for other in _peers:
					if other != peer and _topics.get(other) == message.topic:
						other.send_text(text)
				continue
			if message.event == "phx_join":
				_topics[peer] = message.topic
			peer.send_text(JSON.stringify({"topic": message.topic, "event": "phx_reply", "ref": message.ref, "payload": {"status": "ok", "response": {}}}))
	_peers = _peers.filter(func(p: WebSocketPeer) -> bool: return p.get_ready_state() != WebSocketPeer.STATE_CLOSED)
	return false
