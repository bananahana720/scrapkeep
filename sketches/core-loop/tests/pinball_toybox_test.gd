extends SceneTree

## The arena flipper in its test bowl (`src/dev/pinball_toybox.tscn`): the sweep hits every machine along the blade at 60, 90 and
## 120 Hz, the shot switch and the floor plate fire it, it throws a rider by their timing, and the same run ends the same way.

const T := preload("res://tests/support/t.gd")
const TOYBOX_SCENE := preload("res://src/dev/pinball_toybox.tscn")
const Toybox := preload("res://src/dev/pinball_toybox.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")

const RATES: Array[int] = [60, 90, 120]


func _check(t: T, label: String, ok: bool, detail := "") -> void:
	ArenaFlipperToy.drop(t.check(label, ok, detail))


func _eq(t: T, label: String, got: Variant, want: Variant) -> void:
	ArenaFlipperToy.drop(t.eq(label, got, want))


func _initialize() -> void:
	_run.call_deferred()


func _step_physics(seconds: float) -> void:
	var ticks := maxi(1, ceili(seconds * float(Engine.physics_ticks_per_second)))
	for _i in ticks:
		await physics_frame


func _run() -> void:
	var t := T.new("pinball_toybox_test")
	if t.refused:
		return
	_test_sweep_at_every_rate(t)
	await _test_bowl(t)
	await _test_determinism(t)
	CraftPropMeshes.reset_for_tests()
	quit(t.verdict())


func _test_sweep_at_every_rate(t: T) -> void:
	for rate in RATES:
		var flipper := ArenaFlipperToy.new()
		root.add_child(flipper)
		flipper.setup_toy()
		var row: Array[EnemyBase] = []
		for idx in 5:
			var s := 2.0 + float(idx) * 1.6
			var e := EnemyBase.new()
			root.add_child(e)
			# Inside the sweep, ahead of the blade at rest.
			e.global_position = Vector3(s * cos(deg_to_rad(10.0)), 1.0, -s * sin(deg_to_rad(10.0)))
			row.append(e)
		var speeds: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
		ArenaFlipperToy.drop(flipper.enemy_launched.connect(func(e: EnemyBase, imp: Vector3) -> void:
			speeds[row.find(e)] = Vector2(imp.x, imp.z).length()))
		ArenaFlipperToy.drop(flipper.fire(&"test"))
		for _i in ceili(0.20 * float(rate)):
			flipper.step_toy(1.0 / float(rate), null, row)
		_eq(t, "%d Hz: the sweep hits all 5 machines" % rate, speeds.count(0.0), 0)
		_check(t, "%d Hz: the tip throws harder than the root" % rate, speeds[4] > speeds[0] * 1.25, str(speeds))
		# Thrown again while it flies, a light machine still leaves no faster than the top.
		var light := row[4]
		light.weight = 0.4
		light.global_position = Vector3(8.4 * cos(deg_to_rad(10.0)), 1.0, -8.4 * sin(deg_to_rad(10.0)))
		flipper.phase = ArenaFlipperToy.Phase.IDLE
		ArenaFlipperToy.drop(flipper.fire(&"test"))
		for _i in ceili(0.20 * float(rate)):
			flipper.step_toy(1.0 / float(rate), null, [light])
		_check(t, "%d Hz: a light machine keeps to the top speed" % rate, is_equal_approx(speeds[4], flipper.config.max_chain_speed), str(speeds[4]))
		for e in row:
			e.free()
		flipper.free()


func _test_bowl(t: T) -> void:
	var arena: Toybox = TOYBOX_SCENE.instantiate()
	arena.auto_spawn_squad = false
	root.add_child(arena)
	await _step_physics(0.05)

	var fl: ArenaFlipperToy = arena.get_node("Toys/FlipperLeft") as ArenaFlipperToy
	fl.reset_toy()
	# Shot switch remote trigger swats enemy standing on blade
	var e_flip := arena.spawn_enemy_at(fl.global_position + Vector3(5.5, 0.0, -0.8), 4.0)
	var flipper_cfg: ArenaFlipperConfig = fl.config
	var sw_pos: Vector3 = (fl.get_node("FlipperShotSwitch") as Node3D).global_position + Vector3.UP * flipper_cfg.shot_switch_height_m
	ArenaFlipperToy.drop(arena.fire_bolt_from(sw_pos + Vector3(0.0, 0.0, 8.0), Vector3.FORWARD))
	await _step_physics(0.25)
	_check(t, "shooting ArenaFlipper Shot Switch fires blade and swats enemy",
		fl.trigger_count >= 1 and e_flip.knocks >= 1 and e_flip.global_position.z < fl.global_position.z - 2.0,
		"triggers=%d knocks=%d z=%.1f" % [fl.trigger_count, e_flip.knocks, e_flip.global_position.z])
	arena.clear_enemies()

	# Pressure plate roll-on triggers flipper and spatial hysteresis prevents double-fire
	fl.reset_toy()
	var plate_pos: Vector3 = fl.to_global(Vector3(flipper_cfg.plate_local_offset.x * (1.0 if fl.handedness >= 0.0 else -1.0), flipper_cfg.plate_local_offset.y, flipper_cfg.plate_local_offset.z))
	arena.player.reset_to(plate_pos + Vector3(0.0, 1.0, 0.0), Vector3.ZERO)
	await _step_physics(0.10)
	_check(t, "rolling onto ArenaFlipper Pressure Plate triggers snap",
		fl.trigger_count == 1 and fl.plate_pressed,
		"triggers=%d" % fl.trigger_count)
	# Wait out full cycle while parked inside exit hysteresis band -> must NOT re-trigger!
	await _step_physics(1.35)
	_eq(t, "ArenaFlipper Pressure Plate hysteresis prevents re-trigger until exit", fl.trigger_count, 1)

	# The flipper throws a plain rider low and one who jumps as it swings high, both under the wall's top
	var tops := {}
	for timed: bool in [false, true]:
		fl.reset_toy()
		var cam_yaw_before: float = arena.camera.yaw
		arena.player.reset_to(fl.global_position + Vector3(6.2, 1.0, -0.6), Vector3(0.0, 0.0, -4.0))
		ArenaFlipperToy.drop(fl.fire(&"ride_test"))
		if timed:
			fl.notify_player_jump_or_boost()
		var top := 0.0
		for i in 60:
			await physics_frame
			top = maxf(top, arena.player.ball_position().y)
		tops[timed] = top
		_check(t, "riding the flipper leaves the camera alone", absf(arena.camera.yaw - cam_yaw_before) < 0.01)
	_check(t, "the timed ride goes higher and stays in the bowl",
		float(tops[true]) > float(tops[false]) + 1.0 and float(tops[true]) < 7.0, str(tops))

	# The resting blade is as solid as it looks, from both sides
	var along: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(flipper_cfg.rest_angle_deg) * signf(fl.handedness))
	var across := along.cross(Vector3.UP)
	var middle: Vector3 = fl.global_position + fl.global_basis * (along * flipper_cfg.blade_length_m * 0.6)
	for side: float in [-1.0, 1.0]:
		fl.reset_toy()
		var out: Vector3 = fl.global_basis * across * side
		var runs := fl.trigger_count
		arena.player.reset_to(middle + out * 4.5 + Vector3.UP, -out * 10.0)
		await _step_physics(0.9)
		var ended: float = (arena.player.ball_position() - middle).dot(out)
		_check(t, "the resting blade stops or throws a ball from side %+.0f" % side, ended > 0.0 or fl.trigger_count > runs, "%.1f m, thrown %d" % [ended, fl.trigger_count - runs])

	arena.free()


func _test_determinism(t: T) -> void:
	var results: Array[Vector3] = []
	for run_idx in 2:
		var arena: Toybox = TOYBOX_SCENE.instantiate()
		arena.auto_spawn_squad = false
		root.add_child(arena)
		await _step_physics(0.05)
		var fl: ArenaFlipperToy = arena.get_node("Toys/FlipperLeft") as ArenaFlipperToy
		var e: Node3D = arena.spawn_enemy_at(fl.global_position + Vector3(6.0, 0.0, -0.7), 5.0)
		ArenaFlipperToy.drop(fl.fire(&"det_run"))
		await _step_physics(0.60)
		results.append(e.global_position)
		arena.free()
	var drift := results[0].distance_to(results[1])
	_check(t, "two identical throws are deterministic (< 0.05 m drift)",
		drift <= 0.05, "run0=%s run1=%s drift=%.4f" % [results[0], results[1], drift])
