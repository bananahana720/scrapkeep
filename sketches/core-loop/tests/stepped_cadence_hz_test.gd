extends SceneTree

# PR-PROTO-C Experiment 1: presentation-only stepped cadence ("on twos": 24 fps vs 30 fps vs smooth)
# across 60 / 90 / 120 Hz tick rates for PilotAntics and EnemyGait, plus automatic
# MotionPrefs.reduced_motion smooth bypass and zero mutation of continuous aim/body transforms.

const PilotAntics := preload("res://src/presentation/pilot_antics.gd")
const PilotLiveliness := preload("res://src/presentation/pilot_liveliness.gd")
const EnemyGait := preload("res://src/presentation/enemy_gait.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

const TICK_RATES := [60, 90, 120]
const WINDOW_S := 1.0

var _t := T.new("stepped_cadence_hz_test")


func _initialize() -> void:
	_run.call_deferred()


func _cleanup() -> void:
	PilotAntics.reset_for_tests()
	MotionPrefs.reset_for_tests()
	EnemyMotion.headless_idle = false
	EnemyMotion.motion_scale = 1.0


func _run() -> void:
	_defaults()
	_pilot_antics_hz()
	_enemy_gait_hz()
	_held_heading()
	_reduced_motion_bypass()
	_cleanup()
	quit(_t.verdict())


func _defaults() -> void:
	_t.eq("a pilot's antics are smooth", PilotAntics.STEP_HZ, PilotAntics.STEP_SMOOTH)
	_t.eq("a pilot's ears and tail are smooth", PilotLiveliness.STEP_HZ, PilotLiveliness.STEP_SMOOTH)
	_t.eq("EnemyGait default STEP_HZ is 30 fps (30.0)", EnemyGait.STEP_HZ, EnemyGait.STEP_30)
	_t.eq("PilotAntics supports 0 / 24 / 30 Hz step rates", PilotAntics.STEP_RATES, [0.0, 24.0, 30.0])
	_t.eq("EnemyGait supports 0 / 24 / 30 Hz step rates", EnemyGait.STEP_RATES, [0.0, 24.0, 30.0])


func _pilot_antics_hz() -> void:
	for rate in PilotAntics.STEP_RATES:
		var counts := {}
		for tick_hz in TICK_RATES:
			var dt := 1.0 / float(tick_hz)
			var ticks := int(round(WINDOW_S * float(tick_hz)))
			var changes := 0
			var prev_pose := {}
			var hold_ticks := 0
			var min_ms := INF
			var max_ms := 0.0
			for k in ticks:
				# Anchor at 0.5 s (an exact boundary for both 24 Hz and 30 Hz: 0.5*24=12, 0.5*30=15).
				var sec := 0.50 + float(k) * dt
				var norm_t := sec / PilotAntics.LENGTH
				var pose := PilotAntics.pose_at("pylon_engineer", norm_t, rate)
				var changed := prev_pose.is_empty() or not _pose_same(prev_pose, pose)
				if changed:
					if hold_ticks > 0:
						var hold_ms := float(hold_ticks) * dt * 1000.0
						min_ms = minf(min_ms, hold_ms)
						max_ms = maxf(max_ms, hold_ms)
					changes += 1
					hold_ticks = 1
					prev_pose = pose
				else:
					hold_ticks += 1
			if hold_ticks > 0:
				var tail_ms := float(hold_ticks) * dt * 1000.0
				min_ms = minf(min_ms, tail_ms)
				max_ms = maxf(max_ms, tail_ms)
			counts[tick_hz] = changes
			var spread_ms := max_ms - min_ms
			print("CADENCE pilot_antics rate=%.0fHz tick=%dHz poses=%d hold_ms=[%.2f..%.2f] spread_ms=%.2f" % [
				rate, tick_hz, changes, min_ms, max_ms, spread_ms])
			if rate == 0.0:
				_t.eq("pilot smooth updates every tick at %d Hz" % tick_hz, changes, ticks)
			else:
				var expected := int(round(rate * WINDOW_S))
				_t.eq("pilot %.0f fps emits exact %d poses/s at %d Hz" % [rate, expected, tick_hz], changes, expected)
			if rate == 30.0:
				_t.check("pilot 30 fps has zero pulldown spread at %d Hz (%.2f ms)" % [tick_hz, spread_ms],
					spread_ms < 0.05, "min=%.2f max=%.2f" % [min_ms, max_ms])
		if rate > 0.0:
			_t.eq("pilot %.0f fps pose count invariant across 60/90/120 Hz" % rate,
				[counts[60], counts[90], counts[120]], [int(rate), int(rate), int(rate)])
	# Identical wall-time sampling across 60/90/120 Hz lands on identical quantized poses.
	for rate in [PilotAntics.STEP_24, PilotAntics.STEP_30]:
		var t_60 := (float(30) / 60.0) / PilotAntics.LENGTH
		var t_90 := (float(45) / 90.0) / PilotAntics.LENGTH
		var t_120 := (float(60) / 120.0) / PilotAntics.LENGTH
		var p60 := PilotAntics.pose_at("demolitions_caster", t_60, rate)
		var p90 := PilotAntics.pose_at("demolitions_caster", t_90, rate)
		var p120 := PilotAntics.pose_at("demolitions_caster", t_120, rate)
		_t.check("pilot %.0f fps matches across 60/90/120 Hz at t=0.5s" % rate,
			_pose_same(p60, p90) and _pose_same(p90, p120))


func _enemy_gait_hz() -> void:
	EnemyMotion.headless_idle = true
	EnemyMotion.motion_scale = 1.0
	var body := Node3D.new()
	root.add_child(body)
	var start_xf := body.global_transform
	var final_yaws := {}
	for rate in EnemyGait.STEP_RATES:
		final_yaws[rate] = {}
		var counts := {}
		for tick_hz in TICK_RATES:
			var gait := EnemyGait.new()
			gait.step_hz = rate
			var dt := 1.0 / float(tick_hz)
			var ticks := int(round(WINDOW_S * float(tick_hz)))
			var changes := 0
			var prev_turn := Transform3D()
			var prev_tilt := Transform3D()
			var has_prev := false
			var hold_ticks := 0
			var min_ms := INF
			var max_ms := 0.0
			for k in ticks:
				var aim_target := 1.4 * sin(float(k) * dt * TAU)
				gait.aim(aim_target)
				gait.step(dt, body, Vector3(0.0, 0.0, 3.8), 0.6)
				var changed := not has_prev or not prev_turn.is_equal_approx(gait.turn) or not prev_tilt.is_equal_approx(gait.tilt)
				if changed:
					if hold_ticks > 0:
						var hold_ms := float(hold_ticks) * dt * 1000.0
						min_ms = minf(min_ms, hold_ms)
						max_ms = maxf(max_ms, hold_ms)
					changes += 1
					hold_ticks = 1
					prev_turn = gait.turn
					prev_tilt = gait.tilt
					has_prev = true
				else:
					hold_ticks += 1
			if hold_ticks > 0:
				var tail_ms := float(hold_ticks) * dt * 1000.0
				min_ms = minf(min_ms, tail_ms)
				max_ms = maxf(max_ms, tail_ms)
			counts[tick_hz] = changes
			final_yaws[rate][tick_hz] = gait.yaw()
			var spread_ms := max_ms - min_ms
			print("CADENCE enemy_gait   rate=%.0fHz tick=%dHz poses=%d hold_ms=[%.2f..%.2f] spread_ms=%.2f yaw=%.4f" % [
				rate, tick_hz, changes, min_ms, max_ms, spread_ms, gait.yaw()])
			if rate == 0.0:
				_t.eq("enemy gait smooth updates every tick at %d Hz" % tick_hz, changes, ticks)
			else:
				var expected := int(round(rate * WINDOW_S))
				_t.eq("enemy gait %.0f fps emits exact %d poses/s at %d Hz" % [rate, expected, tick_hz], changes, expected)
			if rate == 30.0:
				_t.check("enemy gait 30 fps has zero pulldown spread at %d Hz (%.2f ms)" % [tick_hz, spread_ms],
					spread_ms < 0.05, "min=%.2f max=%.2f" % [min_ms, max_ms])
		if rate > 0.0:
			_t.eq("enemy gait %.0f fps pose count invariant across 60/90/120 Hz" % rate,
				[counts[60], counts[90], counts[120]], [int(rate), int(rate), int(rate)])
	# Continuous yaw tracking is never stepped or altered by presentation STEP_HZ.
	for tick_hz in TICK_RATES:
		var smooth_yaw: float = final_yaws[0.0][tick_hz]
		_t.near("enemy gait 24 fps keeps continuous yaw exact at %d Hz" % tick_hz, final_yaws[24.0][tick_hz], smooth_yaw, 0.0001)
		_t.near("enemy gait 30 fps keeps continuous yaw exact at %d Hz" % tick_hz, final_yaws[30.0][tick_hz], smooth_yaw, 0.0001)
	_t.check("enemy gait never mutates body transform", body.global_transform.is_equal_approx(start_xf))
	body.free()
	EnemyMotion.headless_idle = false


# A machine that turns under its held picture (enemy.gd _turn_body) must not carry it round between two
# poses: that was a shudder of 0.05 to 0.07 rad, thirty times a second.
func _held_heading() -> void:
	EnemyMotion.headless_idle = true
	for tick_hz: int in TICK_RATES:
		var body := Node3D.new()
		root.add_child(body)
		var gait := EnemyGait.new()
		var dt := 1.0 / float(tick_hz)
		var lowest := INF
		var highest := -INF
		for k: int in tick_hz:
			body.rotation.y = 2.8 * float(k) * dt - 1.0
			gait.aim(0.5)
			gait.step(dt, body, Vector3.ZERO, 0.6)
			if k * 2 > tick_hz:
				var ahead: Vector3 = (body.global_basis * gait.tilt.basis * gait.turn.basis).z
				lowest = minf(lowest, atan2(ahead.x, ahead.z))
				highest = maxf(highest, atan2(ahead.x, ahead.z))
		var _ok: bool = _t.check("a picture that looks one way stays there while its body turns at %d Hz" % tick_hz,
			highest - lowest < 0.002 and absf(lowest - 0.5) < 0.01, "%.4f to %.4f rad" % [lowest, highest])
		body.free()
	EnemyMotion.headless_idle = false


func _reduced_motion_bypass() -> void:
	EnemyMotion.headless_idle = true
	EnemyMotion.motion_scale = 1.0
	_t.eq("PilotAntics effective_step_hz returns 24 when motion enabled", PilotAntics.effective_step_hz(PilotAntics.STEP_24), 24.0)
	_t.eq("EnemyGait effective_step_hz returns 24 when motion enabled", EnemyGait.effective_step_hz(EnemyGait.STEP_24), 24.0)

	MotionPrefs.reduced_motion = true
	_t.eq("PilotAntics bypasses stepping under MotionPrefs.reduced_motion", PilotAntics.effective_step_hz(PilotAntics.STEP_24), 0.0)
	_t.eq("EnemyGait bypasses stepping under MotionPrefs.reduced_motion", EnemyGait.effective_step_hz(EnemyGait.STEP_24), 0.0)
	var sample_t := 0.37123
	_t.near("PilotAntics.step_time returns unquantized t under reduced_motion", PilotAntics.step_time(sample_t, 24.0), sample_t, 1e-6)

	var body := Node3D.new()
	root.add_child(body)
	var gait := EnemyGait.new()
	gait.step_hz = EnemyGait.STEP_24
	var dt := 1.0 / 90.0
	var changes := 0
	var prev_turn := Transform3D()
	var has_prev := false
	for k in 90:
		gait.aim(1.5 * sin(float(k) * dt * TAU))
		gait.step(dt, body, Vector3(0.0, 0.0, 3.8), 0.6)
		if not has_prev or not prev_turn.is_equal_approx(gait.turn):
			changes += 1
			prev_turn = gait.turn
			has_prev = true
	_t.eq("EnemyGait reduced_motion bypass updates turn smoothly on every 90 Hz tick (no holds)", changes, 90)
	body.free()

	MotionPrefs.reduced_motion = false
	_t.eq("PilotAntics resumes 30 Hz once reduced_motion clears", PilotAntics.effective_step_hz(PilotAntics.STEP_30), 30.0)
	_t.eq("EnemyGait resumes 30 Hz once reduced_motion clears", EnemyGait.effective_step_hz(EnemyGait.STEP_30), 30.0)


static func _pose_same(a: Dictionary, b: Dictionary) -> bool:
	return (a.at as Vector3).is_equal_approx(b.at) \
		and is_equal_approx(float(a.yaw), float(b.yaw)) \
		and is_equal_approx(float(a.pitch), float(b.pitch)) \
		and is_equal_approx(float(a.roll), float(b.roll)) \
		and is_equal_approx(float(a.spin), float(b.spin)) \
		and (a.shake as Vector3).is_equal_approx(b.shake)
