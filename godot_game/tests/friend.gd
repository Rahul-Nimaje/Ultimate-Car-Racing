extends SceneTree
## One phone in a race between friends, driven by the AI. Prints what it sees, for tests/friends.py:
## godot --headless --script res://tests/friend.gd -- <launch.json> <skill> [late|drop|sleep|quit]

var main: Node3D
var plan := ""


func say(what: String) -> void:
	print("%.3f %s" % [Time.get_unix_time_from_system(), what])


func _initialize() -> void:
	Engine.max_fps = 40
	var args := OS.get_cmdline_user_args()
	plan = args[2] if args.size() > 2 else ""
	var launch: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if plan == "late":
		await create_timer(4).timeout
	main = load("res://main.tscn").instantiate()
	main.bridge.launch = launch
	root.add_child(main)
	await process_frame
	var race: Race = main.race
	var me: Racer = race.player
	me.driver = Driver.new(float(args[1]), me.offset)
	main.net.went.connect(func() -> void: say("GO %.3f" % main.net.clock()))
	var next := 0.0
	var done := {}
	var lit := {"finish": false, "podium": false, "names": []}
	while not main._shown:
		await process_frame
		if main.get_children().any(func(n: Node) -> bool: return n is Fireworks and not n.is_queued_for_deletion()):
			lit["podium" if main.podium else "finish"] = true
		if main.podium:
			lit.names = main.podium.order.map(func(r: Racer) -> int: return r.slot)
		if main.net.running and main.net.clock() >= next:
			next += 0.5
			for r in race.racers:
				say("AT %.3f %d %.2f %.2f %s" % [main.net.clock(), r.slot, r.distance, r.offset, "gone" if r.gone else "here"])
		if race.time > 12 and plan and not done.has(plan):
			done[plan] = true
			if plan == "drop":
				say("DROP")
				main.net._socket.close()
				main.net._socket = null
				main.net._later()
				main.net._retry = 6.0
			elif plan == "sleep":
				say("SLEEP")
				OS.delay_msec(5000)
				say("WOKE")
			elif plan == "quit":
				main.net.leave()
				say("QUIT")
				quit()
				return
	say("END %s" % JSON.stringify({"slot": me.slot, "place": race.place_of(me), "splits": Array(me.splits_ms), "fireworks": lit.finish, "party": lit.podium, "podium": lit.names}))
	await create_timer(1).timeout
	main.net.leave()
	quit()
