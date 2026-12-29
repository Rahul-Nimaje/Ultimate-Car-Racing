class_name City
extends Node3D
## Builds the city round a track from its shape. Visual only: Racer enforces the barriers.

const EDGE := Track.HALF_WIDTH
const SODIUM := Color(1.0, 0.66, 0.28)
## What stands along each track, in metres from the start; everything lies beside a straight.
## homes: from, to, side (1 is right). park: from, to, always on the right. river: from, to, always on the left.
## floors: fewest and most above the shops. facades: more often listed, more often built.
const PLACES := {
	"harbor_loop": {"homes": [Vector3(1206, 1504, -1), Vector3(664, 790, 1), Vector3(664, 790, -1), Vector3(1632, 1776, -1)],
		"park": Vector2(1206, 1504), "park_name": "HARBOR PARK", "mall": 150.0, "mall_name": "HARBOR MALL",
		"floors": Vector2i(3, 13), "facades": ["stone", "018A", "stone", "009", "stone", "020A", "017"]},
	"skyline_ring": {"homes": [Vector3(1412, 1540, -1)],
		"park": Vector2(686, 820), "park_name": "SKYLINE GARDENS", "mall": 150.0, "mall_name": "SKYLINE MALL",
		"floors": Vector2i(9, 26), "facades": ["017", "009", "017", "018A", "009"]},
	"old_town": {"homes": [Vector3(580, 874, -1), Vector3(1132, 1316, -1), Vector3(1132, 1316, 1), Vector3(244, 320, -1)],
		"park": Vector2(590, 864), "park_name": "OLD TOWN GREEN", "mall": 130.0, "mall_name": "MARKET HALL",
		"floors": Vector2i(1, 4), "facades": ["stone", "018A", "stone", "020A"]},
	"riverside": {"homes": [Vector3(2230, 2508, -1), Vector3(888, 998, -1), Vector3(1130, 1256, -1)],
		"park": Vector2(2226, 2512), "park_name": "RIVERSIDE PARK", "mall": 210.0, "mall_name": "RIVERSIDE MALL",
		"river": Vector2(1734, 2072),
		"floors": Vector2i(2, 10), "facades": ["stone", "009", "020A", "018A", "017"]},
}

var _track: Track
var _place: Dictionary
var _middle: Vector2  ## Of the track, and half its size.
var _half: Vector2
var _gates: Array[StandardMaterial3D] = []
var _random := RandomNumberGenerator.new()
var _heads := PackedVector3Array()
var _reserved: Array[Vector3] = []  ## x, y and radius of ground that city blocks must leave free.
var crowd := Crowd.new()
var world: Environment
var _extras: Array[Light3D] = []  ## Lights that slow phones do without.
var _near_lamps: Array[OmniLight3D] = []
var _boards: Array[Transform3D] = []  ## Neon boards on the house fronts.
var _cars: Node3D
var _letters: Array[Label3D] = []
var _houses: Array[GeometryInstance3D] = []
var _signs := Image.create(256, 2, false, Image.FORMAT_RGBA8)  ## Their colours along the road, for its reflections.
var _road_mat := ShaderMaterial.new()


func _init(race: Race) -> void:
	_track = race.track
	_place = PLACES[_track.id]
	var bounds := Rect2(_track.point(0), Vector2.ZERO)
	for k in ceili(_track.length / 8):
		bounds = bounds.expand(_track.point(k * 8.0))
	_middle = bounds.get_center()
	_half = bounds.size / 2
	_random.seed = 7
	_sky()
	_ground()
	_road()
	_barriers()
	_lamps()
	_park()
	if _place.has("river"):
		_river()
	_homes()
	_buildings()
	_spectators()
	_checkpoints(race)
	_neon()
	_parked()


## Choses how the road reflects, and how much it streaks at this speed.
func mirror(on: bool) -> void:
	_road_mat.shader = preload("res://view/road_mirror.gdshader") if on else preload("res://view/road.gdshader")


## How far away shop names and parked cars are still drawn.
func detail_to(distance: float) -> void:
	for label in _letters:
		label.visibility_range_end = distance
	for group: GeometryInstance3D in _cars.get_children():
		group.visibility_range_end = distance
	for group in _houses:
		group.visibility_range_end = 150 + distance * 2.2


func rush(speed: float) -> void:
	_road_mat.set_shader_parameter("rush", speed)


func _neon() -> void:
	add_child(Neon.new(_boards))
	_road_mat.set_shader_parameter("signs", ImageTexture.create_from_image(_signs))


## A neon board at the edge of a house front, readable along the road.
func _hang_board(s: float, side: float, out: float) -> void:
	var design := _boards.size() % Neon.WORDS.size()
	var yaw := _track.at(s).z
	var p := _track.point(s, side * out)
	_boards.append(Transform3D(Basis(Vector3.UP, -yaw + PI / 2), Vector3(p.x, 10.4, p.y)))
	var color: Color = Neon.BACK[design]
	if color.get_luminance() < 0.05:
		color = Neon.INK[design]
	var middle := int(s / _track.length * _signs.get_width())
	for k in range(-1, 2):
		_signs.set_pixel(posmod(middle + k, _signs.get_width()), 1 if side > 0 else 0, Color(color, 1.0 if k == 0 else 0.45))


func _parked() -> void:
	var places: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		var s := 4.0
		while s < _track.length - 6:
			var bend := false
			for ahead: float in [-6.0, 0.0, 6.0]:
				bend = bend or _track.curvature(fposmod(s + ahead, _track.length)) != 0.0
			var middle := _track.point(s, side * (EDGE + 6.2))
			var free := not StartLine.covers(_track, s, 4)
			for spot in _reserved:
				free = free and Vector2(spot.x, spot.y).distance_to(middle) > spot.z + 3
			if not bend and free and _random.randf() < 0.62:
				var pose := _beside(s, side * (EDGE + 6.2), 0.12, _random.randf_range(-0.02, 0.02))
				places.append(pose)
			s += _random.randf_range(5.6, 7.4)
	_cars = Parked.new(places)
	add_child(_cars)


func highlight(gate: int) -> void:
	for i in _gates.size():
		_gates[i].emission_energy_multiplier = 3.5 if i == gate else 0.25


## Without moonlight every pixel is cheaper to light. A brighter sky makes up for it.
func light_simply(on: bool) -> void:
	for lamp in _extras:
		lamp.visible = not on
	world.ambient_light_energy = Mood.now.ambient * (1.3 if on else 1.0)


## Moves a few real lights to the street lamps nearest the player, so lamps sweep over the cars.
func light_around(at: Vector3, coats: Array[ShaderMaterial]) -> void:
	# Lamps alternate sides at a fixed spacing, so the nearest ones are consecutive.
	var nearest := 0
	for i in _heads.size():
		if _heads[i].distance_squared_to(at) < _heads[nearest].distance_squared_to(at):
			nearest = i
	for k in range(-1, 2):
		var i := posmod(nearest + k, _heads.size())
		var light := _near_lamps[posmod(i, 3)]
		light.position = _heads[i]
		# Fades with distance, so that reassigning a light is not visible.
		var strength := clampf(1.6 - _heads[i].distance_to(at) / 30.0, 0, 1)
		light.light_energy = 7.0 * strength * Mood.now.lamplight
		# The paint shader mirrors the same lamps.
		for coat in coats:
			coat.set_shader_parameter(["lamp_a", "lamp_b", "lamp_c"][posmod(i, 3)],
					Vector4(_heads[i].x, _heads[i].y, _heads[i].z, strength * Mood.now.lamplight))


func _sky() -> void:
	var look := PanoramaSkyMaterial.new()
	look.panorama = load(Mood.now.sky)
	look.energy_multiplier = Mood.now.sky_energy
	var sky := Sky.new()
	sky.sky_material = look
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env := Environment.new()
	world = env
	env.background_mode = Environment.BG_COLOR  # the dome below hides it; the capture is only for reflections
	env.background_color = Color(0.04, 0.04, 0.09)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if Mood.label == "day" else Environment.AMBIENT_SOURCE_COLOR
	env.sky_rotation.y = 0.9 * Mood.now.daylight
	env.tonemap_exposure = Mood.now.exposure
	env.ambient_light_color = Color(0.5, 0.52, 0.68)
	env.ambient_light_energy = Mood.now.ambient
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Mood.now.fog
	env.fog_density = Mood.now.fog_density
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = Mood.now.glow
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	var holder := WorldEnvironment.new()
	holder.environment = env
	add_child(holder)

	var dome := SphereMesh.new()
	dome.radius = 1300
	dome.height = 2600
	var night := ShaderMaterial.new()
	night.shader = preload("res://view/sky.gdshader")
	Mood.tune(night)
	if Mood.now.dome:
		night.set_shader_parameter("photo", load(Mood.now.dome))
		night.set_shader_parameter("turn", -0.12)
	MeshKit.add(self, dome, night, Vector3(_middle.x, 0, _middle.y))

	var moon := DirectionalLight3D.new()
	moon.rotation = Mood.now.sun
	moon.light_color = Mood.now.sun_color
	moon.light_energy = Mood.now.sun_energy
	# No shadow map: it cost a fifth of the frame and is barely visible at night.
	# Cars get a painted contact shadow instead.
	add_child(moon)
	if Mood.label == "night":
		_extras.append(moon)


func _ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2600, 2600)
	MeshKit.add(self, plane, MeshKit.material(Color(0.03, 0.032, 0.04).lerp(Color(0.17, 0.17, 0.17), Mood.now.daylight), 0.95), Vector3(_middle.x, -0.08, _middle.y))


## Strip following the track between two (offset, height) edges. UV holds (offset, distance).
func _ribbon(a: Vector2, b: Vector2, mat: Material, stripe := Callable()) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := ceili(_track.length / 3.0)
	for i in steps:
		var s0 := _track.length * i / steps
		var s1 := _track.length * (i + 1) / steps
		var color: Color = stripe.call(s0, i) if stripe.is_valid() else Color.WHITE
		for corner: Array in [[a, s0], [b, s0], [b, s1], [a, s0], [b, s1], [a, s1]]:
			var edge: Vector2 = corner[0]
			var p := _track.point(corner[1], edge.x)
			st.set_color(color)
			st.set_uv(Vector2(edge.x, corner[1]))
			st.add_vertex(Vector3(p.x, edge.y, p.y))
	st.generate_normals()
	st.generate_tangents()
	MeshKit.add(self, st.commit(), mat)


func _road() -> void:
	var mat := _road_mat
	mirror(false)
	mat.render_priority = -10  # everything see-through lies on top of it
	Mood.tune(mat)
	mat.set_shader_parameter("road_length", _track.length)
	mat.set_shader_parameter("asphalt", preload("res://assets/road/asphalt_02_diff.jpg"))
	mat.set_shader_parameter("bumps", preload("res://assets/road/asphalt_02_nor_gl.jpg"))
	mat.set_shader_parameter("roughness_map", preload("res://assets/road/asphalt_02_rough.jpg"))
	_ribbon(Vector2(EDGE, 0), Vector2(-EDGE, 0), mat)
	var pavement := MeshKit.material(Color(0.09, 0.09, 0.1).lerp(Color(0.26, 0.26, 0.255), Mood.now.daylight), 0.9)
	pavement.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ribbon(Vector2(EDGE + 8.2, 0.12), Vector2(EDGE + 0.5, 0.12), pavement)
	_ribbon(Vector2(-EDGE - 0.5, 0.12), Vector2(-EDGE - 8.2, 0.12), pavement)


func _barriers() -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var paint := func(s: float, i: int) -> Color:
		if _track.curvature(s) == 0.0 and _track.curvature(s + 25) == 0.0:
			return Color(0.27, 0.27, 0.28).lerp(Color(0.56, 0.56, 0.55), Mood.now.daylight)
		return Color(0.85, 0.12, 0.1) if i % 2 else Color(0.9, 0.9, 0.9)
	for side: float in [-1.0, 1.0]:
		_ribbon(Vector2(side * EDGE, 0), Vector2(side * (EDGE + 0.12), 0.85), mat, paint)
		_ribbon(Vector2(side * (EDGE + 0.12), 0.85), Vector2(side * (EDGE + 0.4), 0.85), mat, paint)
		_ribbon(Vector2(side * (EDGE + 0.4), 0.85), Vector2(side * (EDGE + 0.5), 0), mat, paint)


func _lamps() -> void:
	var poles: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var pools: Array[Transform3D] = []
	var s := 12.0
	var i := 0
	while s < _track.length - 8:
		var side := 1.0 if i % 2 else -1.0
		var turn := Basis(Vector3.UP, -_track.at(s).z)
		var place := func(offset: float, y: float) -> Vector3:
			var p := _track.point(s, side * offset)
			return Vector3(p.x, y, p.y)
		poles.append(Transform3D(turn, place.call(EDGE + 1.4, 3.9)))
		arms.append(Transform3D(turn, place.call(EDGE - 0.3, 7.7)))
		heads.append(Transform3D(turn, place.call(EDGE - 2.0, 7.62)))
		_heads.append(place.call(EDGE - 2.0, 7.3))
		pools.append(Transform3D(turn, place.call(EDGE - 3.5, 0.02)))
		s += 27.0
		i += 1
	for n in 3:
		var light := OmniLight3D.new()
		light.omni_range = 24
		light.light_color = SODIUM
		light.light_specular = 0.8
		add_child(light)
		_near_lamps.append(light)
	var steel := MeshKit.material(Color(0.1, 0.1, 0.12), 0.5, 0.5)
	MeshKit.instances(self, MeshKit.cylinder(0.09, 7.8, 6), steel, poles)
	MeshKit.instances(self, MeshKit.box(Vector3(0.09, 0.09, 3.6)), steel, arms)
	MeshKit.instances(self, MeshKit.box(Vector3(0.3, 0.1, 1.0)), MeshKit.material(SODIUM, 0.5, 0, 6 if Mood.label == "night" else 3), heads)
	# Painted light: dozens of real lamps would be far too slow on phones.
	var pool := PlaneMesh.new()
	pool.size = Vector2(24, 17)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_color = Color(SODIUM, 0.13 * Mood.now.lamplight)
	glow.albedo_texture = CarView.glow_texture()
	MeshKit.instances(self, pool, glow, pools)


## Flat ground beside a straight, from distance s0 to s1 and offset a to b. UV is in metres.
func _patch(s0: float, s1: float, a: float, b: float, y: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector2 in [Vector2(s0, a), Vector2(s1, a), Vector2(s1, b), Vector2(s0, a), Vector2(s1, b), Vector2(s0, b)]:
		var p := _track.point(corner.x, corner.y)
		st.set_uv(corner)
		st.set_normal(Vector3.UP)
		st.set_tangent(Plane(1, 0, 0, 1))
		st.add_vertex(Vector3(p.x, y, p.y))
	var ground: StandardMaterial3D = mat.duplicate()
	ground.cull_mode = BaseMaterial3D.CULL_DISABLED
	MeshKit.add(self, st.commit(), ground)
	for s in range(int(s0) + 8, int(s1), 16):
		for d in range(int(minf(a, b)) + 8, int(maxf(a, b)) + 1, 14):
			var p := _track.point(s, d)
			_reserved.append(Vector3(p.x, p.y, 9))


## Pose beside the track with local +Z towards the road.
func _beside(s: float, offset: float, y := 0.0, turn := 0.0) -> Transform3D:
	var p := _track.point(s, offset)
	var yaw := _track.at(s).z
	return Transform3D(Basis(Vector3.UP, -yaw + (PI if offset > 0 else 0.0) + turn), Vector3(p.x, y, p.y))


## Trees of both kinds, each with its own size and turn.
func _plant(spots: Array[Transform3D]) -> void:
	for kind in 2:
		var group: Array[Transform3D] = []
		for i in range(kind, spots.size(), 2):
			group.append(spots[i].rotated_local(Vector3.UP, _random.randf() * TAU).scaled_local(Vector3.ONE * _random.randf_range(0.8, 1.25)))
		# Small groups, so those out of view or far away cost little.
		for i in range(0, group.size(), 8):
			MeshKit.instances(self, ModelKit.mesh("trees", ["TreeA", "TreeB"][kind]), null, group.slice(i, i + 8))


func _homes() -> void:
	var styles := [
		["HouseA", {"Wall": "Brick", "Roof": "Slate"}], ["HouseB", {"Wall": "Stucco", "Roof": "Clay"}],
		["HouseC", {"Wall": "Blue stucco", "Roof": "Slate"}], ["HouseB", {"Wall": "Brick", "Roof": "Slate"}],
		["HouseC", {"Wall": "Stucco", "Roof": "Clay"}],
	]
	var meshes: Array[Mesh] = []
	for style: Array in styles:
		meshes.append(ModelKit.flat(style[0], style[1]))
	var last := -1
	var porches: Array[Transform3D] = []
	for street: Vector3 in _place.homes:
		var side := street.z
		_patch(street.x - 3, street.y + 3, side * (EDGE + 5), side * (EDGE + 32), 0.10, ModelKit.material("Grass"))
		var plots: Array = styles.map(func(_x: Array) -> Array[Transform3D]: return [] as Array[Transform3D])
		var trees: Array[Transform3D] = []
		var s := street.x + 6
		while s < street.y - 5:
			var pick := (last + 1 + _random.randi() % (styles.size() - 1)) % styles.size()  # never the same twice in a row
			last = pick
			var home := _beside(s, side * (EDGE + 14.8), 0.10)
			plots[pick].append(home)
			for k in _random.randi_range(1, 3):  # on the lawn behind the garden wall
				crowd.stand(home * Transform3D(Basis.IDENTITY, Vector3(-4.6 + k * 1.3 + _random.randf(), 0, _random.randf_range(6.4, 7.7))), s)
			if styles[pick][0] == "HouseB":  # on the balcony
				for x: float in [-0.9, 0.8]:
					crowd.stand(home * Transform3D(Basis.IDENTITY, Vector3(x, 3.17, 5.35)), s)
			else:  # on the doorstep
				crowd.stand(home * Transform3D(Basis.IDENTITY, Vector3(-0.2 if styles[pick][0] == "HouseA" else 1.0, 0.35, 4.75)), s)
			# Porch light on the front wall and on the ground before the door.
			porches.append(home * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.6, 2.2, 4.25)))
			porches.append(home * Transform3D(Basis.IDENTITY, Vector3(0.6, 0.08, 6.2)))
			if _random.randf() < 0.6:
				trees.append(_beside(s + 7.7, side * (EDGE + 7.4 + _random.randf() * 2), 0.1))
			trees.append(_beside(s + _random.randf_range(-6, 6), side * (EDGE + 25 + _random.randf() * 4), 0.1))
			s += 15.6
		for i in styles.size():
			var before := get_child_count()
			MeshKit.spread(self, meshes[i], null, plots[i], PackedColorArray(), 160)
			for group: GeometryInstance3D in get_children().slice(before):
				_houses.append(group)
		_plant(trees)
	var wash := PlaneMesh.new()
	wash.size = Vector2(9, 7)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_color = Color(1.0, 0.62, 0.28, 0.30)
	glow.albedo_texture = CarView.glow_texture()
	MeshKit.instances(self, wash, glow, porches)


func _park() -> void:
	var park: Vector2 = _place.park
	var near := EDGE + 5.0
	var far := near + 72
	var links: Array[float] = [park.x + 20, (park.x + park.y) / 2 - 1.6, park.y - 20]
	if park.y - park.x > 200:
		links.append_array([park.x + 85, park.y - 85])
	var middle := (park.x + park.y) / 2
	_patch(park.x - 4, park.y + 4, near, far, 0.10, ModelKit.material("Grass"))
	# A path along the road, one at the back, and links between them.
	var paths: Array[Rect2] = [Rect2(park.x, near + 9, park.y - park.x, 3.2), Rect2(park.x, near + 48, park.y - park.x, 3.2)]
	for s in links:
		paths.append(Rect2(s, near, 3.2, 50))
	for i in paths.size():
		var r := paths[i]
		_patch(r.position.x, r.end.x, r.position.y, r.end.y, 0.115 + 0.004 * i, ModelKit.material("Gravel"))

	# Pond with a fountain.
	var pond := _beside(middle, near + 29, 0.13)
	var water := MeshKit.material(Color(0.012, 0.03, 0.045), 0.04, 0.3)
	MeshKit.add(self, MeshKit.cylinder(14.5, 0.12, 48), ModelKit.material("Gravel"), pond.origin)
	var rim := TorusMesh.new()
	rim.inner_radius = 10.6
	rim.outer_radius = 11.6
	rim.rings = 48
	rim.ring_segments = 8
	MeshKit.add(self, rim, ModelKit.material("Stone"), pond.origin + Vector3(0, 0.1, 0))
	MeshKit.add(self, MeshKit.cylinder(10.8, 0.1, 48), water, pond.origin + Vector3(0, 0.22, 0))
	for tier: Array in [[2.4, 0.5, 0.45], [0.35, 1.4, 1.2], [1.5, 0.22, 1.9], [0.22, 0.9, 2.4], [0.8, 0.16, 2.8]]:
		MeshKit.add(self, MeshKit.cylinder(tier[0], tier[1], 24), ModelKit.material("Stone"), pond.origin + Vector3(0, tier[2], 0))
	_fountain(pond.origin + Vector3(0, 2.9, 0))
	var glow := OmniLight3D.new()
	glow.position = pond.origin + Vector3(0, 1.2, 0)
	glow.omni_range = 16
	glow.light_energy = 3
	glow.light_color = Color(0.55, 0.8, 1.0)
	add_child(glow)
	_extras.append(glow)

	var posts: Array[Transform3D] = []
	var globes: Array[Transform3D] = []
	var pools: Array[Transform3D] = []
	var benches: Array[Transform3D] = []
	for row: float in [near + 13.4, near + 47]:
		for k in int((park.y - park.x - 8) / 15.7) + 1:
			var s := park.x + 8 + k * 15.7
			posts.append(_beside(s, row, 1.8))
			globes.append(_beside(s, row, 3.65))
			pools.append(_beside(s, row, 0.16))
			if k % 2 == 0:
				benches.append(_beside(s + 5, row + (0.4 if row < near + 20 else -0.4), 0.1))
	MeshKit.instances(self, MeshKit.cylinder(0.06, 3.6, 8), ModelKit.material("Metal"), posts)
	var globe := SphereMesh.new()
	globe.radius = 0.2
	globe.height = 0.4
	globe.radial_segments = 12
	globe.rings = 6
	MeshKit.instances(self, globe, MeshKit.material(Color(1.0, 0.82, 0.58), 0.5, 0, 3.5), globes)
	var pool := PlaneMesh.new()
	pool.size = Vector2(15, 15)
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shine.albedo_color = Color(0.85, 0.72, 0.36, 0.34)
	shine.albedo_texture = CarView.glow_texture()
	MeshKit.instances(self, pool, shine, pools)

	var slats: Array[Transform3D] = []
	var legs: Array[Transform3D] = []
	for bench in benches:
		for k in 4:
			slats.append(bench * Transform3D(Basis.from_scale(Vector3(1.8, 0.04, 0.1)), Vector3(0, 0.45, 0.2 - k * 0.12)))
		for k in 3:
			slats.append(bench * Transform3D(Basis.from_scale(Vector3(1.8, 0.1, 0.04)), Vector3(0, 0.6 + k * 0.13, -0.24 - k * 0.03)))
		for x: float in [-0.75, 0.75]:
			legs.append(bench * Transform3D(Basis.from_scale(Vector3(0.06, 0.45, 0.48)), Vector3(x, 0.22, 0)))
			legs.append(bench * Transform3D(Basis.from_scale(Vector3(0.06, 0.5, 0.05)), Vector3(x, 0.68, -0.3)))
	var cube := MeshKit.box(Vector3.ONE)
	MeshKit.instances(self, cube, ModelKit.material("Wood"), slats)
	MeshKit.instances(self, cube, ModelKit.material("Metal"), legs)

	_railing(park, near + 0.3, middle)
	for x: float in [-4.6, 4.6]:
		MeshKit.add(self, MeshKit.box(Vector3(0.8, 3.6, 0.8)), ModelKit.material("Brick"), _beside(middle + x, near + 0.4, 1.8).origin)
		MeshKit.add(self, MeshKit.box(Vector3(1.05, 0.2, 1.05)), ModelKit.material("Stone"), _beside(middle + x, near + 0.4, 3.7).origin)
	var beam := _beside(middle, near + 0.4, 4.0)
	MeshKit.add(self, MeshKit.box(Vector3(10, 0.75, 0.2)), ModelKit.material("Metal"), beam.origin, beam.basis.get_euler())
	var name_at := _beside(middle, near + 0.2, 4.0)
	_sign(_place.park_name, name_at.origin, name_at.basis.get_euler().y, 0.0075, 0)

	# People along the railing, at the gate and round the pond.
	var at_rail := park.x + 8
	while at_rail < park.y - 6:
		for k in _random.randi_range(1, 4):
			crowd.stand(_beside(at_rail + k * 0.85, near + _random.randf_range(0.9, 2.2), 0.1), at_rail)
		at_rail += _random.randf_range(7, 15)
	for k in 7:
		crowd.stand(_beside(middle - 13 + k * 4.2 + _random.randf(), near + 15.4 + _random.randf(), 0.1), middle)

	var trees: Array[Transform3D] = []
	var tries := 0
	while trees.size() < int(78 * minf((park.y - park.x) / 298, 1)) and tries < 2000:
		tries += 1
		var spot := Vector2(_random.randf_range(park.x + 3, park.y - 3), _random.randf_range(near + 3, far - 3))
		var clear := spot.distance_to(Vector2(middle, near + 29)) > 19
		for r in paths:
			clear = clear and not r.grow(2.2).has_point(spot)
		for other in trees:
			clear = clear and other.origin.distance_to(_beside(spot.x, spot.y, 0.1).origin) > 6
		if clear:
			trees.append(_beside(spot.x, spot.y, 0.1))
	# Neighbours along the road end up in the same group.
	trees.sort_custom(func(a: Transform3D, b: Transform3D) -> bool: return a.origin.x < b.origin.x)
	_plant(trees)


## Iron railing from `along.x` to `along.y`, open around `gate`.
func _railing(along: Vector2, offset: float, gate := -INF) -> void:
	var rails: Array[Transform3D] = []
	for k in int((along.y - along.x) / 3):
		var s := along.x + 1.5 + k * 3
		if absf(s - gate) < 5:
			continue
		var at := _beside(s, offset, 0.1)
		for y: float in [0.25, 1.05]:
			rails.append(at * Transform3D(Basis.from_scale(Vector3(3, 0.04, 0.04)), Vector3(0, y, 0)))
		for n in 8:
			rails.append(at * Transform3D(Basis.from_scale(Vector3(0.025, 1.2, 0.025)), Vector3(-1.5 + n * 0.375, 0.6, 0)))
	MeshKit.spread(self, MeshKit.box(Vector3.ONE), ModelKit.material("Metal"), rails, PackedColorArray(), 160)


## Water behind a railing, with people on the promenade and trees on the far bank.
func _river() -> void:
	var from: float = _place.river.x
	var to: float = _place.river.y
	var near := EDGE + 8.0
	var bank := near + 95
	_patch(from, to, -near, -bank, 0.04, MeshKit.material(Color(0.012, 0.03, 0.045).lerp(Color(0.05, 0.12, 0.15), Mood.now.daylight), 0.06, 0.3))
	_patch(from, to, -bank, -bank - 22, 0.10, ModelKit.material("Grass"))
	# Stone edge, so that the water lies below the pavement.
	var edges: Array[Transform3D] = []
	for offset: float in [near, bank]:
		edges.append(_beside((from + to) / 2, -offset, 0.12) * Transform3D(Basis.from_scale(Vector3(to - from, 0.3, 0.7)), Vector3.ZERO))
	for s: float in [from, to]:
		edges.append(_beside(s, -(near + bank) / 2, 0.12) * Transform3D(Basis.from_scale(Vector3(0.7, 0.3, bank - near)), Vector3.ZERO))
	MeshKit.instances(self, MeshKit.box(Vector3.ONE), ModelKit.material("Stone"), edges)
	_railing(_place.river, -(near - 0.5))
	var s := from + 6
	while s < to - 6:
		for k in _random.randi_range(1, 4):
			crowd.stand(_beside(s + k * 0.85, -(near - _random.randf_range(1.2, 2.4)), 0.12), s)
		s += _random.randf_range(9, 18)
	var trees: Array[Transform3D] = []
	s = from + 6
	while s < to - 5:
		trees.append(_beside(s, -(bank + _random.randf_range(5, 17)), 0.1))
		s += _random.randf_range(6, 10)
	_plant(trees)


func _fountain(at: Vector3) -> void:
	var spray := CPUParticles3D.new()
	var drop := QuadMesh.new()
	drop.size = Vector2(0.16, 0.16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(0.75, 0.88, 1.0, 0.5)
	mat.albedo_texture = CarView.glow_texture()
	drop.material = mat
	spray.mesh = drop
	spray.amount = 160
	spray.lifetime = 1.7
	spray.direction = Vector3.UP
	spray.spread = 14
	spray.initial_velocity_min = 5.5
	spray.initial_velocity_max = 7.0
	spray.preprocess = 2
	spray.position = at
	add_child(spray)


## Groups on the pavements all the way round, biggest near the start.
func _spectators() -> void:
	for side: float in [-1.0, 1.0]:
		var s := 6.0
		while s < _track.length - 6:
			var start := s < 120 or s > _track.length - 90
			var people := _random.randi_range(3, 6) if start else _random.randi_range(1, 4)
			for k in people:
				if StartLine.covers(_track, s + k * 0.8, 1):
					continue  # the stands are there
				# Street lamps stand at 1.4 m from the edge, so people keep behind them.
				crowd.stand(_beside(s + k * 0.8, side * (EDGE + _random.randf_range(2.0, 3.4)), 0.12), s)
			s += people * 0.8 + (_random.randf_range(5, 10) if start else _random.randf_range(16, 34))
	StartLine.fill(crowd, _track, _random)
	add_child(crowd)
	crowd.gather(_track)


## Facade photographs with the size and number of their windows. `far` ones are for the skyline.
const FACADES := {
	"017": {"bay": Vector2(3.0, 3.4), "bays": Vector2(12, 12), "shift": Vector2(0.4, 0), "glow": 1.5},
	"009": {"bay": Vector2(3.2, 3.6), "bays": Vector2(16, 16), "shift": Vector2(0, 0), "glow": 1.3},
	"018A": {"bay": Vector2(3.2, 3.4), "bays": Vector2(6, 6), "shift": Vector2(0.5, 0.05), "glow": 1.1},
	"020A": {"bay": Vector2(3.2, 3.4), "bays": Vector2(6, 6), "shift": Vector2(0.6, 0.05), "glow": 1.1},
	"stone": {"bay": Vector2(3.2, 4.0), "bays": Vector2(1, 1), "shift": Vector2(0, 0), "glow": 1.15},
	"012": {"bay": Vector2(3.0, 3.4), "bays": Vector2(32, 32), "shift": Vector2(0.4, 0), "glow": 1.8},
}
const SHOP_HEIGHT := 4.4
const MALL_FLOORS := 3
const SHOP_NAMES := ["CAFE NOVA", "NIGHT MARKET", "SOLE STUDIO", "PIXEL PHONES", "NOODLE BAR", "HARBOR BOOKS",
	"THE CORNER DELI", "URBAN GEAR", "BLOOM FLOWERS", "24H PHARMACY", "VINYL ROOM", "GRILL HOUSE"]


func _buildings() -> void:
	var samples := PackedVector2Array()
	for k in ceili(_track.length / 8):
		samples.append(_track.point(k * 8.0))
	var boxes := {}  # facade name to transforms, and to per-building data below
	var data := {}
	for facade: String in FACADES.keys() + ["mall"]:
		boxes[facade] = [] as Array[Transform3D]
		data[facade] = PackedColorArray()
	var trim: Array[Transform3D] = []
	var strips: Array[Transform3D] = []
	var units: Array[Transform3D] = []
	var beacons: Array[Transform3D] = []
	var placed := _reserved.duplicate()  # x, y and radius of the space already built on

	var put := func(facade: String, at: Vector2, yaw: float, size: Vector3) -> bool:
		var half := Vector2(size.x, size.z) / 2
		for p in samples:
			# Distance from the road to the building's rectangle.
			var local := ((p - at).rotated(-yaw).abs() - half).max(Vector2.ZERO)
			if local.length() < EDGE + 5.5:
				return false
		for other in placed:
			var local := ((Vector2(other.x, other.y) - at).rotated(-yaw).abs() - half).max(Vector2.ZERO)
			if local.length() < other.z + 1:
				return false
		# Remembered as circles along the building's length.
		var along := Vector2.from_angle(yaw)
		for n in range(-2, 3):
			placed.append(Vector3(at.x + along.x * half.x * n * 0.45, at.y + along.y * half.x * n * 0.45, minf(half.y, half.x) * 0.95))
		var turn := Basis(Vector3.UP, -yaw)
		var base := Vector3(at.x, 0, at.y)
		boxes[facade].append(Transform3D(turn * Basis.from_scale(size), base + Vector3(0, size.y / 2, 0)))
		data[facade].append(Color(size.x, size.y, size.z, _random.randf()))
		var part := func(list: Array[Transform3D], offset: Vector3, part_size: Vector3) -> void:
			list.append(Transform3D(turn * Basis.from_scale(part_size), base + turn * offset))
		# Roof edge, and a canopy with a light strip over the shops.
		part.call(trim, Vector3(0, size.y + 0.35, 0), Vector3(size.x + 0.5, 0.9, size.z + 0.5))
		if facade != "012":
			var shops := SHOP_HEIGHT * (MALL_FLOORS if facade == "mall" else 1)
			part.call(trim, Vector3(0, shops + 0.05, 0), Vector3(size.x + 2.2, 0.28, size.z + 2.2))
			part.call(strips, Vector3(0, shops - 0.13, 0), Vector3(size.x + 1.9, 0.05, size.z + 1.9))
		for n in _random.randi_range(1, 4):
			var unit := Vector3(_random.randf_range(1.5, 4), _random.randf_range(1.2, 3), _random.randf_range(1.5, 4))
			part.call(units, Vector3(_random.randf_range(-0.35, 0.35) * size.x, size.y + 0.8 + unit.y / 2,
					_random.randf_range(-0.35, 0.35) * size.z), unit)
		if size.y > 38:
			part.call(units, Vector3(0, size.y + 5, 0), Vector3(0.18, 9, 0.18))
			part.call(beacons, Vector3(0, size.y + 9.6, 0), Vector3(0.45, 0.45, 0.45))
		return true

	# The mall goes first; everything else is built around it.
	var mall := Vector3(75, SHOP_HEIGHT * MALL_FLOORS + 3.4, 24)
	var mall_out := EDGE + 9 + mall.z / 2
	var mall_yaw := _track.at(_place.mall).z
	if put.call("mall", _track.point(_place.mall, -mall_out), mall_yaw, mall):
		var front := _track.point(_place.mall, -(mall_out - mall.z / 2 - 1.3))
		_sign(_place.mall_name, Vector3(front.x, SHOP_HEIGHT * MALL_FLOORS + 1.9, front.y), -mall_yaw, 0.03, 0)

	var shop := 0
	for side: float in [-1.0, 1.0]:
		var s := 0.0
		while s < _track.length:
			var facade: String = _place.facades[_random.randi() % _place.facades.size()]
			var bay: Vector2 = FACADES[facade].bay
			# Whole windows and floors only, so nothing is cut off at a corner.
			var size := Vector3(bay.x * _random.randi_range(5, 8),
					SHOP_HEIGHT + bay.y * _random.randi_range(_place.floors.x, _place.floors.y), bay.x * _random.randi_range(4, 6))
			var out := EDGE + 8 + size.z / 2
			if _track.curvature(s) != 0.0 or _track.curvature(s + size.x / 2) != 0.0:
				out += 8
			var yaw := _track.at(s).z
			var middle := _track.point(s, side * out)
			if put.call(facade, middle, yaw, size):
				var face := _track.point(s, side * (out - size.z / 2 - 1.2))
				_sign(SHOP_NAMES[shop % SHOP_NAMES.size()], Vector3(face.x, SHOP_HEIGHT + 0.85, face.y),
						-yaw + (PI if side > 0 else 0.0), 0.012, shop)
				if shop % 2 == 0 and _track.curvature(s) == 0.0:
					_hang_board(s - size.x / 2 + 1.0, side, out - size.z / 2 - 1.3)
				shop += 1
				s += size.x + 3
			else:
				s += 6
	for ring in 110:
		var a := ring * TAU / 110
		var tall := Vector3(3.0 * _random.randi_range(8, 14), 3.4 * _random.randi_range(12, 42), 3.0 * _random.randi_range(8, 14))
		put.call("012", _middle + Vector2.from_angle(a) * Vector2(_half.x + _random.randf_range(105, 365), _half.y + _random.randf_range(138, 368)), 0.0, tall)

	var cube := MeshKit.box(Vector3.ONE)
	for facade: String in boxes:
		if boxes[facade]:
			MeshKit.spread(self, cube, _facade_material("017" if facade == "mall" else facade, facade == "mall"), boxes[facade], data[facade])
	MeshKit.instances(self, cube, MeshKit.material(Color(0.07, 0.07, 0.08), 0.7), trim)
	MeshKit.instances(self, cube, MeshKit.material(Color(0.13, 0.13, 0.14), 0.6, 0.4), units)
	MeshKit.instances(self, cube, MeshKit.material(Color(1.0, 0.86, 0.66), 0.5, 0, 1.6), strips)
	if beacons:
		MeshKit.instances(self, cube, MeshKit.material(Color(1, 0.05, 0.03), 0.5, 0, 5), beacons)


func _facade_material(facade: String, mall: bool) -> ShaderMaterial:
	var info: Dictionary = FACADES[facade]
	var path := "res://assets/city/f%s_%%s.jpg" % facade
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://view/building.gdshader")
	Mood.tune(mat)
	if facade == "stone":
		mat.set_shader_parameter("carved", true)
		mat.set_shader_parameter("color_map", preload("res://assets/surfaces/stucco_color.jpg"))
	for map: String in ["color", "normal", "rough", "glow"]:
		if ResourceLoader.exists(path % map):
			mat.set_shader_parameter(map + "_map", load(path % map))
	mat.set_shader_parameter("interiors", preload("res://assets/city/interiors.jpg"))
	mat.set_shader_parameter("lights_from_map", ResourceLoader.exists(path % "glow"))
	for key: String in ["bay", "bays", "shift", "glow"]:
		mat.set_shader_parameter(key, info[key])
	mat.set_shader_parameter("shop_height", SHOP_HEIGHT)
	mat.set_shader_parameter("shop_floors", float(MALL_FLOORS) if mall else 1.0)
	return mat


## Glowing letters, readable from the +Z side before turning.
func _sign(text: String, at: Vector3, turn: float, pixel: float, pick: int) -> void:
	var colors := [Color(1, 0.93, 0.82), Color(1, 0.3, 0.42), Color(0.35, 0.85, 1), Color(1, 0.72, 0.25), Color(0.5, 1, 0.65)]
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = colors[pick % colors.size()] * 1.7
	label.modulate.a = 1
	label.position = at
	label.rotation.y = turn
	label.double_sided = false
	_letters.append(label)
	add_child(label)


func _checkpoints(race: Race) -> void:
	var steel := MeshKit.material(Color(0.07, 0.07, 0.09), 0.5, 0.5)
	var posts: Array[Transform3D] = []
	var beams: Array[Transform3D] = []
	for i in race.per_lap:
		var pose := _track.at(race.gate_distance(i))
		var arch := Node3D.new()
		arch.position = Vector3(pose.x, 0, pose.y)
		arch.rotation.y = -pose.z
		add_child(arch)
		var finish := i == race.per_lap - 1
		var glow := MeshKit.material(SODIUM if finish else Color(0.15, 0.6, 1.0), 0.4, 0, 0.25)
		_gates.append(glow)
		for side: float in [-1.0, 1.0]:
			posts.append(arch.transform * Transform3D(Basis(), Vector3(0, 3.2, side * (EDGE + 0.9))))
		beams.append(arch.transform * Transform3D(Basis.from_scale(Vector3(1, 0.9 if finish else 0.4, 1)), Vector3(0, 6.4, 0)))
		# One bar through the beam, so that it shows on both faces.
		MeshKit.add(arch, MeshKit.box(Vector3(0.61, 0.16, EDGE * 2 + 1.6)), glow, Vector3(0, 6.4, 0))
	MeshKit.instances(self, MeshKit.box(Vector3(0.5, 6.4, 0.5)), steel, posts)
	MeshKit.instances(self, MeshKit.box(Vector3(0.5, 1, EDGE * 2 + 2.3)), steel, beams)
