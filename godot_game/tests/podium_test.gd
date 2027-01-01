extends SceneTree
## The award ceremony, picture by picture: nobody and nothing may jump, hands have to be on what they hold,
## the cup has to go from hand to hand, medals have to end round necks, and feet have to stay where they stand.
## godot --headless --script res://tests/podium_test.gd -- three|two|one|champion

const STEP := 1.0 / 30.0

var failures := 0
var said := {}


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		if not said.has(what.get_slice(" (", 0)):
			said[what.get_slice(" (", 0)] = true
			printerr("FAILED: ", what)


func _initialize() -> void:
	await process_frame
	var mode := OS.get_cmdline_user_args()[0]
	var count: int = {"three": 4, "two": 2, "one": 1, "champion": 3}[mode]
	var race := Race.new(1, 4, "harbor_loop")
	var people := ["Female_Adult_15", "Male_Adult_17", "Female_Adult_05", "Male_Adult_06"] if mode != "champion" else ["Male_Adult_12", "Female_Adult_03", "Female_Adult_08"]
	var views: Array[CarView] = []
	for i in count:
		var r := Racer.new()
		r.name = "Racer %d" % i
		r.person = people[i]
		race.add(r, i)
		for k in 4:
			r.splits_ms.append(10000 * (k + 1) + i * 500)
		var view := CarView.new(Color.RED, i == 0)
		views.append(view)
		root.add_child(view)
	race.player = race.racers[mini(1, count - 1)]
	var podium := Podium.new(race, ["VENTO S"], mode == "champion")
	root.add_child(podium)
	var camera := Camera3D.new()
	root.add_child(camera)
	var calls := []
	podium.revealed.connect(func(place: int) -> void: calls.append(place))
	var lifted := [0]
	podium.raised.connect(func() -> void: lifted[0] += 1)
	podium.step(0.0, camera, views)

	var steps := {}
	var places := {}  # of everything in the last picture
	var feet := {}
	var worst := {}
	var both := 0.0
	var carried := 0.0
	var highest := 0.0
	var climbed := 0.0
	var walked := {}
	var over := false
	while not over and podium._time < 140:
		over = podium.step(STEP, camera, views)
		var now := {"cup": podium.cup.position, "tray": podium._tray.position}
		for i in podium.medals.size():
			now["medal %d" % (i + 1)] = podium.medals[i].disc
			now["ribbon %d" % (i + 1)] = podium.medals[i].back
		var crew := {"guest": podium.guest, "official": podium.official}
		for i in podium.drivers.size():
			crew["driver %d" % (i + 1)] = podium.drivers[i]
		for who: String in crew:
			var person: Actor = crew[who]
			now[who] = person.position
			for side in 2:
				now["%s hand %d" % [who, side]] = person.palms[side].origin
				var key := "%s foot %d" % [who, side]
				now[key] = person.soles[side]
				if feet.get(key, false) and person.planted[side] and places.has(key) and not person.seat:
					check(places[key].distance_to(person.soles[side]) < 0.002, "%s slides (%.3f m at %.1f s)" % [key, places[key].distance_to(person.soles[side]), podium._time])
				feet[key] = person.planted[side] and not person.seat
				# The foot of the picture, not only of the plan.
				var ankle := person.part(Actor.SIDES[side] + "Foot")
				check(ankle.distance_to(person.soles[side]) < 0.24, "%s is off its print (%.2f m at %.1f s)" % [key, ankle.distance_to(person.soles[side]), podium._time])
			if places.has(who):
				walked[who] = walked.get(who, 0.0) + places[who].distance_to(person.position)
		for key: String in now:
			if places.has(key):
				var far: float = (places[key] as Vector3).distance_to(now[key])
				if far > worst.get(key, [0.0])[0]:
					worst[key] = [far, podium._time]
				# A quick swing is fine, a sudden one is not.
				var moved: Vector3 = now[key] - places[key]
				var change: float = moved.distance_to(steps.get(key, moved))
				steps[key] = moved
				if "hand" in key or "cup" in key or "medal" in key or "ribbon" in key:
					check(change < 0.1, "%s jerks (%.3f m at %.1f s)" % [key, change, podium._time])
		places = now
		# The cup.
		var plinth := Venue.PLINTH + Vector3(0, Venue.PLINTH_HIGH, 0)
		if not podium.holders.guest and not podium.holders.winner and podium.cup.position.distance_to(plinth) > 0.001:
			check(false, "the cup moves with nobody holding it (at %.1f s)" % podium._time)
		var winner: Actor = podium.drivers[0] if podium.drivers else null
		if podium.holders.guest and podium.holders.winner:
			both += STEP
		for who: String in ["guest", "winner"]:
			if podium.holders[who]:
				carried += STEP
				var person: Actor = podium.guest if who == "guest" else winner
				for side in 2:
					var out := Actor.aside(person.heading) * Actor._sign(side)
					var grip := podium.cup.position + (out * 0.292 + Vector3(0, Podium.CUP_HIGH, 0) if who == "guest" else out * 0.134 + Vector3(0, Podium.CUP_LOW, 0))
					var miss := person.palms[side].origin.distance_to(grip)
					check(miss < 0.05, "a hand of the %s is off the cup (%.2f m at %.1f s)" % [who, miss, podium._time])
		highest = maxf(highest, podium.cup.position.y)
		if winner:
			climbed = maxf(climbed, winner.position.y)
		# Medals in the guest's hands.
		for i in podium.medals.size():
			if podium.medals[i].get_meta("held", false):
				for pair: Array in [[Actor.RIGHT, podium.medals[i].left], [Actor.LEFT, podium.medals[i].right]]:
					var miss := podium.guest.palms[pair[0]].origin.distance_to(pair[1])
					check(miss < (0.02 if podium._gripped > 0.95 else 0.12), "a hand of the guest is off ribbon %d (%.2f m at %.1f s)" % [i + 1, miss, podium._time])
	check(over, "it ends")
	check(podium._time < 100 or mode == "champion", "it lasts %.0f s" % podium._time)
	var best := mini(count, 3)
	check(podium.drivers.size() == best, "%d drivers" % podium.drivers.size())
	check(calls == range(best, 0, -1), "called in the order %s" % str(calls))
	check(lifted[0] == 1, "the cup is raised once")
	check(both > 0.7, "both hold the cup for %.1f s" % both)
	check(highest > Venue.BLOCKS[0].y + 1.65, "the cup goes up to %.2f m" % highest)
	check(absf(climbed - Venue.BLOCKS[0].y) < 0.01, "the winner stands on the block, at %.2f m" % climbed)
	for i in best:
		var neck := podium.drivers[i].part("Neck")
		check(podium._worn[i] and podium.medals[i].back.distance_to(neck) < 0.13, "medal %d is round the neck" % (i + 1))
		check(walked["driver %d" % (i + 1)] > 5, "driver %d walks %.1f m" % [i + 1, walked["driver %d" % (i + 1)]])
		check(podium.drivers[i].mood() > 0.4, "driver %d smiles" % (i + 1))
	# Metres from one picture to the next, of thirty a second.
	for key: String in worst:
		var most := 0.075 if key in ["guest", "official"] or key.length() == 8 and key.begins_with("driver") else 0.24 if "hand" in key else 0.24 if "foot" in key else 0.13
		check(worst[key][0] < most, "%s jumps (%.3f m at %.1f s)" % [key, worst[key][0], worst[key][1]])
	if OS.get_cmdline_user_args().size() > 1:
		print(worst)
	print("%s, %.0f s, both hold the cup %.1f s: PODIUM TEST %s" % [mode, podium._time, both, "FAILED" if failures else "PASSED"])
	quit(mini(failures, 1))
