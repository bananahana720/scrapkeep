# smoke: solo timeout=360s (about 70 ball lanes on the real dam at wall pace, about 220 s alone)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const SNAG_S := 0.2
const SNAG_FROM := 0.5
const BACK_M := 1.0
const KS := [0.75, 1.0, 1.5]
const FOOT := Rect2(141.0, 471.0, 13.0, 80.0)
const TOP_Z := Vector2(487.0, 539.0)
const TOP_Y := 0.4
const RIDE_X := 145.0
const END_X := 150.0
const WALL_X := 145.0
const WALL_Z := Vector2(484.0, 546.0)

var _t := T.new("pump_yard_shelf_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _boot() -> void:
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


func _run() -> void:
	seed(1)
	StageLocks.active = false
	await _boot()
	var planted: Dictionary = await _roll(Vector2(140.0, 460.0), _dir(90.0), 1.0, 40.0)
	_t.check("planted: a ball pushed into the powerhouse's north face reads as a snag", planted["snag"] != "", str(planted))
	for k in [1.0, 1.5]:
		var south: Dictionary = await _roll(Vector2(RIDE_X, 462.0), _dir(90.0), k, 94.0, true)
		_t.check("ride south along x %d at %.2f x: no snag, rides the top, rolls off onto the floor at z 556" % [RIDE_X, k],
			south["snag"] == "" and south["back"] == "" and south["passed"] and south["top_share"] >= 0.9, str(south))
	var north: Dictionary = await _roll(Vector2(RIDE_X, 556.0), _dir(270.0), 1.0, 90.0, true)
	_t.check("ride north along x %d at 1.00 x: no snag, rides the top, rolls off onto the floor at z 466" % RIDE_X,
		north["snag"] == "" and north["back"] == "" and north["passed"] and north["top_share"] >= 0.9, str(north))
	for z in [490.0, 502.0, 515.0, 528.0, 541.0]:
		for k in KS:
			_lane("roof edge east at z %d" % z, await _roll(Vector2(134.0, z), _dir(0.0), k, 28.0), k, false)
	var c := FOOT.get_center()
	for lane in [[0.0, [0.75, 1.5]], [30.0, [1.0]], [-30.0, [1.0]], [60.0, [0.75, 1.0]], [-60.0, [0.75, 1.0]]]:
		for k in lane[1]:
			_lane("east side at z %d, %+d deg" % [c.y, lane[0]], await _cross(Vector2(FOOT.end.x, c.y), _dir(180.0 + lane[0]), k), k,
				absf(lane[0]) >= 60.0)
	for lane in [[0.0, [0.75, 1.5]], [30.0, [1.0]], [-60.0, [0.75, 1.0]]]:
		for k in lane[1]:
			var run_m := 30.0 if k < 1.0 and lane[0] == 0.0 else 0.0
			var off_n: float = -absf(lane[0])
			var into_north: Dictionary = await _cross(Vector2(END_X, FOOT.position.y), _dir(90.0 + off_n), k, run_m)
			_lane("north end at x %d, %+d deg" % [END_X, off_n], into_north, k, false)
			var into_south: Dictionary = await _cross(Vector2(END_X, FOOT.end.y), _dir(270.0 - lane[0]), k, run_m)
			_lane("south end at x %d, %+d deg" % [END_X, -lane[0]], into_south, k, false)
	for k in KS:
		_lane("north-east corner diagonal", await _cross(Vector2(FOOT.end.x, WALL_Z.x - 1.0), _dir(135.0), k), k, true)
		_lane("south-east corner diagonal", await _cross(Vector2(FOOT.end.x, FOOT.end.y), _dir(225.0), k), k, true)
	for k in [0.75, 1.0]:
		_lane("along the north ramp eastward, z 477", await _cross(Vector2(FOOT.position.x, 477.0), _dir(0.0), k, 24.0), k, false)
		_lane("along the south ramp eastward, z 548", await _cross(Vector2(FOOT.position.x, 548.0), _dir(0.0), k, 24.0), k, false)
	for x in [FOOT.end.x - 2.0, FOOT.end.x + 2.0]:
		_lane("along the east side southward, x %d" % x, await _cross(Vector2(x, FOOT.position.y), _dir(90.0), 1.0, 40.0), 1.0, false)
		_lane("along the east side northward, x %d" % x, await _cross(Vector2(x, FOOT.end.y), _dir(270.0), 1.0, 40.0), 1.0, false)
	_lane("wall graze southward, 8 deg into the wall", await _roll(Vector2(148.0, 480.0), _dir(98.0), 1.0, 60.0), 1.0, false)
	_lane("wall graze northward, 8 deg into the wall", await _roll(Vector2(148.0, 552.0), _dir(262.0), 1.0, 60.0), 1.0, false)
	for lane in [[Vector2(148.0, 480.0), 135.0, 26.0], [Vector2(156.0, 476.0), 135.0, 32.0], [Vector2(152.0, 479.0), 135.0, 28.0],
			[Vector2(148.0, 548.0), 225.0, 26.0], [Vector2(156.0, 556.0), 225.0, 32.0], [Vector2(152.0, 553.0), 225.0, 28.0]]:
		var r: Dictionary = await _roll(lane[0], _dir(lane[1]), 0.75, lane[2], false, 12.0)
		_t.check("wall slide from %s heading %d at 0.75 x: no snag or turn-back, still rolling %d m on" % [lane[0], lane[1], lane[2]],
			r["snag"] == "" and r["back"] == "" and r["passed"], str(r))
	var corner: Dictionary = await _roll(Vector2(152.0, 552.0), _dir(225.0), 1.0, 30.0)
	_t.check("diagonal into the wall's south-east corner from (152, 552) at 1.00 x: no snag, rolls 30 m on",
		corner["snag"] == "" and corner["back"] == "" and corner["passed"], str(corner))
	for k in [1.0, 1.2]:
		for lane in [[Vector2(146.0, 436.0), 19.0], [Vector2(149.0, 436.0), 10.0]]:
			var r: Dictionary = await _roll(lane[0], _dir(90.0 - lane[1]), k, 44.0)
			_t.check("yard lane from %s heading %d deg east of south at %.2f x: no snag" % [lane[0], lane[1], k], r["snag"] == "", str(r))
	StageLocks.active = true
	quit(_t.verdict())


func _lane(name: String, r: Dictionary, k: float, wall_clean: bool) -> void:
	var ok: bool = r["snag"] == "" and r["back"] == "" and (k < 1.0 or r["passed"]) and (not wall_clean or r["wall_snag"] == "")
	_t.check("%s at %.2f x: no snag, no turn-back%s%s" % [name, k, "" if k < 1.0 else ", reaches the far side",
		", no snag on the wall" if wall_clean else ""], ok, str(r))


func _dir(deg: float) -> Vector2:
	return Vector2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)))


func _cross(entry: Vector2, dir: Vector2, k: float, run_m := 0.0) -> Dictionary:
	var start := entry - dir * 6.0
	if run_m > 0.0:
		return await _roll(start, dir, k, run_m)
	var far := FOOT.grow(4.0)
	var p := entry
	while far.has_point(p + dir * 0.5):
		p += dir * 0.5
		if p.x < WALL_X and p.y > WALL_Z.x and p.y < WALL_Z.y:
			return await _roll(start, dir, k, -1.0)
	return await _roll(start, dir, k, (p - start).length())


func _roll(at: Vector2, dir: Vector2, k: float, run_m: float, top := false, limit_s := 0.0) -> Dictionary:
	var cruise: float = _game.player.tuning.tier_cruise()
	for i in 18:
		_game.player.set_velocity_now(Vector3.ZERO, "probe")
		_game.player.body().global_position = _game.ctx.terrain.drop_point(at.x, at.y, 1.0)
		await physics_frame
	_game.player.body().global_position = _game.ctx.terrain.drop_point(at.x, at.y, 1.0)
	_game.player.set_velocity_now(Vector3(dir.x, 0.0, dir.y) * cruise * k, "probe")
	var tick_s := 1.0 / float(Engine.physics_ticks_per_second)
	var span := maxi(1, roundi(SNAG_S / tick_s))
	var hist: Array[float] = []
	var snag := ""
	var back := ""
	var wall_snag := ""
	var worst := Vector2.ZERO
	var worst_ratio := INF
	var start := at.dot(dir)
	var wall_bound := run_m < 0.0
	var goal := INF if wall_bound else start + run_m
	var reach := -INF
	var slow := INF
	var rest_s := 0.0
	var t_wall := -1.0
	var near := false
	var top_n := 0
	var top_on := 0
	var t := 0.0
	var limit := limit_s if limit_s > 0.0 else (60.0 if wall_bound else run_m) / (cruise * k) * 2.5 + 1.0
	while t < limit:
		await physics_frame
		t += tick_s
		var ball: Vector3 = _game.player.ball_position()
		var v: Vector3 = _game.player.state.velocity
		var flat := Vector2(v.x, v.z).length()
		if t > 0.1:
			slow = minf(slow, flat)
		if top and ball.z >= TOP_Z.x and ball.z <= TOP_Z.y:
			top_n += 1
			if _game.ctx.terrain.height(ball.x, ball.z) >= TOP_Y:
				top_on += 1
		hist.append(flat)
		if hist.size() > span + 1:
			hist.pop_front()
		if hist.size() == span + 1 and hist[0] >= SNAG_FROM * cruise:
			if flat / hist[0] < worst_ratio:
				worst_ratio = flat / hist[0]
				worst = Vector2(hist[0], flat)
			if flat <= 0.5 * hist[0]:
				var at_s := "(%.1f, %.1f, %.1f) %.2f -> %.2f x" % [ball.x, ball.y, ball.z, hist[0] / cruise, flat / cruise]
				if t_wall >= 0.0:
					if wall_snag == "":
						wall_snag = at_s
				elif snag == "":
					snag = at_s
		if wall_bound and t_wall < 0.0 and ball.x <= WALL_X and ball.z > WALL_Z.x and ball.z < WALL_Z.y:
			t_wall = t
		if t_wall >= 0.0 and t > t_wall + 0.4:
			break
		var here := Vector2(ball.x, ball.z).dot(dir)
		reach = maxf(reach, here)
		if reach >= goal:
			break
		if here < reach - BACK_M and t_wall < 0.0:
			back = "(%.1f, %.1f, %.1f) after a run of %.1f" % [ball.x, ball.y, ball.z, reach - start]
			break
		rest_s = rest_s + tick_s if flat < 0.05 * cruise else 0.0
		if rest_s > 0.5:
			break
		var near_now := FOOT.grow(10.0).has_point(Vector2(ball.x, ball.z))
		if near and not near_now and not top:
			break
		near = near or near_now
	var out := {"snag": snag, "back": back, "wall_snag": wall_snag, "passed": reach >= goal or t_wall >= 0.0,
		"run": snappedf(reach - start, 0.1), "slowest_x": snappedf(slow / cruise, 0.01),
		"worst": "%.2f -> %.2f x" % [worst.x / cruise, worst.y / cruise], "t": snappedf(t, 0.1),
		"end": _game.player.ball_position().snapped(Vector3.ONE * 0.1)}
	if top:
		out["top_share"] = snappedf(float(top_on) / maxf(top_n, 1.0), 0.01)
	return out
