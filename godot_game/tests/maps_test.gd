extends SceneTree
## One map per run, so they can run side by side: godot --headless --script res://tests/maps_test.gd -- old_town
## Its shape, the ground its scenery needs, a race on it, and that game, app and database know the same maps.

const PAVED := Track.HALF_WIDTH + 8.2  ## Road and pavement, from the middle.

var failures := 0
var map := ""
var track: Track


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAILED: %s: %s" % [map, what])


func _initialize() -> void:
	map = OS.get_cmdline_user_args()[0]
	check(Track.ALL.has(map), "is a map")
	track = Track.new(map)
	_shape()
	_scenery()
	_same_everywhere()
	_race()
	if failures == 0:
		print("%s: ALL MAP TESTS PASSED" % map)
	quit(mini(failures, 1))


func _shape() -> void:
	var last := track.segments[-1]
	var end := last.pose(last.length)
	check(Vector2(end.x, end.y).length() < 0.01 and absf(end.z - TAU) < 0.001, "track closes: %s" % end)
	check(track.segments[0].curvature == 0 and track.segments[0].length >= 90, "straight after the start")
	check(last.curvature == 0 and last.length >= 55, "straight before the start")
	for part in track.segments:
		check(part.curvature == 0 or 1 / absf(part.curvature) > PAVED + 5, "room inside the bend at %.0f" % part.start)
	var s := 0.0
	while s < track.length:
		for side: float in [-8.0, 0.0, 8.0]:
			var found := track.locate(track.point(s, side), s + 3)
			check(absf(track.gap(s, found.x)) < 0.02 and absf(found.y - side) < 0.02, "locate %.0f %.0f" % [s, side])
		var t := 0.0
		while t < s:
			if absf(track.gap(s, t)) > 95:
				check(track.point(s).distance_to(track.point(t)) > PAVED * 2 + 10, "roads at %.0f and %.0f are apart" % [s, t])
			t += 5
		s += 5


## Every stretch of ground the scenery takes, as points on it.
func _scenery() -> void:
	var place: Dictionary = City.PLACES[map]
	var grounds := {}
	for i in place.homes.size():
		var street: Vector3 = place.homes[i]
		grounds["homes %d" % i] = [street.x - 3, street.y + 3, street.z, Track.HALF_WIDTH + 32]
	grounds.park = [place.park.x - 4, place.park.y + 4, 1.0, Track.HALF_WIDTH + 77]
	if place.has("river"):
		grounds.river = [place.river.x, place.river.y, -1.0, Track.HALF_WIDTH + 125]
	var points := {}
	for ground: String in grounds:
		var g: Array = grounds[ground]
		points[ground] = PackedVector2Array()
		check(track.index_at(g[0]) == track.index_at(g[1]) and track.curvature(g[0]) == 0, "%s lies beside a straight" % ground)
		for i in 21:
			for k in 12:
				points[ground].append(track.point(lerpf(g[0], g[1], i / 20.0), g[2] * lerpf(Track.HALF_WIDTH + 9, g[3], k / 11.0)))
		var s := 0.0
		var nearest := INF
		while s < track.length:
			for p: Vector2 in points[ground]:
				nearest = minf(nearest, p.distance_to(track.point(s)))
			s += 4
		check(nearest > PAVED, "%s keeps off the road: %.1f m" % [ground, nearest])
	for a: String in points:
		for b: String in points:
			if a >= b:
				continue
			var nearest := INF
			for p: Vector2 in points[a]:
				for q: Vector2 in points[b]:
					nearest = minf(nearest, p.distance_to(q))
			check(nearest > 8, "%s and %s are apart: %.1f m" % [a, b, nearest])


## The `races` table and the little maps in the app describe the same tracks.
func _same_everywhere() -> void:
	var home := ProjectSettings.globalize_path("res://").path_join("..")
	var sql := ""
	for file in DirAccess.get_files_at(home + "/supabase/migrations"):
		sql += FileAccess.get_file_as_string(home + "/supabase/migrations/" + file)
	var row := RegEx.create_from_string("\\('%s',\\s*'([^']+)',\\s*'circuit',\\s*(\\d+),\\s*(\\d+),\\s*(\\d+)," % map).search(sql)
	check(row != null, "is in the database")
	if row:
		check(row.get_string(1) == track.name, "has the same name in the database")
		_fastest(int(row.get_string(2)), int(row.get_string(3)), int(row.get_string(4)))
	var dart := FileAccess.get_file_as_string(home + "/flutter_app/lib/services/tracks.dart")
	var entry := RegEx.create_from_string("'%s': \\[([^\\]]*)\\]" % map).search(dart)
	check(entry != null and dart.contains("'%s': '%s'" % [map, track.name]), "is in the app")
	if entry == null:
		return
	var numbers: Array[float] = []
	for n in RegEx.create_from_string("-?\\d+(\\.\\d+)?").search_all(entry.get_string(1)):
		numbers.append(float(n.get_string()))
	var mine: Array[float] = []
	for piece: Variant in Track.ALL[map].layout:
		mine.append_array([piece.x, piece.y] if piece is Vector2 else [piece])
	mine.append_array([0, 0])  # the app closes with a bend of nothing
	check(numbers == mine, "has the same shape in the app: %s" % [numbers])


## No honest race may be refused, not even a perfect one in the best car.
func _fastest(laps: int, per_lap: int, least: int) -> void:
	var race := Race.new(laps, per_lap, map)
	var r := Racer.new()
	r.car.top_speed = 330 * 1.09 / 3.6
	r.car.acceleration = 10 * 1.29
	r.car.braking = 12.5 * 1.16
	r.car.grip_g = 1.32 * 1.10
	r.car.hold = 1.5  # as the player's
	r.driver = Driver.new(1.15)  # uses some of that, which the usual drivers do not
	race.add(r)
	race.player = r
	for i in 60 * 400:
		race.advance(1.0 / 60)
		if race.is_done(r):
			break
	check(race.is_done(r), "the best car finishes")
	var best := r.splits_ms[-1] if r.splits_ms else 0
	print("%s: %.0f m, best car %d ms, least allowed %d ms" % [map, track.length, best, least])
	check(best > least * 1.1, "min_time_ms leaves margin: %d" % best)
	check(best < least * 1.5, "min_time_ms stops nonsense: %d" % best)


func _race() -> void:
	var race := Race.new(2, 8, map)
	for i in 4:
		var r := Racer.new()
		r.driver = Driver.new([0.93, 0.90, 0.88, 0.95][i], [-3.0, 0.0, 3.0, 0.0][i])
		race.add(r)
	race.player = race.racers[3]
	var overlaps := 0
	var scraped := 0
	for i in 60 * 300:
		race.advance(1.0 / 60)
		for a in 4:
			scraped += int(absf(race.racers[a].offset) > 7.7)
			for b in a:
				overlaps += int(race.racers[a].car.position.distance_to(race.racers[b].car.position) < 1.8)
		if race.racers.all(race.is_done):
			break
	print("%s: starter cars finish two laps in %s ms, %.1f s at the barrier" % [map, race.racers.map(func(r: Racer) -> int: return r.splits_ms[-1] if r.splits_ms else 0), scraped / 60.0])
	check(race.racers.all(race.is_done), "whole grid finishes")
	check(overlaps == 0, "cars do not pass through each other")
	check(scraped < 60 * 3, "rivals stay off the barriers")
