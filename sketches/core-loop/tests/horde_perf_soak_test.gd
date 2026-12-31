extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Director := preload("res://src/world/director.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const T := preload("res://tests/support/t.gd")

const PACK_ORDER := ["grounded", "strung", "netted", "rebound", "reeled", "wobble", "flung", "cupped"]
const HZ_RATES := [60, 90, 120]
const FRAMES_PER_HZ := 18

var _t := T.new("horde_perf_soak_test")
var _game
var _spawned: Array[Node3D] = []
var _saved_hz := 90
var _sim_time := 0.0


func _initialize() -> void:
	_saved_hz = Engine.physics_ticks_per_second
	_run.call_deferred()


func _physics_process(delta: float) -> bool:
	_sim_time += delta
	return false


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
	for _i in 20:
		await physics_frame

	var home: Vector3 = _game.ctx.terrain.beacon_point(1) + Vector3(0.0, 0.0, 22.0)
	var ball: Vector3 = _game.ctx.terrain.drop_point(home.x, home.z, 2.4)
	_game.player.reset_to(ball)
	_clear_existing_enemies()
	await process_frame

	var s4_metrics := await _run_soak_case("s4_horde60", 15, ball)
	_t.eq("s4_horde60 spawned 60 live mobs", int(s4_metrics["live_mobs"]), 60)
	_t.check("s4_horde60 finite positions and 0 NaNs", bool(s4_metrics["finite_ok"]))
	_t.check("s4_horde60 ran across 60/90/120 Hz", int(s4_metrics["hz_count"]) == HZ_RATES.size())

	_clear_mobs()
	await process_frame

	var s5_metrics := await _run_soak_case("s5_horde100", 25, ball)
	_t.eq("s5_horde100 spawned 100 live mobs", int(s5_metrics["live_mobs"]), 100)
	_t.check("s5_horde100 finite positions and 0 NaNs", bool(s5_metrics["finite_ok"]))
	_t.check("s5_horde100 ran across 60/90/120 Hz", int(s5_metrics["hz_count"]) == HZ_RATES.size())

	_reset()
	await process_frame
	quit(_t.verdict())


func _clear_existing_enemies() -> void:
	for enemy in get_nodes_in_group("enemy"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemy")
			if _game.combat != null:
				_game.combat.spatial_hash.remove(enemy)
			enemy.queue_free()
	if _game.combat != null:
		_game.combat.horde_pool.clear()
		_game.combat.spatial_hash.clear()


func _run_soak_case(label: String, packs: int, ball: Vector3) -> Dictionary:
	_spawn_horde(packs, ball)
	_game.ctx.calm = false
	for _w in 4:
		await process_frame

	var frame_samples: Array[float] = []
	var physics_samples: Array[float] = []
	var draw_samples: Array[float] = []
	var hz_summaries := {}

	for hz in HZ_RATES:
		Engine.physics_ticks_per_second = hz
		var hz_frame: Array[float] = []
		var hz_phys: Array[float] = []
		var t0 := _sim_time
		for _f in FRAMES_PER_HZ:
			await physics_frame
			if _f % 3 == 0:
				await process_frame
			var f_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			var p_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			frame_samples.append(f_ms)
			physics_samples.append(p_ms)
			draw_samples.append(draws)
			hz_frame.append(f_ms)
			hz_phys.append(p_ms)
		var t1 := _sim_time
		hz_summaries[str(hz)] = {
			"frame_p50": _pct(hz_frame, 0.5),
			"frame_p95": _pct(hz_frame, 0.95),
			"frame_p99": _pct(hz_frame, 0.99),
			"phys_p50": _pct(hz_phys, 0.5),
			"phys_p95": _pct(hz_phys, 0.95),
			"phys_p99": _pct(hz_phys, 0.99),
			"dt_elapsed": snappedf(t1 - t0, 0.0001),
		}

	var live := 0
	var finite_ok := true
	for enemy in _spawned:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			live += 1
			if not enemy.global_position.is_finite():
				finite_ok = false

	var report := {
		"scene": label,
		"live_mobs": live,
		"finite_ok": finite_ok,
		"hz_count": hz_summaries.size(),
		"frame_ms": {"p50": _pct(frame_samples, 0.5), "p95": _pct(frame_samples, 0.95), "p99": _pct(frame_samples, 0.99)},
		"physics_ms": {"p50": _pct(physics_samples, 0.5), "p95": _pct(physics_samples, 0.95), "p99": _pct(physics_samples, 0.99)},
		"draws_max": snappedf(draw_samples.max() if not draw_samples.is_empty() else -1.0, 0.1),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"by_hz": hz_summaries,
	}
	print("HORDE_PERF_SOAK ", JSON.stringify(report))
	return report


func _spawn_horde(total_packs: int, ball: Vector3) -> void:
	var terrain = _game.ctx.terrain
	for i in total_packs:
		var row: Dictionary = Director.PACKS[PACK_ORDER[i % PACK_ORDER.size()]]
		var ring := i / 12
		var count_in_ring := mini(12, total_packs - ring * 12)
		var angle := TAU * float(i % 12) / float(maxi(count_in_ring, 1)) + float(ring) * 0.25
		var radius := 15.0 + 7.0 * float(ring)
		var centre := ball + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var fourth := "swarm_remnant" if i % 2 == 1 else "chaser"
		var kinds := [row["controller"], row["punisher"], "chaser", fourth]
		for k in kinds.size():
			var spot := centre + Vector3.RIGHT * (float(k) - 1.5) * 2.2
			var at: Vector3 = terrain.drop_point(spot.x, spot.z, 2.4)
			var enemy: Node3D = _game.ctx.spawner.spawn_enemy(String(kinds[k]), at)
			if enemy != null:
				_spawned.append(enemy)


func _clear_mobs() -> void:
	for enemy in get_nodes_in_group("enemy"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemy")
			if _game != null and is_instance_valid(_game) and _game.combat != null:
				_game.combat.spatial_hash.remove(enemy)
			enemy.queue_free()
	for enemy in _spawned:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			enemy.remove_from_group("enemy")
			enemy.queue_free()
	_spawned.clear()
	if _game != null and is_instance_valid(_game) and _game.combat != null:
		_game.combat.horde_pool.clear()
		_game.combat.spatial_hash.clear()


func _pct(values: Array[float], q: float) -> float:
	if values.is_empty():
		return -1.0
	var sorted := values.duplicate()
	sorted.sort()
	var idx := mini(int(floor(q * (sorted.size() - 1) + 0.5)), sorted.size() - 1)
	return snappedf(sorted[idx], 0.001)


func _reset() -> void:
	Engine.physics_ticks_per_second = _saved_hz
	_clear_mobs()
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
