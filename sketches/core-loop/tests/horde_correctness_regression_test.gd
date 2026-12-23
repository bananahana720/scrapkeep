extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const LoadSlot := preload("res://tools/load_slot.gd")
const Intent := preload("res://src/movement/intent.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const WinchDrone := preload("res://src/combat/winch_drone.gd")
const CatchTrap := preload("res://src/combat/catch_trap.gd")
const BolaThrower := preload("res://src/combat/bola_thrower.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const AllyHusk := preload("res://src/combat/ally_husk.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

class Incline:
	var at: Vector3

	func height(x: float, _z: float) -> float:
		return at.y + (at.x - x) * 0.5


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
	await _test_near_horde_telegraph_and_airborne_lod(ball)
	_clear_enemies()
	await _test_horde_no_28m_truncation_and_no_drops(ball)
	_clear_enemies()
	await physics_frame
	await _test_horde_do_rank_and_mid_hit_preserves_far_proxies(ball)
	_clear_enemies()
	await physics_frame
	await _test_horde_60fps_ran_phys_no_starvation(ball)
	_clear_enemies()
	await process_frame
	await _test_pool_resets()
	await _test_custom_move_far_lod_and_yaw_reset(ball)
	await _test_lod_bands()
	await _test_new_formation(ball)
	await _test_emplacements()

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


func _test_emplacements() -> void:
	_clear_enemies()
	await physics_frame
	var ball: Vector3 = _game.player.shown_position()
	var posts := []
	for kind in ["gap_net", "lobber", "foreman"]:
		var at := ball + Vector3(15.0 * posts.size(), 0.0, -85.0)
		posts.append(_game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(at.x, at.z, 2.0)))
	for tick in 6:
		await physics_frame
	var net = posts[0]
	if not _t.check("A gap net has a panel to guard", not net.nets.is_empty()):
		return
	var panel := net.nets[0].mesh as Node3D
	var idle := EnemyMotion.headless_idle
	EnemyMotion.headless_idle = true
	var fixed_at: Vector3 = net.nets[0].origin
	var normal: Vector3 = net.nets[0].normal
	for body in posts:
		var start: Vector3 = body.global_position
		for tier in [EnemyBase.LodTier.MID, EnemyBase.LodTier.FAR]:
			body.set_lod_horde_context(40, true)
			body.set_lod_tier(tier)
			body.set_lod_separation(Vector3.RIGHT * 0.4 if tier == EnemyBase.LodTier.MID else Vector3.ZERO)
			for tick in range(1, 31):
				body.step_lod_due(1.0 / 90.0, Engine.get_physics_frames() + tick)
			var moved: Vector3 = body.global_position - start
			moved.y = 0.0
			_t.check("%s stays put in crowd tier %d" % [body.kind, tier], moved.length() < 0.001, str(moved))
			if body.kind == "foreman":
				_t.check("The crew leader keeps its full rig at tier %d" % tier, not body.is_proxy_rendered() and body.visual_root().is_visible_in_tree())
			else:
				_t.check("%s keeps its batched hull at tier %d" % [body.kind, tier], body.is_proxy_rendered())
		body.set_lod_tier(EnemyBase.LodTier.NEAR)
		_t.check("%s returns with its rig visible" % body.kind, body.visual_root().is_visible_in_tree())
	EnemyMotion.headless_idle = idle
	# The cloth billows up to 8 cm normal to its span. Its mooring and
	# height must remain fixed as the post changes detail.
	var sway := panel.global_position - fixed_at
	_t.check("The net remains strung at its original crossing",
		fixed_at.is_equal_approx(net.nets[0].origin) and sway.slide(normal).length() < 0.001 and sway.length() <= 0.081,
		str(sway))
	var before: Vector3 = net.global_position
	net.set_lod_tier(EnemyBase.LodTier.FAR)
	net.knock(Vector3.RIGHT, 20.0)
	net.step_lod_due(1.0 / 90.0, Engine.get_physics_frames() + 1)
	_t.check("An impact can still dislodge the far post", net.global_position.x > before.x + 0.01)


func _test_new_formation(ball: Vector3) -> void:
	_clear_enemies()
	var leader = _game.combat.spawn_enemy("swarm_remnant", ball + Vector3.FORWARD * 25.0)
	var old = leader.swarm
	var slot := LoadSlot.new(leader, "swarm_remnant", leader.global_position - ball)
	for i in 4:
		_game.combat.spawn_enemy("swarm_remnant", ball + Vector3.LEFT * (17.0 + i * 4.0))
	for drone in get_nodes_in_group("enemy"):
		drone.set_hitstop_frozen(true)
	for tick in 6:
		await physics_frame
	leader.take_damage(leader.hp + 1.0)
	await process_frame
	await process_frame
	var fresh = _game.combat.spawn_enemy("swarm_remnant", ball + Vector3.RIGHT * 35.0)
	_t.check("The rack reuses its retired body in a fresh formation", fresh == leader and fresh.swarm != old and fresh.swarm.lead() == fresh)
	_t.eq("A fallen leader leaves exactly five drones behind", old.alive().size(), 5)
	_t.check("The old rack promotes a survivor", old.lead() != fresh and old.lead().swarm == old)
	_t.eq("The retired life no longer counts in the benchmark", LoadSlot.living([slot]), 0)
	slot.maintain(ball, _game.combat, func(at: Vector3): return at)
	_t.check("The same pack keeps its new leader on the field", slot.node == old.lead())
	_t.eq("Two references to one body count only once", LoadSlot.living([slot, slot]), 1)
	old.scatter(ball)
	_t.check("Scattering one formation leaves its replacement alone", not fresh.is_knocked() and fresh.swarm.scatters == 0)

	var guard = _game.combat.fleet.spawn_guard(ball, ball + Vector3.BACK * 12.0, "chaser")
	var last = guard.alive()[0]
	last.take_damage(last.hp + 1.0)
	await process_frame
	await process_frame
	var recruit = _game.combat.spawn_enemy("chaser", ball + Vector3.BACK * 16.0)
	_t.check("Reusing the last body cannot rebuild a broken guard", recruit == last and guard.alive().is_empty())


func _test_lod_bands() -> void:
	_clear_enemies()
	await physics_frame
	var ball: Vector3 = _game.player.shown_position()
	var probes: Array[EnemyBase] = []
	for distance in [54.0, 56.0, 119.0, 121.0]:
		var probe = _game.combat.spawn_enemy("chaser", ball + Vector3.RIGHT * distance)
		probe.set_hitstop_frozen(true)
		probes.append(probe)
	for i in 21:
		var other = _game.combat.spawn_enemy("chaser", ball + Vector3(0.0, 0.0, 8.0 + i))
		other.set_hitstop_frozen(true)
	for i in 3:
		await physics_frame
	_t.eq("A near fighter stays near just inside 55 m", probes[0].lod_tier, EnemyBase.LodTier.NEAR)
	_t.eq("Beyond 55 m a fighter switches to mid", probes[1].lod_tier, EnemyBase.LodTier.MID)
	_t.eq("A fighter stays mid just inside 120 m", probes[2].lod_tier, EnemyBase.LodTier.MID)
	_t.eq("Beyond 120 m a fighter switches to far", probes[3].lod_tier, EnemyBase.LodTier.FAR)
	_t.check("The mid fighter remains hittable before its far proxy takes over",
		probes[2].get_collision_layer_value(3) and not probes[3].get_collision_layer_value(3))
	probes[0].global_position = ball + Vector3.RIGHT * 80.0
	for i in 130:
		if probes[0].lod_tier == EnemyBase.LodTier.MID:
			break
		await physics_frame
	var proxy_batch := _game.find_child("HordeFarProxy_chaser", true, false) as MultiMeshInstance3D
	var visible := proxy_batch.multimesh.visible_instance_count if proxy_batch and proxy_batch.is_visible_in_tree() else 0
	_t.eq("After crossing 55 m the fourth fighter joins the visible proxies", visible, 4)
	var far := probes[3]
	var start := far.global_position
	var ramp := Incline.new()
	ramp.at = start - Vector3.UP * far.half_height
	far.terrain = ramp
	far.set_hitstop_frozen(false)
	var tick := Engine.get_physics_frames()
	for step in range(1, 4):
		far.step_lod_due(1.0 / 90.0, tick + 10 * step)
	_t.check("The distant fighter climbed more than a metre", start.x - far.global_position.x > 1.4)
	_t.near("Each step stays on the ramp", far.global_position.y, ramp.height(far.global_position.x, 0.0) + far.half_height, 0.01)
	var attacker := probes[2]
	attacker.set_hitstop_frozen(false)
	attacker.set_windup_fact_progress(0.25)
	attacker.global_position = ball + Vector3.RIGHT * 142.0
	for i in 14:
		await physics_frame
	_t.check("Crossing the far boundary keeps a committed attack visible and hittable",
		attacker.is_telegraphing() and not attacker.is_proxy_rendered() and attacker.get_collision_layer_value(3))
	_clear_enemies()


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


func _test_near_horde_telegraph_and_airborne_lod(ball: Vector3) -> void:
	var prev_headless: bool = EnemyClips.headless
	EnemyClips.headless = true
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	# A crew machine thinks as rarely as the others, but close by it never stands frozen.
	var machine = _game.combat.spawn_enemy("chaser", ball + Vector3(10.0, 0.0, 0.0))
	machine.hp = 1000.0
	for _i in 25:
		if machine.is_on_floor():
			break
		await physics_frame
	machine.set_lod_tier(EnemyBase.LodTier.NEAR)
	for rank in [5, 9]:
		machine.set_lod_horde_context(rank, true)
		_t.check("NEAR rank=%d idle crew machine moves its body while its thinking is throttled" % rank,
			machine.machine != null and not machine.is_physics_processing() and machine.seated_clips().is_physics_processing())
	machine.free()
	# The rest is about bodies that do stand still between two steps.
	MachineBody.enabled = false
	# Rank = 5 NEAR non-priority enemy: throttled while idle on floor, wakes clips + physics when telegraphing.
	var e5 = _game.combat.spawn_enemy("chaser", ball + Vector3(12.0, 0.0, 0.0))
	e5.hp = 1000.0
	for _i in 25:
		if e5.is_on_floor() and e5.seated_clips() != null:
			break
		await physics_frame
	e5.set_lod_tier(EnemyBase.LodTier.NEAR)
	e5.set_lod_horde_context(5, true)
	var clips5: Node = e5.seated_clips()
	var idle5_paused: bool = not e5.is_physics_processing() and clips5 != null and not clips5.is_physics_processing()
	e5.set_windup_fact_progress(0.25)
	e5.step_near_due(dt, int(Engine.get_physics_frames()) + 5)
	var tele5_step: bool = e5.is_physics_processing() and clips5 != null and clips5.is_physics_processing()
	e5.set_lod_horde_context(5, true)
	var tele5_ctx: bool = e5.is_physics_processing() and clips5 != null and clips5.is_physics_processing()
	_t.check("NEAR rank=5 telegraphing keeps want_clips=true and step_near_due active",
		idle5_paused and tele5_step and tele5_ctx,
		"idle_paused=%s tele_step=%s tele_ctx=%s" % [idle5_paused, tele5_step, tele5_ctx])
	e5.free()

	# Rank = 9 NEAR non-priority enemy: throttled while idle on floor, wakes clips + physics when telegraphing.
	var e9_tele = _game.combat.spawn_enemy("chaser", ball + Vector3(14.0, 0.0, 0.0))
	e9_tele.hp = 1000.0
	for _i in 25:
		if e9_tele.is_on_floor() and e9_tele.seated_clips() != null:
			break
		await physics_frame
	e9_tele.set_lod_tier(EnemyBase.LodTier.NEAR)
	e9_tele.set_lod_horde_context(9, true)
	var clips9: Node = e9_tele.seated_clips()
	var idle9_paused: bool = not e9_tele.is_physics_processing() and clips9 != null and not clips9.is_physics_processing()
	e9_tele.set_windup_fact_progress(0.25)
	e9_tele.step_near_due(dt, int(Engine.get_physics_frames()) + 10)
	var tele9_step: bool = e9_tele.is_physics_processing() and clips9 != null and clips9.is_physics_processing()
	e9_tele.set_lod_horde_context(9, true)
	var tele9_ctx: bool = e9_tele.is_physics_processing() and clips9 != null and clips9.is_physics_processing()
	for hz in [60, 90, 120]:
		var tick_dt := 1.0 / float(hz)
		_t.near("A near windup advances every tick at %d Hz" % hz, e9_tele.should_step_lod(tick_dt), tick_dt, 0.000001)
	_t.check("NEAR rank=9 telegraphing wakes step_near_due and keeps want_clips=true",
		idle9_paused and tele9_step and tele9_ctx,
		"idle_paused=%s tele_step=%s tele_ctx=%s" % [idle9_paused, tele9_step, tele9_ctx])
	e9_tele.set_lod_tier(EnemyBase.LodTier.MID)
	e9_tele.set_lod_horde_context(999, true)
	_t.check("A committed strike keeps its rig and clock past the crowd cut",
		not e9_tele.is_proxy_rendered() and e9_tele.is_physics_processing() and clips9.is_physics_processing())
	for hz in [60, 90, 120]:
		var tick_dt := 1.0 / float(hz)
		_t.near("A distant windup advances every tick at %d Hz" % hz, e9_tele.should_step_lod(tick_dt), tick_dt, 0.000001)
	e9_tele.free()

	# Rank = 9 NEAR non-priority airborne enemy: wakes immediately via step_near_due / set_lod_horde_context rather than stalling 10 ticks.
	var e9_air = _game.combat.spawn_enemy("chaser", ball + Vector3(16.0, 0.0, 0.0))
	e9_air.hp = 1000.0
	for _i in 25:
		if e9_air.is_on_floor():
			break
		await physics_frame
	e9_air.set_lod_tier(EnemyBase.LodTier.NEAR)
	e9_air.set_lod_horde_context(9, true)
	var air_idle_paused: bool = not e9_air.is_physics_processing()
	e9_air.global_position.y += 4.0
	e9_air.velocity = Vector3(0.0, 2.0, 0.0)
	e9_air.move_and_slide()
	var off_floor: bool = not e9_air.is_on_floor()
	e9_air.step_near_due(dt, int(Engine.get_physics_frames()) + 10)
	var air_woke_step: bool = e9_air.is_physics_processing()
	e9_air.set_lod_horde_context(9, true)
	var air_kept_ctx: bool = e9_air.is_physics_processing()
	var y_before: float = e9_air.global_position.y
	for _k in 4:
		await physics_frame
	var moved_in_air: bool = e9_air.global_position.y != y_before
	_t.check("NEAR rank=9 airborne enemy wakes immediately without stalling for 10 ticks",
		air_idle_paused and off_floor and air_woke_step and air_kept_ctx and moved_in_air,
		"paused=%s off_floor=%s woke=%s kept=%s moved=%s" % [air_idle_paused, off_floor, air_woke_step, air_kept_ctx, moved_in_air])
	e9_air.free()
	MachineBody.enabled = true
	if not prev_headless:
		EnemyClips.reset_for_tests()
	else:
		EnemyClips.headless = prev_headless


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

	_game.combat.spatial_hash.rebuild(enemies)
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
	var event := {"during_hit": false}
	var queue_stage := func(_target, _kind, _force) -> void:
		event.during_hit = _game.combat.door.in_pass()
		for i in 28:
			_game.combat.deal_proc_hit(enemies[i], "arc", 5.0, Vector3.FORWARD, 0.0, "", "item_proc")
	_game.ctx.events.enemy_struck.connect(queue_stage, CONNECT_ONE_SHOT)
	_game.combat.strike(plated_far, "arc", 1.0, "", "weapon")
	_t.check("a real hit triggers 28 procs inside the damage pass", event.during_hit)
	var still_waiting := true
	for i in 28:
		still_waiting = still_waiting and enemies[i].hp == defer_before[i]
	_t.check("queued damage stays outside the triggering hit", still_waiting)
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
	_game.combat.spatial_hash.rebuild(enemies)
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
	_game.combat.spatial_hash.rebuild(enemies)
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
	_game.combat.spatial_hash.rebuild(enemies)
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
	husk.global_position = _game.ctx.terrain.drop_point(ball.x + 36.0, ball.z, 0.0)
	var husk_foe = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(ball.x + 38.0, ball.z, 1.5))
	husk_foe.hp = 1000.0
	husk_foe.set_physics_process(false)
	enemies.append(husk_foe)
	_game.combat.spatial_hash.rebuild(enemies)
	_game.combat.ally_husks.husks.append(husk)
	var foe_hp0: float = husk_foe.hp
	for _a_i in 16:
		await physics_frame
	_t.check("horde ally_husks: husk at 36 m targets and damages enemy at 38 m past 28 m cap",
		husk_foe.hp < foe_hp0, "hp %.1f -> %.1f" % [foe_hp0, husk_foe.hp])
	_game.combat.ally_husks.reset()

	for e in enemies:
		if is_instance_valid(e):
			e.free()


func _test_horde_do_rank_and_mid_hit_preserves_far_proxies(ball: Vector3) -> void:
	var default_preset: String = _game.combat.lod_preset
	_game.combat.lod_preset = "B"
	var enemies: Array = []
	var near_movable = null
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var e = _game.combat.spawn_enemy("chaser", ball + Vector3(cos(ang) * 12.0, 0.0, sin(ang) * 12.0))
		e.hp = 1000.0
		e.set_physics_process(false)
		if i == 0:
			near_movable = e
		enemies.append(e)
	var mid_hit = null
	for j in 6:
		var ang := TAU * float(j) / 6.0
		var me = _game.combat.spawn_enemy("chaser", ball + Vector3(cos(ang) * 54.0, 0.0, sin(ang) * 54.0))
		me.hp = 1000.0
		me.set_physics_process(false)
		if j == 0:
			mid_hit = me
		enemies.append(me)
	for k in 14:
		var ang := TAU * float(k) / 14.0
		var fe = _game.combat.spawn_enemy("chaser", ball + Vector3(cos(ang) * 112.0, 0.0, sin(ang) * 112.0))
		fe.hp = 1000.0
		fe.set_physics_process(false)
		enemies.append(fe)

	_game.combat.spatial_hash.rebuild(enemies)
	for _w in 4:
		await physics_frame

	var mmi := _game.find_child("HordeFarProxy_chaser", true, false) as MultiMeshInstance3D
	var initial_count: int = mmi.multimesh.visible_instance_count if (mmi != null and mmi.multimesh != null) else 0
	_t.check("horde proxies: initial FAR+MID proxy MultiMesh populated (>= 14)",
		_game.combat.horde_pool.far_proxy_draw_count() == 1 and initial_count >= 14,
		"draw_count=%d visible=%d" % [_game.combat.horde_pool.far_proxy_draw_count(), initial_count])

	var hit_slot: int = mid_hit.proxy_slot
	mid_hit.take_damage(1.0)
	await physics_frame
	await physics_frame
	var after_hit_count: int = mmi.multimesh.visible_instance_count if (mmi != null and mmi.multimesh != null) else 0
	_t.check("A hit lights just the struck slot without dropping or reordering the distant hulls",
		_game.combat.horde_pool.far_proxy_draw_count() == 1 and after_hit_count == initial_count
			and hit_slot >= 0 and mid_hit.is_proxy_rendered() and mid_hit.proxy_slot == hit_slot
			and mid_hit.crowd_tint().r > 1.0 and enemies.back().crowd_tint() == Color.WHITE,
		"draws=%d visible=%d slot=%d->%d" % [_game.combat.horde_pool.far_proxy_draw_count(), after_hit_count, hit_slot, mid_hit.proxy_slot])
	if DisplayServer.get_name() != "headless" and hit_slot >= 0:
		_t.check("The struck hull receives its own flash in the shared draw", mmi.multimesh.get_instance_color(hit_slot).is_equal_approx(mid_hit.crowd_tint()))

	near_movable.global_position = ball + Vector3(115.0, 0.0, 0.0)
	_game.combat.spatial_hash.rebuild(enemies)
	for tick in 12:
		await physics_frame
		if near_movable.lod_tier == EnemyBase.LodTier.FAR:
			break
	var after_rerank_count: int = mmi.multimesh.visible_instance_count if (mmi != null and mmi.multimesh != null) else 0
	_t.check("A newly distant hull joins its batch on the same tick with no change in crowd size",
		_game.combat.horde_pool.far_proxy_draw_count() == 1 and near_movable.lod_tier == EnemyBase.LodTier.FAR
			and after_rerank_count >= after_hit_count + 1,
		"before=%d after=%d" % [after_hit_count, after_rerank_count])
	_game.combat.lod_preset = default_preset

	for e in enemies:
		if is_instance_valid(e):
			e.free()


func _test_horde_60fps_ran_phys_no_starvation(ball: Vector3) -> void:
	var enemies: Array = []
	for i in 54:
		var ang := TAU * float(i) / 54.0
		var dist := 14.0 if i < 10 else (52.0 if i < 24 else 108.0)
		var e = _game.combat.spawn_enemy("chaser", ball + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist))
		e.hp = 1000.0
		e.set_physics_process(false)
		enemies.append(e)
	_game.combat.spatial_hash.rebuild(enemies)
	await physics_frame
	await process_frame

	var prev_sim_ticks: bool = SimClock.ticks
	var dt := maxf(0.017, 1.0 / float(Engine.physics_ticks_per_second))
	var sound = _game.audio()
	var can_check_clock: bool = sound != null and not sound.sound_ready
	if can_check_clock:
		SimClock.ticks = true
		sound.bake_now()
		sound._process(dt)

	# Simulate <= 60 FPS: physics_frame increments before EVERY _process(dt) call (ran_phys == true every frame).
	# The wallet can poll. Aim and input cues must reach the same frame as the world.
	_game.run.cogs += 7
	var want_cogs: int = _game.run.cogs
	var cogs_within_4 := false
	for h_i in 12:
		await physics_frame
		_game.hud._process(dt)
		if h_i < 4 and _game.hud.wallet_cogs() == want_cogs:
			cogs_within_4 = true
	_t.check("60fps ran_phys: wallet updates within four frames", cogs_within_4,
		"wallet=%d want=%d" % [_game.hud.wallet_cogs(), want_cogs])
	_t.check("aim and prompts render on the live playfield",
		_game.hud.reticle.get_viewport() == _game.get_viewport() and _game.hud.key_glyphs.get_viewport() == _game.get_viewport())

	# 2. Audio advances engine.clock within <= 4 frames and runs mid_poll/_tend_mix when ran_phys == true every frame.
	var audio_ok := false
	var audio_info := "no_audio"
	if sound != null and sound.sound_ready:
		sound.live_output = false
		sound.mix_db.clear()
		var clock0: int = sound.engine.clock
		var clock_advanced := false
		for a_i in 24:
			await physics_frame
			sound._process(dt)
			if a_i < 4 and sound.engine.clock > clock0:
				clock_advanced = true
			if not sound.mix_db.is_empty() and (not can_check_clock or clock_advanced):
				break
		var clock_after: int = sound.engine.clock
		audio_ok = (not can_check_clock or clock_advanced) and not sound.mix_db.is_empty()
		audio_info = "clock %d -> %d mix_keys=%d" % [clock0, clock_after, sound.mix_db.size()]
	SimClock.ticks = prev_sim_ticks
	_t.check("60fps ran_phys: Audio advances engine clock and tends mix without starvation", audio_ok, audio_info)

	# 3. PlayerBall visuals update face_tags cone within <= 4 frames (<= 0.067 s) when ran_phys == true every frame.
	_game.player.face_tags = [{"point": ball + Vector3(1.0, 0.0, 0.0), "left": 5.0}]
	_game.player.indicator.clear("faces")
	for _p_i in 4:
		await physics_frame
		_game.player._process(dt)
	_t.check("60fps ran_phys: PlayerBall face_tags visuals update without starvation",
		_game.player.indicator.shapes.has("faces"))
	_game.player.face_tags.clear()

	# 4. HeroAssets steers pod and runs staggered mecha/pilot steps when ran_phys == true every frame.
	var hero = _game.presentation.hero_assets
	var pod_mount: Node3D = _game.player.pod_mount()
	var pod: Node3D = pod_mount.get_child(0) as Node3D if pod_mount != null and pod_mount.get_child_count() > 0 else null
	var pilot: Node3D = pod.find_child("AnimatedPilot", true, false) as Node3D if pod != null else null
	var skel_list: Array = pilot.find_children("*", "Skeleton3D", true, false) if pilot != null else []
	var skel: Skeleton3D = skel_list[0] as Skeleton3D if not skel_list.is_empty() else null
	var bone_idx: int = skel.find_bone("spine_02") if skel != null else -1
	var pod_rot0: float = pod.rotation.y if pod != null else 0.0
	var bone_rot0: Quaternion = skel.get_bone_pose_rotation(bone_idx) if (skel != null and bone_idx >= 0) else Quaternion.IDENTITY
	var hero_steered := false
	var hero_stepped := false
	for _ha_i in 18:
		await physics_frame
		_game.player.state.velocity = Vector3(12.0, 0.0, 0.0)
		hero._process(dt)
		if pod != null and not is_equal_approx(pod.rotation.y, pod_rot0):
			hero_steered = true
		if skel != null and bone_idx >= 0 and bone_rot0.angle_to(skel.get_bone_pose_rotation(bone_idx)) > 0.0001:
			hero_stepped = true
	var pod_rot1: float = pod.rotation.y if pod != null else 0.0
	_t.check("60fps ran_phys: HeroAssets steers pod and runs staggered steps without starvation",
		pod != null and hero_steered and (skel == null or bone_idx < 0 or hero_stepped),
		"pod=%s rot %.4f -> %.4f skel=%s stepped=%s" % [pod != null, pod_rot0, pod_rot1, skel != null and bone_idx >= 0, hero_stepped])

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

	var pooled_e = _game.combat.spawn_enemy("chaser", Vector3.ZERO)
	pooled_e.set_meta("_juice_number_key", "e777")
	var had_key_before: bool = pooled_e.has_meta("_juice_number_key")
	pooled_e.reset_for_pool()
	_t.check("enemy: reset_for_pool clears _juice_number_key metadata",
		had_key_before and not pooled_e.has_meta("_juice_number_key"))
	pooled_e.free()

	for kind in ["chaser", "lobber"]:
		var body = _game.combat.spawn_enemy(kind, Vector3.ZERO)
		body.rotation.y = 1.15
		body.take_rank(PackMuster.ranks([kind, kind])[0])
		_t.check("%s ranking keeps its heading" % kind, is_equal_approx(body.rotation.y, 1.15) and body.scale.x > 1.0)
		body.reset_for_pool()
		_t.check("%s returns to the pool without a facing or a rank" % kind,
			body.basis == Basis.IDENTITY and not body.leads_pack and not body.has_meta("pack_lead")
			and body.body_size == 1.0 and body.mark_size == 1.0)
		body.free()


func _test_custom_move_far_lod_and_yaw_reset(ball: Vector3) -> void:
	var floor_y: float = _game.ctx.terrain.height(ball.x + 140.0, ball.z)
	var perch := Vector3(ball.x + 140.0, floor_y + 8.0, ball.z)
	var disp: Node3D = _game.combat.spawn_enemy("dispatcher", perch, "", perch)
	var hover := Vector3(ball.x + 140.0, _game.ctx.terrain.height(ball.x + 140.0, ball.z + 12.0) + 7.0, ball.z + 12.0)
	var drone: Node3D = _game.combat.spawn_enemy("winch_drone", hover)
	disp.set_lod_tier(EnemyBase.LodTier.FAR)
	drone.set_lod_tier(EnemyBase.LodTier.FAR)
	var batch: Array = [disp, drone]
	var tick0 := Engine.get_physics_frames() + 10
	for step_i in 18:
		EnemyBase.step_lod_batch_fast(batch, 1.0 / 90.0, tick0 + step_i, true, _game.player, ball, Callable(_game.flow, "in_play"), true, true, _game.combat.ground)
	_t.check("far lod batch preserves perched dispatcher height without grounding",
		disp.global_position.y >= perch.y - 0.5,
		"disp_y=%.3f perch_y=%.3f" % [disp.global_position.y, perch.y])
	_t.check("far lod batch preserves hovering winch_drone flight without grounding",
		drone.global_position.y >= floor_y + 3.5,
		"drone_y=%.3f floor_y=%.3f" % [drone.global_position.y, floor_y])
	disp.free()
	drone.free()

	var chaser_at := Vector3(ball.x, _game.ctx.terrain.height(ball.x, ball.z + 140.0) + 1.0, ball.z + 140.0)
	var chaser: Node3D = _game.combat.spawn_enemy("chaser", chaser_at)
	_game.player.reset_to(ball)
	chaser.set_lod_tier(EnemyBase.LodTier.FAR)
	var cbatch: Array = [chaser]
	var t_far1 := Engine.get_physics_frames() + 40
	EnemyBase.step_lod_batch_fast(cbatch, 1.0 / 90.0, t_far1, true, _game.player, ball, Callable(_game.flow, "in_play"), true, true, _game.combat.ground)
	chaser.set_lod_tier(EnemyBase.LodTier.NEAR)
	var behind_chaser := chaser.global_position + Vector3(0.0, 0.0, 20.0)
	_game.player.reset_to(behind_chaser)
	for _i in 24:
		await physics_frame
	var slight_offset_ball := Vector3(chaser.global_position.x + 1.4, ball.y, ball.z)
	_game.player.reset_to(slight_offset_ball)
	chaser.set_lod_tier(EnemyBase.LodTier.FAR)
	var t_far2 := Engine.get_physics_frames() + 80
	EnemyBase.step_lod_batch_fast(cbatch, 1.0 / 90.0, t_far2, true, _game.player, slight_offset_ball, Callable(_game.flow, "in_play"), true, true, _game.combat.ground)
	var fwd: Vector3 = -chaser.proxy_transform().basis.z
	var want_dir: Vector3 = Vector3(slight_offset_ball.x - chaser.global_position.x, 0.0, slight_offset_ball.z - chaser.global_position.z).normalized()
	_t.check("chaser returning from NEAR to FAR refreshes proxy yaw immediately within 0.025 rad window",
		Vector3(fwd.x, 0.0, fwd.z).normalized().dot(want_dir) > 0.98,
		"fwd=%s want=%s" % [str(fwd), str(want_dir)])
	_game.player.reset_to(ball)
	chaser.free()
