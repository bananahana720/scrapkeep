extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const ModuleHarness := preload("res://tests/doubles/module_harness.gd")


class ProbeTarget extends Node3D:
	var radius: float = 0.6
	var half_height: float = 0.9
	var dead: bool = false
	var weak: Array = []

	func is_dead() -> bool:
		return dead

	func weak_points() -> Array:
		return weak


var _t := T.new("horde_bolt_targeting_test")
var _game
var _saved_tps: int = 90


func _initialize() -> void:
	_saved_tps = Engine.physics_ticks_per_second
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	ModuleHarness.boot(_game)
	_game.run.set_max_hp(999999.0)
	for _i in 8:
		await physics_frame

	await _test_bolts_same_tick_motion_and_determinism()
	await _test_horde_projectile_targeting()

	_clear_enemies()
	Engine.physics_ticks_per_second = _saved_tps
	_game.free()
	EnemyBase.reset_for_tests()
	Chaser.reset_for_tests()
	EnemyModelKit.reset_for_tests()
	HordePool.reset_for_tests()
	await process_frame
	quit(_t.verdict())


func _make_bolt(origin: Vector3, dir: Vector3, extra: Dictionary = {}) -> Dictionary:
	var b: Dictionary = {
		"origin": origin,
		"dir": dir.normalized(),
		"speed": 80.0,
		"max_dist": 90.0,
		"damage": 10.0,
		"kind": "runner",
		"weapon_id": "rapid_laser",
		"radius": 0.25,
		"knock": 0.0,
		"chain_jumps": 0,
		"chain_range": 0.0,
		"chain_falloff": 1.0,
		"color": Color.WHITE,
		"wave_amp": 0.0,
		"wave_hz": 0.0,
		"phase": 0.0,
		"pierce": 0,
		"source": "weapon",
	}
	for k in extra:
		b[k] = extra[k]
	return b


func _clear_enemies() -> void:
	if _game != null and _game.combat != null:
		_game.combat.bolts.clear()
	for e in get_nodes_in_group("enemy"):
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			if _game != null and _game.combat != null:
				_game.combat.spatial_hash.remove(e)
			e.free()
	if _game != null and _game.combat != null:
		_game.combat.horde_pool.clear()
		_game.combat.spatial_hash.clear()


func _clear_y(a: Vector3, b: Vector3) -> float:
	var best: float = maxf(a.y, b.y)
	for i in 9:
		var f: float = float(i) / 8.0
		var p: Vector3 = a.lerp(b, f)
		best = maxf(best, float(_game.ctx.terrain.height(p.x, p.z)) + 5.0)
	return best


func _make_wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = size
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	root.add_child(wall)
	wall.global_position = at
	return wall


func _fire_live_and_wait(origin: Vector3, dir: Vector3, want_target: Node3D, max_ticks: int, extra: Dictionary = {}) -> bool:
	var hit_state: Dictionary = {"hit": false}
	var listener := func(enemy: Node3D, _kind: String, _force: float) -> void:
		if enemy == want_target:
			hit_state["hit"] = true
	_game.ctx.events.enemy_struck.connect(listener)
	_game.combat.bolts.fire(_make_bolt(origin, dir, extra))
	for _i in max_ticks:
		await physics_frame
		if bool(hit_state["hit"]):
			break
	if _game.ctx.events.enemy_struck.is_connected(listener):
		_game.ctx.events.enemy_struck.disconnect(listener)
	return bool(hit_state["hit"])


func _step_first_hit(bolts: Bolts, step_dt: float, space: PhysicsDirectSpaceState3D, origin: Vector3,
		targets: Array) -> Node3D:
	bolts.clear()
	var got: Dictionary = {"enemy": null}
	bolts.on_hit = func(_b: Dictionary, enemy: Node3D, _pt: Vector3, _part: String) -> void:
		if got["enemy"] == null:
			got["enemy"] = enemy
	bolts.fire(_make_bolt(origin, Vector3.FORWARD, {"speed": 900.0, "max_dist": 12.0}))
	bolts.step(step_dt, space, targets)
	return got["enemy"] as Node3D


func _test_bolts_same_tick_motion_and_determinism() -> void:
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var bolts := Bolts.new()
	root.add_child(bolts)
	bolts.setup()
	# Keep X/Z near origin high in open sky so float32 ULP at z=-6 stays ~7e-7 for sub-1e-5 checks.
	var sky_y: float = _clear_y(Vector3.ZERO, Vector3(0.0, 0.0, -20.0)) + 40.0
	var base: Vector3 = Vector3(0.0, sky_y, 0.0)
	var step_dt: float = 1.0 / float(Engine.physics_ticks_per_second)

	# 1. Sub-0.20 m intra-step move (0.14 m), large move (26 m), and weak point open in one piercing bolt.
	var a := ProbeTarget.new()
	var sub_mover := ProbeTarget.new()
	var far_mover := ProbeTarget.new()
	var wp_target := ProbeTarget.new()
	var group_1: Array = [a, sub_mover, far_mover, wp_target]
	for n in group_1:
		root.add_child(n)
	a.global_position = base + Vector3(0.0, 0.0, -3.0)
	# Bolt radius 0.25 + target radius 0.60 = 0.85 m reach; 0.92 m misses before move, 0.78 m hits after 0.14 m shift.
	sub_mover.global_position = base + Vector3(0.92, 0.0, -8.0)
	far_mover.global_position = base + Vector3(26.0, 0.0, -10.0)
	wp_target.global_position = base + Vector3(4.0, 0.0, -14.0)
	var hits: Array = []
	bolts.on_hit = func(_b: Dictionary, enemy: Node3D, _pt: Vector3, part: String) -> void:
		hits.append([enemy, part])
		if enemy == a:
			sub_mover.global_position = base + Vector3(0.78, 0.0, -8.0)
			far_mover.global_position = base + Vector3(0.0, 0.0, -10.0)
			wp_target.weak = [{"id": "vent", "at": base + Vector3(0.0, 0.0, -14.0), "radius": 0.5}]
	bolts.fire(_make_bolt(base, Vector3.FORWARD, {"speed": 1800.0, "max_dist": 20.0, "pierce": 4}))
	bolts.step(step_dt, space, group_1)
	var hit_sub: bool = false
	var hit_far: bool = false
	var hit_wp: bool = false
	for rec in hits:
		if rec[0] == sub_mover:
			hit_sub = true
		elif rec[0] == far_mover:
			hit_far = true
		elif rec[0] == wp_target and String(rec[1]) == "vent":
			hit_wp = true
	_t.check("bolts: piercing bolt sees intra-step 0.14 m move, 26 m move, and opened weak point",
		hit_sub and hit_far and hit_wp,
		"sub=%s far=%s wp=%s hits=%d" % [hit_sub, hit_far, hit_wp, hits.size()])

	# 2. Cross-bolt same-tick motion: Bolt #1 triggers motion and weak point for Bolt #2 in one step().
	bolts.clear()
	hits.clear()
	sub_mover.global_position = base + Vector3(0.92, 0.0, -8.0)
	far_mover.global_position = base + Vector3(26.0, 0.0, -10.0)
	wp_target.weak = []
	bolts.fire(_make_bolt(base, Vector3.FORWARD, {"speed": 600.0, "max_dist": 5.0}))
	bolts.fire(_make_bolt(base + Vector3(0.0, 0.0, -6.0), Vector3.FORWARD, {"speed": 1200.0, "max_dist": 12.0, "pierce": 3}))
	bolts.step(step_dt, space, group_1)
	var b2_sub: bool = false
	var b2_far: bool = false
	var b2_wp: bool = false
	for rec in hits:
		if rec[0] == sub_mover:
			b2_sub = true
		elif rec[0] == far_mover:
			b2_far = true
		elif rec[0] == wp_target and String(rec[1]) == "vent":
			b2_wp = true
	_t.check("bolts: Bolt #2 sees Bolt #1's sub-0.2 m move, 26 m move, and opened weak point in same step()",
		b2_sub and b2_far and b2_wp,
		"sub=%s far=%s wp=%s" % [b2_sub, b2_far, b2_wp])
	for n in group_1:
		(n as Node).free()

	# 3. Same-tick move before wall-bounce ricochet_home in the same step() call.
	var wall: StaticBody3D = _make_wall(base + Vector3(0.0, 0.0, -10.0), Vector3(20.0, 10.0, 1.0))
	await physics_frame
	await physics_frame
	var trig := ProbeTarget.new()
	var bounce_mover := ProbeTarget.new()
	root.add_child(trig)
	root.add_child(bounce_mover)
	trig.global_position = base + Vector3(0.0, 0.0, -3.0)
	bounce_mover.global_position = base + Vector3(60.0, 0.0, -2.0)
	bolts.clear()
	var bounce_move_hit: Dictionary = {"hit": false}
	bolts.on_hit = func(_b: Dictionary, enemy: Node3D, _pt: Vector3, _part: String) -> void:
		if enemy == trig:
			trig.dead = true
			bounce_mover.global_position = base + Vector3(6.0, 0.0, -2.0)
		elif enemy == bounce_mover:
			bounce_move_hit["hit"] = true
	bolts.fire(_make_bolt(base, Vector3.FORWARD, {"speed": 600.0, "max_dist": 5.0}))
	bolts.fire(_make_bolt(base + Vector3(0.0, 0.0, -5.0), Vector3.FORWARD, {
		"speed": 900.0,
		"max_dist": 60.0,
		"bits": ShotBits.bit("bounce"),
		"ricochet_home": true,
		"ricochet_home_reach": 26.0,
		"ricochet_home_turn": 1.0,
	}))
	for _s in 16:
		bolts.step(step_dt, space, [trig, bounce_mover])
		if bool(bounce_move_hit["hit"]):
			break
	_t.check("bolts: wall-bounce ricochet_home sees target moved during the same step()",
		bool(bounce_move_hit["hit"]))
	trig.free()
	bounce_mover.free()

	# 4. Deterministic ordering: tied along prefers centered over grazing across both orders.
	var centered := ProbeTarget.new()
	var grazing := ProbeTarget.new()
	var twin_a := ProbeTarget.new()
	var twin_b := ProbeTarget.new()
	for n in [centered, grazing, twin_a, twin_b]:
		root.add_child(n)
	centered.global_position = base + Vector3(0.0, 0.0, -6.0)
	grazing.global_position = base + Vector3(0.5, 0.0, -6.0)
	twin_a.global_position = base + Vector3(0.0, 0.0, -6.0)
	twin_b.global_position = base + Vector3(0.0, 0.0, -6.0)
	var perp_ab: Node3D = _step_first_hit(bolts, step_dt, space, base, [centered, grazing])
	var perp_ba: Node3D = _step_first_hit(bolts, step_dt, space, base, [grazing, centered])
	_t.check("bolts: tied-along hit deterministically prefers centered target regardless of order",
		perp_ab == centered and perp_ba == centered)

	# Reorder the twins in the scene without changing their allocation order.
	root.move_child(twin_b, twin_a.get_index())
	var twin_ab: Node3D = _step_first_hit(bolts, step_dt, space, base, [twin_a, twin_b])
	var twin_ba: Node3D = _step_first_hit(bolts, step_dt, space, base, [twin_b, twin_a])
	_t.check("bolts: coincident hits break ties deterministically regardless of order",
		twin_ab == twin_b and twin_ba == twin_b)
	for n in [centered, grazing, twin_a, twin_b]:
		(n as Node).free()

	# 6. Transitive 3-target comparison across all 6 permutations (catches non-transitive epsilon bands).
	var tri_raw: Array = [ProbeTarget.new(), ProbeTarget.new(), ProbeTarget.new()]
	for n in tri_raw:
		root.add_child(n)
	tri_raw.reverse()
	var t_near: ProbeTarget = tri_raw[0]
	var t_mid: ProbeTarget = tri_raw[1]
	var t_far: ProbeTarget = tri_raw[2]
	# The nearest grazing target has to win even with a tiny lead over a centered hit.
	t_near.global_position = base + Vector3(0.4, 0.0, -6.0)
	t_mid.global_position = base + Vector3(0.0, 0.0, -6.000008)
	t_far.global_position = base + Vector3(0.0, 0.0, -6.000016)
	var perms: Array = [
		[t_near, t_mid, t_far],
		[t_near, t_far, t_mid],
		[t_mid, t_near, t_far],
		[t_mid, t_far, t_near],
		[t_far, t_near, t_mid],
		[t_far, t_mid, t_near],
	]
	var all_pick_near: bool = true
	var seen_ids: Array = []
	for perm in perms:
		var picked: Node3D = _step_first_hit(bolts, step_dt, space, base, perm)
		seen_ids.append(picked.get_instance_id() if picked != null else -1)
		if picked != t_near:
			all_pick_near = false
	_t.check("bolts: 3-target near-tied comparison is transitive and identical across all 6 permutations",
		all_pick_near, "want=%d got=%s" % [t_near.get_instance_id(), str(seen_ids)])
	for n in tri_raw:
		(n as Node).free()

	# 7. Deterministic symmetric ricochet_home tiebreak across both orders.
	var sym_b := ProbeTarget.new()
	var sym_a := ProbeTarget.new()
	root.add_child(sym_a)
	root.add_child(sym_b)
	sym_a.global_position = base + Vector3(-5.0, 0.0, -4.0)
	sym_b.global_position = base + Vector3(5.0, 0.0, -4.0)
	var sym_winners: Array = []
	for sym_order in [[sym_a, sym_b], [sym_b, sym_a]]:
		bolts.clear()
		var got_sym: Dictionary = {"enemy": null}
		bolts.on_hit = func(_b: Dictionary, enemy: Node3D, _pt: Vector3, _part: String) -> void:
			if got_sym["enemy"] == null:
				got_sym["enemy"] = enemy
		bolts.fire(_make_bolt(base + Vector3(0.0, 0.0, -5.0), Vector3.FORWARD, {
			"speed": 180.0,
			"max_dist": 60.0,
			"bits": ShotBits.bit("bounce"),
			"ricochet_home": true,
			"ricochet_home_reach": 26.0,
			"ricochet_home_turn": 1.0,
		}))
		for _s in 30:
			bolts.step(step_dt, space, sym_order)
			if got_sym["enemy"] != null:
				break
		sym_winners.append(got_sym["enemy"])
	_t.check("bolts: symmetric wall-bounce ricochet_home breaks ties deterministically regardless of order",
		sym_winners.size() == 2 and sym_winners[0] == sym_a and sym_winners[1] == sym_a)
	sym_a.free()
	sym_b.free()
	wall.free()
	bolts.free()


func _test_horde_projectile_targeting() -> void:
	_clear_enemies()
	var home: Vector3 = _game.ctx.terrain.beacon_point(1) + Vector3(0.0, 0.0, 22.0)
	var ball: Vector3 = _game.ctx.terrain.drop_point(home.x, home.z, 2.4)
	_game.player.reset_to(ball)
	await physics_frame

	# Build a >60-enemy horde kept within <=34 m so far/off-player lanes stay clear of stray blockers.
	var horde: Array = []
	for i in 64:
		var ang: float = TAU * float(i) / 64.0
		var ring: float = 16.0 + float(i % 4) * 6.0
		var spot: Vector3 = _game.ctx.terrain.drop_point(ball.x + cos(ang) * ring, ball.z + sin(ang) * ring, 1.5)
		var e: EnemyBase = _game.combat.spawn_enemy("chaser", spot)
		e.hp = 1000.0
		e.max_hp = 1000.0
		e.set_physics_process(false)
		horde.append(e)
	for _w in 3:
		await physics_frame
	var hash_size: int = _game.combat.spatial_hash.size()
	_t.check("horde targeting setup: spatial_hash holds >60 live enemies",
		hash_size >= 64, "size=%d" % hash_size)

	# 1. Far target at 62 m from ball (beyond baseline 38 m mid-cache cutoff) is hit by a live bolt.
	var far_xz := Vector3(ball.x, 0.0, ball.z - 62.0)
	var far_y: float = _clear_y(ball, far_xz)
	var far_origin := Vector3(ball.x, far_y, ball.z)
	var far_pos := Vector3(far_xz.x, far_y, far_xz.z)
	var far_target: EnemyBase = _game.combat.spawn_enemy("chaser", far_pos)
	far_target.global_position = far_pos
	far_target.hp = 1000.0
	far_target.set_physics_process(false)
	var far_hit: bool = await _fire_live_and_wait(far_origin, Vector3.FORWARD, far_target, 60, {"speed": 180.0, "max_dist": 85.0})
	_t.check("horde (>60 mobs): bolt hits far target 62 m from ball", far_hit)

	# 2. Off-player projectile (stake/sentry/split pattern: segment 54..74 m from ball).
	var off_a := Vector3(ball.x + 54.0, 0.0, ball.z)
	var off_b := Vector3(ball.x + 74.0, 0.0, ball.z)
	var off_y: float = _clear_y(off_a, off_b)
	var off_origin := Vector3(off_a.x, off_y, off_a.z)
	var off_pos := Vector3(off_b.x, off_y, off_b.z)
	var off_target: EnemyBase = _game.combat.spawn_enemy("chaser", off_pos)
	off_target.global_position = off_pos
	off_target.hp = 1000.0
	off_target.set_physics_process(false)
	var off_hit: bool = await _fire_live_and_wait(off_origin, Vector3.RIGHT, off_target, 45, {"speed": 140.0, "max_dist": 35.0})
	_t.check("horde (>60 mobs): off-player bolt (54..74 m from ball) hits target", off_hit)

	# 3. Off-player wall bounce with ricochet_home (>48 m from ball) curves into nearby far target.
	var ric_from_xz := Vector3(ball.x + 48.0, 0.0, ball.z)
	var ric_wall_xz := Vector3(ball.x + 54.0, 0.0, ball.z)
	var ric_mob_xz := Vector3(ball.x + 49.0, 0.0, ball.z - 6.0)
	var ric_y: float = maxf(_clear_y(ric_from_xz, ric_wall_xz), _clear_y(ric_wall_xz, ric_mob_xz))
	var ric_wall: StaticBody3D = _make_wall(Vector3(ric_wall_xz.x, ric_y, ric_wall_xz.z), Vector3(1.0, 10.0, 20.0))
	await physics_frame
	await physics_frame
	var ric_mob: EnemyBase = _game.combat.spawn_enemy("chaser", Vector3(ric_mob_xz.x, ric_y, ric_mob_xz.z))
	ric_mob.global_position = Vector3(ric_mob_xz.x, ric_y, ric_mob_xz.z)
	ric_mob.hp = 1000.0
	ric_mob.set_physics_process(false)
	var ric_hit: bool = await _fire_live_and_wait(Vector3(ric_from_xz.x, ric_y, ric_from_xz.z), Vector3.RIGHT, ric_mob, 45, {
		"speed": 120.0,
		"max_dist": 50.0,
		"bits": ShotBits.bit("bounce"),
		"ricochet_home": true,
		"ricochet_home_reach": 26.0,
		"ricochet_home_turn": 1.0,
	})
	_t.check("horde (>60 mobs): off-player wall bounce with ricochet_home hits far target", ric_hit)
	ric_wall.free()

	# 4. Same-count kill+spawn inside >60-mob horde: kill a far chaser (>38 m) and spawn a fresh lobber
	#    on two consecutive ticks so baseline cannot hide behind a lucky (tick & 15) == 5 refresh or pool reuse.
	var far_sacrifices: Array = []
	for s_i in 2:
		var sac_xz := Vector3(ball.x - 56.0, 0.0, ball.z + float(s_i) * 4.0)
		var sac_pos := Vector3(sac_xz.x, _clear_y(ball, sac_xz), sac_xz.z)
		var sac: EnemyBase = _game.combat.spawn_enemy("chaser", sac_pos)
		sac.global_position = sac_pos
		sac.hp = 10.0
		sac.set_physics_process(false)
		far_sacrifices.append(sac)
	await physics_frame
	var swaps_ok: bool = true
	for s_i in 2:
		var count_before: int = _game.combat.spatial_hash.size()
		var sac_mob: EnemyBase = far_sacrifices[s_i] as EnemyBase
		sac_mob.take_damage(sac_mob.hp + 10.0)
		var swap_a := Vector3(ball.x - 8.0, 0.0, ball.z + float(s_i) * 3.0)
		var swap_b := Vector3(ball.x - 22.0, 0.0, ball.z + float(s_i) * 3.0)
		var swap_y: float = _clear_y(swap_a, swap_b)
		var swap_pos := Vector3(swap_b.x, swap_y, swap_b.z)
		var swap_target: EnemyBase = _game.combat.spawn_enemy("lobber", swap_pos)
		swap_target.global_position = swap_pos
		swap_target.hp = 1000.0
		swap_target.set_physics_process(false)
		var count_after: int = _game.combat.spatial_hash.size()
		var hit_now: bool = await _fire_live_and_wait(Vector3(swap_a.x, swap_y, swap_a.z), Vector3.LEFT,
			swap_target, 2, {"speed": 1500.0, "max_dist": 25.0})
		swaps_ok = swaps_ok and count_before == count_after and hit_now
	_t.check("horde (>60 mobs): same-count kill+spawn target is immediately hit without 16-tick cache stall", swaps_ok)

	# 5. Moving enemy crossing from far (58 m) into close bolt line without count change (2 consecutive checks).
	var movers: Array = []
	for m_i in 2:
		var m_far_xz := Vector3(ball.x + float(m_i) * 4.0, 0.0, ball.z + 58.0)
		var m_far_pos := Vector3(m_far_xz.x, _clear_y(ball, m_far_xz), m_far_xz.z)
		var m_mob: EnemyBase = _game.combat.spawn_enemy("chaser", m_far_pos)
		m_mob.global_position = m_far_pos
		m_mob.hp = 1000.0
		m_mob.set_physics_process(false)
		movers.append(m_mob)
	await physics_frame
	var moves_ok: bool = true
	for m_i in 2:
		var mover: EnemyBase = movers[m_i] as EnemyBase
		var move_a := Vector3(ball.x + float(m_i) * 4.0, 0.0, ball.z + 6.0)
		var move_b := Vector3(ball.x + float(m_i) * 4.0, 0.0, ball.z + 18.0)
		var move_y: float = _clear_y(move_a, move_b)
		mover.global_position = Vector3(move_b.x, move_y, move_b.z)
		var move_hit: bool = await _fire_live_and_wait(Vector3(move_a.x, move_y, move_a.z), Vector3.BACK,
			mover, 2, {"speed": 1500.0, "max_dist": 25.0})
		moves_ok = moves_ok and move_hit
	_t.check("horde (>60 mobs): enemy moving from >38 m into bolt line is immediately relocated and hit", moves_ok)

	# 6. Wide target (radius 6.0, matching Brindle hull) grazed at 4.8 m offset in >60-mob horde.
	var wide_from_xz := Vector3(ball.x - 42.0, 0.0, ball.z - 4.8)
	var wide_mob_xz := Vector3(ball.x - 52.0, 0.0, ball.z)
	var wide_y: float = _clear_y(wide_from_xz, wide_mob_xz)
	var wide_mob: EnemyBase = _game.combat.spawn_enemy("chaser", Vector3(wide_mob_xz.x, wide_y, wide_mob_xz.z))
	wide_mob.global_position = Vector3(wide_mob_xz.x, wide_y, wide_mob_xz.z)
	wide_mob.radius = 6.0
	wide_mob.half_height = 3.0
	wide_mob.hp = 1000.0
	wide_mob.set_physics_process(false)
	var wide_hit: bool = await _fire_live_and_wait(Vector3(wide_from_xz.x, wide_y, wide_from_xz.z), Vector3.LEFT,
		wide_mob, 12, {"speed": 180.0, "max_dist": 25.0})
	_t.check("horde (>60 mobs): grazing bolt at 4.8 m offset hits radius-6.0 target without extra cache", wide_hit)

	# 7. Multi-rate (60 / 90 / 120 Hz) live horde moving-target hit at 52 m from ball.
	var run_from_xz := Vector3(ball.x, 0.0, ball.z - 40.0)
	var run_line_xz := Vector3(ball.x, 0.0, ball.z - 52.0)
	var run_y: float = _clear_y(run_from_xz, run_line_xz)
	var rates_ok: bool = true
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var rate_dt: float = 1.0 / float(hz)
		var runner: EnemyBase = _game.combat.spawn_enemy("chaser", Vector3(ball.x - 2.0, run_y, ball.z - 52.0))
		runner.global_position = Vector3(ball.x - 2.0, run_y, ball.z - 52.0)
		runner.hp = 1000.0
		runner.set_physics_process(false)
		var hit_state: Dictionary = {"ok": false}
		var listener := func(enemy: Node3D, _kind: String, _force: float) -> void:
			if enemy == runner:
				hit_state["ok"] = true
		_game.ctx.events.enemy_struck.connect(listener)
		_game.combat.bolts.fire(_make_bolt(Vector3(run_from_xz.x, run_y, run_from_xz.z), Vector3.FORWARD,
			{"speed": 60.0, "max_dist": 30.0}))
		var steps: int = ceili(0.45 * float(hz))
		for _step_i in steps:
			runner.global_position += Vector3(10.0 * rate_dt, 0.0, 0.0)
			await physics_frame
			if bool(hit_state["ok"]):
				break
		if _game.ctx.events.enemy_struck.is_connected(listener):
			_game.ctx.events.enemy_struck.disconnect(listener)
		rates_ok = rates_ok and bool(hit_state["ok"])
		runner.remove_from_group("enemy")
		_game.combat.spatial_hash.remove(runner)
		runner.free()
	Engine.physics_ticks_per_second = _saved_tps
	_t.check("horde (>60 mobs): moving-target hit at 52 m holds across 60 / 90 / 120 Hz", rates_ok)

	# 8. Localized segment query stays bounded instead of full-horde rescan.
	var seg_from := Vector3(off_a.x, off_y, off_a.z)
	var seg_to := seg_from + Vector3.RIGHT * 2.0
	var local_bucket: Array = _game.combat.spatial_hash.query_segment(seg_from, seg_to, 0.25, 6.25)
	var hit_bucket: Array = _game.combat.spatial_hash.query_segment(off_pos - Vector3.RIGHT * 1.5,
		off_pos + Vector3.RIGHT * 1.5, 0.25, 6.25)
	_t.check("horde (>60 mobs): per-bolt segment query prunes to local cells while keeping target",
		local_bucket.size() <= 12 and hit_bucket.has(off_target) and hit_bucket.size() <= 12,
		"empty_seg=%d hit_seg=%d total=%d" % [local_bucket.size(), hit_bucket.size(), _game.combat.spatial_hash.size()])

	_clear_enemies()
