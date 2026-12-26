extends RefCounted

# A way over the ground from the ball to a gate that goes round what stands between. It is looked for in small bites, a
# few casts each tick, in steps of STEP_M on a grid that starts at the ball. Then every corner it can do without is cut.

const STEP_M := 6.0
const CAST_M := 3.0
# Ground that falls or climbs more than this over one cast is an edge or a wall.
const RISE_M := 2.4
# A tick ends its bite once it has made so many.
const CASTS_A_TICK := 10
# So many places are looked at before it gives up.
const MOST_CELLS := 500
const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

# From the ball to the gate with all corners between; empty as long as none is found.
var corners: Array[Vector3] = []
var done := false

var _ground: Callable
var _blocked: Callable
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _open := {Vector2i.ZERO: 0.0}
var _long := {Vector2i.ZERO: 0.0}
var _came := {}
var _looked := {}
var _rough: Array[Vector3] = []
var _at := 0
var _try := 0
var _casts := 0
# The place whose neighbours are looked at, and the next one of them.
var _here := Vector2i.ZERO
var _side := SIDES.size()
var _straight := true


# `ground` tells the height at x, z, and `blocked` whether something stands in a ball's way between two places on it.
func _init(ground: Callable, blocked: Callable, from: Vector3, to: Vector3) -> void:
	_ground = ground
	_blocked = blocked
	_from = from
	_to = to


func from() -> Vector3:
	return _from


func step() -> void:
	_casts = 0
	while not done and _casts < CASTS_A_TICK:
		if _straight:
			_straight = false
			if _is_free(_from, _to):
				corners = [_from, _to]
				done = true
		elif not _rough.is_empty():
			_cut()
		elif _side < SIDES.size():
			_look_at(_here + SIDES[_side])
			_side += 1
		else:
			_go_on()


# Whether a ball rolls straight from one place to the other.
func _is_free(from: Vector3, to: Vector3) -> bool:
	var parts := maxi(1, ceili(Vector2(to.x - from.x, to.z - from.z).length() / CAST_M))
	var was := Vector3(from.x, _ground.call(from.x, from.z), from.z)
	for i in parts:
		var at := from.lerp(to, float(i + 1) / parts)
		at.y = _ground.call(at.x, at.z)
		_casts += 1
		if not is_finite(at.y) or absf(at.y - was.y) > RISE_M or _blocked.call(was, at):
			return false
		was = at
	return true


# To the most promising place next. The search is over where the gate is seen from it, or where none is left.
func _go_on() -> void:
	if _open.is_empty() or _looked.size() >= MOST_CELLS:
		done = true
		return
	var best := INF
	for other: Vector2i in _open:
		if _open[other] < best:
			best = _open[other]
			_here = other
	_open.erase(_here)
	_looked[_here] = true
	_side = 0
	if _left(_place(_here)) >= STEP_M * 2.0 or not _is_free(_place(_here), _to):
		return
	_rough = [_to]
	var cell := _here
	while cell != Vector2i.ZERO:
		_rough.push_front(_place(cell))
		cell = _came[cell]
	_rough.push_front(_from)
	corners = [_from]
	_try = _rough.size() - 1


func _look_at(next: Vector2i) -> void:
	var long: float = _long[_here] + Vector2(next - _here).length() * STEP_M
	if _looked.has(next) or long >= float(_long.get(next, INF)) or not _is_free(_place(_here), _place(next)):
		return
	_long[next] = long
	_came[next] = _here
	_open[next] = long + _left(_place(next))


# From the last corner straight to the furthest place that can be reached.
func _cut() -> void:
	if _try > _at + 1 and not _is_free(_rough[_at], _rough[_try]):
		_try -= 1
		return
	_at = _try
	corners.append(_rough[_at])
	_try = _rough.size() - 1
	done = _at == _try


func _place(cell: Vector2i) -> Vector3:
	var at := _from + Vector3(cell.x, 0.0, cell.y) * STEP_M
	if cell != Vector2i.ZERO:
		at.y = _ground.call(at.x, at.z)
	return at


func _left(at: Vector3) -> float:
	return Vector2(_to.x - at.x, _to.z - at.z).length()
