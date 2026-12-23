extends Node3D

# Where the ball last broke in this park, a crew has been: a dent in the ground and a road cone
# beside it, one more for each day that ended at the same spot. A cone is a light prop: the ball
# bowls it over and loses no speed.
const PropKicks := preload("res://src/presentation/prop_kicks.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")

# The record of the last days. A build without it remembers no place, so nothing is drawn.
const LAST_DAY := "res://src/core/last_day.gd"
const MOST := 3
# Days that ended this near the last one ended at the same spot.
const SAME_M := 8.0
# How far from the spot the crew will go to find ground to work on, a ring a frame.
const SEARCH_M := 12.0
const RING_M := 1.0
const AROUND := 12
# A cone stands on ground up to about 20 degrees from level.
const FLAT_UP := 0.94
# The size the park's own props are built at, so that it reads from a rolling ball.
const CONE_M := 0.9
const FOOT_M := 0.62
# From the middle of the dent to a cone, and the turns from the first cone's side to try in order.
const BESIDE_M := 1.6
const SIDES := [0.0, 0.7, -0.7, 1.4, -1.4, 2.1, -2.1, PI]
const DENT_M := 2.4
const DENT_PX := 64
const VIEW_M := 160.0
const ORANGE := Color("b4662f")
const CREAM := Color("d8ccae")

signal prop_kicked(at: Vector3, mode: String, speed: float, tags: Array)

var ctx
var kicks := PropKicks.new()
var cones: Array[Dictionary] = []
# The middle of the dent and the ground's own up there: {at, up}. Empty where there is none.
var dent := {}
var _spot := {}
var _ring := 0
var _turn := 0.0
var _done := false


func setup(context_in) -> void:
	ctx = context_in
	name = "DeathCones"
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): clear())
	ctx.events.stage_content_cleared.connect(func(_reason: String): clear())


func clear() -> void:
	for child in get_children():
		child.free()
	kicks.clear()
	cones.clear()
	dent = {}
	_spot = {}
	_done = false


# Where the ball broke in this park on earlier days, oldest first.
static func remembered(profile, map_id: String) -> Array:
	if profile == null or map_id == "" or not ResourceLoader.exists(LAST_DAY):
		return []
	return load(LAST_DAY).places(profile, map_id)


# The place of the last death and how many of the remembered days ended there.
static func last_spot(places: Array) -> Dictionary:
	if places.is_empty():
		return {}
	var at: Vector3 = places[-1]
	var near := places.filter(func(place: Vector3) -> bool: return place.distance_to(at) <= SAME_M)
	return {"at": at, "days": mini(MOST, near.size())}


# Sets the crew to work on the last of `places`. The same run seed lays them out the same way.
func seek(places: Array, map_id: String) -> void:
	clear()
	_spot = last_spot(places)
	_done = _spot.is_empty()
	_ring = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("death_cones:%d:%s" % [int(ctx.run.run_seed), map_id])
	_turn = rng.randf() * TAU


func _process(delta: float) -> void:
	if ctx == null or ctx.player == null:
		return
	if not _done:
		if not ctx.flow.in_stage() or ctx.terrain.top_surface(0.0, 0.0).is_empty():
			return
		if _spot.is_empty():
			var map = ctx.terrain.map()
			var map_id := String(map.park.get("map", "")) if "park" in map else ""
			seek(remembered(ctx.profile, map_id), map_id)
		else:
			_search_ring()
		return
	if cones.is_empty() or ctx.player.frozen():
		return
	var ball: Vector3 = ctx.player.shown_position()
	var floor_of := func(x: float, z: float) -> float:
		var hit := _solid(Vector3(x, ball.y + 2.0, z), Vector3(x, ball.y - 30.0, z))
		return (hit["position"] as Vector3).y if not hit.is_empty() else (dent["at"] as Vector3).y
	for kick: Dictionary in kicks.step(delta, ball, ctx.player.state.velocity, Tuning.RADIUS, floor_of):
		prop_kicked.emit(kick["at"], kick["mode"], kick["speed"], kick["tags"])


# One ring round the spot: the dent goes to the first ground on it that a cone can stand beside.
func _search_ring() -> void:
	var from: Vector3 = _spot["at"]
	var around := 1 if _ring == 0 else AROUND
	for i in around:
		var way := Vector2.from_angle(_turn + TAU * i / around) * _ring * RING_M
		var found := _ground(from.x + way.x, from.z + way.y, from.y + 3.0, from.y - SEARCH_M)
		if found.is_empty() or from.distance_to(found["at"]) > SEARCH_M or not _open(from, found["at"]):
			continue
		var stood := _cones_beside(found["at"], int(_spot["days"]))
		if stood.is_empty():
			continue
		_lay(found, stood)
		return
	_ring += 1
	_done = _ring * RING_M > SEARCH_M


func _cones_beside(centre: Vector3, wanted: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_turn)
	for side: float in SIDES:
		if out.size() == wanted:
			break
		var way := Vector2.from_angle(_turn + side) * BESIDE_M
		var found := _ground(centre.x + way.x, centre.z + way.y, centre.y + 1.5, centre.y - 1.5)
		if found.is_empty() or not _open(centre + Vector3.UP * 0.5, found["at"]):
			continue
		var up: Vector3 = found["up"]
		out.append({"pos": found["at"], "basis": Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU),
			"scale": 1.0, "height": CONE_M, "tags": []})
	return out


# The ground under a point, where a cone can stand on it: level enough, under its whole foot, and dry.
func _ground(x: float, z: float, top: float, bottom: float) -> Dictionary:
	var hit := _solid(Vector3(x, top, z), Vector3(x, bottom, z))
	if hit.is_empty() or (hit["normal"] as Vector3).y < FLAT_UP:
		return {}
	var at: Vector3 = hit["position"]
	var up: Vector3 = hit["normal"]
	if _wet(at):
		return {}
	for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var off := corner * FOOT_M * 0.5
		var y := at.y - (up.x * off.x + up.z * off.y) / up.y
		# A ray that starts in rock hits nothing, so a corner inside a wall fails as one over a drop does.
		if _solid(Vector3(at.x + off.x, y + 0.2, at.z + off.y), Vector3(at.x + off.x, y - 0.12, at.z + off.y)).is_empty():
			return {}
	return {"at": at, "up": up}


# Nothing solid between where the ball was and the ground there, so the ground is not inside rock.
func _open(from: Vector3, ground: Vector3) -> bool:
	return _solid(from, ground + Vector3.UP * 0.5).is_empty()


# The first thing on the way that stays where it is.
func _solid(from: Vector3, to: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	for _pass in 4:
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			break
		var body: Object = hit["collider"]
		if body is StaticBody3D and not body is AnimatableBody3D and not ParkRecipes.moves(body as Node):
			return hit
		ray.exclude = ray.exclude + [hit["rid"]]
	return {}


func _wet(at: Vector3) -> bool:
	var flood = ctx.terrain.flood
	if flood != null and flood.in_basin(at) and flood.surface_y() > at.y:
		return true
	var map = ctx.terrain.map()
	return map.has_method("material_at") and map.material_at(at.x, at.z) == "water"


func _lay(found: Dictionary, stood: Array[Dictionary]) -> void:
	_done = true
	dent = found
	cones = stood
	add_child(_decal(found))
	var mesh := _cone_mesh()
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = cones.size()
	for i in cones.size():
		multi.set_instance_transform(i, PropKicks.place_of(cones[i]))
	multi.custom_aabb = AABB(found["at"], Vector3.ZERO).grow(BESIDE_M + 2.0)
	var view := MultiMeshInstance3D.new()
	view.name = "Cones"
	view.multimesh = multi
	view.visibility_range_end = VIEW_M
	view.set_meta("dress_members", cones)
	add_child(view)
	kicks.reduced_motion = MotionPrefs.reduced_motion
	kicks.index(cones, func(_cone: Dictionary) -> bool: return true, [view])


func _decal(found: Dictionary) -> Decal:
	var images := dent_images()
	var decal := Decal.new()
	decal.name = "Dent"
	decal.size = Vector3(DENT_M, 1.0, DENT_M)
	decal.texture_albedo = ImageTexture.create_from_image(images[0])
	decal.texture_normal = ImageTexture.create_from_image(images[1])
	decal.upper_fade = 0.3
	decal.lower_fade = 0.3
	decal.normal_fade = 0.5
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = VIEW_M
	decal.basis = Basis(Quaternion(Vector3.UP, found["up"])) * Basis(Vector3.UP, _turn)
	decal.position = found["at"]
	return decal


# The dent's colour and the lie of its ground: bare earth in a shallow bowl with a lip of spoil.
static func dent_images() -> Array[Image]:
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.11
	var paint := Image.create_empty(DENT_PX, DENT_PX, false, Image.FORMAT_RGBA8)
	var lie := Image.create_empty(DENT_PX, DENT_PX, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(DENT_PX * DENT_PX)
	for y in DENT_PX:
		for x in DENT_PX:
			var r := Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * DENT_PX * 0.5) / (DENT_PX * 0.5)
			r += noise.get_noise_2d(x, y) * 0.18
			var bowl := -1.0 + pow(r / 0.66, 2.0) if r < 0.66 else 0.0
			var lip := maxf(0.0, 1.0 - absf(r - 0.74) / 0.14)
			heights[y * DENT_PX + x] = bowl * 5.0 + lip * 2.0
			var earth := Color(0.20, 0.15, 0.11).lerp(Color(0.62, 0.53, 0.40), lip)
			earth.a = maxf(0.8 * (1.0 - smoothstep(0.45, 0.7, r)), 0.65 * lip)
			paint.set_pixel(x, y, earth)
	for y in DENT_PX:
		for x in DENT_PX:
			var across := heights[y * DENT_PX + mini(x + 1, DENT_PX - 1)] - heights[y * DENT_PX + maxi(x - 1, 0)]
			var down := heights[mini(y + 1, DENT_PX - 1) * DENT_PX + x] - heights[maxi(y - 1, 0) * DENT_PX + x]
			var normal := Vector3(-across * 0.5, down * 0.5, 1.0).normalized()
			lie.set_pixel(x, y, Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5))
	return [paint, lie]


# A square foot, a tapering body in worn dull orange and one cream band. The origin is on the ground.
static func _cone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var foot := FOOT_M * 0.5 * sqrt(2.0)
	_frustum(st, 4, PI * 0.25, 0.0, foot, 0.07, foot * 0.94, ORANGE.darkened(0.35))
	var radius := func(y: float) -> float: return lerpf(0.23, 0.05, (y - 0.07) / (CONE_M - 0.07))
	var bands := [[0.07, 0.2, ORANGE.darkened(0.18)], [0.2, 0.42, ORANGE], [0.42, 0.6, CREAM], [0.6, CONE_M, ORANGE]]
	for band: Array in bands:
		_frustum(st, 10, 0.0, band[0], radius.call(band[0]), band[1], radius.call(band[1]), band[2])
	st.generate_normals()
	# The scanned grain every code-built part has, without the rusty plate: a cone is moulded.
	var paint := CraftPropMeshes.weathered_material(Color.WHITE, 0.82, 0.0, 0.0, "death_cone", false)
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	st.set_material(paint)
	return st.commit()


static func _frustum(st: SurfaceTool, sides: int, turn: float, y0: float, r0: float, y1: float, r1: float, color: Color) -> void:
	var at := func(i: int, y: float, r: float) -> Vector3:
		var angle := turn + TAU * i / sides
		return Vector3(cos(angle) * r, y, sin(angle) * r)
	for i in sides:
		# A little light and shade from face to face, as on a cone that has been out in the weather.
		st.set_color(color.darkened(0.07 * (i % 3)))
		for corner: Vector3 in [at.call(i, y0, r0), at.call(i + 1, y0, r0), at.call(i + 1, y1, r1),
				at.call(i, y0, r0), at.call(i + 1, y1, r1), at.call(i, y1, r1),
				Vector3(0.0, y1, 0.0), at.call(i, y1, r1), at.call(i + 1, y1, r1)]:
			st.add_vertex(corner)
