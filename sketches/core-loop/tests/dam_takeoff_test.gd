extends SceneTree
# smoke: timeout=300s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const SNAG_S := 0.2
const SNAG_FROM := 0.5
const BACK_M := 1.0
const RIDE_S := 8.0
const RAMP := Vector2(-151.0, 185.0)
const CATCH_X := [-154.0, -151.0, -148.0]
const CATCH_KS := [0.6, 0.75, 0.9, 1.0, 1.5, 2.0]
const BACK_X := [-153.0, -151.0, -149.0]

var _t := T.new("dam_takeoff_test")
var _game
var _rode := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 120:
		await physics_frame
	_game.ctx.calm = true
	_game.run.set_max_hp(99999.0)

	var planted: Dictionary = await _roll(Vector2(-151.0, 170.0), Vector2(0.0, -1.0), 1.0, -150.0)
	_t.check("planted: a ball pushed north into the crest's north wall reads as a snag", planted["snag"] != "", str(planted))

	for x in CATCH_X:
		for k in CATCH_KS:
			var r: Dictionary = await _roll(Vector2(x, 166.0), Vector2(0.0, 1.0), k, 430.0)
			_t.check("catch: pushed south over the takeoff at x %d, %.2f x: the zip takes it" % [x, k], r["zip"], str(r))

	for k in [0.9, 1.25]:
		for x in BACK_X if k < 1.0 else [-151.0]:
			for off in [0.0, 30.0, -30.0]:
				var dir := Vector2(0.0, -1.0).rotated(deg_to_rad(off))
				var at := Vector2(x, 190.0) - dir * 4.0
				_clean("back: up the face over the lip at x %d, %d deg off north" % [x, off], await _roll(at, dir, k, at.dot(dir) + 14.0), k)

	for k in [0.75, 1.5]:
		for off in [30.0, -30.0, 60.0, -60.0]:
			var dir := Vector2(0.0, 1.0).rotated(deg_to_rad(off))
			var at := RAMP - dir * 14.0
			_clean("approach: south at the slot, %d deg off its line" % off, await _roll(at, dir, k, RAMP.dot(dir) + 10.0), k)
	for z in [183.0, 186.0]:
		_clean("side: west to east across the slot at z %d" % z, await _roll(Vector2(-162.0, z), Vector2(1.0, 0.0), 0.75, -140.0), 0.75)
		_clean("side: east to west across the slot at z %d" % z, await _roll(Vector2(-140.0, z), Vector2(-1.0, 0.0), 0.75, 162.0), 0.75)
	for corner in [Vector2(-156.0, 182.0), Vector2(-146.0, 182.0)]:
		var dir: Vector2 = (RAMP - corner).sign().normalized()
		var at: Vector2 = corner - dir * 14.0
		_clean("corner: diagonally in at %s" % corner, await _roll(at, dir, 1.0, corner.dot(dir) + 20.0), 1.0)

	for k in [0.75, 1.5]:
		for z in [186.0, 189.0]:
			for d in [1.0, -1.0]:
				var r: Dictionary = await _roll(Vector2(-151.0 - 12.0 * d, z), Vector2(d, 0.0), k, -151.0 * d + 12.0)
				_t.check("crest: along the crest top at z %d heading %s, %.2f x: no snag, not taken by the zip" % [z, _heading(d), k],
					r["snag"] == "" and not r["zip"], str(r))

	for lane in [[-180.0, 225.0], [-176.0, 225.0], [-124.0, 135.0], [-120.0, 135.0]]:
		var dir := Vector2(0.0, 1.0).rotated(deg_to_rad(lane[1]))
		var at := Vector2(lane[0], 165.0)
		_clean("drift: across the crest from (%d, 165) heading %d" % [lane[0], lane[1]], await _roll(at, dir, 0.75, at.dot(dir) + 20.0), 0.75)

	for z in [190.0, 194.0, 198.0, 202.0]:
		for d in [1.0, -1.0]:
			var r: Dictionary = await _roll(Vector2(-151.0 - 12.0 * d, z), Vector2(d, 0.0), 1.0, -151.0 * d + 12.0)
			var in_band: bool = z > 191.0 and z < 199.0
			_t.check("face: across the dam face at z %d heading %s, 1.00 x: no snag%s" % [z, _heading(d), ", the zip may take it" if in_band else ", not taken by the zip"],
				r["snag"] == "" and (in_band or not r["zip"]), str(r))

	_game.queue_free()
	for i in 3:
		await process_frame
	StageLocks.active = true
	quit(_t.verdict())


func _heading(d: float) -> String:
	return "east" if d > 0.0 else "west"


func _clean(name: String, r: Dictionary, k: float) -> void:
	_t.check("%s, %.2f x: no snag, no turn-back" % [name, k], r["snag"] == "" and r["back"] == "", str(r))


func _roll(at: Vector2, dir: Vector2, k: float, goal: float) -> Dictionary:
	var cruise: float = _game.player.tuning.tier_cruise()
	var hold := 2
	if _game.world.ride != null or _rode:
		_game.world.ride = null
		hold = 100
	for i in hold:
		_game.player.set_velocity_now(Vector3.ZERO, "probe")
		_game.player.body().global_position = _game.ctx.terrain.drop_point(at.x, at.y, 1.0)
		await physics_frame
	_rode = false
	_game.player.body().global_position = _game.ctx.terrain.drop_point(at.x, at.y, 1.0)
	_game.player.set_velocity_now(Vector3(dir.x, 0.0, dir.y) * cruise * k, "probe")
	var tick_s := 1.0 / float(Engine.physics_ticks_per_second)
	var span := maxi(1, roundi(SNAG_S / tick_s))
	var hist: Array[float] = []
	var snag := ""
	var back := ""
	var zip_at := ""
	var reach := -INF
	var slow := INF
	var rest_s := 0.0
	var t := 0.0
	while t < RIDE_S:
		await physics_frame
		t += tick_s
		var ball: Vector3 = _game.player.ball_position()
		var v: Vector3 = _game.player.state.velocity
		var flat := Vector2(v.x, v.z).length()
		if _game.world.ride != null:
			_rode = true
			zip_at = str(ball.snapped(Vector3.ONE * 0.1))
			break
		if t > 0.1:
			slow = minf(slow, flat)
		hist.append(flat)
		if hist.size() > span + 1:
			hist.pop_front()
		if hist.size() == span + 1 and hist[0] >= SNAG_FROM * cruise and snag == "" and flat <= 0.5 * hist[0]:
			snag = "(%.1f, %.1f, %.1f) %.2f -> %.2f x" % [ball.x, ball.y, ball.z, hist[0] / cruise, flat / cruise]
		var here := Vector2(ball.x, ball.z).dot(dir)
		reach = maxf(reach, here)
		if reach >= goal:
			break
		if here < reach - BACK_M:
			back = "(%.1f, %.1f, %.1f) after reach %.1f" % [ball.x, ball.y, ball.z, reach]
			break
		rest_s = rest_s + tick_s if flat < 0.05 * cruise else 0.0
		if rest_s > 0.5:
			break
	return {"snag": snag, "back": back, "zip": _rode, "zip_at": zip_at, "passed": reach >= goal, "reach": snappedf(reach, 0.1),
		"slowest_x": snappedf(slow / cruise, 0.01), "end": _game.player.ball_position().snapped(Vector3.ONE * 0.1)}
