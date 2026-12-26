extends RefCounted
# The way of a machine that something solid keeps from the ball: round it, through whatever door stands open. It is
# searched on a grid, a few steps in each physics step for all machines together, and tried with the machine's own body.
# It only advises: the machine walks by itself.

const CELL_M := 1.5
# So far from the ball it still looks, for another side of it only this near, and at so many places before it gives up.
const FURTHEST_M := 55.0
const ROUND_BALL_M := 14.0
const MOST_PLACES := 2500
# More than this up or down from one place to the next is a wall or a drop. A kerb lower than this it steps over.
const STEP_M := 1.0
const LIFT_M := 0.15
# Another side of the ball is at least this far round it.
const OTHER_SIDE := PI / 3.0
const WORLD_LAYER := 1
const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

static var tries_a_step := 12
static var _step := -1
static var _tries := 0

# The places to walk to, one after the other, once `found`.
var points: Array[Vector3] = []
var found := false
var failed := false
var goal := Vector3.ZERO

var _walker: CharacterBody3D
var _reach := 0.0
var _not_from: Array[Vector3] = []
var _stands_m := 0.0
var _spots := {Vector2i.ZERO: Vector3.ZERO}
var _costs := {Vector2i.ZERO: 0.0}
var _from := {}
var _done := {}
# Places to go on from, as [estimated metres in all, place].
var _open: Array[Array] = [[0.0, Vector2i.ZERO]]


static func _reset() -> void:
	tries_a_step = 12
	_step = -1
	_tries = 0


# From where `walker` stands to a place within `reach` of `ball` that sees it, on none of the sides `not_from`.
func _init(walker: CharacterBody3D, ball: Vector3, reach: float, not_from: Array[Vector3] = []) -> void:
	_walker = walker
	_not_from = not_from
	goal = ball
	_reach = reach
	_spots[Vector2i.ZERO] = walker.global_position
	_stands_m = walker.global_position.y - _floor_at(walker.global_position, 4.0)


# Looks on. Call it once in each physics step until it `found` a way or `failed`.
func look() -> void:
	var now := Engine.get_physics_frames()
	if now != _step:
		_step = now
		_tries = 0
	while _tries < tries_a_step and not found and not failed:
		if _open.is_empty() or _done.size() >= MOST_PLACES or not is_finite(_stands_m):
			failed = true
			return
		var at: Vector2i = _open.pop_front()[1]
		if _done.has(at):
			continue
		_done[at] = true
		_tries += 1
		if _serves(_spots[at]):
			_trace(at)
			return
		for side in SIDES:
			_try_side(at, side)


func _try_side(at: Vector2i, side: Vector2i) -> void:
	var next := at + side
	if _done.has(next):
		return
	var here: Vector3 = _spots[at]
	var there := here + Vector3(side.x, 0.0, side.y) * CELL_M
	var cost: float = _costs[at] + side.length() * CELL_M
	if cost >= _costs.get(next, INF) or flat(there, goal) > (FURTHEST_M if _not_from.is_empty() else ROUND_BALL_M):
		return
	_tries += 1
	there.y = _floor_at(there, _stands_m) + _stands_m
	if not is_finite(there.y) or absf(there.y - here.y) > STEP_M:
		return
	if _walker.test_move(Transform3D(_walker.global_basis, here + Vector3.UP * LIFT_M), there - here):
		return
	_spots[next] = there
	_costs[next] = cost
	_from[next] = at
	var entry := [cost + flat(there, goal), next]
	_open.insert(_open.bsearch_custom(entry, func(a: Array, b: Array) -> bool: return a[0] < b[0]), entry)


func _serves(at: Vector3) -> bool:
	var side := (at - goal) * Vector3(1.0, 0.0, 1.0)
	if side.length() > _reach or _not_from.any(func(old: Vector3) -> bool: return side.angle_to(old) < OTHER_SIDE):
		return false
	var ray := PhysicsRayQueryParameters3D.create(at, goal, WORLD_LAYER, [_walker.get_rid()])
	return _walker.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _trace(at: Vector2i) -> void:
	found = true
	while _from.has(at):
		points.push_front(_spots[at])
		at = _from[at]


# INF where there is none within `STEP_M` of the feet.
func _floor_at(at: Vector3, feet: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * (feet + STEP_M), WORLD_LAYER, [_walker.get_rid()])
	var hit := _walker.get_world_3d().direct_space_state.intersect_ray(ray)
	return INF if hit.is_empty() else hit["position"].y


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
