extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const BossTarget := preload("res://src/boss/boss_target.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const ModuleHarness := preload("res://tests/doubles/module_harness.gd")


class CrowdMockBoss extends RefCounted:
	var hp: float = 100.0
	var max_hp: float = 100.0
	var live: bool = true

	func target_live(_target) -> bool:
		return live

	func charging() -> bool:
		return false

	func plating_for(_target, _strike_kind: String, _part: String) -> float:
		return 0.0

	func hit_mult(_target, _strike_kind: String, _part: String) -> float:
		return 1.0

	func fight(_target) -> String:
		return "plating"

	func posture() -> float:
		return 0.0

	func staggered() -> bool:
		return false

	func stagger_left() -> float:
		return 0.0

	func chunks_left() -> int:
		return 1

	func glances() -> int:
		return 0

	func chunk_cracked() -> bool:
		return false

	func judge_hit(_target, _strike_kind: String, _punch: float, _smash: bool, _tier: int) -> Dictionary:
		return {}

	func contact_part(_target, _ball: Vector3, _strike_kind: String) -> String:
		return ""

	func on_struck(_target, _strike_kind: String, _part: String, _result: Dictionary) -> void:
		pass

	func take_damage(_target, amount: float, _full: bool, _part: String) -> float:
		hp = maxf(0.0, hp - amount)
		return amount

	func tint_for(_target, state: String) -> String:
		return state


var _t := T.new("dynamic_boss_targeting_test")
var _game


func _initialize() -> void:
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

	await _test_brindle_entry_phases_and_motion()
	await _test_crowd_boss_target_without_ctx()
	await _test_waking_entry_and_movement()

	_clear_enemies()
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


func _test_brindle_entry_phases_and_motion() -> void:
	# 1. Immediate Brindle BossTarget visibility in spatial_hash on both even and odd ticks (0 wait ticks).
	var entry_ok: bool = true
	for attempt in 2:
		if attempt == 1:
			await physics_frame
		_game.flow.enter_boss(Vector3.ZERO)
		var hull: Node3D = _game.boss.ship.hull
		var magnets: Array = _game.boss.ship.magnets
		var caps: Array = _game.boss.ship.caps
		var all_indexed: Array = _game.combat.spatial_hash.all()
		var has_hull: bool = all_indexed.has(hull)
		var has_magnets: bool = magnets.size() == 2 and all_indexed.has(magnets[0]) and all_indexed.has(magnets[1])
		var no_caps: bool = true
		for cap in caps:
			if all_indexed.has(cap):
				no_caps = false
		await physics_frame
		var after_tick: Array = _game.combat.spatial_hash.all()
		var stays_indexed: bool = after_tick.has(hull) and after_tick.has(magnets[0]) and after_tick.has(magnets[1])
		entry_ok = entry_ok and has_hull and has_magnets and no_caps and stays_indexed
	_t.check("Brindle: hull and Phase 1 magnets enter spatial_hash immediately on both even and odd ticks", entry_ok)

	var magnet: Node3D = _game.boss.ship.magnets[0]
	var rest := magnet.global_position
	var beside := rest + Vector3.RIGHT * 25.0
	_game.boss.ship.set_magnet(0, beside, 1.0)
	var actual := magnet.global_position
	var follows: bool = _game.combat.spatial_hash.query_radius(actual, 0.0, 0.0).has(magnet)
	_game.boss.ship.set_magnet(0, rest, 0.0)
	var back := magnet.global_position
	_t.check("Magnet movement publishes each new cell before the next physics tick",
		follows and _game.combat.spatial_hash.query_radius(back, 0.0, 0.0).has(magnet)
		and actual.distance_to(beside) < 0.001 and back.distance_to(rest) < 0.001)

	# 2. Phase 2 activates caps and removes magnets immediately, and bolt hits active cap.
	_game.boss.jump_to_phase(2)
	var p2_all: Array = _game.combat.spatial_hash.all()
	var p2_caps_in: bool = true
	for cap in _game.boss.ship.caps:
		p2_caps_in = p2_caps_in and p2_all.has(cap)
	var p2_magnets_out: bool = true
	for mag in _game.boss.ship.magnets:
		p2_magnets_out = p2_magnets_out and not p2_all.has(mag)
	var cap0: Node3D = _game.boss.ship.caps[0]
	var cap_before: Vector3 = cap0.global_position
	_game.boss.ship.move_to(_game.boss.ship.global_position, -_game.boss.ship.heading)
	var cap_rot_dist: float = cap_before.distance_to(cap0.global_position)
	var p2_caps_reloc: bool = cap_rot_dist > 8.0
	for cap in _game.boss.ship.caps:
		p2_caps_reloc = p2_caps_reloc and _game.combat.spatial_hash.query_radius(cap.global_position, 0.0, 0.0).has(cap)
	var cap_hit: bool = await _fire_live_and_wait(cap0.global_position + Vector3.UP * 6.0, Vector3.DOWN, cap0, 6,
		{"speed": 1200.0, "max_dist": 20.0})
	_t.check("Brindle Phase 2: caps activate immediately in spatial_hash, relocate on ship rotation, magnets drop out, and bolt hits cap",
		p2_caps_in and p2_caps_reloc and p2_magnets_out and cap_hit,
		"caps=%s rot_dist=%.1f reloc=%s mags_out=%s hit=%s" % [p2_caps_in, cap_rot_dist, p2_caps_reloc, p2_magnets_out, cap_hit])

	# 3. Phase 3: grazing bolt hits wide hull (radius 6.0) and parent ship.move_to() relocates hull synchronously.
	_game.boss.jump_to_phase(3)
	var hull_node: Node3D = _game.boss.ship.hull
	var arena_center: Vector3 = _game.boss.arena.global_position
	var to_center := Vector3(arena_center.x - hull_node.global_position.x, 0.0, arena_center.z - hull_node.global_position.z)
	to_center = to_center.normalized() if to_center.length() > 0.1 else Vector3.FORWARD
	var side: Vector3 = to_center.cross(Vector3.UP).normalized()
	var graze_origin: Vector3 = hull_node.global_position + to_center * 10.0 + side * 4.8
	var graze_hit: bool = await _fire_live_and_wait(graze_origin, -to_center, hull_node, 6,
		{"speed": 1500.0, "max_dist": 24.0})
	_t.check("Brindle Phase 3: grazing bolt at 4.8 m offset hits wide hull (radius 6.0)", graze_hit)

	var old_hull_pos: Vector3 = hull_node.global_position
	var moved_ship_at: Vector3 = _game.boss.ship.global_position + to_center * 24.0
	_game.boss.ship.move_to(moved_ship_at, _game.boss.ship.heading)
	var new_hull_pos: Vector3 = hull_node.global_position
	var moved_dist: float = old_hull_pos.distance_to(new_hull_pos)
	var in_new_cell: bool = _game.combat.spatial_hash.query_radius(new_hull_pos, 0.0, 0.0).has(hull_node)
	var left_old_cell: bool = not _game.combat.spatial_hash.query_radius(old_hull_pos, 0.0, 0.0).has(hull_node)
	var moved_hit: bool = await _fire_live_and_wait(new_hull_pos + Vector3.UP * 6.0, Vector3.DOWN, hull_node, 6,
		{"speed": 1200.0, "max_dist": 20.0})
	_t.check("Brindle: parent ship.move_to() relocates hull synchronously in spatial_hash and stays hittable",
		moved_dist > 20.0 and in_new_cell and left_old_cell and moved_hit,
		"dist=%.1f new=%s old_clear=%s hit=%s" % [moved_dist, in_new_cell, left_old_cell, moved_hit])

	# 3b. Parent ship.move_to() inside a >24-mob crowd relocates hull synchronously for a same-tick horde bolt hit.
	var crowd_adds: Array = []
	for i in 26:
		var ang: float = TAU * float(i) / 26.0
		var rim_p: Vector3 = arena_center + Vector3(cos(ang) * 34.0, 0.0, sin(ang) * 34.0)
		var spot: Vector3 = Vector3(rim_p.x, float(_game.boss.arena.ground(rim_p)) + 1.5, rim_p.z)
		var mob: EnemyBase = _game.combat.spawn_enemy("chaser", spot)
		mob.hp = 1000.0
		mob.set_physics_process(false)
		crowd_adds.append(mob)
	await physics_frame
	var crowd_active: bool = _game.combat.spatial_hash.size() > _game.combat.HORDE_NEAR_CAP
	var crowd_target_xz: Vector3 = arena_center + side * 16.0
	var crowd_ship_at: Vector3 = Vector3(crowd_target_xz.x, float(_game.boss.arena.ground(crowd_target_xz)), crowd_target_xz.z)
	_game.boss.ship.move_to(crowd_ship_at, -_game.boss.ship.heading)
	var crowd_hull_pos: Vector3 = hull_node.global_position
	var crowd_hull_cell: bool = _game.combat.spatial_hash.query_radius(crowd_hull_pos, 0.0, 0.0).has(hull_node)
	var crowd_hull_hit: bool = await _fire_live_and_wait(crowd_hull_pos + Vector3.UP * 6.0, Vector3.DOWN, hull_node, 2,
		{"speed": 1200.0, "max_dist": 20.0})
	for mob in crowd_adds:
		if is_instance_valid(mob):
			mob.remove_from_group("enemy")
			_game.combat.spatial_hash.remove(mob)
			mob.free()
	_game.combat.bolts.clear()
	_t.check("Brindle Phase 3 (>24-mob crowd): ship.move_to() relocates hull synchronously for same-tick horde bolt hit",
		crowd_active and crowd_hull_cell and crowd_hull_hit,
		"horde=%s cell=%s hit=%s" % [crowd_active, crowd_hull_cell, crowd_hull_hit])

	# 4. Phase 4 (EJECT): scooter stays out while airborne, enters spatial_hash immediately on landing,
	#    relocates across cells while moving, and takes a live bolt hit.
	_game.boss.jump_to_phase(4)
	var scooter: Node3D = _game.boss.scooter
	var p4_air_all: Array = _game.combat.spatial_hash.all()
	var airborne_ok: bool = scooter != null and not bool(_game.boss.scooter_landed()) \
		and not p4_air_all.has(scooter) and not p4_air_all.has(hull_node)
	for _step_i in 40:
		if bool(_game.boss.scooter_landed()):
			break
		_game.boss.advance(0.1)
	var landed_in_hash: bool = bool(_game.boss.scooter_landed()) and _game.combat.spatial_hash.all().has(scooter)
	var land_pos: Vector3 = scooter.global_position
	for _drive_i in 15:
		_game.boss.advance(0.15)
		if scooter.global_position.distance_to(land_pos) > 10.0:
			break
	var drive_pos: Vector3 = scooter.global_position
	var scooter_relocated: bool = drive_pos.distance_to(land_pos) > 10.0 \
		and _game.combat.spatial_hash.query_radius(drive_pos, 0.0, 0.0).has(scooter) \
		and not _game.combat.spatial_hash.query_radius(land_pos, 0.0, 0.0).has(scooter)
	var scoot_to_center := Vector3(arena_center.x - drive_pos.x, 0.0, arena_center.z - drive_pos.z)
	scoot_to_center = scoot_to_center.normalized() if scoot_to_center.length() > 0.1 else Vector3.FORWARD
	var scooter_hit: bool = await _fire_live_and_wait(drive_pos + scoot_to_center * 6.0, -scoot_to_center, scooter, 6,
		{"speed": 1200.0, "max_dist": 20.0})
	_t.check("Brindle Phase 4: scooter activates on landing, relocates across cells while driving, and takes bolt hit",
		airborne_ok and landed_in_hash and scooter_relocated and scooter_hit,
		"air=%s landed=%s reloc=%s hit=%s" % [airborne_ok, landed_in_hash, scooter_relocated, scooter_hit])


func _test_crowd_boss_target_without_ctx() -> void:
	# External BossTarget (without boss.ctx) added into an active >24-mob crowd enters in 1 tick and relocates.
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	for _s_i in 4:
		await physics_frame
	_clear_enemies()
	var stage_home: Vector3 = _game.ctx.terrain.beacon_point(1) + Vector3(0.0, 0.0, 22.0)
	var stage_ball: Vector3 = _game.ctx.terrain.drop_point(stage_home.x, stage_home.z, 2.4)
	_game.player.reset_to(stage_ball)
	for i in 30:
		var ang: float = TAU * float(i) / 30.0
		var spot: Vector3 = _game.ctx.terrain.drop_point(stage_ball.x + cos(ang) * 20.0, stage_ball.z + sin(ang) * 20.0, 1.5)
		var mob: EnemyBase = _game.combat.spawn_enemy("chaser", spot)
		mob.hp = 1000.0
		mob.set_physics_process(false)
	for _c_w in 2:
		await physics_frame

	# Add two targets on consecutive ticks so at least one cannot land on baseline's tick % 64 == 0 rebuild.
	var mock_boss := CrowdMockBoss.new()
	var crowd_bt_a := BossTarget.new()
	var crowd_bt_b := BossTarget.new()
	var bt_a_xz := Vector3(stage_ball.x - 16.0, 0.0, stage_ball.z - 14.0)
	var bt_b_xz := Vector3(stage_ball.x, 0.0, stage_ball.z - 18.0)
	var bt_moved_xz := Vector3(stage_ball.x + 20.0, 0.0, stage_ball.z - 18.0)
	var bt_y: float = maxf(_clear_y(bt_a_xz, bt_b_xz), _clear_y(bt_moved_xz + Vector3(0.0, 0.0, 8.0), bt_moved_xz))
	crowd_bt_a.setup(mock_boss, "hull", "mock_hull_a", Vector3.ZERO, Vector2(2.0, 1.5))
	_game.add_child(crowd_bt_a)
	crowd_bt_a.global_position = Vector3(bt_a_xz.x, bt_y, bt_a_xz.z)
	await physics_frame
	var in_crowd_a: bool = _game.combat.spatial_hash.all().has(crowd_bt_a)

	crowd_bt_b.setup(mock_boss, "hull", "mock_hull_b", Vector3.ZERO, Vector2(2.5, 1.8))
	_game.add_child(crowd_bt_b)
	var old_bt_pos := Vector3(bt_b_xz.x, bt_y, bt_b_xz.z)
	crowd_bt_b.global_position = old_bt_pos
	await physics_frame
	var in_crowd_b: bool = _game.combat.spatial_hash.all().has(crowd_bt_b)

	var moved_bt_pos := Vector3(bt_moved_xz.x, bt_y, bt_moved_xz.z)
	crowd_bt_b.move_to(moved_bt_pos)
	var moved_bt_cell: bool = crowd_bt_b.global_position.is_equal_approx(moved_bt_pos) \
		and _game.combat.spatial_hash.query_radius(moved_bt_pos, 0.0, 0.0).has(crowd_bt_b) \
		and not _game.combat.spatial_hash.query_radius(old_bt_pos, 0.0, 0.0).has(crowd_bt_b)
	var crowd_bt_hit: bool = await _fire_live_and_wait(moved_bt_pos + Vector3(0.0, 0.0, 8.0), Vector3.FORWARD,
		crowd_bt_b, 6, {"speed": 1200.0, "max_dist": 25.0})
	_t.check("BossTarget in >24-mob crowd (without boss.ctx) enters spatial_hash in 1 tick, relocates, and takes bolt hit",
		in_crowd_a and in_crowd_b and moved_bt_cell and crowd_bt_hit,
		"in_a=%s in_b=%s reloc=%s hit=%s" % [in_crowd_a, in_crowd_b, moved_bt_cell, crowd_bt_hit])
	crowd_bt_a.remove_from_group("enemy")
	crowd_bt_b.remove_from_group("enemy")
	crowd_bt_a.free()
	crowd_bt_b.free()
	_clear_enemies()


func _test_waking_entry_and_movement() -> void:
	ModuleHarness.enter_world(_game, 2)
	var waking_mod = ModuleHarness.module(_game, 2)
	var warden: Node3D = ModuleHarness.target(waking_mod)
	var immediate_in: bool = warden != null and _game.combat.spatial_hash.all().has(warden)
	var start_pos: Vector3 = warden.global_position if warden != null else Vector3.ZERO
	var shifted_pos: Vector3 = start_pos + Vector3(18.0, 0.0, 0.0)
	var moved_ok: bool = false
	if warden != null:
		warden.global_position = shifted_pos
		moved_ok = _game.combat.spatial_hash.query_radius(shifted_pos, 0.0, 0.0).has(warden) \
			and not _game.combat.spatial_hash.query_radius(start_pos, 0.0, 0.0).has(warden)
		warden.global_position = start_pos
	_t.check("Waking (StubBoss): Warden enters spatial_hash immediately on boss_arena_entered and relocates on move",
		immediate_in and moved_ok,
		"in_hash=%s reloc=%s" % [immediate_in, moved_ok])
	if waking_mod != null and waking_mod.has_method("exit_arena"):
		waking_mod.exit_arena()
	await physics_frame
