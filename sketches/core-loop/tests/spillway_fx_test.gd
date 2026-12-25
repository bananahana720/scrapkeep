# smoke: solo timeout=300s (enters the dam and the flume)
extends SceneTree

# The Spillway parks' anchored effects (spillway_fx.gd, Specs.places_for_park(); unit 14): on the dam the
# powerhouse steams and the dam's spray curtain stands at its gate leaves once the landmark is built;
# on the flume the weir gatehouse steams, the weir falls spray and the penstock tower vents. Every set
# names a real place in its park, the anchors go through WorldFx's ranking, and the run's seed reaches
# them: one bot seed gives the same look twice, another seed a different one.

# PLANT --plant-violet-shade -> [Window shades in brown-grey, never violet]
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const Grain := preload("res://src/presentation/world_fx/world_fx_grain.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const REEDS := preload("res://assets/park/spillway_rosette.tres")
const Rubble := preload("res://src/world/park/rubble.gd")

# What each Spillway park stands, by set.
const WANT := {
	1: ["spill_powerhouse", "landmark_dam"],
	2: ["spill_powerhouse", "spill_falls", "landmark_penstock_tower"],
}
const LANDMARK_FRAMES := 600

var _t := T.new("spillway_fx_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_table()
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.ctx.run.run_seed_override = 31
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	var terrain = game.ctx.terrain
	var looks := {}
	var all_sets := Specs.all_sets()
	var dam_places := Specs.places_for_park("park_dam")
	var dam_offset := Vector3.ZERO
	for place in dam_places:
		if String(place.get("set", "")) == "landmark_dam":
			dam_offset = place["offset"]
			break
	for stage in WANT:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		await physics_frame
		var stage_root: Node3D = terrain.geometry_root(stage)
		await _wait_stage_build(game, stage_root, stage)
		_check_groundcover(stage_root, terrain, stage)
		await _check_gravel(terrain, stage)
		if stage == 1:
			_crossing(stage_root, "Window", [Vector3(-21, 0, 447), Vector3(-18, -1, 455), Vector3(-18, 1.2, 455),
					Vector3(-15, 0, 461), Vector3(-26, 2, 464)], [Vector3(-26, 0, 435), Vector3(-8, 0, 476)])
			_crossing(stage_root, "Eye", [Vector3(0, 103, 120)], [Vector3(0, 103, 151)])
			_lit_bank(stage_root.get_node("ParkRows/Park_apron_kicker"), Vector4(-20, 460, 30, 35), -0.75, true)
			_lit_bank(stage_root.get_node("ParkRows/Park_tailwater_window"), Vector4(-20, 460, 30, 35), -0.75)
			_cross_pool(stage_root, terrain, "tailwater_bar", Vector2(-20, 426), Vector2(-8, 471))
			_deck_wash(stage_root.get_node("SurfaceWater"), terrain)
		else:
			_crossing(stage_root, "Siphon", [Vector3(55, 0, 235), Vector3(80, 0, 265)], [Vector3(55, 0, 268)])
			_crossing(stage_root, "Penstock", [Vector3(205, 0, 416), Vector3(325, 0, 542)], [Vector3(205, 0, 469)])
			_lit_bank(stage_root.get_node("SpillwayScenery").find_child("spillway_weir_bank*", false, false), Vector4(-650, -690, 83, 73), 108.58)
			_cross_pool(stage_root, terrain, "weir_pond", Vector2(-650, -759), Vector2(-650, -766))
		await _runoff(game, stage, stage_root)
		var fx: Node3D = stage_root.get_node_or_null("SpillwayScenery/SpillwayFx")
		_t.check("stage %d hangs the Spillway's effects" % stage, fx != null)
		if fx == null:
			continue
		for k in LANDMARK_FRAMES:
			if not fx.is_processing():
				break
			await process_frame
		var sets: Array = fx.placed.map(func(a): return String(a.set_id))
		sets.sort()
		var want: Array = WANT[stage].duplicate()
		want.sort()
		_t.eq("stage %d stands its sets" % stage, sets, want)
		_t.eq("stage %d: the run's seed reaches the effects" % stage, Grain.run_seed, int(game.ctx.run.run_seed))
		for a: Node3D in fx.placed:
			_t.check("stage %d %s is in the tree and ranked by WorldFx" % [stage, a.name], a.is_inside_tree()
				and WorldFx.current != null and a.emitters.size() == all_sets[a.set_id].size())
			_t.check("stage %d %s stands inside the park" % [stage, a.name], terrain.map_for(stage).play_rect.grow(400.0).has_point(Vector2(a.global_position.x, a.global_position.z)),
				str(a.global_position))
			for p: GPUParticles3D in a.emitters:
				looks["%d/%s" % [stage, p.get_meta("world_fx")]] = p.seed
			if a.set_id == "landmark_dam":
				var lm: Node3D = a.get_parent()
				var gates: Array = ["gate_l", "gate_r"].map(func(n): return lm.get_node_or_null(n))
				if gates.all(func(n): return n != null):
					var mid: Vector3 = (gates[0].position + gates[1].position) * 0.5
					_t.check("the dam's curtain stands at its gate leaves", a.position.is_equal_approx(mid + dam_offset), "%s vs %s" % [a.position, mid])
		var steam: Array = fx.placed.filter(func(a): return a.set_id == "spill_powerhouse")
		if not steam.is_empty():
			var ground: float = terrain.height(steam[0].global_position.x, steam[0].global_position.z)
			_t.check("stage %d's steam stands on its roof, not under the ground" % stage, steam[0].global_position.y > ground,
				"steam %.1f, ground %.1f" % [steam[0].global_position.y, ground])
			for pipe: Dictionary in terrain.map().park.get("pipe_rows", []):
				if pipe["id"] == "stack_tall":
					var mouth := Vector3(pipe["from"][0], pipe["from"][1], pipe["from"][2])
					_t.check("the powerhouse steams from its stack", steam[0].global_position.distance_to(mouth) < 1.0,
						"steam %s, mouth %s" % [steam[0].global_position, mouth])
					var plume := get_first_node_in_group("pipe_works").get_node_or_null("PipeLook/stack_tall/Smoke") as Node3D
					_t.check("its plume rises from the same mouth", plume != null and plume.global_position.distance_to(mouth) < 0.1, str(plume))
					var drawn: Array = steam[0].find_children("*", "VisualInstance3D", true, false).filter(func(v): return v.layers != 0)
					_t.check("and no second puff is drawn over it", drawn.is_empty() and not steam[0].emitters.is_empty(), str(drawn))
	_t.check("the parks' effects take their run's own particle seeds", looks.values().all(func(s): return s != 917))
	# A second run on the same bot seed looks the same; another seed looks different.
	var first := looks.duplicate()
	for seed in [32, 31]:
		game.ctx.run.run_seed_override = seed
		game.ctx.run.begin(game.ctx.run.class_def)
		game.flow.enter_stage(1, Vector3.ZERO, false)
		await physics_frame
		var stage1_root: Node3D = terrain.geometry_root(1)
		await _wait_stage_build(game, stage1_root, 1)
		var fx: Node3D = stage1_root.get_node("SpillwayScenery/SpillwayFx")
		for k in LANDMARK_FRAMES:
			if not fx.is_processing():
				break
			await process_frame
		var same: bool = fx.placed.all(func(a): return a.emitters.all(func(p): return first.get("1/%s" % p.get_meta("world_fx")) == p.seed))
		if seed == 31:
			_t.check("the same seed gives the same look", same)
		else:
			_t.check("another seed gives another look", not same)
	game.queue_free()
	await physics_frame
	quit(_t.verdict())


func _wait_stage_build(game, stage_root: Node3D, stage: int) -> void:
	for _i in LANDMARK_FRAMES:
		var scenery_done := SpillwayScenery.is_park_built(stage_root)
		var works = game.world.contraptions.get(stage)
		var contraptions_done: bool = works == null or works.is_built()
		if scenery_done and contraptions_done:
			break
		await process_frame
	await process_frame
	await process_frame


# Project fixed points on the ride through the actual material. A displaced
# silhouette can miss the rider or darken the whole ramp even with the right mesh.
func _crossing(stage_root: Node3D, site: String, shade: Array, sun: Array) -> void:
	var cut := stage_root.get_node_or_null("SpillwayScenery/Shade" + site) as MeshInstance3D
	if not _t.check(site + " has a visible crossing", cut != null and cut.is_visible_in_tree() and cut.mesh != null):
		return
	var mat := cut.get_active_material(0) as ShaderMaterial
	var sky := mat.get_shader_parameter(&"skylight") as Texture2D if mat else null
	if not _t.check(site + " has a cast silhouette", sky != null and cut.get_instance_shader_parameter(&"strength") >= 0.4):
		return
	var paint: Vector3 = mat.get_shader_parameter(&"shade")
	if T.plant_active("--plant-violet-shade"):
		paint = Vector3(0.004, 0.014, 0.042)
	_t.check(site + " shades in brown-grey, never violet", paint.x > paint.z, str(paint))
	var mask := sky.get_image()
	var ray: Vector4 = cut.get_instance_shader_parameter(&"projection")
	var span := Vector2(cut.scale.x, cut.scale.z)
	var faces := cut.mesh.get_faces()
	for point: Vector3 in shade + sun:
		var offset := point - cut.position
		var uv := (Vector2(offset.x, offset.z) + Vector2(ray.x, ray.y) * offset.y) / span + Vector2.ONE * 0.5
		var at := Vector2i((uv + Vector2(ray.z, ray.w)) * 0.5 * Vector2(mask.get_size()))
		if not _t.check(site + " covers " + str(point), cut.get_aabb().has_point(cut.to_local(point))
				and Rect2i(Vector2i.ZERO, mask.get_size()).has_point(at)):
			continue
		var sample := mask.get_pixelv(at)
		var overhead := 128.0 * sample.r - 16.0 - offset.y
		if point in shade:
			_t.check(site + " encloses " + str(point), _inside_cut(faces, cut.to_local(point)))
			_t.check(site + " shades " + str(point), overhead > 4.5 and sample.g > 0.8 and sample.b > 0.55, str(sample))
		else:
			_t.check(site + " opens into light at " + str(point), sample.g < 0.1 and sample.b < 0.2, str(sample))


# The volume is convex. A reversed face would vanish with the camera inside it.
func _inside_cut(faces: PackedVector3Array, point: Vector3) -> bool:
	for i in range(0, faces.size(), 3):
		var plane := Plane(faces[i], faces[i + 1], faces[i + 2])
		if plane.is_point_over(point):
			return false
	return not faces.is_empty()


func _lit_bank(bank: Node, bounds: Vector4, level: float, deck := false) -> void:
	if not _t.check("a reflective bank is present", bank != null):
		return
	var lit := 0
	for view: MeshInstance3D in bank.find_children("*", "MeshInstance3D", true, false):
		var area = view.get_instance_shader_parameter("water_bounds")
		var plane = view.get_instance_shader_parameter("water_plane")
		if area is Vector4 and area == bounds and plane is Vector4 and is_equal_approx(plane.z, level):
			if not deck or is_equal_approx(plane.w, view.get_aabb().size.z * 0.5):
				lit += 1
	_t.check("%s receives light from its own waterline" % bank.name, lit > 0)


func _deck_wash(pool: Node, terrain) -> void:
	for hz: int in [60, 90, 120]:
		pool.clear()
		var dt := 1.0 / hz
		var wet := []
		# Roll out over the wet toe, then return across the same foam line.
		for z: float in [465.5, 467.5, 469.0, 471.0, 469.0, 467.5]:
			var ball := Vector3(-8.0, terrain.height(-8.0, z) + 1.0, z)
			wet.append(not is_nan(pool.track(ball, dt, false)))
		_t.check("spray crosses the deck wash and breaks only once each way at %d Hz" % hz,
				wet == [true, true, true, false, false, true], str(wet))
	pool.clear()


func _cross_pool(stage_root: Node3D, terrain, row: String, start: Vector2, dry: Vector2) -> void:
	var pool := stage_root.get_node_or_null("SurfaceWater")
	if not _t.check(row + " tracks the ball", pool != null):
		return
	var bar := stage_root.get_node("ParkRows/Park_" + row)
	var sheets := bar.find_children("*", "MeshInstance3D", true, false)
	if not _t.check("the water has draped shells", not sheets.is_empty()):
		return
	for hz: int in [60, 90, 120]:
		var label := "%s at %d Hz " % [row, hz]
		var dt := 1.0 / hz
		pool.clear()
		var entry := Vector4.ZERO
		var last := Vector4.ZERO
		var ball := Vector3.ZERO
		for tick in hz:
			var z := start.y + 18.0 * tick * dt
			ball = Vector3(start.x, terrain.height(start.x, z) + 1.0, z)
			pool.track(ball, dt, false)
			last = sheets[0].get_instance_shader_parameter("splash_ring")
			if last.w > 0.0 and entry.w == 0.0:
				entry = last
		_t.check(label + "a single entry ring expands from the bank",
				entry.w > 0.0 and entry.y == last.y and last.z > entry.z + 3.0 and last.w < entry.w, str(last))
		_t.check(label + "all shells carry the travelling wake and keep their shadow off", sheets.all(func(sheet):
			var force: Vector4 = sheet.get_instance_shader_parameter("wake_force")
			var path: Vector4 = sheet.get_instance_shader_parameter("wake_path")
			return force.x > 8.0 and force.y > 0.8 and is_equal_approx(path.y, ball.z) and path.w > 0.99 \
					and sheet.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
		for tick in hz:
			pool.track(ball, dt, false)
		_t.check(label + "a stopped ball lets the ripples settle",
				sheets[0].get_instance_shader_parameter("wake_force").y == 0.0
				and sheets[0].get_instance_shader_parameter("splash_ring").w == 0.0)
		pool.track(ball + Vector3.BACK * 18.0 * dt, dt, true)
		var calm: Vector4 = sheets[0].get_instance_shader_parameter("wake_force")
		_t.check(label + "reduced motion damps the wake", calm.y > 0.0 and calm.y < 0.5)
		_t.check(label + "a hop clears the shallows", is_nan(pool.track(ball + Vector3.UP * 4.0, dt, false)))
		var high := Vector3(dry.x, terrain.height(dry.x, dry.y) + 1.0, dry.y)
		_t.check(label + "the raised exit stays dry", is_nan(pool.track(high, dt, false)))
		_t.check(label + "warping leaves no stripe between the two points", sheets.all(func(sheet):
			return sheet.get_instance_shader_parameter("wake_force") == Vector4.ZERO))
		pool.track(ball, dt, false)
		for step in 160:
			ball.z -= 0.125
			ball.y = terrain.height(ball.x, ball.z) + 1.0
			if is_nan(pool.track(ball, dt, false)):
				break
		_t.check(label + "an eddy at the outward edge cannot retrigger the splash",
				ball.z > start.y - 1.0 and is_nan(pool.track(ball + Vector3.BACK * 0.25, dt, false)))
	pool.clear()
	var fx := WorldFx.current
	fx.steer_wake(Vector3(-20, -3, 444), -4.0, Vector3.BACK * 18.0, true)
	_t.check("the draped sheet supplies its own ring while spray rises off it",
			fx.wake.any(func(p): return p.emitting and p.get_meta("world_fx") == "spill_wake_spray")
			and not fx.wake.any(func(p): return p.emitting and p.get_meta("world_fx") == "spill_wake_foam"))
	fx.steer_wake(Vector3(-20, -3, 444), NAN, Vector3.ZERO)


# Overhead vines can frame a jump. Keep the riding surface itself clear of
# growth, including on draped kickers that use the same soil as their banks.
func _check_groundcover(stage_root: Node3D, terrain, stage: int) -> void:
	var ramps: Array = terrain.map_for(stage).park.park_rows.filter(func(r): return r.element == "kicker")
	var beds := 0
	var blocked := {}
	for part: MeshInstance3D in stage_root.get_node("SpillwayScenery").find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			if part.get_surface_override_material(i) != REEDS:
				continue
			beds += 1
			var xf := part.global_transform
			var points: PackedVector3Array = xf * part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			var bounds := xf * part.mesh.get_aabb()
			for ramp in ramps:
				var centre := Vector2(ramp.at[0], ramp.at[1])
				var radius := ParkMap.footprint_half_extents(ramp).length()
				if not Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z)).grow(radius).has_point(centre):
					continue
				for p in points:
					if ParkMap.footprint_contains(ramp, Vector2(p.x, p.z)) and p.y < terrain.height(p.x, p.z) + 5.0:
						blocked[ramp.id] = p
						break
	_t.check("stage %d foliage leaves the ramps clear" % stage, beds > 0 and not ramps.is_empty() and blocked.is_empty(), str(blocked))


# A changed bank must not leave the loose gravel in mid-air or buried under the rideable surface.
# PLANT --plant-lifted-gravel -> [stage 1 gravel hugs the ground], [stage 2 gravel hugs the ground]: every stone 10 cm higher
func _check_gravel(terrain, stage: int) -> void:
	var ground: Callable = terrain.ground_callable(stage)
	var map_id: String = terrain.map_for(stage).title
	var stones := Rubble.read_stones("res://assets/park/%s/rubble.bin" % map_id)
	var gravel := stones.filter(func(stone: Dictionary) -> bool: return stone.size < Rubble.SMALL_M)
	var highest := -INF
	var buried := 0
	for stone: Dictionary in gravel:
		var gap: float = stone.y - ground.call(stone.x, stone.z, 0.0).y + (0.1 if T.plant_active("--plant-lifted-gravel") else 0.0)
		highest = maxf(highest, gap)
		if gap + stone.size * 0.25 <= 0.0:
			buried += 1
	_t.check("stage %d gravel hugs the ground" % stage, gravel.size() > 10000 and highest < 0.08 and buried * 500 < gravel.size(),
			"%d stones, highest %.3f m, %d buried" % [gravel.size(), highest, buried])
	var drawn: Node = terrain.park_ground(stage).get_node("Rubble")
	for frame in LANDMARK_FRAMES:
		if drawn.is_ready():
			break
		await process_frame
	var lots := drawn.find_children("*", "MultiMeshInstance3D", true, false)
	_t.eq("stage %d draws every stone" % stage, lots.reduce(func(sum: int, lot): return sum + lot.multimesh.instance_count, 0), stones.size())


func _runoff(game, stage: int, stage_root: Node3D) -> void:
	var port := stage_root.get_node_or_null("SpillwayScenery/Runoff")
	if not _t.check("the park carries live runoff", port != null):
		return
	var family = game.world.event_families.natural
	var terrain = game.ctx.terrain
	for row in terrain.map_for(stage).park.event_rows:
		if row.kind not in ["flash_flood", "flood_fill", "drain"]:
			continue
		var ctx := {"ball": Vector3(-777, 100, -777), "velocity": Vector3.ZERO, "delta_s": 0.25, "rise_s": 4.0, "clock_s": 10.0}
		for phase in ["telegraph", "land", "step"]:
			family.handle(phase, row, ctx)
		await process_frame
		await process_frame
		var water = family.active[row.id].water
		var area: Dictionary = water.geometry
		var flow := Vector4(area.at.x, area.at.z, sin(area.yaw), cos(area.yaw))
		var skins: Array = water.get_children().filter(func(n): return n is MeshInstance3D and n.material_override == preload("res://assets/park/spillway_runoff.tres"))
		if _t.eq(row.id + " dresses just the flood, leaving its foam and marks intact", skins.size(), 1):
			var skin: MeshInstance3D = skins[0]
			_t.check(row.id + " follows the flood footprint and rising water", skin.mesh == water.surface.mesh
					and skin.get_instance_shader_parameter("extent") == Vector3(area.half.x, area.half.y, 0.0)
					and skin.get_instance_shader_parameter("channel").is_equal_approx(flow)
					and is_equal_approx(skin.position.y, water.depth_m))
		family.handle("end", row, ctx)
		await process_frame
	var works = game.world.contraptions[stage]
	var band: MeshInstance3D = works.get_node_or_null("GlazeSheen")
	if _t.check("the speed banks retain their paired glaze", band != null and not works.glazes.is_empty()):
		var strip: Dictionary = works.glazes[0].strips[0]
		var ground: Callable = terrain.ground_callable(stage)
		var faces := band.mesh.get_faces()
		var clearance := Vector2(INF, -INF)
		for i in range(0, faces.size(), 3):
			var centre := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
			var gap: float = centre.y - ground.call(centre.x, centre.z, 0.0).y
			clearance = Vector2(minf(clearance.x, gap), maxf(clearance.y, gap))
		_t.check("glaze clears the ground across each bank", clearance.x <= clearance.y and clearance.x > 0.0 and clearance.y < 0.18, str(clearance))
		_t.check("the glaze follows both accelerating edges", band.material_override == preload("res://assets/park/spillway_glaze.tres")
				and band.get_instance_shader_parameter("extent") == Vector3(strip.half, strip.inner, strip.outer)
				and band.get_instance_shader_parameter("channel").is_equal_approx(Vector4(strip.centre.x, strip.centre.y, strip.along.x, strip.along.y)))
	var trunks := PackedVector2Array()
	var trees := stage_root.get_node_or_null("Cottonwoods")
	if trees != null:
		for tree: Node3D in trees.get_children():
			if String(tree.name).begins_with("Cottonwood"):
				trunks.append(Vector2(tree.position.x, tree.position.z))
	for valve in works.sluice_valves:
		var id: String = valve.spec.id
		var lane_start := Vector2(valve.lane_from.x, valve.lane_from.z)
		var lane_end := lane_start + Vector2(valve.dir.x, valve.dir.z) * float(valve.length)
		var margin := INF
		for at in trunks:
			margin = minf(margin, at.distance_to(Geometry2D.get_closest_point_to_segment(at, lane_start, lane_end)) - valve.half_width)
		_t.check(id + " keeps its wash clear of tree trunks", is_finite(margin) and margin > 0.0, str(margin))
		var opened := false
		var warned := false
		for tick in 190:
			var facts: Array = works.step(1.0 / 90.0, valve.at if tick == 0 else Vector3(0, 195, 0), Vector3(25, 0, 0), null, false)
			for fact in facts:
				if fact.kind == "fact":
					game.ctx.events.world_fact.emit(fact.fact, fact.at)
			var sheet: MeshInstance3D = port.get_node_or_null("Wash_" + id)
			if sheet == null:
				continue
			if valve.state == "warning" and not sheet.visible:
				warned = true
			if valve.state == "surging" and not opened:
				opened = sheet.visible
				var centre: Vector3 = valve.lane_from + valve.dir * valve.length * 0.5
				_t.check(id + " spans the live surge lane", sheet.get_instance_shader_parameter("extent").is_equal_approx(
						Vector3(valve.half_width, valve.length * 0.5, 1.0)) and sheet.get_instance_shader_parameter("channel").is_equal_approx(
						Vector4(centre.x, centre.z, valve.dir.x, valve.dir.z)))
				var fitted := true
				for v: Vector3 in sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					if absf(v.y - terrain.height(v.x, v.z) - 0.18) > 0.02:
						fitted = false
						break
				_t.check(id + " water follows the terrain through the dip", fitted)
		await process_frame
		await process_frame
		_t.check(id + " stays dry through warning and recedes with the surge",
				warned and opened and not port.get_node("Wash_" + id).visible)
	_t.check("runoff adds no solid barriers", port.find_children("*", "CollisionObject3D", true, false).is_empty())


func _table() -> void:
	var all_sets := Specs.all_sets()
	for place in Specs.spill_places():
		_t.check("place row %s names an anchor set" % place["set"], all_sets.has(place["set"])
			and all_sets[place["set"]].all(func(id): return Specs.SPECS[id]["attach"] == "anchor"))
	for name in ["park_dam", "park_flume"]:
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % name))
		var ids := {}
		for row in park["park_rows"]:
			ids[row["id"]] = true
		var named := 0
		for place in Specs.places_for_park(name):
			for id in place.get("rows", []):
				named += int(ids.has(id))
		_t.check("%s carries at least one place row" % name, named >= 1, str(named))
