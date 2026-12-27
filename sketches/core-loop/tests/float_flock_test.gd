extends SceneTree

# The tank floats of the waterworks (float_flock.gd): they run beside a rolling ball where the camera sees them, jump
# when it jumps, overrun it when it brakes, scatter and come back, keep off marked ground, and never move the ball.

const T := preload("res://tests/support/t.gd")
const FloatFlock := preload("res://src/presentation/float_flock.gd")

const ROWS := [{"id": "puddle", "at": [6.0, 0.0], "count": [5, 5]}]
const VIEW := Vector2(1600.0, 900.0)
# What the display covers there: the skill row, and health with armour.
const TOLD_PX := 22.0
const COVERED := [Rect2(620.0, 735.0, 380.0, 165.0), Rect2(0.0, 785.0, 510.0, 115.0)]

var _t := T.new("float_flock_test")
var _ball := Vector3.ZERO
var _fall := 0.0


func _initialize() -> void:
	for hz: int in [30, 60, 90, 120]:
		for pace: float in [15.0, 25.0]:
			_joins_and_stays_in_the_picture(hz, pace)
		_jumps_in_turn(hz)
		_scatters_and_returns(hz)
	_scatters_and_returns_on_a_slope()
	_every_group_stays_in_the_picture()
	_stays_in_the_picture_of_a_ball_going_sideways()
	_hops_over_the_ball_in_a_canal()
	_overruns_a_ball_that_brakes()
	_overruns_a_ball_that_is_thrown_back()
	_keeps_its_side_when_the_ball_rolls_back()
	_works_to_keep_up()
	_keeps_off_marks_and_out_of_the_line()
	_changes_sides_at_a_wall()
	_climbs_a_stopped_ball()
	_twenty_knocks()
	_knocked_on_the_way()
	_same_seed_same_group()
	_never_ahead_where_the_way_teaches()
	for hz: int in [60, 90, 120]:
		for pace: float in [10.0, 18.0, 28.0]:
			_keeps_quiet_stretches_free(hz, pace)
			_says_goodbye_at_the_end(hz, pace)
			_a_hit_in_a_quiet_stretch_goes_aside(hz, pace)
		_a_hit_never_carries_over_the_end(hz)
		_makes_room_for_the_rival(hz)
	for hz: int in [60, 90, 120]:
		for row: Array in [[10.0, 1.5], [14.0, 1.5], [18.0, 1.5], [22.0, 1.5]]:
			_the_goodbye_is_seen(hz, row[0], row[1])
	_goes_on_after_a_goodbye()
	_swims_when_the_water_comes()
	_degenerate_enemy_segment()
	quit(_t.verdict())


func _flat(_x: float, _z: float) -> float:
	return 0.0


func _flock(rows := ROWS, group := 7) -> FloatFlock:
	var flock := FloatFlock.new()
	flock.setup(rows, group, _flat)
	_ball = Vector3(0.0, 1.0, -90.0)
	_fall = 0.0
	return flock


func _roll(flock: FloatFlock, seconds: float, hz: int, pace: float, each := Callable(), enemies := PackedVector3Array(), marked := Callable(), look := Vector3.ZERO) -> void:
	var dt := 1.0 / hz
	for i in roundi(seconds * hz):
		var grounded := _ball.y <= 1.0 and _fall <= 0.0
		if not grounded:
			_fall -= 22.0 * dt
		_ball += Vector3(0.0, _fall, pace) * dt
		if _ball.y <= 1.0:
			_ball.y = 1.0
			_fall = 0.0
			grounded = true
		flock.step(dt, _ball, Vector3(0.0, _fall, pace), grounded, enemies, marked, look)
		if each.is_valid():
			each.call(i * dt)


func _roll_until_beside(flock: FloatFlock, pace: float, hz := 60) -> void:
	_roll(flock, 90.0 / pace + 2.5, hz, pace)


# How many the chase camera sees behind a ball that rolls along +z, at its narrowest: 65 degrees high, 7.7 m behind
# the ball, 4 m above it, 0.3 rad down. least_px: smaller than that
# across does not count, because nobody could tell what it is.
func _seen(flock: FloatFlock, least_px: float, high_deg := 65.0) -> int:
	var eye := _eye()
	var open := tan(deg_to_rad(high_deg * 0.5))
	var n := 0
	for tin in flock.tins:
		var at := eye.affine_inverse() * tin.pos
		var across := FloatFlock.RADIUS * VIEW.y / open / -at.z
		if at.z > -1.0 or at.z < -60.0 or across < least_px:
			continue
		var on := Vector2(at.x, -at.y) / -at.z / open * VIEW.y * 0.5 + VIEW * 0.5
		if Rect2(Vector2.ZERO, VIEW).has_point(on) and not COVERED.any(func(r: Rect2) -> bool: return r.has_point(on)):
			n += 1
	return n


func _eye() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(-0.3, PI, 0.0)), Vector3(_ball.x, 1.0, _ball.z) + Vector3(0.0, 4.0, -7.7))


# Whether it is between the camera and the ball.
func _covers(at: Vector3) -> bool:
	var seen := _eye().affine_inverse() * at
	var ball := _eye().affine_inverse() * _ball
	if seen.z > -0.5 or seen.length() > ball.length():
		return false
	return seen.angle_to(ball) < asin(FloatFlock.BALL_M / ball.length()) + asin(minf(1.0, FloatFlock.RADIUS / seen.length()))


# The longest time without at least two of them in the picture.
func _blind(flock: FloatFlock, hz: int, worst: Array, least_px := TOLD_PX) -> Callable:
	var run := [0.0]
	return func(_at: float) -> void:
		run[0] = 0.0 if _seen(flock, least_px) >= 2 else run[0] + 1.0 / hz
		worst[0] = maxf(worst[0], run[0])


func _joins_and_stays_in_the_picture(hz: int, pace: float) -> void:
	var flock := _flock()
	var what := "%d Hz at %d m/s" % [hz, pace]
	_roll(flock, 50.0 / pace, hz, pace)
	_t.eq(what + ": nobody runs before the ball is near", flock.following(), 0)
	_t.check(what + ": but all have seen it", flock.tins.all(func(tin) -> bool: return tin.awake))
	var worst := [0.0]
	# They set off well ahead of the ball, so until they have joined they may be small.
	_roll(flock, 40.0 / pace + 2.5, hz, pace, _blind(flock, hz, worst, 0.0))
	_t.eq(what + ": all five run beside it", flock.beside().size(), 5)
	_roll(flock, 12.0, hz, pace, _blind(flock, hz, worst))
	_t.check(what + ": two are always in the picture", worst[0] == 0.0, "%.2f s without" % worst[0])


# Not only one lucky group: from three floats up, over a run with a smash and a jump in it.
func _every_group_stays_in_the_picture() -> void:
	var bad := []
	for group in 24:
		var flock := _flock([{"id": "g", "at": [6.0 if group % 2 == 0 else -6.0, 0.0], "count": [3, 5]}], group)
		var pace := 15.0 + group % 4 * 6.0
		_roll_until_beside(flock, pace)
		var worst := [0.0]
		var watch := _blind(flock, 60, worst)
		flock.scare(_ball)
		_roll(flock, 4.0, 60, pace, watch)
		_fall = 9.0
		_ball.y = 1.01
		_roll(flock, 4.0, 60, pace, watch)
		if worst[0] > 0.0:
			bad.append("group %d of %d at %d m/s: %.2f s" % [group, flock.tins.size(), pace, worst[0]])
	_t.check("two of every group stay in the picture", bad.is_empty(), str(bad))


# The ball goes at an angle to the way the camera looks, first to one side, then to the other.
func _stays_in_the_picture_of_a_ball_going_sideways() -> void:
	var flock := _flock()
	_roll_until_beside(flock, 18.0)
	for off: float in [-0.7, 0.7]:
		var velocity := Vector3.BACK.rotated(Vector3.UP, off) * 18.0
		var out := 0
		var nearest := INF
		for i in 60 * 5:
			_ball += velocity / 60.0
			flock.step(1.0 / 60.0, _ball, velocity, true, PackedVector3Array(), Callable(), Vector3.BACK)
			for tin in flock.tins:
				nearest = minf(nearest, tin.pos.distance_to(_ball))
			out += 1 if i > 60 and _seen(flock, TOLD_PX) < 2 else 0
		_t.eq("the ball goes %.1f rad off the view: two are still seen" % off, out, 0)
		_t.check("the ball goes %.1f rad off the view: it touches nobody" % off, nearest > FloatFlock.BALL_M + FloatFlock.RADIUS, "%.2f m" % nearest)


# A canal with round walls, and a ball that swings from one to the other. They change sides over it, not through it.
# Four groups each. A glance without two of them is no longer than the hop that causes it.
func _hops_over_the_ball_in_a_canal() -> void:
	var canal := func(x: float, _z: float) -> float: return pow(maxf(absf(x) - 14.0, 0.0), 2.0) * 0.12
	for hz: int in [30, 60, 90, 120]:
		for pace: float in [16.0, 24.0]:
			var longest := 0.0
			var over := 0
			var nearest := INF
			var covered := 0
			for group in range(6, 10):
				var flock := FloatFlock.new()
				flock.setup(ROWS, group, canal)
				_ball = Vector3(0.0, 1.0, -90.0)
				_fall = 0.0
				_roll_until_beside(flock, pace, hz)
				var out := 0
				for i in hz * 12:
					var velocity := Vector3(cos(i * TAU / (hz * 6.0)) * 14.0 * TAU / 6.0, 0.0, pace)
					_ball += velocity / hz
					flock.step(1.0 / hz, _ball, velocity, true, PackedVector3Array(), Callable(), Vector3.BACK)
					out = out + 1 if _seen(flock, TOLD_PX) < 2 else 0
					longest = maxf(longest, float(out) / hz)
					for tin in flock.tins:
						nearest = minf(nearest, tin.pos.distance_to(_ball))
						over += 1 if absf(tin.pos.x - _ball.x) < 1.0 and tin.pos.y > _ball.y + 1.0 else 0
						covered += 1 if _covers(tin.pos) else 0
			var what := "a canal at %d m/s, %d Hz" % [pace, hz]
			_t.check(what + ": two stay in the picture", longest < 0.25, "%.2f s without" % longest)
			_t.check(what + ": they go over the ball", over > 0)
			_t.check(what + ": hardly ever one lies across the ball in the picture", float(covered) / hz < 0.6, "%.2f of 48 s" % (float(covered) / hz))
			_t.check(what + ": and never touch it", nearest > FloatFlock.BALL_M + FloatFlock.RADIUS, "%.2f m" % nearest)


func _jumps_in_turn(hz: int) -> void:
	var flock := _flock()
	_roll_until_beside(flock, 20.0, hz)
	_fall = 9.0
	_ball.y = 1.01
	var first := {}
	var worst := [0.0]
	var watch := _blind(flock, hz, worst)
	_roll(flock, 1.6, hz, 20.0, func(at: float) -> void:
		watch.call(at)
		for tin in flock.beside():
			if tin.aloft and not first.has(tin.id):
				first[tin.id] = [at, tin.slot])
	var order := first.values()
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	_t.eq("%d Hz: all five jump" % hz, order.size(), 5)
	var in_turn := true
	for i in range(1, order.size()):
		in_turn = in_turn and order[i][0] > order[i - 1][0]
	_t.check("%d Hz: one after the other" % hz, in_turn, str(order))
	_t.check("%d Hz: the jump is in the picture" % hz, worst[0] == 0.0, "%.2f s without" % worst[0])


func _scatters_and_returns(hz: int) -> void:
	for pace: float in [15.0, 25.0, 35.0]:
		var flock := _flock()
		_roll_until_beside(flock, pace, hz)
		var worst := [0.0]
		var watch := _blind(flock, hz, worst)
		flock.scare(_ball)
		_roll(flock, 0.3, hz, pace, watch)
		_t.eq("%d Hz at %d m/s: a smash breaks the bunch" % [hz, pace], flock.beside().size(), 0)
		# One the ball hits meanwhile rides on it for a while: that is with it, too.
		var back := [INF]
		_roll(flock, 2.7, hz, pace, func(at: float) -> void:
			watch.call(at)
			if flock.tins.all(func(tin) -> bool: return tin.state in [FloatFlock.BESIDE, FloatFlock.PERCHED]):
				back[0] = minf(back[0], 0.3 + at))
		_t.check("%d Hz at %d m/s: all are back within three seconds" % [hz, pace], back[0] <= 3.0, "%.2f s" % back[0])
		_t.eq("%d Hz at %d m/s: and that is told once" % [hz, pace], flock.happened.filter(func(thing: Array) -> bool: return thing[0] == "back").size(), 1)
		_t.check("%d Hz at %d m/s: two stay in the picture" % [hz, pace], worst[0] == 0.0, "%.2f s without" % worst[0])


# On a slope they bounce with every step. That must not keep them scattered.
func _scatters_and_returns_on_a_slope() -> void:
	for slope: float in [-0.3, -0.12, 0.12, 0.3]:
		var ground := func(_x: float, z: float) -> float: return z * slope
		var flock := FloatFlock.new()
		flock.setup(ROWS, 7, ground)
		var ball := Vector3(0.0, 0.0, -90.0)
		var pace := Vector3(0.0, 24.0 * slope, 24.0)
		var back := -1.0
		for i in 60 * 10:
			ball += pace / 60.0
			ball.y = ball.z * slope + 1.0
			if i == 60 * 6:
				flock.scare(ball)
			flock.step(1.0 / 60.0, ball, pace, true)
			if back < 0.0 and i > 60 * 6 + 20 and flock.beside().size() == 5:
				back = (i - 60 * 6) / 60.0
		_t.check("slope %.2f: all are back within three seconds" % slope, back > 0.0 and back <= 3.0, "%.2f s" % back)


# It rolls back towards the camera and sets off again. Also when something breaks right before it, so that they are
# still flying apart. Three of them, all on one side.
func _overruns_a_ball_that_is_thrown_back() -> void:
	for smash_s: float in [-1.0, 0.1, 0.4, 0.8]:
		var flock := _flock([{"id": "g", "at": [6.0, 0.0], "count": [3, 3]}], 3)
		_roll_until_beside(flock, 24.0)
		var worst := [0.0]
		var watch := _blind(flock, 60, worst)
		if smash_s >= 0.0:
			flock.scare(_ball)
			_roll(flock, smash_s, 60, 24.0, watch)
		_roll(flock, 1.0, 60, 2.0, watch)
		_roll(flock, 1.5, 60, -5.0, watch, PackedVector3Array(), Callable(), Vector3.BACK)
		_roll(flock, 1.0, 60, 6.0, watch, PackedVector3Array(), Callable(), Vector3.BACK)
		_roll(flock, 1.5, 60, 16.0, watch, PackedVector3Array(), Callable(), Vector3.BACK)
		_t.check("thrown back, smash %.1f s before: two are still in the picture" % smash_s, worst[0] == 0.0, "%.2f s without" % worst[0])


# The picture does not turn round with a ball that rolls back, so nobody changes sides for it.
func _keeps_its_side_when_the_ball_rolls_back() -> void:
	var flock := _flock([{"id": "g", "at": [6.0, 0.0], "count": [3, 3]}], 3)
	_roll_until_beside(flock, 12.0)
	var sides := flock.beside().map(func(tin) -> float: return signf(tin.pos.x - _ball.x))
	var crossed := [0]
	_roll(flock, 2.5, 60, -7.0, func(_at: float) -> void:
		for i in flock.beside().size():
			crossed[0] += int(signf(flock.beside()[i].pos.x - _ball.x) != sides[i]),
		PackedVector3Array(), Callable(), Vector3.BACK)
	_t.eq("nobody changes sides when the ball rolls back", crossed[0], 0)


func _overruns_a_ball_that_brakes() -> void:
	var flock := _flock()
	_roll_until_beside(flock, 22.0)
	var ahead := [-INF]
	var nearest := [INF]
	var worst := [0.0]
	var watch := _blind(flock, 60, worst)
	_roll(flock, 1.2, 60, 4.0, func(at: float) -> void:
		watch.call(at)
		for tin in flock.tins:
			ahead[0] = maxf(ahead[0], tin.pos.z - _ball.z)
			nearest[0] = minf(nearest[0], tin.pos.distance_to(_ball)))
	_t.check("they run past a ball that brakes", ahead[0] > 4.0, "%.1f m ahead" % ahead[0])
	_t.check("but not out of sight", ahead[0] < 10.0 and worst[0] == 0.0, "%.1f m, %.2f s" % [ahead[0], worst[0]])
	_t.check("and not through it", nearest[0] > FloatFlock.BALL_M + FloatFlock.RADIUS, "%.2f m" % nearest[0])
	var looking := 0
	for tin in flock.tins:
		var to := _ball - tin.pos
		looking += 1 if absf(angle_difference(tin.yaw, atan2(to.x, to.z))) < 0.6 else 0
	_t.check("and look round at it", looking >= 4, str(looking))
	_roll(flock, 3.0, 60, 20.0)
	_t.eq("then they run again", flock.beside().size(), 5)


func _works_to_keep_up() -> void:
	var swing := {}
	for pace: float in [10.0, 25.0]:
		var flock := _flock()
		_roll_until_beside(flock, pace)
		var span := [INF, -INF, 0.0]
		_roll(flock, 8.0, 60, pace, func(_at: float) -> void:
			var tin = flock.tins[0]
			span[0] = minf(span[0], tin.pos.z - _ball.z)
			span[1] = maxf(span[1], tin.pos.z - _ball.z)
			span[2] = maxf(span[2], tin.pos.y))
		swing[pace] = span
	_t.check("fast, one falls back and catches up", swing[25.0][1] - swing[25.0][0] > 1.5, str(swing[25.0]))
	_t.check("in hops higher than when it is slow", swing[25.0][2] > swing[10.0][2] + 0.2, str(swing))


func _keeps_off_marks_and_out_of_the_line() -> void:
	var flock := _flock()
	_roll_until_beside(flock, 18.0)
	var side: float = flock.beside()[0].side
	var across := Vector3.BACK.cross(Vector3.UP) * side
	# Marks on the ground right where the first three run, one every 40 m.
	var line := _ball.x + across.x * 5.6
	var marked := func(at: Vector3) -> bool: return Vector2(at.x - line, fposmod(at.z, 40.0) - 20.0).length() < 3.0
	var inside := {}
	var worst := [0.0]
	for minded: bool in [false, true]:
		var n := [0]
		var watch := _blind(flock, 60, worst)
		_roll(flock, 9.0, 60, 18.0, func(at: float) -> void:
			watch.call(at)
			for tin in flock.beside():
				n[0] += 1 if marked.call(tin.pos) else 0, PackedVector3Array(), marked if minded else Callable())
		inside[minded] = n[0]
	_t.check("they keep off marked ground", inside[true] < inside[false] * 0.35, str(inside))
	_t.check("and two are still in the picture", worst[0] == 0.0, "%.2f s without" % worst[0])
	var between := [0]
	_roll(flock, 0.6, 60, 0.0)
	_roll(flock, 4.0, 60, 18.0)
	for i in 300:
		var enemy := _ball + across * 14.0
		_roll(flock, 1.0 / 60.0, 60, 18.0, Callable(), PackedVector3Array([enemy]))
		if i > 50:
			for tin in flock.beside():
				var off := Vector2(tin.pos.x, tin.pos.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(tin.pos.x, tin.pos.z), Vector2(_ball.x, _ball.z), Vector2(enemy.x, enemy.z)))
				between[0] += 1 if off < 0.8 else 0
	_t.check("nobody runs between the ball and an enemy", between[0] < 40, "%d of 1250" % between[0])


func _changes_sides_at_a_wall() -> void:
	var flock := FloatFlock.new()
	flock.setup(ROWS, 7, func(x: float, z: float) -> float: return 9.0 if x > 3.5 and z > 60.0 else 0.0)
	_ball = Vector3(0.0, 1.0, -90.0)
	_fall = 0.0
	_roll(flock, 11.0, 60, 20.0)
	var inside := 0
	for tin in flock.tins:
		inside += 1 if tin.pos.x < 3.5 else 0
	_t.eq("a wall on one side: they run on the other", inside, 5)
	_t.check("three of them beside the ball at least", flock.beside().size() >= 3, str(flock.beside().size()))


func _climbs_a_stopped_ball() -> void:
	var flock := _flock()
	_roll_until_beside(flock, 22.0)
	var most := [0]
	_roll(flock, 7.0, 60, 0.0, func(_at: float) -> void:
		most[0] = maxi(most[0], flock.tins.filter(func(tin) -> bool: return tin.state == FloatFlock.PERCHED).size()))
	_t.eq("one, and only one, climbs on a ball that stands", most[0], 1)


# The ball swerves into one that runs beside it, on eight different runs.
func _knocked_on_the_way() -> void:
	var hit := 0
	var slowest := 0.0
	for group in 8:
		var flock := _flock([{"id": "g", "at": [6.0, 0.0], "count": [4, 4]}], group)
		_roll_until_beside(flock, 20.0)
		var tin: FloatFlock.Tin = flock.beside()[0]
		var knocks := tin.knocks
		tin.pos = _ball + Vector3(signf(tin.pos.x - _ball.x) * 0.9, 0.0, 0.0)
		var back := [0.0]
		_roll(flock, 5.0, 60, 20.0, func(at: float) -> void:
			if tin.pos.distance_to(_ball) > 12.0:
				back[0] = at)
		hit += int(tin.knocks > knocks)
		slowest = maxf(slowest, back[0])
	_t.eq("a ball that swerves hits one that runs along", hit, 8)
	_t.check("and it is back within three seconds", slowest <= 3.0, "%.2f s" % slowest)


func _twenty_knocks() -> void:
	var flock := _flock([{"id": "one", "at": [0.0, 0.0], "count": [1, 1]}])
	var tin = flock.tins[0]
	var last := ""
	var twice := 0
	var kinds := {}
	for i in 20:
		tin.pos.y = FloatFlock.RADIUS
		tin.vel = Vector3.ZERO
		_ball = Vector3(tin.pos.x, 1.0, tin.pos.z - 3.0)
		flock.step(1.0 / 60.0, _ball, Vector3.ZERO, true)
		tin.state = FloatFlock.JOIN
		tin.touched = 0.0
		tin.wait = 9.0
		tin.t = 0.0
		_roll(flock, 0.4, 60, 20.0)
		twice += 1 if tin.knock == last else 0
		last = tin.knock
		kinds[last] = true
	_t.eq("twenty hits land", tin.knocks, 20)
	_t.eq("never the same answer twice running", twice, 0)
	_t.check("at least four different answers", kinds.size() >= 4, str(kinds.keys()))


func _same_seed_same_group() -> void:
	var a := _flock([{"id": "p", "at": [0.0, 0.0], "count": [2, 7]}])
	var b := _flock([{"id": "p", "at": [0.0, 0.0], "count": [2, 7]}])
	_t.check("the same seed gives the same group", a.tins.size() == b.tins.size() and a.tins[0].home == b.tins[0].home)


# In a quiet place the ball may brake, smash and stop: nobody gets in front of it.
func _never_ahead_where_the_way_teaches() -> void:
	for held: bool in [true, false]:
		var flock := FloatFlock.new()
		var places: Array[Rect2] = []
		if held:
			places.append(Rect2(-50.0, 15.0, 100.0, 400.0))
		flock.setup(ROWS, 7, _flat, Callable(), places)
		_ball = Vector3(0.0, 1.0, -90.0)
		_fall = 0.0
		_roll(flock, 7.0, 60, 22.0)
		var ahead := [-INF]
		var watch := func(_at: float) -> void:
			for tin in flock.tins:
				ahead[0] = maxf(ahead[0], tin.pos.z - _ball.z)
		_roll(flock, 3.0, 60, 22.0, watch)
		_roll(flock, 0.8, 60, 3.0, watch)
		_roll(flock, 1.5, 60, 20.0, watch)
		flock.scare(_ball)
		_roll(flock, 1.5, 60, 20.0, watch)
		if held:
			_t.check("nobody gets ahead of the ball there", ahead[0] < 1.0, "%.1f m ahead" % ahead[0])
		else:
			_t.check("elsewhere a ball that brakes is overrun", ahead[0] > 4.0, "%.1f m ahead" % ahead[0])


# In a canal, weaving, braking hard, stopping, jumping, hitting something, and starting again.
func _keeps_quiet_stretches_free(hz: int, pace: float) -> void:
	var canal := func(x: float, _z: float) -> float: return pow(maxf(absf(x) - 14.0, 0.0), 2.0) * 0.12
	var quiet: Array[Rect2] = [Rect2(-50.0, 30.0, 100.0, 2000.0)]
	var worst := {"ahead": -INF, "over": 0, "before": 0, "gone": 0}
	for group in 3:
		var flock := FloatFlock.new()
		flock.setup(ROWS, group, canal, Callable(), quiet)
		_ball = Vector3(0.0, 1.0, -90.0)
		_fall = 0.0
		_roll(flock, 120.0 / pace, hz, pace)
		var going := pace
		for i in hz * 20:
			var at := float(i) / hz
			var part := fmod(at, 5.0)
			going = move_toward(going, [3.0, 0.0, 7.0, 0.0][int(at / 5.0) % 4] if part > 2.6 and part < 4.2 else pace, 45.0 / hz)
			var velocity := Vector3(cos(at * 1.1) * 13.0 * clampf(going / 12.0, 0.0, 1.0), 0.0, going)
			var grounded := _ball.y <= 1.0
			if int(at * hz) % (hz * 7) == hz:
				_fall = 9.0
				grounded = false
			_fall = _fall - 22.0 / hz if not grounded or _fall > 0.0 else 0.0
			velocity.y = _fall
			_ball += velocity / hz
			_ball.x = clampf(_ball.x, -16.0, 16.0)
			if _ball.y <= 1.0:
				_ball.y = 1.0
				_fall = 0.0
			if i % (hz * 6) == hz * 3:
				flock.scare(_ball)
			flock.step(1.0 / hz, _ball, velocity, _ball.y <= 1.0, PackedVector3Array(), Callable(), Vector3.BACK)
			for tin in flock.tins:
				var from: Vector3 = tin.pos - _ball
				worst["ahead"] = maxf(worst["ahead"], from.z)
				worst["before"] += 1 if from.z > 0.6 and absf(from.x) < 2.5 else 0
				# One the ball has just hit is on its way aside.
				worst["over"] += 1 if tin.state != FloatFlock.KNOCKED and absf(from.x) < 1.0 and absf(from.z) < 6.0 and from.y > 0.6 else 0
		worst["gone"] += 5 - flock.following()
	var what := "quiet stretch at %d m/s, %d Hz" % [pace, hz]
	_t.check(what + ": nobody gets ahead", worst["ahead"] < 1.8, "%.1f m" % worst["ahead"])
	_t.eq(what + ": the middle before the ball stays free", worst["before"], 0)
	_t.eq(what + ": nobody hops over the ball or its track", worst["over"], 0)
	_t.eq(what + ": and all are still with it", worst["gone"], 0)


func _a_hit_in_a_quiet_stretch_goes_aside(hz: int, pace: float) -> void:
	var quiet: Array[Rect2] = [Rect2(-50.0, 30.0, 100.0, 2000.0)]
	var before := 0
	var rode := 0
	for group in 8:
		var flock := FloatFlock.new()
		flock.setup(ROWS, group, _flat, Callable(), quiet)
		_ball = Vector3(0.0, 1.0, -90.0)
		_fall = 0.0
		_roll(flock, 150.0 / pace, hz, pace)
		flock.tins[0].pos = _ball + Vector3(0.3, -0.7, 1.6)
		flock.tins[0].vel = Vector3.ZERO
		_roll(flock, 0.6, hz, pace)
		for i in roundi(2.0 * hz):
			_roll(flock, 1.0 / hz, hz, pace)
			for tin in flock.tins:
				var from: Vector3 = tin.pos - _ball
				before += 1 if from.z > 1.0 and absf(from.x) < 2.5 else 0
				rode += 1 if tin.state == FloatFlock.PERCHED else 0
	var what := "a hit in a quiet stretch at %d m/s, %d Hz" % [pace, hz]
	_t.eq(what + ": nothing is thrown on before the ball", before, 0)
	_t.eq(what + ": and nobody rides on it", rode, 0)


func _a_hit_never_carries_over_the_end(hz: int) -> void:
	var ends: Array[Rect2] = [Rect2(-60.0, 60.0, 120.0, 30.0)]
	for state: int in [FloatFlock.KNOCKED, FloatFlock.SCATTERED, FloatFlock.OVERRUN]:
		var flock := FloatFlock.new()
		flock.setup(ROWS, 7, _flat, Callable(), [] as Array[Rect2], ends)
		_ball = Vector3(0.0, 1.0, 49.0)
		for tin in flock.tins:
			tin.pos = Vector3(tin.id * 2.0, 0.5, 57.5)
			tin.vel = Vector3(3.0, 8.0, 32.0)
			tin.slot = tin.id
			tin.along = true
			tin.state = state
		var past := [-INF]
		_roll(flock, 2.0, hz, 0.0, func(_at: float) -> void:
			for tin in flock.tins:
				past[0] = maxf(past[0], tin.pos.z))
		_t.check("thrown at the end in state %d, %d Hz: nobody flies in" % [state, hz], past[0] < 60.0, "%.1f m" % past[0])


# A rival lands beside the ball, in the open and shortly before the end of their way.
func _makes_room_for_the_rival(hz: int) -> void:
	for near_end: bool in [false, true]:
		var flock := FloatFlock.new()
		var ends: Array[Rect2] = []
		if near_end:
			ends.append(Rect2(-60.0, 60.0, 120.0, 40.0))
		flock.setup(ROWS, 7, _flat, Callable(), [] as Array[Rect2], ends)
		_ball = Vector3(0.0, 1.0, -90.0)
		_fall = 0.0
		_roll(flock, 6.8, hz, 18.0)
		var rival := _ball + Vector3(7.0, 0.0, 6.0)
		var nearest := INF
		var past := -INF
		for i in hz * 4:
			flock.step(1.0 / hz, _ball, Vector3(0.0, 0.0, 2.0), true, PackedVector3Array(), Callable(), Vector3.BACK, rival)
			for tin in flock.tins:
				past = maxf(past, tin.pos.z)
				if i > hz * 2:
					nearest = minf(nearest, minf(tin.pos.distance_to(rival), tin.pos.distance_to(_ball)))
		var what := "a rival, %s, %d Hz" % ["before the end" if near_end else "in the open", hz]
		_t.check(what + ": they leave both alone", nearest > 13.0, "%.1f m" % nearest)
		_t.check(what + ": and stay out of the end", not near_end or past < 60.0, "%.1f m" % past)
		if not near_end:
			_roll(flock, 5.0, hz, 14.0)
			_t.eq(what + ": once it is gone they run along again", flock.beside().size(), 5)

	var waiting := FloatFlock.new()
	waiting.setup(ROWS, 7, _flat, Callable())
	for i in hz * 2:
		waiting.step(1.0 / hz, Vector3(0.0, 1.0, -20.0 + 18.0 * i / hz), Vector3(0.0, 0.0, 18.0), true, PackedVector3Array(), Callable(), Vector3.BACK, Vector3(-6.0, 1.0, 5.0))
	_t.check("a rival, %d Hz: who waits there does not start" % hz, waiting.tins.all(func(tin) -> bool: return tin.state == FloatFlock.REST))


# The way of the floats ends 60 m on. One time the ball rolls on, one time it brakes just before and then goes, one time
# it carries one of them on top, one time something breaks at the edge.
func _says_goodbye_at_the_end(hz: int, pace: float) -> void:
	var end := 60.0
	for how: String in ["on", "brake", "carry", "smash"]:
		var flock := FloatFlock.new()
		var ends: Array[Rect2] = [Rect2(-60.0, end, 120.0, 300.0)]
		flock.setup(ROWS, 7, _flat, Callable(), [] as Array[Rect2], ends)
		_ball = Vector3(0.0, 1.0, -90.0)
		_fall = 0.0
		_roll(flock, 120.0 / pace, hz, pace)
		var past := [-INF]
		var high := [0.0]
		var each := func(_at: float) -> void:
			for tin in flock.tins:
				past[0] = maxf(past[0], tin.pos.z)
				high[0] = maxf(high[0], tin.pos.y) if tin.state == FloatFlock.BYE else high[0]
		if how == "carry":
			flock.tins[0].state = FloatFlock.PERCHED
			flock.tins[0].wait = 60.0
		var to_edge := (end - _ball.z) / pace
		if how == "smash":
			_roll(flock, maxf(to_edge - 1.3, 0.0), hz, pace, each)
			flock.scare(_ball - Vector3.BACK * 5.0)
			to_edge = (end - _ball.z) / pace
		if how == "brake":
			_roll(flock, to_edge - 0.4, hz, pace, each)
			_roll(flock, 0.6, hz, 1.0, each)
			to_edge = (end - _ball.z) / pace
		_roll(flock, to_edge + 0.2, hz, pace, each)
		_roll(flock, 2.0, hz, minf(pace, 12.0), each)
		var what := "the end, %s, at %d m/s, %d Hz" % [how, pace, hz]
		_t.check(what + ": nobody goes in", past[0] < end, "%.1f m" % (past[0] - end))
		_t.eq(what + ": all wave", flock.tins.filter(func(tin) -> bool: return tin.state == FloatFlock.BYE).size(), 5)
		_t.check(what + ": they jump for it", high[0] > 1.2, "%.1f m" % high[0])
		var stands := flock.tins.filter(func(tin) -> bool: return tin.pos.z > end - 12.0 and Vector2(tin.vel.x, tin.vel.z).length() < 1.0).size()
		_t.check(what + ": standing at the edge", stands >= 4, "%d, %s" % [stands, str(flock.tins.map(func(tin) -> float: return snappedf(tin.pos.z - end, 0.1)))])
		_t.eq(what + ": nobody is sad", flock.happened.filter(func(thing: Array) -> bool: return thing[0] in ["lost", "left"]).size(), 0)


# As in the Dam: the last quiet stretch ends 26 m before the end of their way. Only from there may they get ahead, or
# along both sides from 60 m before the end.
# The ball comes past while they stand and wave. Behind the camera a goodbye is for nobody.
func _the_goodbye_is_seen(hz: int, pace: float, least_s: float) -> void:
	var flock := FloatFlock.new()
	var behind: Array[Rect2] = [Rect2(-60.0, -45.0, 120.0, 79.0)]
	var ends: Array[Rect2] = [Rect2(-60.0, 60.0, 120.0, 300.0)]
	var ahead: Array[Rect2] = [Rect2(-21.0, 0.0, 14.0, 60.0), Rect2(7.0, 0.0, 14.0, 60.0)]
	flock.setup([{"id": "puddle", "at": [6.0, -60.0], "count": [5, 5]}], 7, _flat, Callable(), behind, ends, ahead)
	_ball = Vector3(0.0, 1.0, -140.0)
	_fall = 0.0
	var told := {"seen": 0.0, "near": INF, "astray": false, "before": 0}
	_roll(flock, 210.0 / pace, hz, pace, func(_at: float) -> void:
		# One of them is just crossing over behind the ball.
		if not told["astray"] and _ball.z > 34.0:
			told["astray"] = true
			flock.tins[0].pos = _ball + Vector3(0.3, -0.7, -5.0)
		var waving := flock.tins.filter(func(tin) -> bool: return tin.state == FloatFlock.BYE and tin.pos.z > _ball.z + 2.0)
		for tin in flock.tins:
			if _ball.z > -45.0 and _ball.z < 34.0 and tin.state == FloatFlock.BYE and tin.pos.z > _ball.z + 1.0 and absf(tin.pos.x) < 6.9:
				told["before"] += 1
			if tin.state == FloatFlock.BYE:
				told["near"] = minf(told["near"], tin.pos.distance_to(_ball - Vector3.UP))
		var all := flock.tins
		flock.tins = waving
		# At speed the camera opens to 85 degrees, and whoever is ahead looks smaller.
		told["seen"] += 1.0 / hz if mini(_seen(flock, TOLD_PX), _seen(flock, TOLD_PX, 85.0)) >= 2 else 0.0
		flock.tins = all)
	var what := "a goodbye at %d m/s, %d Hz" % [pace, hz]
	_t.check(what + ": two or more are seen ahead, waving", told["seen"] >= least_s, "%.2f s" % told["seen"])
	_t.eq(what + ": nobody runs ahead for it in the middle of the quiet stretch", told["before"], 0)
	_t.check(what + ": and nobody runs through the ball for it", told["near"] > 1.6, "%.1f m" % told["near"])


func _goes_on_after_a_goodbye() -> void:
	for back: bool in [true, false]:
		var flock := FloatFlock.new()
		var ends: Array[Rect2] = [Rect2(-60.0, 60.0, 120.0, 30.0)]
		flock.setup(ROWS, 7, _flat, Callable(), [] as Array[Rect2], ends)
		_ball = Vector3(0.0, 1.0, -90.0)
		_fall = 0.0
		_roll(flock, 8.5, 60, 18.0)
		if back:
			_roll(flock, 6.0, 60, -16.0)
			_t.eq("the ball comes back out: they run along again", flock.following(), 5)
		else:
			_roll(flock, 12.0, 60, 18.0)
			_t.eq("the ball is gone: they lie at home again", flock.tins.filter(func(tin) -> bool: return tin.state == FloatFlock.REST).size(), 5)


func _swims_when_the_water_comes() -> void:
	var flock := FloatFlock.new()
	var level := [-INF]
	flock.setup(ROWS, 7, _flat, func(_at: Vector3) -> float: return level[0])
	_ball = Vector3(0.0, 1.0, -90.0)
	_fall = 0.0
	_roll_until_beside(flock, 18.0)
	flock.happened.clear()
	level[0] = 1.2
	_roll(flock, 1.5, 60, 18.0)
	_t.eq("each is glad once", flock.happened.filter(func(thing: Array) -> bool: return thing[0] == "first_swim").size(), 5)
	var up := true
	for tin in flock.beside():
		up = up and absf(tin.pos.y - 1.28) < 0.15
	_t.check("they ride on top of the water, not on the ground", up and flock.beside().size() == 5)


func _degenerate_enemy_segment() -> void:
	var flock := _flock()
	_roll_until_beside(flock, 18.0)
	var foot := _ball - Vector3.UP * FloatFlock.BALL_M
	# Enemy coincident with ball foot (seg_sq == 0.0): must remain finite and keep tins running cleanly.
	var enemies := PackedVector3Array([foot])
	var all_finite := true
	for i in 60:
		_ball += Vector3(0.0, 0.0, 18.0) / 60.0
		enemies[0] = _ball - Vector3.UP * FloatFlock.BALL_M
		flock.step(1.0 / 60.0, _ball, Vector3(0.0, 0.0, 18.0), true, enemies, Callable(), Vector3.BACK)
		for tin in flock.tins:
			if not tin.pos.is_finite() or not tin.dodge.is_finite():
				all_finite = false
	_t.check("coincident enemy segment stays finite and stable", all_finite and flock.beside().size() == 5)
