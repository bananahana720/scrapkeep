extends SceneTree

# PLANT --plant-sim-clock-fixed-hz -> [SimClock scales non-zero physics frames across 60, 90 and 120 Hz]
# PLANT --plant-fixed-dt -> [WorkTick, RunClock and BallState match across 60, 90 and 120 Hz]
# PLANT --plant-momentum-drop -> [DamageRule.shove and never_brake preserve rolling ball momentum]

const T := preload("res://tests/support/t.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const WorkTick := preload("res://src/core/work_tick.gd")
const RunClock := preload("res://src/build/run_clock.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")

const RATES: Array[int] = [60, 90, 120]
const PLANT_FIXED_HZ_INDEX: int = 1
const WORK_SEED: int = 7
const WORK_STAGE: int = 5
# 29.6 s sits midway between WorkTick turns 42 (29.30 s) and 43 (30.00 s) with exact step counts at 60/90/120 Hz.
const WORK_WINDOW_S: float = 29.6
const RUN_CLOCK_WINDOW_S: float = 50.0
const BALL_WINDOW_S: float = 0.1
const ROLL_SPEED_MPS: float = 14.0
const PUSH_MPS: float = 14.0
const LIFT_MPS: float = 9.0
const TURN_LIMIT_DEG: float = 16.7

var _t: T = T.new("clock_hz_matrix_contract_test")


class _FixedWorkTick extends WorkTick:
	var fixed_dt: float = 0.0

	func _init(dt: float) -> void:
		fixed_dt = dt

	func step(_delta: float, give_way: bool = false) -> void:
		super(fixed_dt, give_way)


class _FixedRunClock extends RunClock:
	var fixed_dt: float = 0.0

	func _init(dt: float) -> void:
		fixed_dt = dt

	func advance(_delta: float, run_time: float, in_stage: bool) -> void:
		super(fixed_dt, run_time, in_stage)


class _FixedBallState extends BallState:
	var fixed_dt: float = 0.0

	func _init(dt: float) -> void:
		fixed_dt = dt

	func tick_timers(_delta: float) -> void:
		super(fixed_dt)

	func swing_on_rope(swings: bool, _delta: float) -> void:
		super(swings, fixed_dt)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var orig_hz: int = Engine.physics_ticks_per_second
	ChallengeDials.reset()

	_check_sim_clock_reset()
	await _check_sim_clock_scaling()
	_check_dt_stepped_modules()
	_check_momentum_rules()

	Engine.physics_ticks_per_second = orig_hz
	SimClock.reset_for_tests()
	ChallengeDials.reset()
	quit(_t.verdict())


func _check_sim_clock_reset() -> void:
	SimClock.ticks = true
	SimClock.movie_input = true
	SimClock.reset_for_tests()
	var _ok: bool = _t.check("SimClock.reset_for_tests clears ticks and movie_input",
		(not SimClock.ticks) and (not SimClock.movie_input),
		"ticks=%s movie_input=%s" % [str(SimClock.ticks), str(SimClock.movie_input)],
	)


func _check_sim_clock_scaling() -> void:
	var fixed_hz_plant: bool = T.plant_active("--plant-sim-clock-fixed-hz")
	var live_ok: bool = true
	var live_notes: Array[String] = []

	for hz: int in RATES:
		var step_frames: int = int(floor(float(hz) / 10.0))
		Engine.physics_ticks_per_second = RATES[PLANT_FIXED_HZ_INDEX] if fixed_hz_plant else hz
		SimClock.ticks = true
		SimClock.movie_input = true
		var f_before: int = Engine.get_physics_frames()
		var ms_before: int = SimClock.msec()
		var us_before: int = SimClock.device_usec()
		for _step: int in step_frames:
			await physics_frame
		var f_after: int = Engine.get_physics_frames()
		var ms_after: int = SimClock.msec()
		var disp_after: int = SimClock.display_msec()
		var us_after: int = SimClock.device_usec()

		var want_ms_before: int = _expected_ms(f_before, hz)
		var want_ms_after: int = _expected_ms(f_after, hz)
		var want_us_before: int = _expected_us(f_before, hz)
		var want_us_after: int = _expected_us(f_after, hz)
		var rate_ok: bool = (
			(f_after >= f_before + step_frames)
			and (ms_after == want_ms_after)
			and (disp_after == ms_after)
			and (us_after == want_us_after)
			and (ms_after > ms_before)
			and (us_after > us_before)
			and ((ms_after - ms_before) == (want_ms_after - want_ms_before))
			and ((us_after - us_before) == (want_us_after - want_us_before))
		)
		if not rate_ok:
			live_ok = false
		live_notes.append(
			"%dHz:df=%d,dms=%d(want=%d)" % [hz, f_after - f_before, ms_after - ms_before, want_ms_after - want_ms_before]
		)

	var frames: int = Engine.get_physics_frames()
	var ms_by_hz: Dictionary = {}
	var us_by_hz: Dictionary = {}
	var same_frame_ok: bool = frames >= 27

	for hz: int in RATES:
		Engine.physics_ticks_per_second = RATES[PLANT_FIXED_HZ_INDEX] if fixed_hz_plant else hz
		SimClock.ticks = true
		SimClock.movie_input = false
		var tick_only_ms: int = SimClock.msec()

		SimClock.ticks = false
		SimClock.movie_input = true
		var movie_ms: int = SimClock.msec()
		var disp_ms: int = SimClock.display_msec()
		var dev_us: int = SimClock.device_usec()

		var want_ms: int = _expected_ms(frames, hz)
		var want_us: int = _expected_us(frames, hz)
		if (
			(tick_only_ms != want_ms)
			or (movie_ms != want_ms)
			or (disp_ms != want_ms)
			or (dev_us != want_us)
		):
			same_frame_ok = false
		ms_by_hz[hz] = movie_ms
		us_by_hz[hz] = dev_us

	var ms_60: int = int(ms_by_hz[RATES[0]])
	var ms_90: int = int(ms_by_hz[RATES[1]])
	var ms_120: int = int(ms_by_hz[RATES[2]])
	var us_60: int = int(us_by_hz[RATES[0]])
	var us_90: int = int(us_by_hz[RATES[1]])
	var us_120: int = int(us_by_hz[RATES[2]])
	var ordered_ok: bool = (
		(ms_60 > ms_90) and (ms_90 > ms_120) and (ms_120 > 0)
		and (us_60 > us_90) and (us_90 > us_120) and (us_120 > 0)
	)
	var _ok: bool = _t.check("SimClock scales non-zero physics frames across 60, 90 and 120 Hz",
		live_ok and same_frame_ok and ordered_ok,
		"frames=%d ms=[%d,%d,%d] us=[%d,%d,%d] live=[%s]" % [
			frames, ms_60, ms_90, ms_120, us_60, us_90, us_120, "; ".join(live_notes),
		],
	)


func _check_dt_stepped_modules() -> void:
	var fixed_dt_plant: bool = T.plant_active("--plant-fixed-dt")
	var fixed_dt: float = 1.0 / float(RATES[PLANT_FIXED_HZ_INDEX])

	var base_turns: Array = []
	var base_times: Array[float] = []
	var base_holds: Array[int] = []
	var work_min: float = INF
	var work_max: float = -INF
	var max_tick_drift_s: float = 0.0
	var work_seq_ok: bool = true

	var stage_min: float = INF
	var stage_max: float = -INF
	var frac_min: float = INF
	var frac_max: float = -INF
	var tier_ok: bool = true

	var coyote_min: float = INF
	var coyote_max: float = -INF
	var cooldown_min: float = INF
	var cooldown_max: float = -INF
	var swing_min: float = INF
	var swing_max: float = -INF

	for hz: int in RATES:
		var dt: float = 1.0 / float(hz)

		var tick: WorkTick = _FixedWorkTick.new(fixed_dt) if fixed_dt_plant else WorkTick.new()
		tick.start(WORK_SEED, WORK_STAGE)
		var turns: Array = []
		var times: Array[float] = []
		var holds: Array[int] = []
		var now_box: Array[float] = [0.0]
		var on_struck: Callable = func(turn: int, late: bool) -> void:
			turns.append([turn, late])
			times.append(now_box[0])
		var on_held: Callable = func(turn: int) -> void:
			holds.append(turn)
		var _e1: int = tick.struck.connect(on_struck)
		var _e2: int = tick.held.connect(on_held)
		var work_steps: int = int(round(WORK_WINDOW_S * float(hz)))
		for _step: int in work_steps:
			now_box[0] += dt
			tick.step(dt)
		tick.struck.disconnect(on_struck)
		tick.held.disconnect(on_held)

		var final_work: float = tick.work()
		work_min = minf(work_min, final_work)
		work_max = maxf(work_max, final_work)
		if base_turns.is_empty():
			base_turns = turns
			base_times = times
			base_holds = holds
		else:
			if turns != base_turns or holds != base_holds:
				work_seq_ok = false
			var pair_count: int = mini(times.size(), base_times.size())
			for idx: int in pair_count:
				max_tick_drift_s = maxf(max_tick_drift_s, absf(times[idx] - base_times[idx]))

		var clock: RunClock = _FixedRunClock.new(fixed_dt) if fixed_dt_plant else RunClock.new()
		clock.begin_run({})
		var run_steps: int = int(round(RUN_CLOCK_WINDOW_S * float(hz)))
		var run_elapsed: float = 0.0
		for _step: int in run_steps:
			run_elapsed += dt
			clock.advance(dt, run_elapsed, true)
		if clock.difficulty_tier() != 1:
			tier_ok = false
		stage_min = minf(stage_min, clock.stage_seconds)
		stage_max = maxf(stage_max, clock.stage_seconds)
		frac_min = minf(frac_min, clock.difficulty_fraction())
		frac_max = maxf(frac_max, clock.difficulty_fraction())

		var ball: BallState = _FixedBallState.new(fixed_dt) if fixed_dt_plant else BallState.new()
		ball.coyote = 0.6
		ball.boost_cooldown = 1.0
		ball.swing = 0.0
		var ball_steps: int = int(round(BALL_WINDOW_S * float(hz)))
		for _step: int in ball_steps:
			ball.tick_timers(dt)
			ball.swing_on_rope(true, dt)
		coyote_min = minf(coyote_min, ball.coyote)
		coyote_max = maxf(coyote_max, ball.coyote)
		cooldown_min = minf(cooldown_min, ball.boost_cooldown)
		cooldown_max = maxf(cooldown_max, ball.boost_cooldown)
		swing_min = minf(swing_min, ball.swing)
		swing_max = maxf(swing_max, ball.swing)

	var one_slow_step: float = 1.01 / float(RATES[0])
	var work_ok: bool = (
		work_seq_ok
		and (base_turns.size() > 40)
		and (base_holds.size() >= 1)
		and (max_tick_drift_s <= one_slow_step)
		and ((work_max - work_min) <= 0.01)
	)
	var run_clock_ok: bool = (
		tier_ok
		and (absf(stage_min - RUN_CLOCK_WINDOW_S) <= 0.001)
		and (absf(stage_max - RUN_CLOCK_WINDOW_S) <= 0.001)
		and ((frac_max - frac_min) <= 0.0005)
	)
	var ball_ok: bool = (
		(absf(coyote_min - 0.5) <= 0.001)
		and (absf(coyote_max - 0.5) <= 0.001)
		and (absf(cooldown_min - 0.9) <= 0.001)
		and (absf(cooldown_max - 0.9) <= 0.001)
		and ((swing_max - swing_min) <= 0.001)
		and (absf(swing_min - (BALL_WINDOW_S / BallState.SWING_FADE_S)) <= 0.001)
	)
	var _ok: bool = _t.check("WorkTick, RunClock and BallState match across 60, 90 and 120 Hz",
		work_ok and run_clock_ok and ball_ok,
		"work=[%.3f..%.3f] drift=%.4fs turns=%d holds=%d stage=[%.3f..%.3f] coyote=[%.4f..%.4f] swing=[%.4f..%.4f]" % [
			work_min, work_max, max_tick_drift_s, base_turns.size(), base_holds.size(),
			stage_min, stage_max, coyote_min, coyote_max, swing_min, swing_max,
		],
	)


func _check_momentum_rules() -> void:
	var velocity := Vector3(ROLL_SPEED_MPS, 0.0, 0.0)
	var least_ratio: float = INF
	var most_turn: float = 0.0
	var most_lift: float = 0.0
	for side: int in 8:
		var push: Vector3 = Vector3(PUSH_MPS, 0.0, 0.0).rotated(Vector3.UP, TAU * float(side) / 8.0) + Vector3.UP * LIFT_MPS
		var applied: Vector3 = push if T.plant_active("--plant-momentum-drop") else DamageRule.shove(velocity, push)
		var after: Vector3 = velocity + applied
		var flat := Vector3(after.x, 0.0, after.z)
		least_ratio = minf(least_ratio, flat.length() / ROLL_SPEED_MPS)
		most_turn = maxf(most_turn, rad_to_deg(flat.angle_to(velocity)))
		most_lift = maxf(most_lift, after.y)

	var braking_force := Vector3(-12.0, 1.5, 5.0)
	var filtered: Vector3 = DamageRule.never_brake(braking_force, velocity)
	var never_brake_ok: bool = (
		(filtered.x >= -0.0001)
		and is_equal_approx(filtered.y, braking_force.y)
		and is_equal_approx(filtered.z, braking_force.z)
	)
	var shove_ok: bool = (
		(least_ratio >= 0.9999)
		and (most_turn <= TURN_LIMIT_DEG)
		and (most_lift <= DamageRule.KEEP_LIFT + 0.001)
	)
	var _ok: bool = _t.check("DamageRule.shove and never_brake preserve rolling ball momentum",
		shove_ok and never_brake_ok,
		"ratio_min=%.4f turn_max=%.2f lift_max=%.3f filtered=%s" % [least_ratio, most_turn, most_lift, str(filtered)],
	)


static func _expected_ms(frames: int, hz: int) -> int:
	return int(floor(float(frames * 1000) / float(hz)))


static func _expected_us(frames: int, hz: int) -> int:
	return int(floor(float(frames * 1000000) / float(hz)))
