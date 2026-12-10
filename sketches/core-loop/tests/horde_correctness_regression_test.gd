extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const WinchDrone := preload("res://src/combat/winch_drone.gd")
const CatchTrap := preload("res://src/combat/catch_trap.gd")
const BolaThrower := preload("res://src/combat/bola_thrower.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const AllyHusk := preload("res://src/combat/ally_husk.gd")

var _t := T.new("horde_correctness_regression_test")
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
	await process_frame

	await _test_hitstop_lod_guard(ball)
	_clear_enemies()
	await _test_horde_no_28m_truncation_and_no_drops(ball)
	_clear_enemies()
	await _test_pool_resets()

	_game.free()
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


func _test_hitstop_lod_guard(ball: Vector3) -> void:
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var wait_ticks := ceili(0.18 * float(Engine.physics_ticks_per_second))
	var near_e = _game.combat.spawn_enemy("chaser", ball + Vector3(12.0, 0.0, 0.0))
	near_e.hp = 1000.0
	for _i in 25:
		if near_e.is_on_floor():
			break
		await physics_frame
	near_e.set_lod_tier(EnemyBase.LodTier.NEAR)
	near_e.set_lod_horde_context(5, true)
	var paused_before: bool = not near_e.is_physics_processing()
	_game.localized_hit_stop(0.10, [near_e])
	var frozen_after_stop: bool = near_e.is_hitstop_frozen() and not near_e.is_physics_processing()
	var pos_before: Vector3 = near_e.global_position
	near_e.knock(Vector3.RIGHT, 18.0)
	near_e.take_damage(5.0)
	near_e.step_near_due(dt, int(Engine.get_physics_frames()) + 10)
	var stayed_frozen_near: bool = near_e.is_hitstop_frozen() and not near_e.is_physics_processing() and near_e.global_position == pos_before
	for _t_i in wait_ticks:
		await physics_frame
	var resumed_after_knock: bool = not near_e.is_hitstop_frozen() and near_e.is_physics_processing()
	_t.check("hitstop: NEAR LOD-paused enemy stays frozen across knock/take_damage/step_near_due and resumes after unfreeze",
		paused_before and frozen_after_stop and stayed_frozen_near and resumed_after_knock,
		"paused=%s frozen=%s stayed=%s resumed=%s" % [paused_before, frozen_after_stop, stayed_frozen_near, resumed_after_knock])

	var mid_e = _game.combat.spawn_enemy("chaser", ball + Vector3(45.0, 0.0, 0.0))
	mid_e.set_lod_tier(EnemyBase.LodTier.MID)
	_game.localized_hit_stop(0.10, [mid_e])
	var mid_pos: Vector3 = mid_e.global_position
	mid_e.step_lod_due(dt, int(Engine.get_physics_frames()) + 20)
	var mid_stayed_frozen: bool = mid_e.is_hitstop_frozen() and mid_e.global_position == mid_pos
	for _m_i in wait_ticks:
		await physics_frame
	_t.check("hitstop: MID LOD enemy does not step while hitstop-frozen and clears flag on unfreeze",
		mid_stayed_frozen and not mid_e.is_hitstop_frozen())
	near_e.free()
	mid_e.free()


func _test_horde_no_28m_truncation_and_no_drops(ball: Vector3) -> void:
	var enemies: Array = []
	for i in 20:
		var ang := TAU * float(i) / 20.0
		var e = _game.combat.spawn_enemy("chaser", ball + Vector3(cos(ang) * 14.0, 0.0, sin(ang) * 14.0))
		e.hp = 1000.0
		e.max_hp = 1000.0
		e.set_physics_process(false)
		enemies.append(e)
	for j in 8:
		var ang := TAU * float(j) / 8.0
		var far_e = _game.combat.spawn_enemy("chaser", ball + Vector3(cos(ang) * 52.0, 0.0, sin(ang) * 52.0))
		far_e.hp = 1000.0
		far_e.max_hp = 1000.0
		far_e.set_physics_process(false)
		enemies.append(far_e)

	# Plated NEAR enemy at 34 m (past 28 m, inside NEAR 32-40 m hysteresis window).
	var plated_far = _game.combat.spawn_enemy("chaser", ball + Vector3(34.0, 0.0, 0.0))
	plated_far.plating = 999.0
	plated_far.tint_state = ""
	plated_far.set_lod_tier(EnemyBase.LodTier.NEAR)
	plated_far.set_proxy_rendered(false)
	plated_far.set_physics_process(false)
	enemies.append(plated_far)

	_game.combat.spatial_hash.rebuild(enemies, Engine.get_physics_frames())
	for _slot in 8:
		await physics_frame
		plated_far.set_physics_process(false)
	_t.check("horde _tint: NEAR plated enemy at 34 m is not truncated by 28 m cap",
		plated_far.tint_state == "slate" or plated_far.tint_state == "amber",
		"tint_state=%s" % plated_far.tint_state)

	# 28 simultaneous deal_proc_hit calls in horde mode: zero dropped, zero 1/tick stall.
	var hp_before: Array = []
	for i in 28:
		hp_before.append(enemies[i].hp)
	for i in 28:
		_game.combat.deal_proc_hit(enemies[i], "arc", 10.0, Vector3.FORWARD, 0.0, "", "item_proc")
	var damaged_all := true
	for i in 28:
		if enemies[i].hp >= float(hp_before[i]):
			damaged_all = false
	_t.check("horde deal_proc_hit: 28 item_proc hits all land without dropping past 24", damaged_all)

	# Deferred procs during DamageDoor pass: all 28 queued procs drain on the very next tick.
	var defer_before: Array = []
	for i in 28:
		defer_before.append(enemies[i].hp)
	var noop_stage := func(_h: Dictionary) -> void: pass
	var queue_stage := func(_h: Dictionary) -> void:
		for i in 28:
			_game.combat.deal_proc_hit(enemies[i], "arc", 5.0, Vector3.FORWARD, 0.0, "", "item_proc")
	_game.combat.door.pass_hit({}, {
		"armour": queue_stage, "caps": noop_stage, "crit": noop_stage, "announce": noop_stage,
		"plates": noop_stage, "health": noop_stage, "execute": noop_stage, "events": noop_stage,
	})
	await physics_frame
	var drained_all := true
	for i in 28:
		if enemies[i].hp >= float(defer_before[i]):
			drained_all = false
	_t.check("horde deferred procs: drains all 28 queued procs in one tick", drained_all)

	# _pin_step: 3 carriers each hitting a separate victim all pin in one tick (no pin_budget := 1).
	var pins_before: int = _game.combat.pins
	for p_i in 3:
		var base_at := ball + Vector3(-20.0 + float(p_i) * 20.0, 0.0, -32.0)
		var carrier = _game.combat.spawn_enemy("chaser", base_at)
		var victim = _game.combat.spawn_enemy("chaser", base_at + Vector3(1.5, 0.0, 0.0))
		carrier.hp = 1000.0
		victim.hp = 1000.0
		carrier.knock(Vector3.RIGHT, Weapons.PIN_MIN_SPEED + 6.0)
		carrier.velocity = Vector3(Weapons.PIN_MIN_SPEED + 6.0, 0.0, 0.0)
		carrier.set_physics_process(false)
		victim.set_physics_process(false)
		enemies.append(carrier)
		enemies.append(victim)
	_game.combat.spatial_hash.rebuild(enemies, Engine.get_physics_frames())
	await physics_frame
	_t.check("horde _pin_step: 3 knocked carriers all pin victims in one tick",
		_game.combat.pins - pins_before >= 3, "delta_pins=%d" % (_game.combat.pins - pins_before))

	# _hulk_step: 3 active hulks all collide and pin victims (no hulk_budget := 1 tunneling).
	var hulk_pins_before: int = _game.combat.pins
	for h_i in 3:
		var h_at := ball + Vector3(-20.0 + float(h_i) * 20.0, 0.0, -44.0)
		var h_src = _game.combat.spawn_enemy("chaser", h_at)
		var hv = _game.combat.spawn_enemy("chaser", h_at + Vector3(1.4, 0.0, 0.0))
		h_src.hp = 1000.0
		hv.hp = 1000.0
		h_src.set_physics_process(false)
		hv.set_physics_process(false)
		enemies.append(h_src)
		enemies.append(hv)
		_game.combat.bowl_hulk(h_src, Vector3.RIGHT, Weapons.PIN_MIN_SPEED + 6.0)
	_game.combat.spatial_hash.rebuild(enemies, Engine.get_physics_frames())
	await physics_frame
	_t.check("horde _hulk_step: all 3 hulks check collisions without tunneling",
		_game.combat.pins - hulk_pins_before >= 3, "delta_pins=%d" % (_game.combat.pins - hulk_pins_before))

	# _step_kest_fuse_trace in horde mode queries spatial_hash with KEST_FUSE_TRACE_RANGE (42 m), not 28 m.
	var prev_class = _game.run.class_def
	var kest_def: Resource = ClassDef.by_id("demolitions_caster")
	_game.run.class_def = kest_def
	var eye: Vector3 = _game.player.ball_position() + Vector3.UP * 0.65
	var far_kest = _game.combat.spawn_enemy("lobber", eye + Vector3(0.0, 5.0, -34.0))
	far_kest.hp = 1000.0
	far_kest.set_physics_process(false)
	enemies.append(far_kest)
	_game.combat.spatial_hash.rebuild(enemies, Engine.get_physics_frames())
	_game.combat.refresh_kest_fuse_trace(0.5)
	_game.player.air_draw_active = true
	await physics_frame
	_game.player.air_draw_active = false
	var kest_weaks: Array = (_game.combat.last_kest_trace.get("weak_points", []) as Array).map(func(w): return int(w["enemy_id"]))
	_t.check("horde _step_kest_fuse_trace: detects target at 36 m inside 42 m KEST_FUSE_TRACE_RANGE",
		kest_weaks.has(far_kest.get_instance_id()), "weaks=%s" % str(kest_weaks))
	_game.run.class_def = prev_class

	# ally_husks in horde mode still targets and attacks enemies past 28 m from ball.
	var husk := AllyHusk.HuskUnit.new()
	husk.kind = "chaser"
	husk.damage = 25.0
	husk.move_speed = 8.0
	husk.attack_range = 6.0
	husk.warn_s = 0.05
	husk.live_s = 0.1
	husk.rest_s = 1.0
	husk.zone_shape = "ring"
	husk.zone_radius = 4.0
	husk.shift_left = 10.0
	husk.world_root = _game
	_game.add_child(husk)
	husk.global_position = ball + Vector3(36.0, 0.0, 0.0)
	var husk_foe = _game.combat.spawn_enemy("chaser", ball + Vector3(38.0, 0.0, 0.0))
	husk_foe.hp = 1000.0
	husk_foe.set_physics_process(false)
	enemies.append(husk_foe)
	_game.combat.spatial_hash.rebuild(enemies, Engine.get_physics_frames())
	_game.combat.ally_husks.husks.append(husk)
	var foe_hp0: float = husk_foe.hp
	for _a_i in 12:
		await physics_frame
	_t.check("horde ally_husks: husk at 36 m targets and damages enemy at 38 m past 28 m cap",
		husk_foe.hp < foe_hp0, "hp %.1f -> %.1f" % [foe_hp0, husk_foe.hp])
	_game.combat.ally_husks.reset()

	for e in enemies:
		if is_instance_valid(e):
			e.free()


func _test_pool_resets() -> void:
	var wd := WinchDrone.new()
	root.add_child(wd)
	wd.setup(_game.player, _game.ctx.terrain, _game, Callable(), 1.0, {})
	wd.winched = 3
	wd.phase = WinchDrone.Phase.LIVE
	wd.reset_for_pool()
	wd.setup(_game.player, _game.ctx.terrain, _game, Callable(), 1.0, {})
	var speed_count := 0
	for b in (wd.row.get("breaks", []) as Array):
		if String(b) == "speed":
			speed_count += 1
	var winch_body := wd.find_child("WinchBody", true, false) as Node3D
	_t.check("winch_drone: reset_for_pool clears state and setup does not duplicate 'speed' in breaks",
		wd.winched == 0 and wd.phase == WinchDrone.Phase.ROAM and speed_count == 1
			and (winch_body == null or winch_body.transform == Transform3D.IDENTITY),
		"winched=%d phase=%d speed_count=%d" % [wd.winched, wd.phase, speed_count])
	wd.free()

	var ct := CatchTrap.new()
	root.add_child(ct)
	ct.setup(_game.player, _game.ctx.terrain, _game, Callable(), 1.0, {})
	ct.cupped = 2
	var cup := ct.find_child("CatchCup", true, false) as Node3D
	if cup != null:
		cup.top_level = true
	ct.reset_for_pool()
	_t.check("catch_trap: reset_for_pool clears cupped and cup top_level",
		ct.cupped == 0 and (cup == null or not cup.top_level))
	ct.free()

	var bt := BolaThrower.new()
	root.add_child(bt)
	bt.setup(_game.player, _game.ctx.terrain, _game, Callable(), 1.0, {})
	var bola := bt.find_child("BolaLoop", true, false) as Node3D
	if bola != null:
		bola.top_level = true
		bola.position = Vector3(5.0, 5.0, 5.0)
	bt.reset_for_pool()
	_t.check("bola_thrower: reset_for_pool clears flight pose and top_level",
		bola == null or (not bola.top_level and bola.position.is_equal_approx(Vector3(0.0, BolaThrower.CREW_HALF + 1.1, 0.0))))
	bt.free()
