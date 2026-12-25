extends SceneTree

const OnGround := preload("res://tests/support/on_ground.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const HordeSoA := preload("res://src/combat/horde_soa.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const Swarm := preload("res://src/combat/swarm.gd")

var _t := T.new("horde_soa_parity_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await process_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	for _i in 15:
		await physics_frame

	var home: Vector3 = _game.ctx.terrain.beacon_point(1) + Vector3(0.0, 0.0, 22.0)
	var ball: Vector3 = _game.ctx.terrain.drop_point(home.x, home.z, 2.4)
	_game.player.reset_to(ball)
	_clear_enemies()
	await physics_frame

	_test_freed_tail(ball)
	_clear_enemies()
	await _test_native_vs_gdscript_parity(ball)
	_clear_enemies()
	await physics_frame
	await _test_clocks_60_90_120_hz(ball)
	_clear_enemies()
	await physics_frame
	await _test_lobber_wake_from_manual_tick(ball)
	_clear_enemies()
	await physics_frame
	await _test_swarm_hitstop_freeze(ball)
	_clear_enemies()
	await physics_frame
	await _test_over_cap_far_spawn_registers(ball)
	_clear_enemies()

	_game.free()
	quit(_t.verdict())


func _test_freed_tail(ball: Vector3) -> void:
	var hash_ref := SpatialHash.new()
	var roster := _spawn_parity_roster(ball, hash_ref)
	var soa := HordeSoA.new()
	var cands: Array[EnemyBase] = []
	var preset: Dictionary = _game.combat.LOD_PRESETS[_game.combat.lod_preset]
	soa.step_combat(_game.combat, 1.0 / Engine.physics_ticks_per_second, roster, preset, _game.combat.HORDE_NEAR_CAP, _game.combat.HORDE_MID_CAP, _game.player, ball,
		Callable(_game.flow, "in_play"), true, true, _game.ctx.terrain, _game.combat.horde_pool, hash_ref, cands, [], [])
	var original := soa.count
	var reused := soa.nodes[0]
	var survivor := soa.nodes[original - 3]
	soa.nodes[original - 1].free()
	soa.nodes[original - 2].free()
	soa.remove_node(reused)
	_t.check("pool reuse skips freed tail slots before the next rank", soa.count == original - 3 and soa.nodes[0] == survivor)
	soa.remove_node(survivor)
	_t.eq("the swapped fighter remains removable", soa.count, original - 4)
	soa.clear()


func _clear_enemies() -> void:
	for e in get_nodes_in_group("enemy"):
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			if _game.combat != null:
				_game.combat.spatial_hash.remove(e)
			e.free()
	if _game.combat != null:
		_game.combat.horde_pool.clear()
		_game.combat.spatial_hash.clear()
		_game.combat.fleet.packs.clear()


func _spawn_parity_roster(ball: Vector3, hash_ref: SpatialHash) -> Array:
	_game.combat.horde_pool.clear()
	EnemyBase.reset_for_tests()
	seed(20261216)
	var before := {}
	for e in get_nodes_in_group("enemy"):
		if is_instance_valid(e):
			before[e.get_instance_id()] = true
	var terr = _game.ctx.terrain
	var placements := [
		# 12 NEAR enemies covering ranks 0..2 (NATIVE), 3..7 (1/5), 8..11 (1/10)
		["chaser", Vector3(8.0, 0.0, 0.0)],
		["pit_jaw", Vector3(10.0, 0.0, 2.0)],
		["chaser", Vector3(12.0, 0.0, -2.0)],
		["chaser", Vector3(15.0, 0.0, 4.0)],
		["pit_jaw", Vector3(16.0, 0.0, -4.0)],
		["chaser", Vector3(18.0, 0.0, 6.0)],
		["chaser", Vector3(19.0, 0.0, -6.0)],
		["lobber", Vector3(20.0, 0.0, 8.0)],
		["chaser", Vector3(22.0, 0.0, -8.0)],
		["pit_jaw", Vector3(24.0, 0.0, 10.0)],
		["chaser", Vector3(26.0, 0.0, -10.0)],
		["chaser", Vector3(28.0, 0.0, 12.0)],
		# 14 MID enemies (walkers, plated_brute, lobber, splitter, + 6-drone swarm_remnant)
		["chaser", Vector3(60.0, 0.0, 0.0)],
		["pit_jaw", Vector3(60.0, 0.0, 2.2)],
		["pit_jaw", Vector3(60.0, 0.0, 4.4)],
		["plated_brute", Vector3(64.0, 0.0, -4.0)],
		["lobber", Vector3(66.0, 0.0, 6.0)],
		["splitter", Vector3(68.0, 0.0, -6.0)],
		["chaser", Vector3(70.0, 0.0, 8.0)],
		["chaser", Vector3(72.0, 0.0, -8.0)],
		["swarm_remnant", Vector3(76.0, 0.0, 12.0)],
		# 22 FAR enemies (chasers, close pit_jaw pair for separation, winch_drone hover, + 6-drone swarm_remnant)
		["chaser", Vector3(126.0, 0.0, 0.0)],
		["chaser", Vector3(126.0, 0.0, 2.4)],
		["chaser", Vector3(128.0, 0.0, -2.0)],
		["chaser", Vector3(128.0, 0.0, 4.0)],
		["pit_jaw", Vector3(130.0, 0.0, 0.0)],
		["pit_jaw", Vector3(130.0, 0.0, 2.55)],
		["pit_jaw", Vector3(130.0, 0.0, 5.10)],
		["pit_jaw", Vector3(134.0, 0.0, -3.0)],
		["plated_brute", Vector3(136.0, 0.0, 6.0)],
		["winch_drone", Vector3(138.0, 7.0, -6.0)],
		["winch_drone", Vector3(140.0, 7.0, 8.0)],
		["chaser", Vector3(142.0, 0.0, 10.0)],
		["chaser", Vector3(144.0, 0.0, -10.0)],
		["chaser", Vector3(146.0, 0.0, 12.0)],
		["chaser", Vector3(148.0, 0.0, -12.0)],
		["swarm_remnant", Vector3(150.0, 0.0, 4.0)],
	]
	for entry in placements:
		var kind: String = entry[0]
		var off: Vector3 = entry[1]
		var at: Vector3 = terr.drop_point(ball.x + off.x, ball.z + off.z, 1.5 if kind != "winch_drone" else off.y)
		_game.combat.spawn_enemy(kind, at)
	var roster: Array = []
	for e in get_nodes_in_group("enemy"):
		if is_instance_valid(e) and not before.has(e.get_instance_id()):
			if e is EnemyBase:
				var eb := e as EnemyBase
				eb.hp = 10000.0
				eb.max_hp = 10000.0
				eb.track_movement(hash_ref)
				var sw = eb.get("swarm")
				if sw is Swarm:
					sw.fleet = null
				# The ground's height alone puts some of these inside a slope or a block.
				OnGround.lift(eb)
				roster.append(eb)
	hash_ref.rebuild(roster)
	return roster


func _run_parity_pass(ball: Vector3, use_native: bool) -> Dictionary:
	_clear_enemies()
	# Align to LCM(4, 5, 6, 8, 10, 16) = 240 so every tick-modulo cadence matches across both passes.
	while Engine.get_physics_frames() % 240 != 0:
		await physics_frame
	_game.player.reset_to(ball)
	var hash_ref := SpatialHash.new()
	var roster := _spawn_parity_roster(ball, hash_ref)
	var soa := HordeSoA.new()
	soa.native_disabled = not use_native
	var preset: Dictionary = _game.combat.LOD_PRESETS[_game.combat.lod_preset]
	var flow_cb := Callable(_game.flow, "in_play")
	var cands: Array[EnemyBase] = []
	var mids: Array = []
	var plated: Array = []

	var rates := [60, 90, 120]
	var ever_active := false
	var step_num := 0
	var start_pf := Engine.get_physics_frames()
	for hz in rates:
		var dt := 1.0 / float(hz)
		for _sub in 12:
			await physics_frame
			step_num += 1
			var uncloaked := not (step_num >= 16 and step_num <= 24)
			if not uncloaked:
				_game.combat.cloak_left = 5.0
				_game.combat.cloak_at = ball + Vector3(-40.0, 0.0, 28.0)
			else:
				_game.combat.cloak_left = 0.0
			if step_num == 15:
				for k in roster.size():
					if roster[k].kind == "swarm_remnant" and roster[k].lod_tier == EnemyBase.LodTier.FAR:
						roster[k].swarm.scatter(ball)
						break
			soa.step_combat(_game.combat, dt, roster, preset, _game.combat.HORDE_NEAR_CAP,
				_game.combat.HORDE_MID_CAP, _game.player, ball, flow_cb, true, uncloaked,
				_game.ctx.terrain, _game.combat.horde_pool, hash_ref, cands, mids, plated)
			if soa.is_native_active():
				ever_active = true

	_game.combat.cloak_left = 0.0
	soa.clear()
	var snap := []
	for k in roster.size():
		var e: EnemyBase = roster[k]
		snap.append({
			"kind": e.kind,
			"serial": e.lod_slot_id(),
			"pos": e.global_position,
			"vel": e.velocity,
			"tier": e.lod_tier,
			"last_tick_rel": e.soa_last_step_tick() - start_pf,
			"pend": e.soa_pending_dt(),
			"sh": e.soa_shoulder_push(),
			"sep": e.soa_separation(),
		})
	_clear_enemies()
	return {"active": ever_active, "snap": snap}


func _test_native_vs_gdscript_parity(ball: Vector3) -> void:
	var prev_lod_enabled: bool = _game.combat.horde_lod_enabled
	var prev_combat_phys: bool = _game.combat.is_physics_processing()
	_game.combat.horde_lod_enabled = false
	_game.combat.set_physics_process(false)

	var nat := await _run_parity_pass(ball, true)
	var gd := await _run_parity_pass(ball, false)
	var snap_nat: Array = nat["snap"]
	var snap_gd: Array = gd["snap"]

	_t.eq("parity rosters have identical size", snap_nat.size(), snap_gd.size())
	var serials_match := true
	for k in snap_nat.size():
		if snap_nat[k]["serial"] != snap_gd[k]["serial"] or snap_nat[k]["kind"] != snap_gd[k]["kind"]:
			serials_match = false
			break
	_t.check("parity rosters share identical serials and kinds", serials_match, "count=%d" % snap_nat.size())
	_t.check("native C++ stepper was genuinely active on Stage 1 heightfield", bool(nat["active"]))
	_t.check("GDScript stepper stayed off native path", not bool(gd["active"]))

	var max_pos_diff := 0.0
	var max_vel_diff := 0.0
	var max_pend_diff := 0.0
	var max_sh_diff := 0.0
	var max_sep_diff := 0.0
	var tier_mismatches := 0
	var tick_mismatches := 0
	var worst_desc := ""
	for k in snap_nat.size():
		var a: Dictionary = snap_nat[k]
		var b: Dictionary = snap_gd[k]
		var pd: float = (a["pos"] as Vector3).distance_to(b["pos"] as Vector3)
		var vd: float = (a["vel"] as Vector3).distance_to(b["vel"] as Vector3)
		var pt: float = absf(float(a["pend"]) - float(b["pend"]))
		var sd: float = (a["sh"] as Vector3).distance_to(b["sh"] as Vector3)
		var xd: float = (a["sep"] as Vector3).distance_to(b["sep"] as Vector3)
		if pd > max_pos_diff:
			max_pos_diff = pd
			worst_desc = "k=%d %s tier=%d a=%s b=%s" % [k, a["kind"], a["tier"], a["pos"], b["pos"]]
		max_vel_diff = maxf(max_vel_diff, vd)
		max_pend_diff = maxf(max_pend_diff, pt)
		max_sh_diff = maxf(max_sh_diff, sd)
		max_sep_diff = maxf(max_sep_diff, xd)
		if a["tier"] != b["tier"]:
			tier_mismatches += 1
		if a["last_tick_rel"] != b["last_tick_rel"]:
			tick_mismatches += 1

	_t.check("native vs GDScript position parity across NEAR/MID/FAR at 60/90/120 Hz",
		max_pos_diff <= 1e-5, "max_pos=%.8f (%s)" % [max_pos_diff, worst_desc])
	_t.check("native vs GDScript velocity parity", max_vel_diff <= 1e-5, "max_vel=%.8f" % max_vel_diff)
	_t.check("native vs GDScript pending_dt float64 parity", max_pend_diff <= 1e-12, "max_pend=%.12f" % max_pend_diff)
	_t.check("native vs GDScript shoulder & separation parity",
		max_sh_diff <= 1e-5 and max_sep_diff <= 1e-5, "sh=%.8f sep=%.8f" % [max_sh_diff, max_sep_diff])
	_t.check("native vs GDScript tier and last_step_tick exact parity",
		tier_mismatches == 0 and tick_mismatches == 0, "tier=%d tick=%d" % [tier_mismatches, tick_mismatches])

	_game.combat.horde_lod_enabled = prev_lod_enabled
	_game.combat.set_physics_process(prev_combat_phys)


func _test_clocks_60_90_120_hz(ball: Vector3) -> void:
	# Planted control: summing 1/90 in float32 108 times drifts past exact 1.2 s (the Seed 2 splitter bug).
	var f32_acc := PackedFloat32Array([0.0])
	var hz90 := 90
	var dt90 := 1.0 / float(hz90)
	for _i in 108:
		f32_acc[0] = f32_acc[0] + dt90
	_t.check("planted: float32 accumulator drifts at 90 Hz over 108 ticks",
		absf(f32_acc[0] - 1.2) > 1e-7, "f32=%.9f" % f32_acc[0])

	var prev_lod_enabled: bool = _game.combat.horde_lod_enabled
	var prev_combat_phys: bool = _game.combat.is_physics_processing()
	_game.combat.horde_lod_enabled = false
	_game.combat.set_physics_process(false)

	for hz in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		var steps := 14 # stays between MID 16-tick scheduled wakes so pending_acc accumulates cleanly
		var expected := 0.0
		for _s in steps:
			expected += dt
		for use_native in [true, false]:
			_clear_enemies()
			EnemyBase.reset_for_tests()
			var hash_ref := SpatialHash.new()
			var e: EnemyBase = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(ball.x + 70.0, ball.z, 1.5))
			e.hp = 10000.0
			e.track_movement(hash_ref)
			hash_ref.rebuild([e])
			var ser := e.lod_slot_id()
			var soa := HordeSoA.new()
			soa.native_disabled = not use_native
			var flow_cb := Callable(_game.flow, "in_play")
			var preset: Dictionary = _game.combat.LOD_PRESETS[_game.combat.lod_preset]
			var cands: Array[EnemyBase] = []
			var mids: Array = []
			var plated: Array = []
			# Advance until the enemy has been ranked into MID and hits a scheduled due tick
			# (draining pending_dt to 0.0), then accumulate `steps` consecutive non-due ticks.
			var aligned := false
			for _wait in 20:
				await physics_frame
				var pf := Engine.get_physics_frames()
				soa.step_combat(_game.combat, dt, [e], preset, 0, 10, _game.player, ball, flow_cb, true, true,
					_game.ctx.terrain, _game.combat.horde_pool, hash_ref, cands, mids, plated)
				if soa.count == 1 and e.lod_tier == EnemyBase.LodTier.MID and ((pf + 2) & 15) == (ser & 15):
					aligned = true
					break
			var ran := 0
			for _s in steps:
				await physics_frame
				soa.step_combat(_game.combat, dt, [e], preset, 0, 10, _game.player, ball, flow_cb, true, true,
					_game.ctx.terrain, _game.combat.horde_pool, hash_ref, cands, mids, plated)
				ran += 1
			var active_ok: bool = soa.is_native_active() if use_native else not soa.is_native_active()
			soa.clear()
			var label := "native" if use_native else "GDScript"
			_t.check("%s pending_acc float64 precision at %d Hz (%d ticks)" % [label, hz, ran],
				aligned and active_ok and absf(e.soa_pending_dt() - expected) <= 1e-12,
				"aligned=%s active=%s got=%.15f want=%.15f" % [aligned, active_ok, e.soa_pending_dt(), expected])

	_game.combat.horde_lod_enabled = prev_lod_enabled
	_game.combat.set_physics_process(prev_combat_phys)


func _test_lobber_wake_from_manual_tick(ball: Vector3) -> void:
	var lob = _game.combat.spawn_enemy("lobber", _game.ctx.terrain.drop_point(ball.x + 65.0, ball.z, 1.5))
	OnGround.lift(lob)
	lob.hp = 1000.0
	for _i in 6:
		await physics_frame
	lob.set_lod_tier(EnemyBase.LodTier.MID)
	lob.set_lod_horde_context(999, true, true)
	var paused_before: bool = not lob.is_physics_processing()
	lob.set_windup_fact_progress(0.25)
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	lob.step_lod_due(dt, Engine.get_physics_frames() + 1)
	var woke: bool = lob.is_physics_processing()
	var step_dt: float = lob.should_step_lod(dt)
	_t.check("MID lobber waking during MANUAL_TICK stays in NATIVE mode (not re-trapped in BATCHED)",
		paused_before and woke and step_dt >= dt - 1e-9,
		"paused_before=%s woke=%s step_dt=%.6f" % [paused_before, woke, step_dt])


func _test_swarm_hitstop_freeze(ball: Vector3) -> void:
	var leader = _game.combat.spawn_enemy("swarm_remnant", _game.ctx.terrain.drop_point(ball.x + 70.0, ball.z, 2.0))
	var sw: Swarm = leader.swarm
	for e in get_nodes_in_group("enemy"):
		if is_instance_valid(e):
			e.set_hitstop_frozen(true)
	var centre_before: Vector3 = sw.centre
	for _i in 12:
		await physics_frame
	_t.check("hitstop-frozen swarm_remnant pack does not advance Swarm.centre",
		sw.centre.is_equal_approx(centre_before),
		"before=%s after=%s" % [centre_before, sw.centre])


func _test_over_cap_far_spawn_registers(ball: Vector3) -> void:
	var terr = _game.ctx.terrain
	for i in 40:
		var ang := TAU * float(i) / 40.0
		var dist := 18.0 if i < 24 else 70.0
		var e = _game.combat.spawn_enemy("chaser", terr.drop_point(ball.x + cos(ang) * dist, ball.z + sin(ang) * dist, 1.5))
		e.hp = 10000.0
	for _i in 12:
		await physics_frame
	# Spawn a 41st chaser directly into FAR tier between rank intervals
	var fresh = _game.combat.spawn_enemy("chaser", terr.drop_point(ball.x + 132.0, ball.z, 1.5))
	fresh.hp = 10000.0
	var p0: Vector3 = fresh.global_position
	await physics_frame
	await physics_frame
	var moved := Vector2(fresh.global_position.x - p0.x, fresh.global_position.z - p0.z).length()
	_t.check("FAR enemy spawned past NEAR+MID cap registers into SoA and moves immediately",
		moved > 0.05, "tier=%d moved=%.4f" % [fresh.lod_tier, moved])
