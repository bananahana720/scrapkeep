extends SceneTree

# Whoever is freed from a cage (freed_run.gd) is seen by the rolling ball: flung ahead of it, on the side with room,
# long enough to do their one thing, never on its line, and gone afterwards.

const T := preload("res://tests/support/t.gd")
const FreedRun := preload("res://src/presentation/freed_run.gd")

const VIEW := Vector2(1600.0, 900.0)
# What the display covers: the skill row, health with armour, and the goal at the top.
const COVERED := [Rect2(620.0, 735.0, 380.0, 165.0), Rect2(0.0, 785.0, 510.0, 115.0), Rect2(630.0, 0.0, 340.0, 105.0)]
const TALL := 1.1
# Half as wide as the ball with its arms, and as somebody small.
const BALL_WIDE_M := 1.4
const BODY_WIDE_M := 0.4

var _t := T.new("freed_run_test")


func _initialize() -> void:
	for hz: int in [30, 60, 90, 120]:
		for pace: float in [0.0, 8.0, 15.0, 25.0, 32.0]:
			for cage_x: float in [-1.5, 1.5]:
				_is_seen(hz, pace, cage_x, 0.0)
	for turn: float in [-0.9, 0.9]:
		_is_seen(60, 15.0, 1.5, turn)
	for slant: float in [-1.0, -0.65, 0.65, 1.0]:
		for pace: float in [8.0, 15.0]:
			for cage_x: float in [-1.5, 1.5]:
				_is_not_hidden_by_the_ball(slant, pace, cage_x)
	_takes_the_side_with_room()
	_stays_on_firm_ground()
	_goes_home()
	_comes_back_from_a_hanging_cage()
	quit(_t.verdict())


func _flat(_x: float, _z: float) -> float:
	return 0.0


# Head and feet both in the chase camera's picture: 65 degrees high, 7.7 m behind the ball, 4 m above it, 0.3 rad down.
func _seen(at: Vector3, ball: Vector3, heading: float) -> bool:
	var turned := Basis(Vector3.UP, heading)
	var eye := Transform3D(turned * Basis.from_euler(Vector3(-0.3, PI, 0.0)), ball + turned * Vector3(0.0, 4.0, -7.7))
	for up: float in [0.0, TALL]:
		var p := eye.affine_inverse() * (at + Vector3.UP * up)
		if p.z > -1.0:
			return false
		var on := Vector2(p.x, -p.y) / -p.z / tan(deg_to_rad(32.5)) * VIEW.y * 0.5 + VIEW * 0.5
		if not Rect2(Vector2.ZERO, VIEW).has_point(on) or COVERED.any(func(r: Rect2) -> bool: return r.has_point(on)):
			return false
	return true


func _is_seen(hz: int, pace: float, cage_x: float, turn: float) -> void:
	var dt := 1.0 / hz
	var heading := 0.0
	var ball := Vector3(0.0, 1.0, 0.0)
	var run := FreedRun.new()
	run.setup(Vector3(cage_x, 0.0, 1.5), ball, Vector3(0.0, 0.0, pace), _flat)
	var seen := 0.0
	var act_seen := 0.0
	var nearest := INF
	var off := -1.0
	for i in roundi(FreedRun.SHOW_S * hz):
		heading += turn * dt
		var v := Basis(Vector3.UP, heading) * Vector3(0.0, 0.0, pace)
		ball += v * dt
		run.step(dt, ball, v)
		var on := _seen(run.pos, ball, heading)
		seen += dt if on else 0.0
		if off < 0.0 and run.act > 0.0:
			var to := ball - run.pos
			off = absf(angle_difference(run.yaw, atan2(to.x, to.z)))
		act_seen += dt if on and run.act > 0.0 and run.act < 1.0 else 0.0
		if run.state == FreedRun.RUN:
			nearest = minf(nearest, absf((Basis(Vector3.UP, heading).inverse() * (run.pos - ball)).x))
	var what := "%d Hz, %d m/s, cage at %.1f, turning %.1f" % [hz, pace, cage_x, turn]
	_t.check(what + ": seen", seen > (2.5 if pace <= 25.0 else 1.9), "%.2f s" % seen)
	_t.check(what + ": and what they do", act_seen > (0.9 if pace <= 15.0 else 0.6), "%.2f s" % act_seen)
	_t.check(what + ": they look at the ball before they do it", off >= 0.0 and off < 0.35, "%.2f rad" % off)
	if pace > 0.0:
		_t.check(what + ": never on the ball's line", nearest > 1.7, "%.2f m" % nearest)


# After a cage the ball often rolls across the picture. Ahead of it and beside it can then be right behind it.
func _is_not_hidden_by_the_ball(slant: float, pace: float, cage_x: float) -> void:
	var v := Basis(Vector3.UP, slant) * Vector3(0.0, 0.0, pace)
	var ball := Vector3(0.0, 1.0, 0.0)
	var run := FreedRun.new()
	run.setup(Vector3(cage_x, 0.0, 1.5), ball, v, _flat, Vector3.BACK)
	var clear := 0.0
	var nearest := INF
	for i in roundi(FreedRun.SHOW_S * 60.0):
		ball += v / 60.0
		run.step(1.0 / 60.0, ball, v)
		var eye := ball + Vector3(0.0, 4.0, -7.7)
		var to := run.pos - eye
		clear += 1.0 / 60.0 if _seen(run.pos, ball, 0.0) and absf(to.x / to.z) > BALL_WIDE_M / 7.7 + BODY_WIDE_M / to.z else 0.0
		if run.state == FreedRun.RUN:
			nearest = minf(nearest, absf((run.pos - ball).cross(v.normalized()).y))
	var what := "rolling %.2f rad across the picture at %d m/s, cage at %.1f" % [slant, pace, cage_x]
	_t.check(what + ": the ball does not hide them", clear > 2.2, "%.2f s" % clear)
	_t.check(what + ": nor are they on its line", nearest > 1.7, "%.2f m" % nearest)


func _takes_the_side_with_room() -> void:
	for walled: float in [1.0, -1.0]:
		var ground := func(x: float, _z: float) -> float: return 6.0 if x * walled > 3.0 else 0.0
		var run := FreedRun.new()
		run.setup(Vector3(walled, 0.0, 1.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 15.0), ground)
		var ball := Vector3(0.0, 1.0, 0.0)
		var inside := false
		for i in 180:
			ball.z += 0.25
			run.step(1.0 / 60.0, ball, Vector3(0.0, 0.0, 15.0))
			inside = inside or run.pos.x * walled > 3.0
		_t.check("a wall at x %d: they land and run on the other side" % (walled * 3), run.pos.x * walled < 0.0 and not inside, "%.1f" % run.pos.x)
	var edge := func(x: float, _z: float) -> float: return -20.0 if x > 4.0 else 0.0
	_t.eq("nor over an edge", FreedRun.roomier_side(edge, Vector3.UP, Vector3.BACK, -1.0), 1.0)


# A cage hangs out over an edge: nobody is flung into the depth, whether the ball stops there or turns along it.
func _stays_on_firm_ground() -> void:
	var edge := func(_x: float, z: float) -> float: return -200.0 if z > 3.0 else 0.0
	for pace: float in [0.0, 8.0, 20.0]:
		var run := FreedRun.new()
		var ball := Vector3(0.0, 1.0, -2.0)
		run.setup(Vector3(0.0, 0.0, 0.0), ball, Vector3(0.0, 0.0, pace), edge)
		var lowest := 0.0
		var seen := 0.0
		for i in 180:
			var v := Vector3(0.0, 0.0, pace) if ball.z < 0.0 else Vector3.ZERO
			ball += v / 60.0
			run.step(1.0 / 60.0, ball, v)
			lowest = minf(lowest, run.pos.y)
			seen += 1.0 / 60.0 if _seen(run.pos, ball, 0.0) else 0.0
		_t.check("an edge ahead at %d m/s: they stay on the ground" % pace, lowest > -0.5 and run.pos.z < 3.5, "%.1f m, z %.1f" % [lowest, run.pos.z])
		_t.check("an edge ahead at %d m/s: and in the picture" % pace, seen > 2.0, "%.2f s" % seen)


func _goes_home() -> void:
	var run := FreedRun.new()
	var ball := Vector3(0.0, 1.0, 0.0)
	run.setup(Vector3(1.5, 0.0, 1.5), ball, Vector3(0.0, 0.0, 6.0), _flat)
	var away := 0.0
	for i in 60 * 12:
		ball.z += 0.1
		run.step(1.0 / 60.0, ball, Vector3(0.0, 0.0, 6.0))
		if run.state == FreedRun.GO:
			away = maxf(away, absf(run.pos.x))
	_t.check("then they turn off to the side", away > 12.0, "%.1f m" % away)
	_t.eq("and are gone", run.state, FreedRun.GONE)


# A cage hangs out over a drop: flung at it, the ball goes down and comes up again. Whoever was in it is flung back, stands
# near the edge within two seconds, does their thing when the ball is up again, and is still there four seconds on.
# Planted fault: "plant_nohome" leaves them to run with the ball.
func _comes_back_from_a_hanging_cage() -> void:
	var edge := func(_x: float, z: float) -> float: return -40.0 if z > 3.0 else 0.0
	for hz: int in [60, 90, 120]:
		var dt := 1.0 / hz
		var run := FreedRun.new()
		var ball := Vector3(0.0, 1.0, 12.0)
		var v := Vector3(0.0, 0.0, 14.0)
		run.setup(Vector3(0.0, 1.0, 14.0), ball, v, edge)
		if not _t.plant_active("plant_nohome"):
			run.stand_back(Vector3.ZERO)
		var lowest := INF
		var landed := INF
		var act_from := INF
		var moved := 0.0
		var there := run.pos
		for i in 4 * hz:
			var t := (i + 1) * dt
			# Down for a second and a half, then thrown back up over the ground it came from.
			v = Vector3(0.0, -36.0 if t < 1.5 else 36.0, 2.0 if t < 1.5 else -12.0)
			ball += v * dt
			run.step(dt, ball, v)
			lowest = minf(lowest, run.pos.y)
			if landed == INF and run.state == FreedRun.RUN:
				landed = t
			if act_from == INF and run.act > 0.0:
				act_from = t
			if t > 2.0:
				moved = maxf(moved, run.pos.distance_to(there))
			else:
				there = run.pos
		var what := "a hanging cage at %d Hz" % hz
		_t.check(what + ": they come down on the ground, not under it", lowest > -0.5 and landed < 1.5, "lowest %.1f m, landed at %.2f s" % [lowest, landed])
		_t.check(what + ": and stand near its edge", run.pos.z > -3.0 and run.pos.z < 3.0 and absf(run.pos.y) < 0.2 and absf(run.pos.x) > 1.7 and moved < 0.5,
			"at %s, moving %.1f m after 2 s" % [run.pos, moved])
		_t.check(what + ": and keep their one thing for when the ball is up again", act_from > 2.0 and act_from < 4.0, "from %.2f s" % act_from)
		_t.check(what + ": and are still there", run.state == FreedRun.RUN, "state %d" % run.state)
		for i in 20 * hz:
			run.step(dt, Vector3(0.0, 1.0, -6.0), Vector3.ZERO)
		_t.check(what + ": they do not vanish while the ball is by them", run.state == FreedRun.RUN, "state %d" % run.state)
		run.step(dt, Vector3(0.0, 1.0, -60.0), Vector3.ZERO)
		_t.check(what + ": and are gone once it is far off", run.state == FreedRun.GONE, "state %d" % run.state)
