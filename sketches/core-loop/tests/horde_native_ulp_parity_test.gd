extends SceneTree

# Guards bit-exact (0-ULP) parity across native C++ HordeStepperNative, GDScript HordeSoA,
# and baseline EnemyBase math on:
# 1. EVT_MID_CUSTOM (plated_brute, hooker) and EVT_SWARM_DUE float32 (nx, nz) height lookup
#    before ground.height() so native and GDScript never diverge by 1 ULP on sloped terrain.
# 2. FAR walker desired velocity matching baseline float64 (FAR_SPEED / sqrt(d2)) before
#    narrowing to Vector3, plus pack_approach double precision and swarm hover float32 vel_y.
# Tested at 60 / 90 / 120 Hz with clean teardown for --shuffle.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const HordeSoA := preload("res://src/combat/horde_soa.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const Swarm := preload("res://src/combat/swarm.gd")

var _t := T.new("horde_native_ulp_parity_test")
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

	_check_planted_controls(ball)
	await _check_far_baseline_velocity(ball)
	await _check_bit_exact_mid_and_far_parity(ball)
	await _check_sync_rate_no_dropped_tick(ball)
	await _check_overlay_handoff_no_teleport(ball)
	_clear_enemies()
	await physics_frame

	_game.free()
	EnemyBase.reset_for_tests()
	quit(_t.verdict())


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


func _check_planted_controls(ball: Vector3) -> void:
	# Control A: verify float32 Vector3.normalized() * 4.5 diverges by 1 ULP from baseline
	# float64 (4.5 / sqrt(d2)) on the FAR offsets exercised below.
	var probe_offsets := [
		Vector2(10.37, 129.71),
		Vector2(10.37, 132.71),
		Vector2(10.37, 135.71),
		Vector2(10.37, 138.71),
	]
	var far_split_hits := 0
	for off: Vector2 in probe_offsets:
		var p := Vector3(ball.x - off.x, 0.0, ball.z - off.y)
		var v_f32 := Vector3(ball.x - p.x, 0.0, ball.z - p.z).normalized() * HordeSoA.FAR_SPEED
		var rx := ball.x - p.x
		var rz := ball.z - p.z
		var sc := HordeSoA.FAR_SPEED / sqrt(rx * rx + rz * rz)
		var v_f64 := Vector3(rx * sc, 0.0, rz * sc)
		if v_f32.x != v_f64.x or v_f32.z != v_f64.z:
			far_split_hits += 1
	_t.check("planted: FAR float32 normalized() differs from float64 baseline on probe offsets",
		far_split_hits >= 2, "hits=%d" % far_split_hits)

	# Control B: verify float64 (nx, nz) vs float32 Vector2(nx, nz) produces a non-zero
	# terrain.height() ULP difference on sloped Stage 1 terrain.
	var terr = _game.ctx.terrain
	var slope_split_hits := 0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	for k in 24:
		var ang := TAU * float(k) / 24.0
		var x := ball.x + cos(ang) * 64.0
		var z := ball.z + sin(ang) * 64.0
		var p := Vector3(x, 0.0, z)
		var vx := -cos(ang) * 4.5
		var vz := -sin(ang) * 4.5
		var nx64 := p.x + vx * dt
		var nz64 := p.z + vz * dt
		var n32 := Vector2(nx64, nz64)
		var y64 := Vector3(0.0, float(terr.height(nx64, nz64)) + 1.0, 0.0).y
		var y32 := Vector3(0.0, float(terr.height(n32.x, n32.y)) + 1.0, 0.0).y
		if y64 != y32:
			slope_split_hits += 1
	_t.check("planted: float64 vs float32 (nx, nz) causes height() ULP drift on sloped terrain",
		slope_split_hits >= 1, "hits=%d" % slope_split_hits)


func _check_far_baseline_velocity(ball: Vector3) -> void:
	# Directly verifies 1-step FAR velocity at exact split offsets matches baseline float64
	# (FAR_SPEED / sqrt(d2)) bit-for-bit on both native C++ and pure GDScript paths.
	var prev_lod_enabled: bool = _game.combat.horde_lod_enabled
	var prev_combat_phys: bool = _game.combat.is_physics_processing()
	_game.combat.horde_lod_enabled = false
	_game.combat.set_physics_process(false)

	var terr = _game.ctx.terrain
	var preset: Dictionary = _game.combat.LOD_PRESETS[_game.combat.lod_preset]
	var flow_cb := Callable(_game.flow, "in_play")
	var offsets := [
		Vector2(10.37, 129.71),
		Vector2(-10.37, 132.71),
		Vector2(10.37, -135.71),
		Vector2(-10.37, -138.71),
	]
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var nat_miss := 0
	var gd_miss := 0
	var checked := 0

	for use_native in [true, false]:
		_clear_enemies()
		EnemyBase.reset_for_tests()
		_game.player.reset_to(ball)
		var hash_ref := SpatialHash.new()
		var roster: Array = []
		for off: Vector2 in offsets:
			var at: Vector3 = terr.drop_point(ball.x - off.x, ball.z - off.y, 1.5)
			var e: EnemyBase = _game.combat.spawn_enemy("hooker", at)
			e.hp = 10000.0
			e.max_hp = 10000.0
			e.track_movement(hash_ref)
			roster.append(e)
		hash_ref.rebuild(roster)
		var soa := HordeSoA.new()
		soa.native_disabled = not use_native
		var cands: Array[EnemyBase] = []
		var mids: Array = []
		var plated: Array = []
		# Tick 1 registers and promotes into FAR; Tick 2 steps FAR from the exact split coordinates.
		await physics_frame
		soa.step_combat(_game.combat, dt, roster, preset, 12, 0, _game.player, ball,
			flow_cb, true, true, terr, _game.combat.horde_pool, hash_ref, cands, mids, plated)
		var pre_pos: Array[Vector3] = []
		for k in roster.size():
			var e: EnemyBase = roster[k]
			var off: Vector2 = offsets[k]
			var p: Vector3 = terr.drop_point(ball.x - off.x, ball.z - off.y, 1.5)
			e.global_position = p
			pre_pos.append(p)
		await physics_frame
		soa.step_combat(_game.combat, dt, roster, preset, 12, 0, _game.player, ball,
			flow_cb, true, true, terr, _game.combat.horde_pool, hash_ref, cands, mids, plated)
		soa.clear()
		for k in roster.size():
			var e: EnemyBase = roster[k]
			var p0: Vector3 = pre_pos[k]
			var rx := ball.x - p0.x
			var rz := ball.z - p0.z
			var sc := HordeSoA.FAR_SPEED / sqrt(rx * rx + rz * rz)
			var want_v := Vector3(rx * sc, 0.0, rz * sc)
			checked += 1
			if e.velocity.x != want_v.x or e.velocity.z != want_v.z:
				if use_native:
					nat_miss += 1
				else:
					gd_miss += 1

	_t.check("1-step FAR velocity at split offsets matches baseline float64 bit-for-bit on native and GDScript",
		checked == offsets.size() * 2 and nat_miss == 0 and gd_miss == 0,
		"checked=%d nat_miss=%d gd_miss=%d" % [checked, nat_miss, gd_miss])

	_clear_enemies()
	_game.combat.horde_lod_enabled = prev_lod_enabled
	_game.combat.set_physics_process(prev_combat_phys)


func _spawn_ulp_roster(ball: Vector3, hash_ref: SpatialHash) -> Array:
	_game.combat.horde_pool.clear()
	EnemyBase.reset_for_tests()
	seed(20261216)
	var before := {}
	for e in get_nodes_in_group("enemy"):
		if is_instance_valid(e):
			before[e.get_instance_id()] = true
	var terr = _game.ctx.terrain
	var placements := []
	# 12 MID custom-stride enemies (plated_brute + hooker) around a 64m sloped ring
	# to exercise EVT_MID_CUSTOM on sloped terrain every non-due tick.
	for k in 12:
		var ang := TAU * float(k) / 12.0
		var kind := "plated_brute" if (k % 2) == 0 else "hooker"
		placements.append([kind, Vector3(cos(ang) * 64.0, 0.0, sin(ang) * 64.0)])
	# 1 MID swarm_remnant rack to exercise EVT_SWARM_DUE and swarm hover vel_y float32 narrowing.
	placements.append(["swarm_remnant", Vector3(68.0, 0.0, 14.0)])
	# FAR walkers spaced > 6 m apart so zero neighbors enter separation, at exact offsets
	# that trigger float32 vs float64 normalization splits, plus close FAR chasers that
	# exercise double-precision pack_approach.
	placements.append(["hooker", Vector3(-10.37, 0.0, -129.71)])
	placements.append(["mag_trapper", Vector3(10.37, 0.0, -132.71)])
	placements.append(["plated_brute", Vector3(-10.37, 0.0, 135.71)])
	placements.append(["chaser", Vector3(10.37, 0.0, 138.71)])
	placements.append(["chaser", Vector3(11.40, 0.0, 136.50)])
	placements.append(["chaser", Vector3(9.20, 0.0, 137.10)])
	placements.append(["chaser", Vector3(10.10, 0.0, 141.00)])
	placements.append(["swarm_remnant", Vector3(-40.0, 0.0, -134.0)])

	for entry in placements:
		var kind: String = entry[0]
		var off: Vector3 = entry[1]
		var at: Vector3 = terr.drop_point(ball.x + off.x, ball.z + off.z, 1.5)
		_game.combat.spawn_enemy(kind, at)

	var roster: Array = []
	for e in get_nodes_in_group("enemy"):
		if is_instance_valid(e) and not before.has(e.get_instance_id()) and e is EnemyBase:
			var eb := e as EnemyBase
			eb.hp = 10000.0
			eb.max_hp = 10000.0
			eb.track_movement(hash_ref)
			var sw = eb.get("swarm")
			if sw is Swarm:
				sw.fleet = null
			roster.append(eb)
	hash_ref.rebuild(roster)
	return roster


func _run_pass(ball: Vector3, use_native: bool) -> Dictionary:
	_clear_enemies()
	while Engine.get_physics_frames() % 240 != 0:
		await physics_frame
	_game.player.reset_to(ball)
	var hash_ref := SpatialHash.new()
	var roster := _spawn_ulp_roster(ball, hash_ref)
	var soa := HordeSoA.new()
	soa.native_disabled = not use_native
	var preset: Dictionary = _game.combat.LOD_PRESETS[_game.combat.lod_preset]
	var flow_cb := Callable(_game.flow, "in_play")
	var cands: Array[EnemyBase] = []
	var mids: Array = []
	var plated: Array = []

	var ever_active := false
	var far_baseline_mismatches := 0
	var far_baseline_checked := 0
	var mid_custom_moved := 0
	var last_far_p0 := {}
	var step_num := 0
	for hz in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		for _sub in 16:
			await physics_frame
			step_num += 1
			if step_num == 20:
				for k in roster.size():
					if roster[k].kind == "swarm_remnant" and roster[k].lod_tier == EnemyBase.LodTier.FAR:
						roster[k].swarm.scatter(ball)
						break
			var pre_far := {}
			if step_num >= 2:
				for k in roster.size():
					var e: EnemyBase = roster[k]
					if e.lod_tier == EnemyBase.LodTier.FAR and e.kind in ["hooker", "mag_trapper", "plated_brute"]:
						pre_far[k] = e.global_position
			var pre_mid_y := {}
			if step_num >= 2:
				for k in roster.size():
					var e: EnemyBase = roster[k]
					if e.lod_tier == EnemyBase.LodTier.MID and e.kind in ["plated_brute", "hooker"]:
						pre_mid_y[k] = e.global_position.y

			# Use near_cap=0 so horde_on is active while keeping our MID ring in MID and probes in FAR.
			soa.step_combat(_game.combat, dt, roster, preset, 0, 24, _game.player, ball,
				flow_cb, true, true, _game.ctx.terrain, _game.combat.horde_pool, hash_ref, cands, mids, plated)
			if soa.is_native_active():
				ever_active = true

			for k in pre_mid_y:
				var e: EnemyBase = roster[k]
				if e.global_position.y != float(pre_mid_y[k]):
					mid_custom_moved += 1
			for k in pre_far:
				var e: EnemyBase = roster[k]
				if e.lod_tier != EnemyBase.LodTier.FAR:
					continue
				if e.soa_shoulder_push() != Vector3.ZERO or e.soa_separation() != Vector3.ZERO:
					continue
				var p0: Vector3 = pre_far[k]
				var rx := ball.x - p0.x
				var rz := ball.z - p0.z
				var d2 := rx * rx + rz * rz
				if d2 <= 1.0:
					continue
				var sc := HordeSoA.FAR_SPEED / sqrt(d2)
				var want_v := Vector3(rx * sc, 0.0, rz * sc)
				var want_xz := Vector2(p0.x + want_v.x * dt, p0.z + want_v.z * dt)
				far_baseline_checked += 1
				if e.global_position.x != want_xz.x or e.global_position.z != want_xz.y:
					far_baseline_mismatches += 1
			last_far_p0 = pre_far

	soa.clear()
	for k in last_far_p0:
		var e: EnemyBase = roster[k]
		if e.lod_tier != EnemyBase.LodTier.FAR or e.soa_shoulder_push() != Vector3.ZERO or e.soa_separation() != Vector3.ZERO:
			continue
		var p0: Vector3 = last_far_p0[k]
		var rx := ball.x - p0.x
		var rz := ball.z - p0.z
		var d2 := rx * rx + rz * rz
		if d2 <= 1.0:
			continue
		var sc := HordeSoA.FAR_SPEED / sqrt(d2)
		var want_v := Vector3(rx * sc, 0.0, rz * sc)
		far_baseline_checked += 1
		if e.velocity.x != want_v.x or e.velocity.z != want_v.z:
			far_baseline_mismatches += 1
	var snap := []
	for k in roster.size():
		var e: EnemyBase = roster[k]
		snap.append({
			"kind": e.kind,
			"tier": e.lod_tier,
			"pos": e.global_position,
			"vel": e.velocity,
		})
	_clear_enemies()
	return {
		"active": ever_active,
		"snap": snap,
		"far_checked": far_baseline_checked,
		"far_mismatches": far_baseline_mismatches,
		"mid_custom_moved": mid_custom_moved,
	}


func _check_bit_exact_mid_and_far_parity(ball: Vector3) -> void:
	var prev_lod_enabled: bool = _game.combat.horde_lod_enabled
	var prev_combat_phys: bool = _game.combat.is_physics_processing()
	_game.combat.horde_lod_enabled = false
	_game.combat.set_physics_process(false)

	var nat := await _run_pass(ball, true)
	var gd := await _run_pass(ball, false)
	var snap_nat: Array = nat["snap"]
	var snap_gd: Array = gd["snap"]

	_t.check("native C++ stepper was active during 60/90/120 Hz ULP parity pass", bool(nat["active"]))
	_t.check("GDScript stepper stayed off native path", not bool(gd["active"]))
	_t.check("MID custom-stride enemies moved across sloped terrain",
		int(nat["mid_custom_moved"]) > 0 and int(gd["mid_custom_moved"]) > 0,
		"nat=%d gd=%d" % [int(nat["mid_custom_moved"]), int(gd["mid_custom_moved"])])
	_t.check("FAR walkers match baseline float64 (FAR_SPEED / sqrt(d2)) bit-for-bit on native and GDScript",
		int(nat["far_checked"]) > 0 and int(nat["far_mismatches"]) == 0 and int(gd["far_mismatches"]) == 0,
		"checked=%d nat_miss=%d gd_miss=%d" % [int(nat["far_checked"]), int(nat["far_mismatches"]), int(gd["far_mismatches"])])

	var pos_ulp_diffs := 0
	var vel_ulp_diffs := 0
	var first_diff := ""
	for k in snap_nat.size():
		var a: Dictionary = snap_nat[k]
		var b: Dictionary = snap_gd[k]
		var pa: Vector3 = a["pos"]
		var pb: Vector3 = b["pos"]
		var va: Vector3 = a["vel"]
		var vb: Vector3 = b["vel"]
		if pa.x != pb.x or pa.y != pb.y or pa.z != pb.z:
			pos_ulp_diffs += 1
			if first_diff == "":
				first_diff = "pos k=%d %s tier=%d diff=(%.9f,%.9f,%.9f)" % [k, a["kind"], a["tier"], pa.x - pb.x, pa.y - pb.y, pa.z - pb.z]
		if va.x != vb.x or va.y != vb.y or va.z != vb.z:
			vel_ulp_diffs += 1
			if first_diff == "":
				first_diff = "vel k=%d %s tier=%d diff=(%.9f,%.9f,%.9f)" % [k, a["kind"], a["tier"], va.x - vb.x, va.y - vb.y, va.z - vb.z]

	_t.eq("native vs GDScript positions are 0-ULP bit-identical across MID custom, FAR walkers, chasers, and swarms",
		pos_ulp_diffs, 0)
	_t.eq("native vs GDScript velocities are 0-ULP bit-identical across 60/90/120 Hz",
		vel_ulp_diffs, 0)
	if first_diff != "":
		print("horde_native_ulp_parity_test first diff: ", first_diff)

	_game.combat.horde_lod_enabled = prev_lod_enabled
	_game.combat.set_physics_process(prev_combat_phys)


func _check_sync_rate_no_dropped_tick(ball: Vector3) -> void:
	# Guards EVT_SYNC_RATE when a MID/FAR enemy transitions from is_physics_processing()==true
	# back to BATCHED (e.g. falling lobber with horde_on=false): native must step the enemy on
	# the transition tick instead of dropping the tick.
	var prev_lod_enabled: bool = _game.combat.horde_lod_enabled
	var prev_combat_phys: bool = _game.combat.is_physics_processing()
	_game.combat.horde_lod_enabled = false
	_game.combat.set_physics_process(false)

	var terr = _game.ctx.terrain
	var preset: Dictionary = _game.combat.LOD_PRESETS[_game.combat.lod_preset]
	var flow_cb := Callable(_game.flow, "in_play")
	var all_match := true
	var detail := ""

	for hz in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		var out_y := {}
		var active_nat := false
		for use_native in [true, false]:
			_clear_enemies()
			EnemyBase.reset_for_tests()
			while Engine.get_physics_frames() % 16 != 0:
				await physics_frame
			var hash_ref := SpatialHash.new()
			var at: Vector3 = terr.drop_point(ball.x + 68.0, ball.z + 10.0, 4.0)
			var lob: EnemyBase = _game.combat.spawn_enemy("lobber", at)
			lob.hp = 10000.0
			lob.max_hp = 10000.0
			lob.track_movement(hash_ref)
			hash_ref.rebuild([lob])
			var soa := HordeSoA.new()
			soa.native_disabled = not use_native
			var cands: Array[EnemyBase] = []
			var mids: Array = []
			var plated: Array = []
			# Tick 1: register into MID while horde_on=false (1 enemy <= near_cap=12).
			await physics_frame
			soa.step_combat(_game.combat, dt, [lob], preset, 12, 12, _game.player, ball,
				flow_cb, true, true, terr, _game.combat.horde_pool, hash_ref, cands, mids, plated)
			# Place airborne in MID with physics_processing=true so the next tick hits EVT_SYNC_RATE
			# on a non-due tick (transitioning from NATIVE back to BATCHED).
			lob.global_position = at
			lob.velocity = Vector3(0.0, -0.5, 0.0)
			lob.set_physics_process(true)
			var y_before := lob.global_position.y
			await physics_frame
			soa.step_combat(_game.combat, dt, [lob], preset, 12, 12, _game.player, ball,
				flow_cb, true, true, terr, _game.combat.horde_pool, hash_ref, cands, mids, plated)
			if use_native and soa.is_native_active():
				active_nat = true
			var y_after := lob.global_position.y
			var paused_now := not lob.is_physics_processing()
			soa.clear()
			out_y[use_native] = [y_before, y_after, paused_now]
		var nat_r: Array = out_y[true]
		var gd_r: Array = out_y[false]
		var ok := active_nat and bool(nat_r[2]) and bool(gd_r[2]) \
			and float(nat_r[1]) < float(nat_r[0]) and float(nat_r[1]) == float(gd_r[1])
		if not ok:
			all_match = false
			detail = "hz=%d active=%s nat=(%.6f->%.6f paused=%s) gd=(%.6f->%.6f paused=%s)" % [
				hz, active_nat, nat_r[0], nat_r[1], nat_r[2], gd_r[0], gd_r[1], gd_r[2]]
			break

	_t.check("EVT_SYNC_RATE pauses and steps on the same tick with 0-ULP native/GDScript parity at 60/90/120 Hz",
		all_match, detail)

	_game.combat.horde_lod_enabled = prev_lod_enabled
	_game.combat.set_physics_process(prev_combat_phys)


func _check_overlay_handoff_no_teleport(ball: Vector3) -> void:
	# Guards native -> GDScript -> native handoff when terrain.overlays toggles non-empty and
	# clears (e.g. plunge_pool_flood / powerhouse_boiler): native must flush on exit and
	# resync last_tick/pos on re-entry so FAR enemies never teleport on stale last_tick.
	var prev_lod_enabled: bool = _game.combat.horde_lod_enabled
	var prev_combat_phys: bool = _game.combat.is_physics_processing()
	_game.combat.horde_lod_enabled = false
	_game.combat.set_physics_process(false)

	var terr = _game.ctx.terrain
	var saved_overlays: Array = terr.overlays.duplicate()
	var preset: Dictionary = _game.combat.LOD_PRESETS[_game.combat.lod_preset]
	var flow_cb := Callable(_game.flow, "in_play")
	var all_match := true
	var detail := ""

	for hz in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		var snaps := {}
		var max_resume_step := 0.0
		var saw_toggles := false
		for use_native in [true, false]:
			terr.overlays.clear()
			_clear_enemies()
			EnemyBase.reset_for_tests()
			while Engine.get_physics_frames() % 240 != 0:
				await physics_frame
			_game.player.reset_to(ball)
			seed(20261216)
			var hash_ref := SpatialHash.new()
			var far_e: EnemyBase = _game.combat.spawn_enemy("plated_brute", terr.drop_point(ball.x + 140.0, ball.z - 20.0, 1.5))
			var mid_e: EnemyBase = _game.combat.spawn_enemy("chaser", terr.drop_point(ball.x + 65.0, ball.z + 15.0, 1.5))
			var roster: Array = [far_e, mid_e]
			for e: EnemyBase in roster:
				e.hp = 10000.0
				e.max_hp = 10000.0
				e.track_movement(hash_ref)
			hash_ref.rebuild(roster)
			var soa := HordeSoA.new()
			soa.native_disabled = not use_native
			var cands: Array[EnemyBase] = []
			var mids: Array = []
			var plated: Array = []
			var active_before := false
			var inactive_during := false
			var active_after := false

			# Phase 1: 8 ticks on native (overlays empty)
			for _s in 8:
				await physics_frame
				soa.step_combat(_game.combat, dt, roster, preset, 0, 1, _game.player, ball,
					flow_cb, true, true, terr, _game.combat.horde_pool, hash_ref, cands, mids, plated)
				if use_native and soa.is_native_active():
					active_before = true

			# Phase 2: 24 ticks with overlay active (native falls back to GDScript)
			terr.overlays.append("guard_overlay")
			for _s in 24:
				await physics_frame
				soa.step_combat(_game.combat, dt, roster, preset, 0, 1, _game.player, ball,
					flow_cb, true, true, terr, _game.combat.horde_pool, hash_ref, cands, mids, plated)
				if use_native and not soa.is_native_active():
					inactive_during = true

			# Phase 3: clear overlay and resume native for 8 ticks
			terr.overlays.clear()
			var p_before_resume := far_e.global_position
			for s3 in 8:
				await physics_frame
				soa.step_combat(_game.combat, dt, roster, preset, 0, 1, _game.player, ball,
					flow_cb, true, true, terr, _game.combat.horde_pool, hash_ref, cands, mids, plated)
				if use_native:
					if s3 == 0:
						var p_after_resume := far_e.global_position
						max_resume_step = Vector2(p_after_resume.x - p_before_resume.x, p_after_resume.z - p_before_resume.z).length()
					if soa.is_native_active():
						active_after = true
			if use_native:
				saw_toggles = active_before and inactive_during and active_after
			soa.clear()
			snaps[use_native] = [far_e.global_position, mid_e.global_position, mid_e.soa_pending_dt()]

		var nat_s: Array = snaps[true]
		var gd_s: Array = snaps[false]
		var step_bound := HordeSoA.FAR_SPEED * dt + 0.01
		var ok: bool = saw_toggles and max_resume_step <= step_bound \
			and (nat_s[0] as Vector3) == (gd_s[0] as Vector3) and (nat_s[1] as Vector3) == (gd_s[1] as Vector3) \
			and absf(float(nat_s[2]) - float(gd_s[2])) <= 1e-12
		if not ok:
			all_match = false
			detail = "hz=%d toggles=%s resume_step=%.4f (max %.4f) far=%s vs %s mid=%s vs %s" % [
				hz, saw_toggles, max_resume_step, step_bound, nat_s[0], gd_s[0], nat_s[1], gd_s[1]]
			break

	terr.overlays.assign(saved_overlays)
	_t.check("native <-> GDScript overlay handoff keeps 0-ULP parity with zero FAR teleport at 60/90/120 Hz",
		all_match, detail)

	_game.combat.horde_lod_enabled = prev_lod_enabled
	_game.combat.set_physics_process(prev_combat_phys)
