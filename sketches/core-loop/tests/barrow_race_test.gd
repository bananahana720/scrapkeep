extends SceneTree

# The wheelbarrow that races the ball (barrow_race.gd): a fast ball wins, a slow one loses, it keeps off the ball's
# line and in the picture, and it gives what it carries once.

const T := preload("res://tests/support/t.gd")
const BarrowRace := preload("res://src/presentation/barrow_race.gd")

const VIEW := Vector2(1600.0, 900.0)
const WAY := {"way": [[0.0, 0.0], [0.0, 70.0], [30.0, 130.0]], "wide_m": 8.0}

var _t := T.new("barrow_race_test")


func _initialize() -> void:
	for hz: int in [30, 60, 90, 120]:
		_fast_wins_slow_loses(hz)
	for group in 24:
		_keeps_clear_and_in_the_picture(group)
	for pace: float in [8.0, 10.0, 12.0, 14.0, 16.0, 20.0, 24.0, 28.0, 32.0]:
		_the_end_is_seen(pace)
	for hz: int in [60, 90, 120]:
		for pace: float in [10.0, 16.0, 26.0]:
			_jumps_down_a_step(hz, pace)
	_hit_on_the_way()
	_a_ball_that_stops()
	_only_who_goes_its_way()
	quit(_t.verdict())


func _barrow(seed_number := 3) -> BarrowRace:
	var barrow := BarrowRace.new()
	barrow.setup(WAY, seed_number, func(_x: float, _z: float) -> float: return 0.0)
	return barrow


# Rolls a ball along the way at one pace. each: called with the ball after every step.
func _roll(barrow: BarrowRace, hz: int, pace: float, aside := 0.0, each := Callable(), most_s := 30.0) -> Array:
	var told := []
	var points: Array = WAY["way"]
	var at := Vector2(aside, -40.0)
	var leg := 1
	var way := Vector2.DOWN
	for i in int(most_s * hz):
		if leg < points.size() and at.distance_to(Vector2(points[leg][0] + aside, points[leg][1])) < pace / hz * 1.5:
			leg += 1
		# Past the gate it rolls straight on.
		if leg < points.size():
			way = (Vector2(points[leg][0] + aside, points[leg][1]) - at).normalized()
		at += way * pace / hz
		barrow.step(1.0 / hz, Vector3(at.x, 1.0, at.y), Vector3(way.x, 0.0, way.y) * pace)
		for thing in barrow.happened:
			told.append(thing[0])
		barrow.happened.clear()
		if each.is_valid():
			each.call(Vector3(at.x, 1.0, at.y), Vector3(way.x, 0.0, way.y))
	return told


func _fast_wins_slow_loses(hz: int) -> void:
	var fast := _barrow()
	var told := _roll(fast, hz, 24.0)
	_t.eq("%d Hz: a fast ball beats it, and it tips out its load once" % hz, told, ["start", "beaten", "tips"])
	_t.check("%d Hz: and is empty" % hz, not fast.loaded)
	var slow := _barrow()
	told = _roll(slow, hz, 12.0)
	_t.eq("%d Hz: a slow ball loses, and it falls over from pride" % hz, told, ["start", "wins", "falls"])
	_t.check("%d Hz: and keeps what it has" % hz, slow.loaded and slow.state == BarrowRace.FALLEN)


# Whoever wins sees the load come down ahead, and whoever loses sees it fall over.
func _the_end_is_seen(pace: float) -> void:
	var barrow := _barrow()
	var seen := {"down": -1, "fell": -1}
	var spot := [Vector3.INF, 0.0]
	_roll(barrow, 60, pace, 0.0, func(ball: Vector3, way: Vector3) -> void:
		if not barrow.loaded and seen["down"] < 0:
			if spot[0] == Vector3.INF:
				spot[0] = barrow.spilt_at
			spot[1] += 1.0 / 60.0
			if spot[1] >= BarrowRace.ARC_S:
				seen["down"] = int(_in_view(spot[0], ball, way))
		if barrow.state == BarrowRace.FALLEN and seen["fell"] < 0 and barrow.t > 0.4:
			seen["fell"] = int(_in_view(barrow.pos, ball, way)))
	if barrow.loaded:
		_t.eq("at %d m/s: the loser sees it fall over" % pace, seen["fell"], 1)
	else:
		_t.eq("at %d m/s: the winner sees the load come down" % pace, seen["down"], 1)


func _keeps_clear_and_in_the_picture(group: int) -> void:
	var barrow := _barrow(group)
	var pace := 12.0 + group * 0.75
	var aside := float(group % 5 - 2) * 1.5
	var nearest := [INF]
	var counts := [0, 0]
	_roll(barrow, 60, pace, aside, func(ball: Vector3, way: Vector3) -> void:
		if barrow.state != BarrowRace.RACE:
			return
		nearest[0] = minf(nearest[0], barrow.pos.distance_to(ball - Vector3.UP))
		if barrow.t > 1.2:
			counts[0] += 1
			counts[1] += int(_in_view(barrow.pos, ball, way)))
	var what := "at %d m/s, %.1f m aside" % [pace, aside]
	_t.check(what + ": never touches a ball that rolls straight", nearest[0] > 2.0, "%.2f m" % nearest[0])
	_t.check(what + ": in the picture nearly all the way", counts[0] > 0 and counts[1] > counts[0] * 0.9, "%d of %d" % [counts[1], counts[0]])


# The chase camera: 65 degrees high, 7.7 m behind the ball, 4 m above it, 0.3 rad down.
func _in_view(at: Vector3, ball: Vector3, way: Vector3) -> bool:
	var eye := Transform3D(Basis.from_euler(Vector3(-0.3, atan2(way.x, way.z) + PI, 0.0)), ball + Vector3.UP * 4.0 - way * 7.7)
	var from := eye.affine_inverse() * (at + Vector3.UP * 0.5)
	if from.z > -1.0 or from.z < -30.0:
		return false
	return Rect2(Vector2.ZERO, Vector2(1600.0, 790.0)).has_point(Vector2(from.x, -from.y) / -from.z / tan(deg_to_rad(32.5)) * VIEW.y * 0.5 + VIEW * 0.5)


# A step as in the Dam's canal: 6 m down within 30 m.
func _jumps_down_a_step(hz: int, pace: float) -> void:
	var ground := func(_x: float, z: float) -> float: return -6.0 * clampf((z - 25.0) / 30.0, 0.0, 1.0)
	var barrow := BarrowRace.new()
	barrow.setup(WAY, 3, ground)
	var seen := {"high": 0.0, "air": 0, "under": INF, "steepest": 0.0}
	var last := [INF]
	var told := _roll(barrow, hz, pace, 0.0, func(_ball: Vector3, _way: Vector3) -> void:
		if barrow.state != BarrowRace.RACE:
			return
		var over: float = barrow.pos.y - ground.call(barrow.pos.x, barrow.pos.z)
		seen["high"] = maxf(seen["high"], over)
		seen["under"] = minf(seen["under"], over)
		seen["air"] += 1 if over > 0.05 else 0
		seen["steepest"] = maxf(seen["steepest"], absf(barrow.pos.y - last[0]) * hz if last[0] < INF else 0.0)
		last[0] = barrow.pos.y)
	var what := "a step at %d m/s, %d Hz" % [pace, hz]
	_t.check(what + ": it jumps once and lands once", told.count("jumps") == 1 and told.count("lands") == 1, str(told))
	_t.check(what + ": high and long enough to see", seen["high"] > 1.0 and seen["air"] > 0.5 * hz, str(seen))
	_t.check(what + ": never in the ground, never thrown", seen["under"] > -0.01 and seen["steepest"] < 20.0, str(seen))


func _hit_on_the_way() -> void:
	var barrow := _barrow()
	var same := 0
	var last := ""
	var ball := Vector3(0.0, 1.0, -10.0)
	for i in 30:
		ball.z += 0.3
		barrow.step(1.0 / 60.0, ball, Vector3(0.0, 0.0, 18.0))
	for hit in 20:
		var before := barrow.knocks
		for i in 60:
			# The ball swerves right into it.
			barrow.step(1.0 / 60.0, barrow.pos + Vector3.UP if i == 0 else ball, Vector3(0.0, 0.0, 0.5 if i == 0 else 18.0))
			ball = Vector3(0.0, 1.0, minf(barrow.pos.z, 30.0))
		same += int(barrow.knock == last)
		last = barrow.knock
		if barrow.knocks == before:
			break
	_t.check("it can be hit again and again", barrow.knocks >= 3, str(barrow.knocks))
	_t.eq("never the same answer twice running", same, 0)
	_t.check("and it is down on its wheel again", barrow.tumble().length() < 0.01 and barrow.pos.y < 0.01)


func _a_ball_that_stops() -> void:
	var barrow := _barrow()
	var ball := Vector3(0.0, 1.0, -14.0)
	for i in 60:
		ball.z += 0.25
		barrow.step(1.0 / 60.0, ball, Vector3(0.0, 0.0, 15.0))
	for i in 120:
		barrow.step(1.0 / 60.0, ball, Vector3.ZERO)
	_t.eq("it waits for a ball that stops", barrow.state, BarrowRace.WAITS)
	for i in 60 * 15:
		barrow.step(1.0 / 60.0, ball, Vector3.ZERO)
	_t.eq("and goes back to its place after a while", barrow.state, BarrowRace.REST)
	_t.check("the race can still be had", barrow.loaded)


func _only_who_goes_its_way() -> void:
	var barrow := _barrow()
	for i in 240:
		barrow.step(1.0 / 60.0, Vector3(0.0, 1.0, 40.0 - i * 0.3), Vector3(0.0, 0.0, -18.0))
	_t.eq("a ball that comes the other way does not start it", barrow.state, BarrowRace.REST)
