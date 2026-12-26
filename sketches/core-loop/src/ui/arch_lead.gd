extends RefCounted

# Where the goal lamp may lead once the way out is open: to an arch the ball can roll to from where it is, or, while
# something stands before every one of them, first to a place beside it from which the way to an arch is clear.
# It looks a few times a second and only while the ball rolls. With no way found every arch is as good as before.

const LOOK_S := 0.12
# So far ahead of the ball the way is looked at. What stands further off is seen in time as it comes nearer.
const AHEAD_M := 130.0
# A ball rolls down over a ledge this deep. Deeper is no way.
const LEDGE_M := 6.0
# The posts of the arch itself stand in nobody's way.
const ARCH_M := 8.0
# How wide the way must stay clear, in metres to each side: more to be taken than to be kept. Nobody steers to the metre.
const KEEPS_M := 2.6
const TAKES_M := 4.0
# It parts from the sides of the ball and is that wide so far on. One to be taken is looked at to its end.
const BALL_M := 0.8
const WIDE_AT_M := 35.0
# So long the other answer must hold before it counts.
const SHUT_S := 0.2
const OPEN_S := 0.6
# What it leads to stays for so long at least, but for a place the ball has come to.
const HOLDS_S := 1.2
# On the way to a place beside an obstacle it stays longer, or the lamp would go there and straight back.
const HOLDS_STOP_S := 3.0
# The places round something in the way: degrees off the straight way, and metres from the ball.
const TURNS := [25.0, 50.0, 75.0, 100.0, 130.0]
const REACHES := [18.0, 36.0, 60.0]
# This near the place all arches are looked at anew. One that leads no further is given up when the ball stands on it.
const THERE_M := 8.0
const ON_IT_M := 3.0
const LOST_M := 80.0
const AGAIN_S := 1.0
# A place it does not come to in so long was no good: then the arches lead by themselves for a while.
const STOP_S := 7.0
const ALONE_S := 6.0
# This near an arch it goes in by itself.
const AT_ARCH_M := 20.0
# After so long in the air the ball is somewhere else, and what was seen from up there is worth nothing.
const FLOWN_S := 0.5

var _arches: Array[Vector3] = []
# For each arch {open, since}: since when the last looks say otherwise, -1 while they agree.
var _ways: Array[Dictionary] = []
var _stop := Vector3.INF
var _stop_shut_at := -1.0
var _there := false
var _leads: Array[Vector3] = []
var _left: Array[Vector3] = []
var _clock := 0.0
var _led_since := -INF
var _look_at := 0.0
var _search_at := 0.0
var _turn := 0
var _at_lit := false
var _shut := false
var _air_s := 0.0


# `lit` is where the lamp points now. `rolls` says of two places whether the ball can roll from one to the other, `ground` how high the ground is at x, z.
func step(delta: float, ball: Vector3, grounded: bool, lit: Vector3, arches: Array[Vector3], rolls: Callable, ground: Callable) -> void:
	if arches != _arches:
		_begin(arches)
	_clock += delta
	_air_s = 0.0 if grounded and _air_s < FLOWN_S else _air_s + delta
	if grounded and _air_s >= FLOWN_S:
		_begin(arches)
	if arches.is_empty() or not grounded or not _stop.is_finite() and _flat(_nearest(ball) - ball).length() < AT_ARCH_M:
		return
	if _stop.is_finite() and _clock - _led_since > STOP_S:
		_stop = Vector3.INF
		_left.clear()
		_search_at = _clock + ALONE_S
		_leads = arches.duplicate()
	if _stop.is_finite() and not _there and _flat(_stop - ball).length() < THERE_M:
		_there = true
		_ways.clear()
	if _ways.is_empty():
		for at in arches:
			_ways.append({"open": not (_shut and at == lit) and _clear(ball, at, TAKES_M, rolls), "since": -1.0})
		_shut = false
	elif _clock >= _look_at:
		_look_at = _clock + LOOK_S
		_look(ball, lit, rolls)
		if _ways.is_empty():
			return
	var open: Array[Vector3] = []
	for i in arches.size():
		if _ways[i].open:
			open.append(arches[i])
	if not open.is_empty():
		_left.clear()
		_search_at = 0.0
		if _lead_to(open):
			_stop = Vector3.INF
	elif not _stop.is_finite():
		_search(ball, rolls, ground)


# Whether it leads there now.
func _lead_to(places: Array[Vector3]) -> bool:
	if places == _leads:
		return true
	var fewer := places.all(func(at: Vector3) -> bool: return at in _leads)
	if fewer:
		# It goes on to one that it led to all along.
		_leads = places.duplicate()
		return true
	if _clock - _led_since < (HOLDS_STOP_S if _stop.is_finite() else HOLDS_S) and not (_there and _stop.is_finite()):
		return false
	_leads = places.duplicate()
	_led_since = _clock
	return true


# The places the lamp may lead to now.
func leads() -> Array[Vector3]:
	return _leads


# The place beside an obstacle that it leads to first, INF while it leads to an arch.
func stop() -> Vector3:
	return _stop


func _begin(arches: Array[Vector3]) -> void:
	_arches = arches.duplicate()
	_leads = arches.duplicate()
	_ways.clear()
	_left.clear()
	_shut = false
	_air_s = 0.0
	_stop = Vector3.INF
	_search_at = 0.0
	_led_since = -INF


# One way each time: the one the lamp points along every other time, the rest in turn.
func _look(ball: Vector3, lit: Vector3, rolls: Callable) -> void:
	var which := _arches.find(lit)
	_at_lit = not _at_lit
	if not _at_lit or which < 0:
		_turn = (_turn + 1) % (_arches.size() + int(_stop.is_finite()))
		which = _turn
	if which == _arches.size():
		_look_at_stop(ball, rolls)
		return
	var way := _ways[which]
	if _clear(ball, _arches[which], KEEPS_M if way.open else TAKES_M, rolls) == way.open:
		way.since = -1.0
	elif way.since < 0.0:
		way.since = _clock
	elif _clock - way.since >= (SHUT_S if way.open else OPEN_S):
		way.open = not way.open
		way.since = -1.0
		if not way.open and _arches[which] == lit:
			# What shut this one may stand before the others too: all are looked at anew before it goes on.
			_ways.clear()
			_shut = true
			_led_since = -INF


func _look_at_stop(ball: Vector3, rolls: Callable) -> void:
	var off := _flat(_stop - ball).length()
	if off < ON_IT_M or off > LOST_M:
		_stop = Vector3.INF
	elif _clear(ball, _stop, KEEPS_M, rolls):
		_stop_shut_at = -1.0
	elif _stop_shut_at < 0.0:
		_stop_shut_at = _clock
	elif _clock - _stop_shut_at >= SHUT_S:
		_stop = Vector3.INF


# One place in each step, the shortest way round first. It waits while the lamp has to stay where it is.
func _search(ball: Vector3, rolls: Callable, ground: Callable) -> void:
	if _clock - _led_since < HOLDS_S:
		return
	if _left.is_empty():
		if _clock < _search_at:
			return
		_search_at = _clock + AGAIN_S
		_left = _places(ball, ground)
	var place: Vector3 = _left.pop_front()
	if _clear(ball, place, TAKES_M, rolls) and _arches.any(func(at: Vector3) -> bool: return _clear(place, at, TAKES_M, rolls)):
		_stop = place
		_stop_shut_at = -1.0
		_there = false
		_left.clear()
		_lead_to([_stop])
	elif _left.is_empty():
		_lead_to(_arches)


func _places(ball: Vector3, ground: Callable) -> Array[Vector3]:
	var rows := []
	var goal := _nearest(ball)
	var way := _flat(goal - ball).normalized()
	for reach: float in REACHES:
		for turn: float in TURNS:
			for side: float in [-1.0, 1.0]:
				var at := ball + way.rotated(Vector3.UP, deg_to_rad(turn * side)) * reach
				at.y = ground.call(at.x, at.z)
				rows.append([reach + _flat(_nearest(at) - at).length(), at])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[Vector3] = []
	out.assign(rows.map(func(row: Array) -> Vector3: return row[1]))
	return out


func _nearest(from: Vector3) -> Vector3:
	var best := _arches[0]
	for at in _arches:
		if _flat(at - from).length_squared() < _flat(best - from).length_squared():
			best = at
	return best


# The middle of the way and both its sides.
static func _clear(from: Vector3, to: Vector3, wide: float, rolls: Callable) -> bool:
	var way := _flat(to - from)
	var far := minf(way.length() - ARCH_M, AHEAD_M)
	if far <= 0.0:
		return true
	way = way.normalized()
	if not rolls.call(from, from + way * far):
		return false
	var ends := [minf(far, WIDE_AT_M)]
	if wide >= TAKES_M and far > WIDE_AT_M:
		ends.append(far)
	for side: Vector3 in [way.cross(Vector3.UP), Vector3.UP.cross(way)]:
		for end: float in ends:
			if not rolls.call(from + side * BALL_M, from + way * end + side * wide):
				return false
	return true


static func _flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0.0, way.z)
