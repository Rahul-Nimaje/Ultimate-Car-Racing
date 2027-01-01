extends SceneTree
## The award ceremony: nobody may be inside a thing or another person. Takes about a minute, as it looks at the
## skin of everybody eight times a second.
## godot --headless --script res://tests/overlap_test.gd -- three|two|one|champion

const MOST := 0.025  ## Metres. Skin that touches gives way; cloth and hair hide this much.

func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var count: int = {"three": 4, "two": 2, "one": 1, "champion": 3}[a[0]]
	var race := Race.new(1, 4, "harbor_loop")
	var people := ["Female_Adult_15", "Male_Adult_17", "Female_Adult_05", "Male_Adult_06"] if a[0] != "champion" else ["Male_Adult_12", "Female_Adult_03", "Female_Adult_08"]
	if a[0] == "one":
		people = ["Male_Adult_06"]
	var views: Array[CarView] = []
	for i in count:
		var r := Racer.new()
		r.name = "Racer %d" % i
		r.person = people[i]
		race.add(r, i)
		for k in 4:
			r.splits_ms.append(10000 * (k + 1) + i * 500)
		var v := CarView.new(Color.RED, i == 0)
		views.append(v)
		root.add_child(v)
	race.player = race.racers[mini(1, count - 1)]
	var podium := Podium.new(race, ["VENTO S"], a[0] == "champion")
	root.add_child(podium)
	var cam := Camera3D.new()
	root.add_child(cam)
	podium.step(0, cam, views)
	var overlap := Overlap.new(podium)
	var n := 0
	while not podium.step(1.0 / 30, cam, views) and podium._time < 140:
		n += 1
		if podium.order and not overlap.cars:
			for k in mini(3, podium.order.size()):
				overlap.cars.append(views[race.racers.find(podium.order[k])])
		if n % 4 == 0:
			overlap.look(4.0 / 30)
	var failures := 0
	for key: String in overlap.found:
		var f: Dictionary = overlap.found[key]
		if f.depth > MOST:
			failures += 1
			printerr("FAILED: %s, %.1f cm at %.1f s (%s)" % [key, f.depth * 100, f.time, f.part])
		elif OS.get_cmdline_user_args().size() > 1:
			print("%s, %.1f cm at %.1f s (%s)" % [key, f.depth * 100, f.time, f.part])
	print("%s: OVERLAP TEST %s" % [a[0], "FAILED" if failures else "PASSED"])
	quit(mini(failures, 1))
