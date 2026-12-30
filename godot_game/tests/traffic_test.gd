extends SceneTree
## Races among traffic, one map per run: godot --headless --script res://tests/traffic_test.gd -- old_town
## Everybody has to get through, ordinary cars stay in their lanes, and a knocked one finds its way back.

var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAILED: ", what)


func _race(map: String) -> Race:
	var race := Race.new(2, 8, map)
	for i in 4:
		var r := Racer.new()
		r.driver = Driver.new([0.93, 0.90, 0.88, 0.95][i], [-3.0, 0.0, 3.0, 0.0][i])
		race.add(r)
	race.player = race.racers[3]
	race.add_traffic(int(race.track.length / 220))
	return race


func _initialize() -> void:
	var map := OS.get_cmdline_user_args()[0]
	var race := _race(map)
	check(race.traffic.size() >= 6, "there is traffic")
	for other in race.traffic:
		check(absf(race.track.gap(0, other.distance)) > 110, "none stands at the start")
	var knocks := 0
	var strayed := 0
	var stuck := 0
	var through := 0
	for i in 60 * 300:
		race.advance(1.0 / 60)
		for other in race.traffic:
			knocks += int(other._loose > Traffic.LOOSE - 0.017)
			strayed += int(absf(other.offset) > 8.1)
			stuck += int(other.car.forward < 1 and race.countdown <= 0)
			for r in race.racers:
				through += int(r.car.position.distance_to(other.car.position) < 1.7)
		if race.racers.all(race.is_done):
			break
	print("%s: %d ordinary cars, %d knocks, places %s" % [map, race.traffic.size(), knocks, race.racers.map(func(r: Racer) -> int: return r.splits_ms[-1] if r.splits_ms else 0)])
	check(race.racers.all(race.is_done), "everybody finishes")
	check(knocks <= 8, "rivals drive round the traffic: %d knocks" % knocks)
	check(strayed == 0, "traffic stays on the road")
	check(stuck < 60 * 8, "traffic keeps moving: %d" % stuck)
	check(through == 0, "nobody drives through an ordinary car: %d" % through)

	# The same cars every time, so that times can be compared.
	var again := _race(map)
	var fresh := _race(map)
	for i in again.traffic.size():
		check(again.traffic[i].distance == fresh.traffic[i].distance and again.traffic[i].lane == fresh.traffic[i].lane, "same traffic every time")
	# A hard knock from behind and from the side.
	again.countdown = 0
	var victim := again.traffic[0]
	var bully := again.player
	bully.driver = null
	for r in again.racers.slice(0, 3):
		r.place(again.track, victim.distance + 600, 0)
	bully.place(again.track, victim.distance - 12, victim.offset * 0.75)
	bully.car.forward = 45
	for i in 60:
		again.advance(1.0 / 60)
	check(bully.car.speed() < 44, "the knock is felt")
	bully.place(again.track, victim.distance + 800, 0)
	for i in 60 * 12:
		again.advance(1.0 / 60)
	check(absf(victim.offset - victim.lane) < 0.1 and absf(victim.car.forward - victim.cruise) < 2
			and absf(angle_difference(victim.car.yaw, again.track.at(victim.distance).z)) < 0.1, "a knocked car drives on in its lane: %.1f at %.1f m/s" % [victim.offset, victim.car.forward])
	print("%s: TRAFFIC TEST %s" % [map, "FAILED" if failures else "PASSED"])
	quit(mini(failures, 1))
