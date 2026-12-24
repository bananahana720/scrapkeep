extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Triggers := preload("res://src/build/triggers.gd")
const Synergies := preload("res://src/build/synergies.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const Panels := preload("res://src/build/panels.gd")
const MakerBonuses := preload("res://src/build/maker_bonuses.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")

var _t := T.new("proc_burst_regression_test")
var _game
var _enemies: Array[Node3D] = []


class RecoveryDrop:
	var at: Vector3

	func drop_point(_x: float, _z: float, _height: float) -> Vector3:
		return at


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

	await _test_horde_bus_burst_no_silent_drop(ball)
	_clear_enemies()
	await _test_horde_synergy_buckets_and_slams_no_suppression(ball)
	_clear_enemies()
	await _test_orbital_rapid_proc_burst_drain_and_bound(ball)
	_clear_enemies()
	await _test_horde_loose_panel_preservation(ball)
	_clear_enemies()
	await _test_horde_recovery(ball)
	_clear_enemies()
	await _test_full_tooth_trail(ball)
	_clear_enemies()
	await _test_horde_bench_teeth_no_starvation(ball)
	_clear_enemies()
	await _test_horde_part_timing(ball)
	_clear_enemies()
	await _test_reset_clears_all_queues(ball)

	_reset()
	await process_frame
	await process_frame
	quit(_t.verdict())


func _clear_enemies() -> void:
	for enemy in _enemies:
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemy")
			if _game != null and _game.combat != null:
				_game.combat.spatial_hash.remove(enemy)
			enemy.free()
	_enemies.clear()
	for enemy in get_nodes_in_group("enemy"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemy")
			if _game != null and _game.combat != null:
				_game.combat.spatial_hash.remove(enemy)
			enemy.free()
	if _game != null and _game.combat != null:
		_game.combat.horde_pool.clear()
		_game.combat.spatial_hash.clear()


func _spawn_horde_field(ball: Vector3, near_count := 8, far_count := 22) -> Array[Node3D]:
	var near_list: Array[Node3D] = []
	for i in near_count:
		var ang := TAU * float(i) / float(maxi(1, near_count))
		var e: Node3D = _game.combat.spawn_enemy("chaser", ball + Vector3(cos(ang) * 4.0, 0.0, sin(ang) * 4.0))
		e.max_hp = 100000.0
		e.hp = 100000.0
		e.set_physics_process(false)
		e.set_hitstop_frozen(true, false)
		_enemies.append(e)
		near_list.append(e)
	for j in far_count:
		var ang := TAU * float(j) / float(maxi(1, far_count))
		var far_e: Node3D = _game.combat.spawn_enemy("chaser", ball + Vector3(cos(ang) * 24.0, 0.0, sin(ang) * 24.0))
		far_e.max_hp = 100000.0
		far_e.hp = 100000.0
		far_e.set_physics_process(false)
		far_e.set_hitstop_frozen(true, false)
		_enemies.append(far_e)
	_game.combat.spatial_hash.rebuild(_enemies)
	return near_list


func _set_parts(parts: Array) -> void:
	_game.run.parts.assign(parts)
	_game.build.recompute()


func _test_horde_part_timing(ball: Vector3) -> void:
	await physics_frame
	var near := _spawn_horde_field(ball)
	_set_parts(["focus_lens"])
	var build = _game.build
	build.reset_queues()
	var hits := []
	var fired := func(enemy: Node3D, kind: String, _force: float):
		if kind == "synergy":
			hits.append(enemy)
	_game.events.enemy_struck.connect(fired)
	_game.events.enemy_struck.emit(near[0], "turret", 10.0)
	await physics_frame
	_t.eq("a lone hit and its lens bonus arrive on the same tick", hits, [near[0]])
	await physics_frame
	hits.clear()
	for foe in near:
		_game.events.enemy_struck.emit(foe, "turret", 10.0)
	var first := 0
	for tick in 4:
		await physics_frame
		if tick == 0:
			first = hits.size()
	_game.events.enemy_struck.disconnect(fired)
	_t.check("a burst starts immediately and spreads the follow-up hits", first > 0 and first < near.size(), "%d of %d" % [first, near.size()])
	_t.eq("all eight lenses hit their original targets in order", hits, near)


func _test_horde_bus_burst_no_silent_drop(ball: Vector3) -> void:
	var near := _spawn_horde_field(ball, 6, 24)
	_set_parts(["clean_break"])
	var build = _game.build
	build.reset_queues()
	build.bus.reset_stats()
	build.effects.procs.clear()
	_t.check("horde mode active (>24 enemies in spatial hash)", build.horde_active(),
		"sh_size=%d" % _game.combat.spatial_hash.size())

	var target := near[0]
	var burst_n := 20
	for i in burst_n:
		_game.events.enemy_struck.emit(target, "ram", 10.0)
		_game.events.enemy_killed.emit("chaser", target.global_position, 0)
		build.field.resolved.emit({
			"element": "arc",
			"material": "ice",
			"behaviour": "test_react",
			"at": target.global_position,
			"key": "arc:ice",
			"struck": 1,
		})

	var q0: Dictionary = build.queue_stats()
	_t.eq("horde bus queues all 60 triggers without dropping at 5 or 8", int(q0["bus_pending"]), burst_n * 3)

	var ticks := 0
	while int(build.queue_stats()["bus_pending"]) > 0 and ticks < 10:
		await physics_frame
		ticks += 1

	var q1: Dictionary = build.queue_stats()
	_t.check("horde bus drains all 60 triggers promptly (<= 6 ticks)", int(q1["bus_pending"]) == 0 and ticks <= 6,
		"remaining=%d ticks=%d" % [int(q1["bus_pending"]), ticks])
	# 20 direct ON_HIT + 20 ON_HIT from clean_break's 20 ON_KILL item_hit strikes.
	_t.eq("all 20 direct ON_HIT + 20 clean_break ON_HIT triggers executed", int(build.bus.fired.get(Triggers.Kind.ON_HIT, 0)), burst_n * 2)
	_t.eq("all 20 ON_KILL triggers executed", int(build.bus.fired.get(Triggers.Kind.ON_KILL, 0)), burst_n)
	_t.eq("all 20 ON_ELEMENT_REACT triggers executed", int(build.bus.fired.get(Triggers.Kind.ON_ELEMENT_REACT, 0)), burst_n)
	_t.eq("clean_break executed all 20 ON_KILL reactions", int(build.effects.procs.get("clean_break", 0)), burst_n)
	_t.check("EXP-06 bus did not leak", not build.bus.leaked())

	# Verify EXP-06 chain bounds still hold under horde mode.
	build.bus.reset_stats()
	build.bus.post(Triggers.Commitment.new(Triggers.Kind.ON_HIT, "chain", 1.0, Vector3.ZERO, null, 1.0, 0, "exp06_root"))
	var exp06_events := [0]
	build.bus.run(func(c: Triggers.Commitment, _draw: float) -> void:
		exp06_events[0] += 1
		if c.depth == 0:
			for k in 20:
				build.bus.post(Triggers.Commitment.new(Triggers.Kind.ON_ELEMENT_REACT, "synergy", 1.0, Vector3.ZERO, null, 1.0, 1, "exp06_sub_%d" % k))
	, build.loot_rng)
	_t.check("EXP-06 MAX_EVENTS_PER_PASS (16) and budget_capped respected",
		exp06_events[0] == Triggers.MAX_EVENTS_PER_PASS and build.bus.budget_capped == 5,
		"events=%d cap=%d" % [exp06_events[0], build.bus.budget_capped])


func _test_horde_synergy_buckets_and_slams_no_suppression(ball: Vector3) -> void:
	var near := _spawn_horde_field(ball, 8, 22)
	var saved_table = Synergies.table
	Synergies.table = null
	_set_parts(["double_feed", "hot_rivets", "slag_rounds", "rivet_plating", "clean_break", "cross_split", "pin_setter", "loose_trigger", "long_barrel", "synergy_lens", "par_chip"])
	var build = _game.build
	build.reset_queues()
	_t.check("synergies woke for burst test",
		build.has_transformer("wrecking_ball") and build.has_transformer("shrapnel_bloom") and build.has_transformer("glacier_hull") and build.has_transformer("pinwheel"),
		"synergies=%s" % str(build.active_synergies()))

	var cause_counts := {}
	var on_cause := func(syn_id: String, _body: Node3D, _at: Vector3) -> void:
		cause_counts[syn_id] = int(cause_counts.get(syn_id, 0)) + 1
	_game.events.cause_fired.connect(on_cause)

	var arc_strikes := [0]
	var on_struck := func(_enemy: Node3D, kind: String, _force: float) -> void:
		if kind == "arc":
			arc_strikes[0] += 1
	_game.events.enemy_struck.connect(on_struck)

	# Queue 5 slams (resolved first in _step_elements -> seeds 20+ pending arc_burst strikes before _step_synergies),
	# plus simultaneous rams (6), kills (5), and hard landings (2) on the same tick.
	for _i in 5:
		_game.events.slammed.emit(ball, 1.0, 1.0)
	for i in 6:
		_game.events.enemy_struck.emit(near[i % near.size()], "ram", 10.0)
	for i in 5:
		_game.events.enemy_killed.emit("chaser", ball + Vector3(0.0, 0.0, float(i) * 0.2), 0)
	_game.events.landed.emit(12.0)
	_game.events.landed.emit(14.0)

	var ticks := 0
	var qs: Dictionary = build.queue_stats()
	while (int(qs["synergy_strikes"]) > 0 or int(qs["rams"]) > 0 or int(qs["kills"]) > 0 or int(qs["landings"]) > 0 or int(qs["slams"]) > 0) and ticks < 15:
		await physics_frame
		ticks += 1
		qs = build.queue_stats()

	_game.events.cause_fired.disconnect(on_cause)
	_game.events.enemy_struck.disconnect(on_struck)
	Synergies.table = saved_table

	_t.check("all synergy & slam queues drain cleanly in horde mode (<= 10 ticks)",
		int(qs["synergy_strikes"]) == 0 and int(qs["rams"]) == 0 and int(qs["kills"]) == 0 and int(qs["landings"]) == 0 and int(qs["slams"]) == 0 and ticks <= 10,
		"ticks=%d stats=%s" % [ticks, str(qs)])
	# Each of the 6 rams hits 3 neighbours (WRECK_TARGETS=4 minus self at distance 0) = 18 fires.
	_t.check("wrecking_ball fired all 6 rams without truncation or burst_done suppression",
		int(cause_counts.get("wrecking_ball", 0)) >= 18,
		"wrecking_ball=%d" % int(cause_counts.get("wrecking_ball", 0)))
	_t.check("shrapnel_bloom fired all 5 kills without burst_done suppression",
		int(cause_counts.get("shrapnel_bloom", 0)) >= 15,
		"shrapnel_bloom=%d" % int(cause_counts.get("shrapnel_bloom", 0)))
	_t.check("glacier_hull fired despite simultaneous pending strikes",
		int(cause_counts.get("glacier_hull", 0)) >= 8,
		"glacier_hull=%d" % int(cause_counts.get("glacier_hull", 0)))
	_t.check("all 5 slams ran arc_burst without resize(3) truncation (5 * 6 = 30 arc hits)",
		arc_strikes[0] >= 30,
		"arc_strikes=%d" % arc_strikes[0])
	_t.check("all near targets took damage",
		near.all(func(e: Node3D) -> bool: return e.hp < 100000.0))


func _test_orbital_rapid_proc_burst_drain_and_bound(ball: Vector3) -> void:
	var near := _spawn_horde_field(ball, 6, 24)
	_set_parts(["tread_plating", "arc_coil", "magnet_spool"])
	var orbitals = _game.combat.orbitals
	orbitals.reset_attempt()
	orbitals.clear_telemetry()

	# Force SpeedTier.FAST so overclocked_circuit triggers.
	_game.player.state.velocity = Vector3(_game.player.tuning.f("cruise") * 1.4, 0.0, 0.0)
	_t.check("horde spatial hash active for orbitals", orbitals.horde_active())

	var hp_before := 0.0
	for e in near:
		hp_before += e.hp

	# Fire 5 waves of overclocked_circuit + scrap_magnetron + magnet_spool separated by 0.55s step advances.
	var wbolt := {"origin": ball, "fired_from": ball, "dir": Vector3.RIGHT, "damage": 15.0, "source": "weapon", "travelled": 4.0}
	for wave in 5:
		orbitals.step(0.55, _enemies)
		orbitals.on_bolt_hit(wbolt, near[0], near[0].global_position, "")
		for p in 4:
			_game.ctx.events.scrap_collected.emit(1, ball, wave * 4 + p + 1)

	_t.eq("overclocked_circuit fired all 5 waves", orbitals.proc_count("overclocked_circuit"), 5)
	_t.eq("scrap_magnetron fired all 5 waves", orbitals.proc_count("scrap_magnetron"), 5)
	_t.eq("magnet_spool fired all 4 fifth-pickup procs (no >4 drop or missed note_proc)", orbitals.proc_count("magnet_spool"), 4)
	_t.check("pending procs queued before drain", orbitals.pending_proc_count() > 0,
		"pending=%d" % orbitals.pending_proc_count())

	var drain_ticks := 0
	while orbitals.pending_proc_count() > 0 and drain_ticks < 16:
		await physics_frame
		drain_ticks += 1

	var hp_after := 0.0
	for e in near:
		hp_after += e.hp

	_t.check("orbital pending procs drain completely within short window (<= 6 ticks)",
		orbitals.pending_proc_count() == 0 and drain_ticks <= 6,
		"remaining=%d ticks=%d" % [orbitals.pending_proc_count(), drain_ticks])
	_t.check("orbital burst dealt expected cumulative damage", hp_before - hp_after > 500.0,
		"dealt=%.1f" % (hp_before - hp_after))

	# Saturation bound test: rapid burst > PENDING_PROC_COALESCE_AT (48) coalesces cleanly instead of growing unboundedly.
	orbitals.step(0.55, _enemies)
	orbitals.on_bolt_hit(wbolt, near[0], near[0].global_position, "")
	for s in 300:
		_game.ctx.events.scrap_collected.emit(1, ball, s + 1)
	_t.check("orbital pending queue stays bounded under extreme burst saturation",
		orbitals.pending_proc_count() <= 55,
		"pending=%d" % orbitals.pending_proc_count())
	var sat_ticks := 0
	while orbitals.pending_proc_count() > 0 and sat_ticks < 20:
		await physics_frame
		sat_ticks += 1
	_t.check("saturated orbital queue drains completely promptly", orbitals.pending_proc_count() == 0 and sat_ticks <= 12,
		"remaining=%d ticks=%d" % [orbitals.pending_proc_count(), sat_ticks])


func _test_horde_loose_panel_preservation(ball: Vector3) -> void:
	_spawn_horde_field(ball, 6, 24)
	await physics_frame
	var build = _game.build
	var scrap = build.scrap
	scrap.clear()
	_game.run.panels.clear()
	_t.check("horde mode active on scrap field", build.horde_active() and scrap.horde_active)

	var panel_ids: Array = Panels.ROWS.keys()
	var drop_origin := ball + Vector3(80.0, 0.0, 0.0)
	var cache_origin := ball + Vector3(-80.0, 0.0, 0.0)
	var drop_spots: Array[Vector3] = []
	var expected_panels := 0
	var expected_jackpots := 0
	var caches_n := 3
	var normal_n := 8
	var jackpot_n := 2

	for c in caches_n:
		var spot := cache_origin + Vector3(float(c) * 4.0, 0.0, 0.0)
		scrap.drop_panel(spot, String(panel_ids[c % panel_ids.size()]), false, true)
		drop_spots.append(spot)
		expected_panels += 1
	for i in normal_n:
		var spot := drop_origin + Vector3(float(i) * 3.0, 0.0, 0.0)
		scrap.drop_panel(spot, String(panel_ids[(i + 1) % panel_ids.size()]), false, false)
		drop_spots.append(spot)
		expected_panels += 1
	for j in jackpot_n:
		var spot := drop_origin + Vector3(0.0, 0.0, 6.0 + float(j) * 3.0)
		scrap.drop_panel(spot, String(panel_ids[(j + 2) % panel_ids.size()]), true, false)
		drop_spots.append(spot)
		expected_panels += 1
		expected_jackpots += 1
	var yard_spot := drop_origin + Vector3(4.0, 0.0, 12.0)
	build.yard_cleared(yard_spot)
	drop_spots.append(yard_spot)
	expected_panels += 1
	var overtime_spot := drop_origin + Vector3(8.0, 0.0, 12.0)
	build.overtime_paid(overtime_spot, 1)
	drop_spots.append(overtime_spot)
	expected_panels += 1

	_t.eq("all 3 caches remain intact without counting against loose cap", scrap.cache_count(), caches_n)
	_t.check("loose panel draw nodes stay bounded at HORDE_PANEL_CAP while keeping caches",
		scrap.panel_count() <= ScrapField.HORDE_PANEL_CAP + scrap.cache_count(),
		"panel_count=%d caches=%d cap=%d" % [scrap.panel_count(), scrap.cache_count(), ScrapField.HORDE_PANEL_CAP])
	_t.eq("all 15 dropped panels and caches preserve 100% of value on field", scrap.panel_value(), expected_panels)

	var gained_total := [0]
	var gained_jackpots := [0]
	var on_gained := func(_id: String, _count: int, _at: Vector3, is_jackpot: bool) -> void:
		gained_total[0] += 1
		if is_jackpot:
			gained_jackpots[0] += 1
	_game.events.panel_gained.connect(on_gained)

	for spot in drop_spots:
		if scrap.panel_count() == 0:
			break
		_game.player.reset_to(spot + Vector3.UP * 1.2)
		await physics_frame

	_game.events.panel_gained.disconnect(on_gained)
	_game.player.reset_to(ball)

	_t.eq("collecting field drains every panel node and cache", scrap.panel_count(), 0)
	_t.eq("collecting field leaves zero panel value on field", scrap.panel_value(), 0)
	_t.eq("collecting field drains every cache", scrap.cache_count(), 0)
	_t.eq("run state receives 100% of all dropped panels, jackpots, yard_cleared, overtime_paid, and caches",
		_game.run.panels.size(), expected_panels)
	_t.eq("panel_gained signal fired for every folded and un-folded panel", gained_total[0], expected_panels)
	_t.eq("jackpot flags preserved across folding", gained_jackpots[0], expected_jackpots)

	# Verify juice._on_near_miss() honors _is_horde_active() throttling in horde mode.
	var juice = _game.presentation.juice
	var r_before: int = juice.rumble_log.size()
	var glyphs: Dictionary = _game.presentation.vfx.spawned
	var before: int = glyphs.get("near_miss", 0)
	_game.events.near_miss.emit("charge", ball)
	_game.events.near_miss.emit("charge", ball)
	_t.eq("juice._on_near_miss throttles repeat bursts within 120ms in horde mode", juice.rumble_log.size() - r_before, 1)
	_t.eq("A crowded near miss leaves just one expanding ring", int(glyphs.get("near_miss", 0)) - before, 1)


func _test_horde_recovery(ball: Vector3) -> void:
	_spawn_horde_field(ball, 6, 24)
	await physics_frame
	var scrap = _game.build.scrap
	scrap.clear()
	var drop := RecoveryDrop.new()
	drop.at = ball
	var before := int(_game.run.metrics["recovered"])
	_t.check("Recovery is tested during an armoured horde", _game.run.armor_mode and _game.build.horde_active())
	var immediate := 0
	for i in 12:
		_game.player.reset_to(ball)
		scrap.drop_recovery(drop, ball, Vector3.FORWARD, 1, 1, _game.ctx.rng)
		await physics_frame
		if int(_game.run.metrics["recovered"]) - before == i + 1:
			immediate += 1
	_t.eq("Recovery credits the ball on contact", immediate, 12)
	for i in 6:
		await physics_frame
	_t.eq("All twelve clusters were picked up", scrap.recovery_count(), 0)
	_t.eq("Every collected cluster returns its mass exactly once", int(_game.run.metrics["recovered"]) - before, 12)


func _test_full_tooth_trail(ball: Vector3) -> void:
	var near := _spawn_horde_field(ball, 6, 24)
	_set_parts(["pin_setter", "ten_pin", "clean_break"])
	var makers = _game.build.makers
	_t.check("Bench Teeth is active in a horde", "bench_teeth" in _game.build.maker_bonuses() and _game.build.horde_active())
	for i in MakerBonuses.MAX_TEETH - 1:
		makers.lay_tooth(ball + Vector3.FORWARD * (40.0 + i * MakerBonuses.TOOTH_SPACING))
	var hp_before: float = near[0].hp
	makers.lay_tooth(near[0].global_position)
	for i in ceili(MakerBonuses.TOOTH_LIFE * Engine.physics_ticks_per_second):
		await physics_frame
		if int(makers.fires.get("bench_teeth", 0)) > 0:
			break
	_t.check("The last tooth in a full trail can bite before it expires",
		int(makers.fires.get("bench_teeth", 0)) > 0 and float(near[0].hp) < hp_before)


func _test_horde_bench_teeth_no_starvation(ball: Vector3) -> void:
	var near := _spawn_horde_field(ball, 6, 24)
	await physics_frame
	var build = _game.build
	build.makers.reset()
	_set_parts(["pin_setter", "ten_pin", "clean_break"])
	var bonuses: Array = build.maker_bonuses()
	_t.check("bench_teeth active under horde mode", build.horde_active() and "bench_teeth" in bonuses,
		"horde=%s bonuses=%s" % [str(build.horde_active()), str(bonuses)])

	# 1 tooth: previously phase-locked to index 2 when makers.step runs on b_tick % 6 == 5.
	var hp0: float = near[0].hp
	var fires0 := int(build.makers.fires.get("bench_teeth", 0))
	build.makers.lay_tooth(near[0].global_position)
	for _f in 12:
		await physics_frame
	_t.check("1 tooth triggers cleanly in horde mode without phase lock",
		near[0].hp < hp0 and int(build.makers.fires.get("bench_teeth", 0)) > fires0,
		"hp=%.1f->%.1f fires=%d->%d" % [hp0, near[0].hp, fires0, int(build.makers.fires.get("bench_teeth", 0))])

	# 2 teeth on separate targets: both teeth get scanned fairly across staggered steps.
	build.makers.reset()
	_set_parts(["pin_setter", "ten_pin", "clean_break"])
	build.maker_bonuses()
	var hp1: float = near[1].hp
	var hp2: float = near[2].hp
	var fires1 := int(build.makers.fires.get("bench_teeth", 0))
	build.makers.lay_tooth(near[1].global_position)
	build.makers.lay_tooth(near[2].global_position)
	for _f in 18:
		await physics_frame
	_t.check("2 teeth both trigger cleanly in horde mode",
		near[1].hp < hp1 and near[2].hp < hp2 and int(build.makers.fires.get("bench_teeth", 0)) >= fires1 + 2,
		"hp1=%.1f->%.1f hp2=%.1f->%.1f fires=%d" % [hp1, near[1].hp, hp2, near[2].hp, int(build.makers.fires.get("bench_teeth", 0))])

	# 6 teeth where only the 6th sits under an enemy: cursor rotates through all teeth without starving tail indices.
	build.makers.reset()
	_set_parts(["pin_setter", "ten_pin", "clean_break"])
	build.maker_bonuses()
	var hp3: float = near[3].hp
	for i in 5:
		build.makers.lay_tooth(ball + Vector3(80.0 + float(i) * 3.0, 0.0, 80.0))
	build.makers.lay_tooth(near[3].global_position)
	for _f in 24:
		await physics_frame
	_t.check("6th tooth triggers cleanly via rotating cursor in horde mode",
		near[3].hp < hp3,
		"hp3=%.1f->%.1f teeth=%d" % [hp3, near[3].hp, build.makers.teeth().size()])
	build.makers.reset()


func _test_reset_clears_all_queues(ball: Vector3) -> void:
	var near := _spawn_horde_field(ball, 4, 24)
	var saved_table = Synergies.table
	Synergies.table = null
	_set_parts(["double_feed", "hot_rivets", "slag_rounds", "rivet_plating", "clean_break", "cross_split", "pin_setter", "tread_plating", "arc_coil", "magnet_spool"])
	var build = _game.build
	var orbitals = _game.combat.orbitals

	_game.events.slammed.emit(ball, 1.0, 1.0)
	_game.events.enemy_struck.emit(near[0], "ram", 10.0)
	_game.events.enemy_killed.emit("chaser", ball, 0)
	_game.events.landed.emit(12.0)

	_game.player.state.velocity = Vector3(_game.player.tuning.f("cruise") * 1.4, 0.0, 0.0)
	var wbolt := {"origin": ball, "fired_from": ball, "dir": Vector3.RIGHT, "damage": 15.0, "source": "weapon", "travelled": 4.0}
	orbitals.on_bolt_hit(wbolt, near[0], near[0].global_position, "")
	orbitals.storm_charges = 3

	var q_before: Dictionary = build.queue_stats()
	_t.check("pre-reset queues are populated",
		int(q_before["slams"]) > 0 and int(q_before["rams"]) > 0 and int(q_before["kills"]) > 0
		and int(q_before["landings"]) > 0 and int(q_before["bus_pending"]) > 0
		and orbitals.pending_proc_count() > 0 and orbitals.storm_charge_count() > 0,
		"stats=%s orb_pending=%d" % [str(q_before), orbitals.pending_proc_count()])

	build.reset_queues()
	orbitals.reset_attempt()
	Synergies.table = saved_table

	var q_after: Dictionary = build.queue_stats()
	_t.check("build.reset_queues() empties all build queues and bus",
		int(q_after["slams"]) == 0 and int(q_after["rams"]) == 0 and int(q_after["kills"]) == 0
		and int(q_after["landings"]) == 0 and int(q_after["shots"]) == 0
		and int(q_after["synergy_strikes"]) == 0 and int(q_after["bus_pending"]) == 0)
	_t.check("orbitals.reset_attempt() empties pending procs and storm charges",
		orbitals.pending_proc_count() == 0 and orbitals.storm_charge_count() == 0)


func _reset() -> void:
	_clear_enemies()
	if _game != null and is_instance_valid(_game):
		if _game.combat != null:
			_game.combat.horde_pool.detach()
			_game.combat.spatial_hash.clear()
		_game.queue_free()
		_game = null
	EnemyBase.reset_for_tests()
	Chaser.reset_for_tests()
	EnemyModelKit.reset_for_tests()
	HordePool.reset_for_tests()
