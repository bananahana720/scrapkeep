extends SceneTree

# The tank floats of the waterworks (float_flock.gd): they fall in behind a rolling ball, jump where it jumped, one
# after the other, scatter when something breaks and come back, hide from danger, and never move the ball.

const T := preload("res://tests/support/t.gd")
const FloatFlock := preload("res://src/presentation/float_flock.gd")

const ROWS := [{"id": "puddle", "at": [6.0, 0.0], "count": [5, 5]}]

var _t := T.new("float_flock_test")
var _ball := Vector3.ZERO
var _fall := 0.0


func _initialize() -> void:
	for hz: int in [60, 90, 120]:
		_joins_and_keeps_up(hz)
		_jumps_in_turn(hz)
		_scatters_and_returns(hz)
	_hides()
	_goes_round_a_stopped_ball()
	_twenty_knocks()
	_same_seed_same_group()
	_never_ahead_where_the_way_teaches()
	_swims_when_the_water_comes()
	quit(_t.verdict())


func _flat(_x: float, _z: float) -> float:
	return 0.0


func _flock(rows := ROWS) -> FloatFlock:
	var flock := FloatFlock.new()
	flock.setup(rows, 7, _flat)
	_ball = Vector3(0.0, 1.0, -60.0)
	_fall = 0.0
	return flock


func _roll(flock: FloatFlock, seconds: float, hz: int, pace: float, dangers := PackedVector3Array(), each := Callable()) -> void:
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
		flock.step(dt, _ball, Vector3(0.0, _fall, pace), grounded, Vector3.UP, dangers)
		if each.is_valid():
			each.call(i * dt)


func _joins_and_keeps_up(hz: int) -> void:
	var flock := _flock()
	_roll(flock, 2.0, hz, 20.0)
	_t.eq("%d Hz: nobody moves before the ball is there" % hz, flock.following(), 0)
	_roll(flock, 5.0, hz, 20.0)
	_t.eq("%d Hz: all five fall in" % hz, flock.in_row().size(), 5)
	var back: float = _ball.z - flock.in_row().back().pos.z
	_t.check("%d Hz: the row ends where the camera still sees it" % hz, back < 9.0, "%.1f m behind" % back)
	_t.check("%d Hz: the first is behind the ball" % hz, _ball.z - flock.in_row()[0].pos.z > 1.3)


func _jumps_in_turn(hz: int) -> void:
	var flock := _flock()
	_roll(flock, 7.0, hz, 20.0)
	_fall = 9.0
	_ball.y = 1.01
	var first := {}
	_roll(flock, 1.6, hz, 20.0, PackedVector3Array(), func(at: float) -> void:
		for tin in flock.in_row():
			if tin.aloft and not first.has(tin.id):
				first[tin.id] = [at, tin.slot])
	var order := first.values()
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	_t.eq("%d Hz: all five jump" % hz, order.size(), 5)
	var in_turn := true
	for i in range(1, order.size()):
		in_turn = in_turn and order[i][0] > order[i - 1][0]
	_t.check("%d Hz: one after the other" % hz, in_turn, str(order))


func _scatters_and_returns(hz: int) -> void:
	var flock := _flock()
	_roll(flock, 7.0, hz, 18.0)
	flock.scare(_ball)
	_roll(flock, 0.4, hz, 18.0)
	_t.eq("%d Hz: a smash empties the row" % hz, flock.in_row().size(), 0)
	_roll(flock, 5.0, hz, 18.0)
	_t.eq("%d Hz: all are back within five seconds" % hz, flock.in_row().size(), 5)


func _hides() -> void:
	var flock := _flock()
	_roll(flock, 7.0, 60, 16.0)
	var danger := PackedVector3Array([_ball + Vector3(0.0, 0.0, 14.0)])
	_roll(flock, 1.0, 60, 2.0, danger)
	_t.eq("in a fight nobody is in the row", flock.in_row().size(), 0)
	var clear := true
	for tin in flock.tins:
		clear = clear and absf(tin.pos.x) > 3.0
	_t.check("they lie beside the line, not on it", clear)
	_roll(flock, 5.0, 60, 16.0)
	_t.eq("when it is over they come back", flock.in_row().size(), 5)


func _goes_round_a_stopped_ball() -> void:
	var flock := _flock()
	_roll(flock, 7.0, 60, 22.0)
	var nearest := [INF]
	_roll(flock, 5.0, 60, 0.0, PackedVector3Array(), func(_at: float) -> void:
		for tin in flock.tins:
			if tin.state != FloatFlock.PERCHED:
				nearest[0] = minf(nearest[0], tin.pos.distance_to(_ball)))
	_t.check("nobody goes through a stopped ball", nearest[0] > FloatFlock.BALL_M, "%.2f m" % nearest[0])
	_t.eq("one sits on top", flock.tins.filter(func(tin) -> bool: return tin.state == FloatFlock.PERCHED).size(), 1)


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
		flock.trail.clear()
		tin.state = FloatFlock.JOIN
		tin.touched = 0.0
		tin.wait = 9.0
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
			places.append(Rect2(-50.0, 40.0, 100.0, 400.0))
		flock.setup(ROWS, 7, _flat, Callable(), places)
		_ball = Vector3(0.0, 1.0, -60.0)
		_roll(flock, 6.0, 60, 22.0)
		var ahead := [-INF]
		var watch := func(_at: float) -> void:
			for tin in flock.tins:
				ahead[0] = maxf(ahead[0], tin.pos.z - _ball.z)
		_roll(flock, 0.8, 60, 0.0, PackedVector3Array(), watch)
		_roll(flock, 1.5, 60, 20.0, PackedVector3Array(), watch)
		flock.scare(_ball)
		_roll(flock, 1.5, 60, 20.0, PackedVector3Array(), watch)
		if held:
			_t.check("nobody gets ahead of the ball there", ahead[0] < 0.5, "%.1f m ahead" % ahead[0])
		else:
			_t.check("elsewhere a ball that brakes is overrun", ahead[0] > 1.0, "%.1f m ahead" % ahead[0])


func _swims_when_the_water_comes() -> void:
	var flock := FloatFlock.new()
	var level := [-INF]
	flock.setup(ROWS, 7, _flat, func(_at: Vector3) -> float: return level[0])
	_ball = Vector3(0.0, 1.0, -60.0)
	_roll(flock, 6.0, 60, 18.0)
	flock.happened.clear()
	level[0] = 1.2
	_roll(flock, 1.0, 60, 18.0)
	_t.eq("each is glad once", flock.happened.filter(func(thing: Array) -> bool: return thing[0] == "first_swim").size(), 5)
	var up := true
	for tin in flock.in_row():
		up = up and absf(tin.pos.y - 1.28) < 0.15
	_t.check("they ride on top of the water, not on the ground", up and flock.in_row().size() == 5)
