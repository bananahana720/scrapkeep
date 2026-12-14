# smoke: solo timeout=300s (enters the dam and the flume)
extends SceneTree

# The Spillway parks' anchored effects (spillway_fx.gd, Specs.places_for_park(); unit 14): on the dam the
# powerhouse steams and the dam's spray curtain stands at its gate leaves once the landmark is built;
# on the flume the weir gatehouse steams, the weir falls spray and the penstock tower vents. Every set
# names a real place in its park, the anchors go through WorldFx's ranking, and the run's seed reaches
# them: one bot seed gives the same look twice, another seed a different one.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const Grain := preload("res://src/presentation/world_fx/world_fx_grain.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const REEDS := preload("res://assets/park/spillway_rosette.tres")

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
		_check_ramps(stage_root, terrain, stage)
		if stage == 1:
			_cross_pool(stage_root, terrain, "tailwater_bar", Vector2(-20, 426), Vector2(-8, 471))
		else:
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
	_t.check("the parks' effects take their run's own particle seeds", looks.values().all(func(s): return s != 917))
	# A second run on the same bot seed looks the same; another seed looks different.
	var first := looks.duplicate()
	for seed in [32, 31]:
		game.ctx.run.run_seed_override = seed
		game.ctx.run.begin(game.ctx.run.class_def)
		game.flow.enter_stage(1, Vector3.ZERO, false)
		await physics_frame
		var fx: Node3D = terrain.geometry_root(1).get_node("SpillwayScenery/SpillwayFx")
		var same: bool = fx.placed.all(func(a): return a.emitters.all(func(p): return first.get("1/%s" % p.get_meta("world_fx")) == p.seed))
		if seed == 31:
			_t.check("the same seed gives the same look", same)
		else:
			_t.check("another seed gives another look", not same)
	game.queue_free()
	await physics_frame
	quit(_t.verdict())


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
			and not fx.wake.any(func(p): return p.emitting and p.get_meta("world_fx") == "spill_wake_foam")
			and not fx.has_node("Word_SPLOSH"))
	fx.steer_wake(Vector3(-20, -3, 444), NAN, Vector3.ZERO)


# Overhead vines can frame a jump. Keep the riding surface itself clear of
# growth, including on draped kickers that use the same soil as their banks.
func _check_ramps(stage_root: Node3D, terrain, stage: int) -> void:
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
	for valve in works.sluice_valves:
		var id: String = valve.spec.id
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
