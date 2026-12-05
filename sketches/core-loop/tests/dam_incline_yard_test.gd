extends SceneTree
# smoke: timeout=300s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const FOOT_Z := 420.0
const RIDE_S := 5.0
const FOOT_MIN_X := 1.9
const SNAG_TICKS := 18

var _t := T.new("dam_incline_yard_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	_rule()
	for x in [-30.0, 0.0]:
		await _ride(x)
	StageLocks.active = false
	for x in [-30.0, 0.0, 30.0]:
		await _ride_free(x)
	StageLocks.active = true
	quit(_t.verdict())


func _rule() -> void:
	var within := float(LockRows.row("park_dam")["lock"]["within_m"])
	var slope := cos(deg_to_rad(23.0))
	_t.check("level ground in the circle arms", StageLocks.lock_arms(true, 1.0, within - 1.0, within))
	_t.check("the incline in the outer circle does not arm", not StageLocks.lock_arms(true, slope, within - 1.0, within))
	_t.check("the incline in the inner share arms",
		StageLocks.lock_arms(true, slope, within * StageLocks.LOCK_ANY_SLOPE_SHARE - 1.0, within))
	_t.check("a gripped wall in the inner share arms",
		StageLocks.lock_arms(true, 0.1, within * StageLocks.LOCK_ANY_SLOPE_SHARE - 1.0, within))
	_t.check("airborne never arms", not StageLocks.lock_arms(false, 1.0, 10.0, within))
	_t.check("outside the circle never arms", not StageLocks.lock_arms(true, 1.0, within + 1.0, within))
	var beacon := Vector2(0.0, 575.0)
	for x in [-50.0, 0.0, 50.0]:
		_t.check("the inner share starts past the incline foot at x %d" % x,
			beacon.distance_to(Vector2(x, FOOT_Z)) > within * StageLocks.LOCK_ANY_SLOPE_SHARE)


func _ride(x: float) -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 120:
		await physics_frame
	game.ctx.calm = true
	game.run.set_max_hp(99999.0)
	var locks = game.flow.gate
	_t.eq("x %d: the yard is armed before the ride" % x, locks.lock_state, "armed")
	var cruise: float = game.player.tuning.tier_cruise()
	game.player.body().global_position = game.ctx.terrain.drop_point(x, 330.0, 1.0)
	game.player.set_velocity_now(Vector3(0.0, 0.0, cruise), "probe")
	var turned_at := INF
	var foot_min := INF
	var foot_n := 0
	var locked_at := INF
	var t := 0.0
	while t < RIDE_S:
		await physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		var ball: Vector3 = game.player.ball_position()
		if locked_at == INF and locks.lock_state == "locked":
			locked_at = ball.z
		if ball.z < FOOT_Z + 6.0 and game.player.state.velocity.z < 0.0 and turned_at == INF and t > 0.2:
			turned_at = ball.z
		if ball.z >= FOOT_Z - 2.0 and ball.z <= FOOT_Z + 6.0:
			foot_min = minf(foot_min, Vector2(game.player.state.velocity.x, game.player.state.velocity.z).length())
			foot_n += 1
		if ball.z > FOOT_Z + 6.0:
			break
	_t.check("x %d: the ball never turns back up the incline" % x, turned_at == INF, "turned at z %.1f" % turned_at)
	_t.check("x %d: the foot window was sampled" % x, foot_n > 0, "%d ticks" % foot_n)
	_t.check("x %d: its slowest speed through the foot stays at %.1f x cruise" % [x, FOOT_MIN_X], foot_min >= FOOT_MIN_X * cruise,
		"min %.2f x cruise over %d ticks" % [foot_min / cruise, foot_n])
	_t.check("x %d: the yard shuts past the foot, before the ride leaves it" % x, locked_at >= FOOT_Z and locked_at < INF,
		"locked at z %.1f" % locked_at)
	if locks.lock_state == "locked":
		var c: Vector3 = locks.lock_centre
		var rise: float = absf(game.ctx.terrain.height(c.x, c.z + 4.0) - game.ctx.terrain.height(c.x, c.z - 4.0)) / 8.0
		_t.check("x %d: the yard's centre is on level ground" % x, rise < 0.2, "grade %.2f at z %.1f" % [rise, c.z])
	game.queue_free()
	for i in 3:
		await process_frame


func _ride_free(x: float) -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 120:
		await physics_frame
	game.ctx.calm = true
	game.run.set_max_hp(99999.0)
	var cruise: float = game.player.tuning.tier_cruise()
	game.player.body().global_position = game.ctx.terrain.drop_point(x, 330.0, 1.0)
	game.player.set_velocity_now(Vector3(0.0, 0.0, cruise), "probe")
	var hist: Array[float] = []
	var snag_at := INF
	var turned_at := INF
	var win_min := INF
	var win_n := 0
	var prev_z := -INF
	var ticks := 0
	var t := 0.0
	while t < RIDE_S:
		await physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		ticks += 1
		var ball: Vector3 = game.player.ball_position()
		var v: Vector3 = game.player.state.velocity
		var flat := Vector2(v.x, v.z).length()
		hist.append(flat)
		if hist.size() > SNAG_TICKS + 1:
			hist.pop_front()
		if hist.size() == SNAG_TICKS + 1 and snag_at == INF and hist[0] > cruise and flat <= 0.5 * hist[0]:
			snag_at = ball.z
		if ticks > SNAG_TICKS and ball.z < prev_z - 0.001 and turned_at == INF:
			turned_at = ball.z
		prev_z = ball.z
		if ball.z >= 400.0 and ball.z <= 430.0:
			win_min = minf(win_min, flat)
			win_n += 1
		if ball.z > 430.0:
			break
	_t.check("x %d free: the window z 400 to 430 was sampled" % x, win_n > 0, "%d ticks" % win_n)
	_t.check("x %d free: no half-speed loss within 0.2 s" % x, snag_at == INF, "snag at z %.1f" % snag_at)
	_t.check("x %d free: the ball never turns back" % x, turned_at == INF, "turned at z %.1f" % turned_at)
	_t.check("x %d free: its slowest speed through z 400 to 430 stays at %.1f x cruise" % [x, FOOT_MIN_X],
		win_min >= FOOT_MIN_X * cruise, "min %.2f x cruise over %d ticks" % [win_min / cruise, win_n])
	game.queue_free()
	for i in 3:
		await process_frame
