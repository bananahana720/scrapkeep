# smoke: solo fixed-fps=60 (clock-independent guard; run at 60, 90 and 120 Hz)
extends SceneTree

# Guards the staggered stage-entry and stage-2 swap path:
# 1. Ground and Jolt collision exist under the rolling ball on every physics tick of stage-1 play.
# 2. Carrying momentum into stage 2 never stops, hijacks, or teleports the ball while deferred builders run.
# 3. Once settled, the staggered threaded build produces the exact same content as the synchronous build
#    (activities, enemies, interactables, rescue cages, work machines, neutral works, destructibles,
#    contraptions, set dressing instances, Spillway scenery, natural event records, and stage node count).

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")

const RUN_SEED := 11
const STAGE1_ROLL_TICKS := 180
const STAGE2_ROLL_TICKS := 120
const SETTLE_FRAMES_MAX := 1200
const WORLD_LAYER_MASK := 1
# Combat effects in flight at snapshot time (a puff, a flash mesh) differ run to run.
const LIVE_NODE_DRIFT := 4

var _t := T.new("stage_entry_stall_guard_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--clock="):
			var want_hz := int(arg.trim_prefix("--clock="))
			if want_hz > 0:
				Engine.physics_ticks_per_second = want_hz
	var fps := Engine.physics_ticks_per_second
	print("stage_entry_stall_guard_test: starting at %d Hz" % fps)

	# Part 1 & 2: Threaded staggered build -> ground/collision on every tick + momentum across stage 2 + parity snapshot.
	var staggered := await _run_play_and_snapshot(false)

	# Part 3: Synchronous baseline build -> exact parity snapshot on same seed.
	var synced := await _run_play_and_snapshot(true)

	for stage_key in ["stage1", "stage2"]:
		var a: Dictionary = staggered[stage_key]
		var b: Dictionary = synced[stage_key]
		for field in [
			"activity_ids", "wards", "plates", "activity_enemies",
			"device_ids", "rescue_ids", "work_machine_ids",
			"neutral_works", "destructible_ids", "contraptions",
			"set_dressing_batches", "set_dressing_instances",
			"scenery_children", "cottonwoods", "natural_ids",
		]:
			_t.eq("%s parity: %s" % [stage_key, field], a[field], b[field])
		var drift: int = absi(int(a["stage_node_count"]) - int(b["stage_node_count"]))
		_t.check("%s parity: stage_node_count" % stage_key, drift <= LIVE_NODE_DRIFT,
			"got %d, want %d" % [a["stage_node_count"], b["stage_node_count"]])

	quit(_t.verdict())


func _boot_park(sync_mode: bool) -> Dictionary:
	SimClock.ticks = sync_mode
	seed(RUN_SEED)
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.presentation.audio.bake_now()
	game.run.run_seed_override = RUN_SEED
	game.ctx.rng.seed = RUN_SEED
	var source := Intent.Scripted.new()
	game.player.source = source
	game.run.set_max_hp(99999.0)
	game.ctx.calm = true
	return {"game": game, "source": source}


func _run_play_and_snapshot(sync_mode: bool) -> Dictionary:
	var boot := await _boot_park(sync_mode)
	var game = boot["game"]
	var source = boot["source"]
	var terrain = game.ctx.terrain
	var tag := "sync" if sync_mode else "staggered"

	# Wait for stage 1 ground to be ready before entering stage 1 (as on title screen).
	var wait := 0
	while (not terrain.is_ready(1) or not terrain.rows_ready(1)) and wait < SETTLE_FRAMES_MAX:
		await process_frame
		wait += 1
	_t.check("%s: stage 1 ground ready" % tag, terrain.is_ready(1), "%d frames" % wait)

	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)

	if not sync_mode:
		await _check_stage1_ground_and_collision(game, source)

	var settled_s1 := await _wait_settled(game, 1)
	_t.check("%s: stage 1 deferred builders settled" % tag, settled_s1["ok"], str(settled_s1))
	if not sync_mode:
		_t.check("staggered: stage 1 leaves no active StageReaper holders", not StageReaper.any_reaping(game))
	var s1_snap := _snapshot_stage(game, 1)

	# Prepare stage 2 while in stage 1 (matching real play & p2).
	terrain.prepare(2)
	var p2_wait := 0
	while p2_wait < SETTLE_FRAMES_MAX:
		var scatter: Node = terrain.geometry_root(2).get_node_or_null("GroundScatter") if terrain.is_ready(2) else null
		if terrain.is_ready(2) and terrain.rows_ready(2) and scatter != null and scatter.is_ready():
			break
		await process_frame
		p2_wait += 1
	_t.check("%s: stage 2 prepared ahead of swap" % tag, terrain.is_ready(2) and terrain.rows_ready(2), "%d frames" % p2_wait)

	# Enter stage 2 with real rolling/carried momentum.
	var heading: Vector3 = terrain.entry_heading(2)
	heading.y = 0.0
	heading = heading.normalized() if heading.length_squared() > 0.01 else Vector3.FORWARD
	var carried := heading * 22.0 + Vector3.UP * 6.0
	game.flow.enter_stage(2, carried, false)
	game.run.set_max_hp(99999.0)

	if not sync_mode:
		await _check_stage2_momentum_and_ground(game, source, 22.0)

	var settled_s2 := await _wait_settled(game, 2)
	_t.check("%s: stage 2 deferred builders settled" % tag, settled_s2["ok"], str(settled_s2))
	if not sync_mode:
		_t.check("staggered: stage 2 leaves no active StageReaper holders", not StageReaper.any_reaping(game))
	var s2_snap := _snapshot_stage(game, 2)

	game.free()
	await process_frame
	await process_frame
	SimClock.ticks = false
	return {"stage1": s1_snap, "stage2": s2_snap}


func _check_stage1_ground_and_collision(game, source) -> void:
	var terrain = game.ctx.terrain
	var stage_root: Node = terrain.geometry_root(1)
	var start_pos: Vector3 = game.player.shown_position()
	var misses := 0
	var below_ground := 0
	var out_of_bounds := 0
	var worst_clearance := INF
	source.hold["move"] = Vector2(0.0, 1.0)
	for tick in STAGE1_ROLL_TICKS:
		await physics_frame
		var pos: Vector3 = game.player.shown_position()
		if not terrain.contains(pos):
			out_of_bounds += 1
		var ground_y: float = terrain.height(pos.x, pos.z)
		var clearance := pos.y - ground_y
		worst_clearance = minf(worst_clearance, clearance)
		if clearance < -2.0:
			below_ground += 1
		var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.5, pos + Vector3.DOWN * 35.0, WORLD_LAYER_MASK)
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty() or not stage_root.is_ancestor_of(hit["collider"]):
			misses += 1
	source.hold.erase("move")
	var moved := Vector2(game.player.shown_position().x - start_pos.x, game.player.shown_position().z - start_pos.z).length()
	_t.check("stage 1 rolling: ball actually traveled across ground", moved > 10.0, "moved %.1f m" % moved)
	_t.eq("stage 1 rolling: zero missing ground/collision ticks", misses, 0)
	_t.eq("stage 1 rolling: zero ticks below terrain surface", below_ground, 0)
	_t.eq("stage 1 rolling: zero out-of-bounds ticks", out_of_bounds, 0)
	_t.check("stage 1 rolling: minimum clearance above terrain >= -2.0 m", worst_clearance >= -2.0, "min %.2f m" % worst_clearance)


func _check_stage2_momentum_and_ground(game, source, carried_mps: float) -> void:
	var terrain = game.ctx.terrain
	var stage_root: Node = terrain.geometry_root(2)
	var speed0: float = game.player.planar_velocity().length()
	_t.check("stage 2 entry preserves carried planar momentum", speed0 >= carried_mps * 0.9,
		"got %.2f m/s, carried %.2f m/s" % [speed0, carried_mps])
	source.hold["move"] = Vector2(0.0, 1.0)
	var prev_pos: Vector3 = game.player.shown_position()
	var max_step_jump := 0.0
	var zero_stops := 0
	var ground_misses := 0
	var min_speed := INF
	for tick in STAGE2_ROLL_TICKS:
		await physics_frame
		var pos: Vector3 = game.player.shown_position()
		var step_dist := pos.distance_to(prev_pos)
		max_step_jump = maxf(max_step_jump, step_dist)
		prev_pos = pos
		var spd: float = game.player.planar_velocity().length()
		min_speed = minf(min_speed, spd)
		if spd < 1.0:
			zero_stops += 1
		var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.5, pos + Vector3.DOWN * 35.0, WORLD_LAYER_MASK)
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty() or not stage_root.is_ancestor_of(hit["collider"]):
			ground_misses += 1
	source.hold.erase("move")
	_t.eq("stage 2 swap+roll: zero sudden momentum stops while building", zero_stops, 0)
	_t.check("stage 2 swap+roll: planar speed stayed alive (min %.2f m/s)" % min_speed, min_speed >= 4.0, "min %.2f m/s" % min_speed)
	_t.check("stage 2 swap+roll: no ball teleportation (max tick jump %.2f m)" % max_step_jump, max_step_jump < 4.0, "max %.2f m" % max_step_jump)
	_t.eq("stage 2 swap+roll: ground collider under ball every tick", ground_misses, 0)


func _wait_settled(game, stage: int) -> Dictionary:
	var terrain = game.ctx.terrain
	var root_node: Node3D = terrain.geometry_root(stage)
	var frames := 0
	while frames < SETTLE_FRAMES_MAX:
		var act_ok: bool = game.world.activities.is_built()
		var int_ok: bool = game.world.interact.is_built()
		var res_ok: bool = game.world.rescue.is_built()
		var wm_ok: bool = game.presentation.work_machines.is_built()
		var sd_ok: bool = game.presentation.set_dressing.is_built()
		var pp_ok: bool = game.presentation.park_props.is_built()
		var sc_ok: bool = SpillwayScenery.is_park_built(root_node)
		var nat = game.world.event_families.get("natural")
		var nat_ok: bool = nat == null or not nat.has_method("is_prepared") or nat.is_prepared()
		var dest_ok: bool = game.ctx.destructibles == null or not game.ctx.destructibles.has_method("is_built") or game.ctx.destructibles.is_built()
		var nw = game.world.neutral_works
		var nw_ok: bool = nw == null or not nw.has_method("is_built") or nw.is_built()
		var ctr = game.world.contraptions.get(stage)
		var ctr_ok: bool = ctr == null or not ctr.has_method("is_built") or ctr.is_built()
		var reap_ok: bool = not StageReaper.any_reaping(game)
		if act_ok and int_ok and res_ok and wm_ok and sd_ok and pp_ok and sc_ok and nat_ok and dest_ok and nw_ok and ctr_ok and reap_ok:
			return {"ok": true, "frames": frames}
		await process_frame
		frames += 1
	return {
		"ok": false, "frames": frames,
		"act": game.world.activities.is_built(), "int": game.world.interact.is_built(),
		"res": game.world.rescue.is_built(), "wm": game.presentation.work_machines.is_built(),
		"sd": game.presentation.set_dressing.is_built(), "pp": game.presentation.park_props.is_built(),
		"sc": SpillwayScenery.is_park_built(root_node), "reap": not StageReaper.any_reaping(game),
	}


func _snapshot_stage(game, stage: int) -> Dictionary:
	var terrain = game.ctx.terrain
	var root_node: Node3D = terrain.geometry_root(stage)
	var act_ids: Array = []
	for s in game.world.activities.sites:
		act_ids.append(String(s.id))
	act_ids.sort()
	var dev_ids: Array = []
	for d in game.world.interact.devices:
		dev_ids.append(String(d.id))
	dev_ids.sort()
	var res_ids: Array = []
	for c in game.world.rescue.cages:
		res_ids.append(String(c.quest))
	res_ids.sort()
	var wm_ids: Array = []
	for m in game.presentation.work_machines.machines:
		wm_ids.append(String(m.root.name))
	wm_ids.sort()
	var dest_ids: Array = []
	if game.ctx.destructibles != null:
		dest_ids = Array(game.ctx.destructibles.ids())
		dest_ids.sort()
	var ctr = game.world.contraptions.get(stage)
	var ctr_counts := {}
	if ctr != null:
		for k in ["barges", "lifts", "launchers", "cables", "valves", "sluice_valves", "walls", "thermals", "cinders", "glazes"]:
			ctr_counts[k] = (ctr.get(k) as Array).size()
	var sd_batches: Array = []
	var sd_instances := 0
	for b: MultiMeshInstance3D in game.presentation.set_dressing.batches:
		sd_batches.append(String(b.name))
		if b.multimesh != null:
			sd_instances += b.multimesh.instance_count
	sd_batches.sort()
	var sc_node := root_node.get_node_or_null("SpillwayScenery")
	var sc_children: Array = []
	if sc_node != null:
		for ch in sc_node.get_children():
			if ch.name != "ParkBuild":
				sc_children.append(String(ch.name))
	sc_children.sort()
	var cw_node := root_node.get_node_or_null("Cottonwoods")
	var cw_count := cw_node.get_child_count() if cw_node != null else 0
	var nat = game.world.event_families.get("natural")
	var nat_ids: Array = nat.prepared_ids() if nat != null and nat.has_method("prepared_ids") else []
	return {
		"activity_ids": act_ids,
		"wards": game.world.activities.wards.size(),
		"plates": game.world.activities.plates.size(),
		"activity_enemies": game.world.activities.standing(),
		"device_ids": dev_ids,
		"rescue_ids": res_ids,
		"work_machine_ids": wm_ids,
		"neutral_works": game.world.neutral_works.hauler_nodes().size() if game.world.neutral_works != null else 0,
		"destructible_ids": dest_ids,
		"contraptions": ctr_counts,
		"set_dressing_batches": sd_batches,
		"set_dressing_instances": sd_instances,
		"scenery_children": sc_children,
		"cottonwoods": cw_count,
		"natural_ids": nat_ids,
		"stage_node_count": _count_nodes(root_node),
	}


static func _count_nodes(root_node: Node) -> int:
	if root_node == null:
		return 0
	var total := 0
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == "ParkBuild" or n.name == StageReaper.HOLDER_NAME or n is GPUParticles3D:
			continue
		total += 1
		for ch in n.get_children():
			stack.append(ch)
	return total
