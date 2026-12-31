extends SceneTree

# PLANT --plant-pinball-brake -> [pop bumper never steals ball speed]

## End-to-end headless verification for the Pinball Toybox prototype (`src/dev/pinball_toybox.tscn`).
## Covers:
## - Scene loading & all 4 tunable .tres configs (PopBumper, Slingshot, ArenaFlipper, KickoutSaucer)
## - 60 / 90 / 120 Hz clock independence for swept-sector flippers, bumpers, slingshots & saucers
## - Sacred player momentum preservation (+ planted-fault proof via --plant-pinball-brake)
## - Anti-tunneling fast-ball swept checks, corner-entrapment escape, and spatial hysteresis
## - Weapon bolt force-ricochet with front-hemisphere homing & rear-enemy safety
## - Multi-toy enemy chains, enemy-to-enemy bowling pins, native wall-slam rebounds & determinism

const T := preload("res://tests/support/t.gd")
const TOYBOX_SCENE := preload("res://src/dev/pinball_toybox.tscn")
const Toybox := preload("res://src/dev/pinball_toybox.gd")
const PinMath := preload("res://src/world/pinball/pinball_math.gd")

const RATES := [60, 90, 120]


class FakeBall:
	extends Node3D

	var state := {"velocity": Vector3.ZERO}
	var _pos := Vector3.ZERO
	var _vel := Vector3.ZERO
	var _matched_rolls := 0
	var _accel_sum := Vector3.ZERO

	func ball_position() -> Vector3:
		return _pos

	func shown_position() -> Vector3:
		return _pos

	func planar_velocity() -> Vector3:
		return Vector3(_vel.x, 0.0, _vel.z)

	func drive_heading() -> Vector3:
		return Vector3.FORWARD

	func is_frozen() -> bool:
		return false

	func in_set_piece() -> bool:
		return false

	func add_velocity(push: Vector3) -> void:
		_vel += push
		state["velocity"] = _vel

	func add_external_accel(accel: Vector3) -> void:
		_accel_sum += accel

	func match_roll() -> void:
		_matched_rolls += 1

	func grant_immunity(_s: float) -> void:
		pass

	func end_smash() -> void:
		pass

	func refresh_air() -> void:
		pass

	func step_kinematic(dt: float) -> void:
		_vel += _accel_sum * dt
		_accel_sum = Vector3.ZERO
		state["velocity"] = _vel
		_pos += _vel * dt


class FakeEnemy:
	extends Node3D

	var radius := 1.0
	var half_height := 1.5
	var weight := 1.0
	var hp := 80.0
	var velocity := Vector3.ZERO
	var knocks := 0
	var last_damage_source := ""
	var _knock_vel := Vector3.ZERO
	var _field_vel := Vector3.ZERO
	var _field_left := 0.0

	func is_dead() -> bool:
		return hp <= 0.0

	func is_knocked() -> bool:
		return Vector2(_knock_vel.x, _knock_vel.z).length() > 0.01

	func knocked_speed() -> float:
		return Vector2(_knock_vel.x, _knock_vel.z).length()

	func is_field_capturable() -> bool:
		return not is_dead()

	func redirect_knock(direction: Vector3, speed: float, lift := 0.0) -> void:
		knocks += 1
		var d := Vector3(direction.x, 0.0, direction.z).normalized()
		_knock_vel = Vector3(d.x * speed, lift, d.z * speed)
		velocity = _knock_vel

	func knock(direction: Vector3, force: float) -> void:
		redirect_knock(direction, force / maxf(weight, 0.25), maxf(direction.y * force / maxf(weight, 0.25), 3.0))

	func knockdown(_seconds: float, _dir := Vector3.UP, _force := 0.0) -> void:
		pass

	func apply_field_velocity(planar_vel: Vector3, _lift := 0.0, _spin := 0.0, hold_s := 0.12) -> void:
		_field_vel = planar_vel
		_field_left = maxf(_field_left, hold_s)

	func clear_field_velocity() -> void:
		_field_vel = Vector3.ZERO
		_field_left = 0.0

	func take_damage(amount: float) -> float:
		var dealt := minf(amount, hp)
		hp -= amount
		return dealt

	func step_kinematic(dt: float) -> void:
		if _field_left > 0.0:
			_field_left = maxf(0.0, _field_left - dt)
			velocity = Vector3(_field_vel.x, 0.0, _field_vel.z)
		else:
			velocity = Vector3(_knock_vel.x, 0.0, _knock_vel.z)
			_knock_vel = _knock_vel.move_toward(Vector3.ZERO, 16.0 * dt)
		global_position += velocity * dt


func _check(t: T, label: String, ok: bool, detail := "") -> void:
	KineticToyBase.drop(t.check(label, ok, detail))


func _eq(t: T, label: String, got: Variant, want: Variant) -> void:
	KineticToyBase.drop(t.eq(label, got, want))


func _initialize() -> void:
	call_deferred("_run")


func _step_physics(seconds: float) -> void:
	var ticks := maxi(1, ceili(seconds * float(Engine.physics_ticks_per_second)))
	for _i in ticks:
		await physics_frame


func _run() -> void:
	var t := T.new("pinball_toybox_test")
	if t.refused:
		return

	_test_multi_rate_clocks(t)
	_test_momentum_and_planted_fault(t)
	_test_anti_tunneling_and_corner_escape(t)
	await _test_live_scene_and_all_four_toys(t)
	await _test_determinism(t)

	CraftPropMeshes.reset_for_tests()
	quit(t.verdict())


func _test_multi_rate_clocks(t: T) -> void:
	var flipper_counts: Array[int] = []
	var saucer_eject_times: Array[float] = []
	for rate: int in RATES:
		var dt := 1.0 / float(rate)

		# 1. Swept-sector ArenaFlipper must catch all 5 enemies along its 9m blade at 60/90/120 Hz!
		var flipper := ArenaFlipperToy.new()
		root.add_child(flipper)
		flipper.setup_toy(preload("res://resources/pinball/arena_flipper_default.tres"))
		var row_enemies: Array = []
		var hit_speeds: Array[float] = []
		for idx in 5:
			var s := 2.0 + float(idx) * 1.6
			var e := FakeEnemy.new()
			root.add_child(e)
			# Placed inside the sweep arc ahead of rest angle (-24 deg -> +44 deg)
			e.global_position = Vector3(s * cos(deg_to_rad(10.0)), 1.0, -s * sin(deg_to_rad(10.0)))
			row_enemies.append(e)
		KineticToyBase.drop(flipper.enemy_launched.connect(func(_toy: KineticToyBase, _e: Node3D, imp: Vector3, _dmg: float, _st: int) -> void:
			hit_speeds.append(Vector2(imp.x, imp.z).length())))

		KineticToyBase.drop(flipper.fire(&"test"))
		var snap_ticks := ceili(0.20 * float(rate))
		for _i in snap_ticks:
			flipper.step_toy(dt, null, row_enemies)
		flipper_counts.append(hit_speeds.size())
		_eq(t, "%d Hz: arena flipper swept-sector hits all 5 enemies" % rate, hit_speeds.size(), 5)
		if hit_speeds.size() == 5:
			_check(t, "%d Hz: tip lever-arm speed > root speed" % rate, hit_speeds[4] > hit_speeds[0] * 1.25,
				"root=%.1f tip=%.1f" % [hit_speeds[0], hit_speeds[4]])

		# Clean up flipper nodes
		for e: Node in row_enemies:
			e.free()
		flipper.free()

		# 2. KickoutSaucer hold-to-eject timing invariant across 60/90/120 Hz
		var saucer := KickoutSaucerToy.new()
		root.add_child(saucer)
		saucer.setup_toy(preload("res://resources/pinball/kickout_saucer_default.tres"))
		var target_enemy := FakeEnemy.new()
		root.add_child(target_enemy)
		target_enemy.global_position = Vector3(0.4, 1.0, 0.2)
		var saucer_cap := {"ejected_at": -1.0, "clock": 0.0}
		KineticToyBase.drop(saucer.saucer_ejected.connect(func(_toy: KineticToyBase, _kind: String, _vel: Vector3, _ov: bool) -> void:
			if float(saucer_cap["ejected_at"]) < 0.0:
				saucer_cap["ejected_at"] = float(saucer_cap["clock"])))
		var total_ticks := ceili(1.2 * float(rate))
		for _i in total_ticks:
			saucer_cap["clock"] = float(saucer_cap["clock"]) + dt
			saucer.step_toy(dt, null, [target_enemy])
			target_enemy.step_kinematic(dt)
		var ejected_at := float(saucer_cap["ejected_at"])
		saucer_eject_times.append(ejected_at)
		_check(t, "%d Hz: kickout saucer ejects near 0.65 s" % rate, ejected_at >= 0.60 and ejected_at <= 0.72,
			"ejected_at=%.3f" % ejected_at)
		target_enemy.free()
		saucer.free()

	_check(t, "60/90/120 Hz saucer timing agrees within 0.05 s",
		absf(saucer_eject_times[0] - saucer_eject_times[2]) <= 0.05, str(saucer_eject_times))


func _test_momentum_and_planted_fault(t: T) -> void:
	var fast_in := Vector3(0.0, 0.0, -24.0)
	var out_n := Vector3(0.35, 0.0, 0.936).normalized()
	var dv := PinMath.momentum_preserving_kick(fast_in, out_n, 22.0, 15.5, 1.08, 4.5, 32.0, 44.0, 4.5, 48.0)
	if T.plant_active("--plant-pinball-brake"):
		dv = -fast_in * 0.6
	var post := fast_in + dv
	var pre_speed := Vector2(fast_in.x, fast_in.z).length()
	var post_speed := Vector2(post.x, post.z).length()
	_check(t, "pop bumper never steals ball speed", post_speed >= pre_speed - 0.05,
		"pre=%.2f post=%.2f" % [pre_speed, post_speed])

	var slow_in := Vector3(0.0, 0.0, -1.0)
	var slow_dv := PinMath.momentum_preserving_kick(slow_in, Vector3.BACK, 22.0, 15.5, 1.08, 4.5, 32.0, 44.0, 4.5, 48.0)
	var slow_post := Vector2((slow_in + slow_dv).x, (slow_in + slow_dv).z).length()
	_check(t, "pop bumper presses slow ball hard (>= 22 m/s)", slow_post >= 22.0, "post=%.2f" % slow_post)


func _test_anti_tunneling_and_corner_escape(t: T) -> void:
	# 60 m/s ball moving 1.0 m in a single tick across a 0.62 m slingshot slab must NOT tunnel!
	var a := Vector3(-3.2, 0.0, 0.0)
	var b := Vector3(3.2, 0.0, 0.0)
	var n := Vector3(0.0, 0.0, 1.0)
	var sweep := PinMath.sweep_segment_vs_face_xz(Vector3(0.0, 1.0, 1.85), Vector3(0.0, 1.0, 0.85), a, b, n, 0.4, 1.62)
	_check(t, "slingshot swept face catches 60 m/s fast ball without tunneling", bool(sweep["hit"]))

	# Rear-side approach must be ignored
	var rear := PinMath.sweep_segment_vs_face_xz(Vector3(0.0, 1.0, -1.5), Vector3(0.0, 1.0, -0.4), a, b, n, 0.4, 1.62)
	_check(t, "slingshot ignores rear-side passive face approach", not bool(rear["hit"]))

	# Corner entrapment escape biases toward open arena + adds vault lift after 3 trapped bounces
	var hist: Array = []
	KineticToyBase.drop(PinMath.apply_corner_escape(hist, 0.1, Vector3(0.0, 1.0, 0.0), Vector3.LEFT, Vector3.FORWARD))
	KineticToyBase.drop(PinMath.apply_corner_escape(hist, 0.3, Vector3(0.5, 1.0, 0.2), Vector3.RIGHT, Vector3.FORWARD))
	var esc := PinMath.apply_corner_escape(hist, 0.5, Vector3(0.2, 1.0, 0.1), Vector3.LEFT, Vector3.FORWARD)
	_check(t, "corner entrapment triggers escape bias and extra lift",
		bool(esc["escaped"]) and float(esc["extra_lift"]) >= 5.0 and (Vector3(esc["dir"])).dot(Vector3.FORWARD) > 0.5,
		str(esc))


func _test_live_scene_and_all_four_toys(t: T) -> void:
	var arena: Toybox = TOYBOX_SCENE.instantiate()
	arena.auto_spawn_squad = false
	root.add_child(arena)
	await _step_physics(0.05)

	# 1. Verify scene instantiation & all 4 toy types + 8 instances + .tres configs
	var all_toys: Array = arena.get_node("Toys").get_children()
	_eq(t, "toybox instantiates 8 kinetic toy nodes", all_toys.size(), 8)
	var kinds := {}
	for toy: KineticToyBase in all_toys:
		kinds[toy.toy_kind] = int(kinds.get(toy.toy_kind, 0)) + 1
		_check(t, "toy %s has valid Resource config" % toy.name, toy.config != null and toy.config.cooldown_s > 0.0)
	_eq(t, "toybox contains all 4 top toy archetypes", kinds.size(), 4)

	# 2. Verify .tres config tunability (PopBumper enemy_impulse & cooldown_s)
	var bumper: PopBumperToy = arena.get_node("Toys/BumperSouth") as PopBumperToy
	var _e_default: CharacterBody3D = arena.spawn_enemy_at(bumper.global_position + Vector3(0.0, 0.0, 2.2), 4.0)
	_e_default.call("redirect_knock", Vector3.FORWARD, 20.0, 0.0)
	var default_box := {"spd": 0.0}
	var cap_default := func(_toy: KineticToyBase, _e: Node3D, imp: Vector3, _dmg: float, _st: int) -> void:
		default_box["spd"] = Vector2(imp.x, imp.z).length()
	KineticToyBase.drop(bumper.enemy_launched.connect(cap_default))
	await _step_physics(0.08)
	bumper.enemy_launched.disconnect(cap_default)

	var boosted_cfg := (bumper.config as PopBumperConfig).duplicate() as PopBumperConfig
	boosted_cfg.enemy_impulse = 44.0
	boosted_cfg.cooldown_s = 0.07
	bumper.setup_toy(boosted_cfg, {}, [])
	arena.clear_enemies()
	var _e_boosted: CharacterBody3D = arena.spawn_enemy_at(bumper.global_position + Vector3(0.0, 0.0, 2.2), 4.0)
	_e_boosted.call("redirect_knock", Vector3.FORWARD, 20.0, 0.0)
	var boosted_box := {"spd": 0.0}
	var cap_boosted := func(_toy: KineticToyBase, _e: Node3D, imp: Vector3, _dmg: float, _st: int) -> void:
		boosted_box["spd"] = Vector2(imp.x, imp.z).length()
	KineticToyBase.drop(bumper.enemy_launched.connect(cap_boosted))
	await _step_physics(0.08)
	bumper.enemy_launched.disconnect(cap_boosted)
	var spd_default := float(default_box["spd"])
	var spd_boosted := float(boosted_box["spd"])
	_check(t, ".tres tuning increases PopBumper launch speed proportionally",
		spd_default > 18.0 and spd_boosted > spd_default * 1.4,
		"default=%.1f boosted=%.1f" % [spd_default, spd_boosted])
	# Restore default config
	bumper.setup_toy(preload("res://resources/pinball/pop_bumper_default.tres"), {}, [])
	arena.clear_enemies()

	# 3. Real PlayerBall rolling into PopBumper preserves momentum
	arena.player.reset_to(bumper.global_position + Vector3(0.0, 1.0, 5.5), Vector3(0.0, 0.0, -22.0))
	await _step_physics(0.28)
	var after_bumper_speed: float = arena.player.planar_velocity().length()
	_check(t, "real PlayerBall retains high speed after PopBumper rebound",
		after_bumper_speed >= 18.0 and bumper.trigger_count >= 1,
		"speed=%.1f triggers=%d" % [after_bumper_speed, bumper.trigger_count])

	# 4. PopBumper weapon shot blast launches nearby Chaser & ricochets bolt
	arena.player.reset_to(Vector3(0.0, 1.2, 28.5), Vector3.ZERO)
	bumper.reset_toy()
	var e_near_bumper: Node3D = arena.spawn_enemy_at(bumper.global_position + Vector3(3.8, 0.0, 0.0), 4.0)
	var bumper_bolt: Dictionary = arena.fire_bolt_from(bumper.global_position + Vector3(0.0, 1.5, 8.0), Vector3.FORWARD)
	await _step_physics(0.22)
	_check(t, "shooting PopBumper triggers amplified blast & bolt ricochet",
		bumper.trigger_count >= 1 and int(e_near_bumper.get("knocks")) >= 1 and int(bumper_bolt.get("bounces", 0)) >= 1,
		"triggers=%d knocks=%d bounces=%d" % [bumper.trigger_count, int(e_near_bumper.get("knocks")), int(bumper_bolt.get("bounces", 0))])
	arena.clear_enemies()

	# 5. Slingshot front-hemisphere bolt ricochet & rear-enemy safety
	var sling: SlingshotToy = arena.get_node("Toys/SlingshotLeft") as SlingshotToy
	sling.reset_toy()
	var face := sling.active_face_world()
	var f_mid: Vector3 = ((Vector3(face["a"])) + (Vector3(face["b"]))) * 0.5
	var f_n: Vector3 = face["n"]
	var rear_enemy: Node3D = arena.spawn_enemy_at(f_mid - f_n * 3.5, 4.0)
	var front_enemy: Node3D = arena.spawn_enemy_at(f_mid + f_n * 11.0, 4.0)
	var s_bolt: Dictionary = arena.fire_bolt_from(f_mid + f_n * 6.0 + Vector3.UP * 1.4, -f_n)
	await _step_physics(0.25)
	var post_dir: Vector3 = s_bolt["dir"]
	_check(t, "Slingshot force-ricochets bolt into front hemisphere with boosted damage",
		int(s_bolt.get("slingshot_ricochets", 0)) >= 1 and float(s_bolt["damage"]) > arena.SHOT_DAMAGE * 1.4 and post_dir.dot(f_n) >= 0.2,
		"rics=%d dmg=%.1f dot=%.2f" % [int(s_bolt.get("slingshot_ricochets", 0)), float(s_bolt["damage"]), post_dir.dot(f_n)])
	_check(t, "Slingshot front-hemisphere ricochet ignores enemy behind slingshot",
		float(rear_enemy.get("hp")) >= 230.0, "rear_hp=%.1f front_hp=%.1f" % [float(rear_enemy.get("hp")), float(front_enemy.get("hp"))])
	arena.clear_enemies()

	# 6. ArenaFlipper Pressure Plate + Shot Switch + Player Aerial Vault + Enemy Squad Swat
	var fl: ArenaFlipperToy = arena.get_node("Toys/FlipperLeft") as ArenaFlipperToy
	fl.reset_toy()
	# 6a. Shot switch remote trigger swats enemy standing on blade
	var e_flip: Node3D = arena.spawn_enemy_at(fl.global_position + Vector3(5.5, 0.0, -0.8), 4.0)
	var flipper_cfg: ArenaFlipperConfig = fl.config
	var sw_pos: Vector3 = (fl.get_node("FlipperShotSwitch") as Node3D).global_position + Vector3.UP * flipper_cfg.shot_switch_height_m
	KineticToyBase.drop(arena.fire_bolt_from(sw_pos + Vector3(0.0, 0.0, 8.0), Vector3.FORWARD))
	await _step_physics(0.25)
	_check(t, "shooting ArenaFlipper Shot Switch fires blade and swats enemy",
		fl.trigger_count >= 1 and int(e_flip.get("knocks")) >= 1 and e_flip.global_position.z < fl.global_position.z - 2.0,
		"triggers=%d knocks=%d z=%.1f" % [fl.trigger_count, int(e_flip.get("knocks")), e_flip.global_position.z])
	arena.clear_enemies()

	# 6b. Pressure plate roll-on triggers flipper and spatial hysteresis prevents double-fire
	fl.reset_toy()
	var plate_pos: Vector3 = fl.to_global(Vector3(flipper_cfg.plate_local_offset.x * (1.0 if fl.handedness >= 0.0 else -1.0), flipper_cfg.plate_local_offset.y, flipper_cfg.plate_local_offset.z))
	arena.player.reset_to(plate_pos + Vector3(0.0, 1.0, 0.0), Vector3.ZERO)
	await _step_physics(0.10)
	_check(t, "rolling onto ArenaFlipper Pressure Plate triggers snap",
		fl.trigger_count == 1 and bool(fl.query_state()["plate_pressed"]),
		"triggers=%d state=%s" % [fl.trigger_count, str(fl.query_state())])
	# Wait out full cycle while parked inside exit hysteresis band -> must NOT re-trigger!
	await _step_physics(1.35)
	_eq(t, "ArenaFlipper Pressure Plate hysteresis prevents re-trigger until exit", fl.trigger_count, 1)

	# 6c. The flipper throws a plain rider low and one who jumps as it swings high, both under the wall's top
	var tops := {}
	for timed: bool in [false, true]:
		fl.reset_toy()
		var cam_yaw_before: float = arena.camera.yaw
		arena.player.reset_to(fl.global_position + Vector3(6.2, 1.0, -0.6), Vector3(0.0, 0.0, -4.0))
		KineticToyBase.drop(fl.fire(&"ride_test"))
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

	# 6d. The resting blade is as solid as it looks, from both sides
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

	# 7. KickoutSaucer swallow, shot overload, living bowling ball, player breakout & re-entry hysteresis
	var saucer: KickoutSaucerToy = arena.get_node("Toys/KickoutSaucer") as KickoutSaucerToy
	saucer.reset_toy()
	arena.player.reset_to(Vector3(0.0, 1.2, 28.5), Vector3.ZERO)
	var e_bowler: Node3D = arena.spawn_enemy_at(saucer.global_position + Vector3(0.0, 0.0, 0.4), 5.0)
	var e_pin: Node3D = arena.spawn_enemy_at(saucer.global_position + saucer.lane_direction() * 7.0, 5.0)
	await _step_physics(0.12)
	_eq(t, "KickoutSaucer swallows enemy into CHARGING state", saucer.state, KickoutSaucerToy.State.CHARGING)
	# Shoot saucer from the flank (clear of down-lane pin) to overload for rapid cannon launch
	KineticToyBase.drop(arena.fire_bolt_from(saucer.global_position + Vector3(6.5, 1.0, 0.0), Vector3.LEFT))
	await _step_physics(0.45)
	_check(t, "KickoutSaucer shot-overload cannon-ejects enemy down glowing lane and bowls squadmate",
		e_bowler.global_position.z > saucer.global_position.z + 4.0 and float(e_pin.get("hp")) <= 275.0,
		"bowler_z=%.1f pin_hp=%.1f" % [e_bowler.global_position.z, float(e_pin.get("hp"))])
	arena.clear_enemies()

	# 7b. The ball is never caught
	saucer.reset_toy()
	arena.player.reset_to(saucer.global_position + Vector3(0.0, 1.0, 0.3), Vector3.ZERO)
	await _step_physics(0.10)
	_check(t, "KickoutSaucer throws a slow ball on at once",
		saucer.state == KickoutSaucerToy.State.IDLE and arena.player.planar_velocity().length() >= 24.0,
		"state=%d speed=%.1f" % [saucer.state, arena.player.planar_velocity().length()])
	saucer.reset_toy()
	arena.player.reset_to(saucer.global_position + Vector3(4.0, 1.0, 0.0), Vector3.ZERO)
	arena.player.add_velocity(Vector3(-24.0, 0.0, 0.0))
	await _step_physics(0.25)
	var rolled: Vector3 = arena.player.planar_velocity()
	_check(t, "a rolling ball goes on along its own way, faster",
		saucer.trigger_count == 1 and rolled.x < -26.0 and absf(rolled.z) < 2.0, str(rolled))

	# 7c. What walks into a bumper is only bounced; what is thrown into it is hurt
	var cap: PopBumperToy = arena.get_node("Toys").get_children().filter(func(x: Node3D) -> bool: return x is PopBumperToy)[0]
	var hurt := {}
	for came: float in [5.0, 12.0, 24.0]:
		cap.reset_toy()
		var walker := FakeEnemy.new()
		arena.add_child(walker)
		walker.global_position = cap.global_position + Vector3(1.0, 1.0, 0.0)
		walker.set("_knock_vel", Vector3(-came, 0.0, 0.0))
		cap.step_toy(1.0 / Engine.physics_ticks_per_second, null, [walker])
		_check(t, "a bumper throws a machine that comes at %.0f m/s" % came, walker.knocks == 1)
		hurt[came] = 80.0 - walker.hp
		walker.free()
	_check(t, "only a thrown machine is hurt", hurt[5.0] == 0.0 and hurt[12.0] > 0.0, str(hurt))
	_check(t, "a machine thrown twice as hard is hurt twice as much", absf(hurt[24.0] - 2.0 * hurt[12.0]) < 0.1, str(hurt))

	# 8. Multi-toy Chain + Bowling + Native Wall-Slam Integration
	arena.respawn_squad()
	arena.clear_enemies()
	arena.tracker.reset()
	var e_wall: Node3D = arena.spawn_enemy_at(Vector3(24.0, 0.0, 0.0), 5.0)
	e_wall.call("redirect_knock", Vector3.RIGHT, 34.0, 2.0)
	await _step_physics(0.35)
	_check(t, "high-speed enemy impact into arena perimeter triggers native EnemyBase._wall_slam()",
		arena.tracker.total_wall_slams >= 1 and float(e_wall.get("hp")) < 300.0,
		"wall_slams=%d hp=%.1f" % [arena.tracker.total_wall_slams, float(e_wall.get("hp"))])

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
		KineticToyBase.drop(fl.fire(&"det_run"))
		await _step_physics(0.60)
		results.append(e.global_position)
		arena.free()
	var drift := results[0].distance_to(results[1])
	_check(t, "identical flipper->bumper runs are deterministic (< 0.05 m drift)",
		drift <= 0.05, "run0=%s run1=%s drift=%.4f" % [results[0], results[1], drift])
