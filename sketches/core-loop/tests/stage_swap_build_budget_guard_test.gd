# smoke: solo timeout=120s
extends SceneTree

# Regression guard for Stall 2 (swap.build_ground_frame_max_ms 48-54 ms after stage-entry merge):
# 1. BuildBudget arbitrates concurrent background builders across one shared per-frame budget,
#    grants ParkTerrain priority during LOADING/BUILDING/ATTACHING, and resets cleanly in _reset().
# 2. BakeWarm decomposes heavy stage-extra monoliths (W50 props, HeroAssets chunks/shell, ElementField)
#    and queues threaded glb_hold prefetches before instantiating props or shells.
# 3. Contraptions incremental glaze build slices across build_next() calls with full sync parity.
# 4. SpillwayScenery WaterMist uses a direct unshaded alpha ArrayMesh without LOD generation.

const T := preload("res://tests/support/t.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const Context := preload("res://src/core/context.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const W50AssetHooks := preload("res://src/presentation/w50_asset_hooks.gd")

const PARK_TABLE := {"DEFS": [{"stage": 1, "world": 1, "map": "park_flume"}]}
const MAX_WAIT_FRAMES := 1200

var _t := T.new("stage_swap_build_budget_guard_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Terrain3D follows the active camera; without one it prints an ERROR line.
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	await _check_build_budget_arbitration()
	await _check_park_terrain_priority()
	await _check_bake_warm_decomposition()
	await _check_glaze_and_mist_paths()
	camera.free()
	BuildBudget.reset_for_tests()
	SimClock.ticks = false
	quit(_t.verdict())


func _check_build_budget_arbitration() -> void:
	BuildBudget.reset_for_tests()
	await process_frame
	var cap := BuildBudget.FRAME_BUDGET_USEC
	_t.check("G2-1a fresh BuildBudget starts open with no active priority",
		not BuildBudget.priority_active()
		and BuildBudget.has_room(2000)
		and BuildBudget.remaining_usec(cap) == cap,
		"stats=%s" % [BuildBudget.stats()])

	BuildBudget.record(cap - 500)
	_t.check("G2-1b spending budget blocks same-frame second builder",
		not BuildBudget.has_room(1500)
		and BuildBudget.remaining_usec(cap) == 500,
		"remaining=%d" % BuildBudget.remaining_usec(cap))

	BuildBudget.mark_priority(1)
	_t.check("G2-1c mark_priority(1) holds active on current frame", BuildBudget.priority_active())
	await process_frame
	_t.check("G2-1d mark_priority(1) stays active on next frame while budget resets",
		BuildBudget.priority_active() and BuildBudget.remaining_usec(cap) == cap,
		"priority=%s remaining=%d" % [BuildBudget.priority_active(), BuildBudget.remaining_usec(cap)])
	await process_frame
	_t.check("G2-1e priority releases once hold expires", not BuildBudget.priority_active())

	BuildBudget.record(2000)
	BuildBudget.reset_for_tests()
	_t.check("G2-1f reset_for_tests clears spent budget and counters cleanly",
		BuildBudget.remaining_usec(cap) == cap
		and int(BuildBudget.stats().get("frame_max_usec", -1)) == 0,
		"stats=%s" % [BuildBudget.stats()])


func _check_park_terrain_priority() -> void:
	BuildBudget.reset_for_tests()
	SimClock.ticks = true
	var holder := Node3D.new()
	root.add_child(holder)
	var terrain = Terrain.new(PARK_TABLE)
	terrain.build(holder)
	var map = terrain.map_for(1)

	SimClock.ticks = false
	var pt := ParkTerrain.new()
	pt.draw_regions = false
	holder.add_child(pt)
	pt.start("park_flume", map, true, null)
	_t.check("G2-2a threaded ParkTerrain marks priority immediately upon start (LOADING)",
		pt.phase == ParkTerrain.Phase.LOADING and BuildBudget.priority_active(),
		"phase=%d priority=%s" % [pt.phase, BuildBudget.priority_active()])

	var active_frames := 0
	var missed_priority := 0
	var wait := 0
	while pt.phase != ParkTerrain.Phase.READY and wait < MAX_WAIT_FRAMES:
		if not BuildBudget.priority_active():
			missed_priority += 1
		active_frames += 1
		await process_frame
		wait += 1
	_t.check("G2-2b ParkTerrain holds BuildBudget priority across all active build phases until READY",
		pt.phase == ParkTerrain.Phase.READY and active_frames > 0 and missed_priority == 0,
		"phase=%d frames=%d missed=%d" % [pt.phase, active_frames, missed_priority])

	# Hold expires within 2 frames after READY.
	await process_frame
	await process_frame
	_t.check("G2-2c BuildBudget priority releases after ParkTerrain reaches READY",
		not BuildBudget.priority_active())

	pt.stop_build()
	holder.queue_free()
	await process_frame


func _check_bake_warm_decomposition() -> void:
	BakeWarm.reset_for_tests()
	var holder := Node3D.new()
	root.add_child(holder)
	var events := GameEvents.new()
	holder.add_child(events)
	var ctx := Context.new()
	ctx.events = events
	ctx.root = holder
	ctx.stages = PARK_TABLE
	BakeWarm.hook(ctx)
	var bw := holder.get_node("BakeWarm")
	bw.queue_stage_extras(1)
	var tags: Array[String] = bw.extra_queue_tags()

	var forbidden := [
		"combat_group:enemy_motion_w50",
		"combat_group:roll_warm",
		"combat_group:fx_element",
		"combat_group:element_field",
		"combat_group:shell_chunks",
		"combat_group:misc_extras",
		"combat_group:fx_player",
		"combat_group:fx_machine",
	]
	var found_monoliths: Array[String] = []
	for bad in forbidden:
		if tags.has(bad):
			found_monoliths.append(bad)
	_t.check("G2-3a BakeWarm stage extras contain zero unsplit blocking monoliths",
		found_monoliths.is_empty(),
		"found=%s" % [found_monoliths])

	var w50_paths := W50AssetHooks.warm_paths()
	var missing_w50_order: Array[String] = []
	for p in w50_paths:
		if not ResourceLoader.exists(p):
			continue
		var hold_idx := tags.find("glb_hold:" + p)
		var warm_idx := tags.find("w50_prop:" + p)
		if hold_idx < 0 or warm_idx < 0 or hold_idx > warm_idx:
			missing_w50_order.append(p.get_file())
	var chunks_hold := tags.find("glb_hold:" + HeroAssets.CHUNKS_PATH)
	var chunks_warm := tags.find("combat_group:roll_warm_chunks_0")
	var shell_warm_ok := tags.has("combat_group:shell_step_0_core") \
		and tags.has("combat_group:shell_step_0_pod") \
		and tags.has("combat_group:shell_step_0_cockpit") \
		and tags.has("combat_group:fx_element_0") \
		and tags.has("combat_group:fx_element_3")
	_t.check("G2-3b BakeWarm queues threaded glb_hold prefetches before split W50/chunks/shell/element steps",
		missing_w50_order.is_empty() and chunks_hold >= 0 and chunks_warm > chunks_hold and shell_warm_ok,
		"missing_w50=%s chunks=%d->%d shell_ok=%s" % [missing_w50_order, chunks_hold, chunks_warm, shell_warm_ok])

	BakeWarm.reset_for_tests()
	holder.queue_free()
	await process_frame


func _check_glaze_and_mist_paths() -> void:
	SimClock.ticks = true
	var holder := Node3D.new()
	root.add_child(holder)
	var terrain = Terrain.new(PARK_TABLE)
	terrain.build(holder)
	var map = terrain.map_for(1)
	var ground: Callable = terrain.ground_callable(1)

	var sync_c := Contraptions.new()
	holder.add_child(sync_c)
	sync_c.setup(map, ground, 14.0, 26.0)
	var inc_c := Contraptions.new()
	holder.add_child(inc_c)
	inc_c.begin(map, ground, 14.0, 26.0)
	var steps := 0
	while inc_c.unbuilt() and steps < 500:
		inc_c.build_next()
		steps += 1
	inc_c.finish()
	var sync_glaze := sync_c.get_node_or_null("GlazeSheen") as MeshInstance3D
	var inc_glaze := inc_c.get_node_or_null("GlazeSheen") as MeshInstance3D
	var glaze_parity := sync_c.glazes.size() == inc_c.glazes.size() \
		and (sync_glaze == null) == (inc_glaze == null) \
		and (sync_glaze == null or sync_glaze.mesh.get_surface_count() == inc_glaze.mesh.get_surface_count())
	_t.check("G2-4a incremental Contraptions.build_next matches synchronous setup including GlazeSheen",
		steps >= map.contraptions.size() and glaze_parity,
		"steps=%d specs=%d glazes=%d/%d" % [steps, map.contraptions.size(), inc_c.glazes.size(), sync_c.glazes.size()])

	var sc_root := Node3D.new()
	holder.add_child(sc_root)
	# Spray hangs only where water falls, and in no park as it stands does any: here it does over one wet row.
	@warning_ignore("unsafe_method_access")
	var wet: Dictionary = map.park["park_rows"].filter(func(row: Dictionary) -> bool: return row["landform"] in SpillwayScenery.PARK_WET and row["element"] != "anchor_field")[0]
	wet["water_falls"] = true
	SpillwayScenery.build_park(sc_root, map, ground, 1)
	@warning_ignore("return_value_discarded")
	wet.erase("water_falls")
	var mist := sc_root.find_child("WaterMist", true, false) as MeshInstance3D
	var mist_ok := mist != null and mist.mesh is ArrayMesh \
		and mist.mesh.get_surface_count() == 1 \
		and mist.material_override is StandardMaterial3D \
		and (mist.material_override as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED \
		and (mist.material_override as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
	_t.check("G2-4b SpillwayScenery WaterMist builds direct unshaded alpha ArrayMesh",
		mist_ok, "mist=%s mesh=%s" % [mist, mist.mesh if mist != null else null])

	holder.queue_free()
	await process_frame
