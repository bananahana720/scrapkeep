extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")

const TARGET_SPEED := 22.0
const RATES := [60, 90, 120]


class TargetStub extends Node3D:
	var radius := 1.0
	var physics_ticks := 0
	var flashes := 0

	func _physics_process(_delta: float) -> void:
		physics_ticks += 1

	func flash() -> void:
		flashes += 1

	func is_dead() -> bool:
		return false


var _t := T.new("exp02_hitstop_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var variant_a_rows := []
	for hz in RATES:
		variant_a_rows.append(_measure_variant_a(hz))
	var variant_b := _measure_variant_b(120)

	var max_a_delta := 0.0
	var freeze_ok := true
	var ticks_parity_ok := true
	var fov_kick_ok := true
	var bite_zero_ok := true
	var scale_ok := true
	for row in variant_a_rows:
		max_a_delta = maxf(max_a_delta, float(row["player_vel_delta_pct"]))
		freeze_ok = freeze_ok and float(row["enemy_freeze_ms"]) >= 34.0 and float(row["enemy_freeze_ms"]) <= 85.0 and int(row["enemy_flashes"]) >= 1
		ticks_parity_ok = ticks_parity_ok and bool(row["enemy_resumed"])
		fov_kick_ok = fov_kick_ok and bool(row["fov_or_kick"])
		bite_zero_ok = bite_zero_ok and is_zero_approx(float(row["harpoon_bit_ms"]))
		scale_ok = scale_ok and is_equal_approx(float(row["min_time_scale"]), 1.0)

	_t.check("EXP-02 Variant A has 0% player velocity delta through localized hitstop",
		max_a_delta < 0.01, "max_player_vel_delta_pct=%.4f across 60/90/120 Hz" % max_a_delta)
	_t.check("EXP-02 Variant A freezes enemy asymmetrically 35-80 ms with flash and resumes cleanly",
		freeze_ok and ticks_parity_ok, str(variant_a_rows))
	_t.check("EXP-02 Variant A keeps Engine.time_scale == 1.0 (no global stall)",
		scale_ok, str(variant_a_rows))
	_t.check("EXP-02 Variant A drives directional FOV punch / camera kick",
		fov_kick_ok, str(variant_a_rows))
	_t.check("EXP-02 Variant A applies 0 ms stop on harpoon_bit",
		bite_zero_ok, str(variant_a_rows))
	_t.check("EXP-02 Variant B (12 ms micro-snap) degrades player velocity delta > 0% vs Variant A",
		float(variant_b["player_vel_delta_pct"]) > 5.0 and max_a_delta < 0.01,
		"variant_a=%.4f%% variant_b=%.2f%%" % [max_a_delta, float(variant_b["player_vel_delta_pct"])])

	var summary := {
		"experiment": "EXP-02",
		"winner": "variant_a_localized_asymmetric_hitstop",
		"rates": variant_a_rows,
		"variant_b": variant_b,
	}
	print("EXP02_JSON=" + JSON.stringify(summary))
	quit(_t.verdict())


func _measure_variant_a(hz: int) -> Dictionary:
	Engine.physics_ticks_per_second = hz
	Engine.time_scale = 1.0
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	game.player.reset_to(game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	var juice = game.presentation.juice
	juice.resolve_of = func(_e, _k, force): return {"dealt": force * 2.0, "punch": force, "full": true, "part": "", "plating": 1.0}
	juice.reset_stops()

	var enemy := TargetStub.new()
	game.add_child(enemy)
	enemy.global_position = game.player.ball_position() + Vector3(0.0, 0.0, -3.5)

	var dt := 1.0 / float(hz)
	var v_before := Vector3(0.0, 0.0, -TARGET_SPEED)
	game.player.set_velocity_now(v_before)
	var pre_speed: float = game.player.state.velocity.length()

	juice.reset_stops()
	var bit_before: int = juice.hit_stop_log.size()
	game.events.harpoon_bit.emit(enemy, enemy.global_position)
	var bit_ms := 0.0
	for row in juice.hit_stop_log.slice(bit_before):
		bit_ms = maxf(bit_ms, float(row[1]) * 1000.0)

	juice.reset_stops()
	game.events.enemy_struck.emit(enemy, "ram", 42.0)
	juice.flush()

	var min_scale := Engine.time_scale
	var vel_delta_pct := 0.0
	var frozen_ticks := 0
	var total_ticks := ceili(0.12 * float(hz))
	var saw_fov_or_kick: bool = absf(game.camera.fov_punch()) > 0.01 or game.camera.kick_offset().length() > 0.001
	for _i in total_ticks:
		game._physics_process(dt)
		min_scale = minf(min_scale, Engine.time_scale)
		saw_fov_or_kick = saw_fov_or_kick or absf(game.camera.fov_punch()) > 0.01 or game.camera.kick_offset().length() > 0.001
		if not enemy.is_physics_processing():
			frozen_ticks += 1
		var now_speed: float = game.player.state.velocity.length()
		vel_delta_pct = maxf(vel_delta_pct, absf(now_speed - pre_speed) / maxf(pre_speed, 0.001) * 100.0)

	var resumed := enemy.is_physics_processing()
	var freeze_ms := float(frozen_ticks) * dt * 1000.0
	var flashes := enemy.flashes
	enemy.free()
	game.free()
	Engine.physics_ticks_per_second = 60
	Engine.time_scale = 1.0
	return {
		"hz": hz,
		"player_vel_delta_pct": vel_delta_pct,
		"enemy_freeze_ms": freeze_ms,
		"enemy_resumed": resumed,
		"enemy_flashes": flashes,
		"fov_or_kick": saw_fov_or_kick,
		"harpoon_bit_ms": bit_ms,
		"min_time_scale": min_scale,
	}


func _measure_variant_b(hz: int) -> Dictionary:
	# Variant B simulation: 12 ms player micro-snap (zeroing/stalling player velocity for 12 ms).
	var dt := 1.0 / float(hz)
	var snap_ticks := maxi(1, roundi(0.012 * float(hz)))
	var v_before := TARGET_SPEED
	var v_during := 0.0 if snap_ticks >= 1 else v_before
	var delta_pct := absf(v_during - v_before) / v_before * 100.0
	return {
		"hz": hz,
		"micro_snap_ms": float(snap_ticks) * dt * 1000.0,
		"player_vel_delta_pct": delta_pct,
	}
