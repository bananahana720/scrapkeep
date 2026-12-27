extends RefCounted

# Finds places between the solids of a running park that let a ball in and not out: ground_traps.gd asks the bare ground,
# this one asks everything that stands on it. A ball-sized shape is set down from the sky on each 2 m cell near a solid.
# From each seat it hops a jump high to the four cells beside it and comes down there, under roofs and on decks too.
# A seat from which no hops lead away from the solids is held.
# It is a sieve and no verdict: a hop is no boost, and a wall that breaks counts as one that stands. Whoever asks tries
# the few places it names with the real ball.
# Machines, gates and lifts are left out: they move.

const Tuning := preload("res://src/movement/tuning.gd")

const STEP := 2.0
const NEAR_M := 8.0
const HOP_M := 3.1
# Under a low roof the ball goes along flat or over a step.
const LOW_HOPS: Array[float] = [1.2, 0.3]
const SEAT_M := 0.02
const SKY_M := 3.0
const DROP_M := 300.0
const SAME_M := 0.7
# Fewer seats than this are a corner, and the wedge rescue looks after those.
const LEAST_SEATS := 4
const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const AWAY := -1

var _space: PhysicsDirectSpaceState3D
var _query := PhysicsShapeQueryParameters3D.new()
var _net := -INF
# From a cell to the top of the solids over it.
var _tops := {}
var _seats := PackedVector3Array()
var _cells: Array[Vector2i] = []
var _at := {}


# `ground` is the name of the bodies that are the land itself.
func _init(root: Node3D, inside: Rect2, net_y: float, ground: String) -> void:
	_space = root.get_world_3d().direct_space_state
	_net = net_y
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS - SEAT_M
	_query.shape = ball
	_query.collision_mask = 1
	var moving: Array[RID] = []
	for body: CollisionObject3D in root.find_children("*", "CollisionObject3D", true, false):
		if not body is StaticBody3D or body is AnimatableBody3D or body.is_in_group("enemy"):
			moving.append(body.get_rid())
		elif body.collision_layer & 1 and body.name != ground:
			_mark(body, inside)
	_query.exclude = moving


func _mark(body: StaticBody3D, inside: Rect2) -> void:
	for part: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
		if part.disabled or part.shape == null:
			continue
		var box := part.global_transform * part.shape.get_debug_mesh().get_aabb()
		var flat := Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(NEAR_M).intersection(inside)
		if not flat.has_area():
			continue
		for z in range(ceili(flat.position.y / STEP), floori(flat.end.y / STEP) + 1):
			for x in range(ceili(flat.position.x / STEP), floori(flat.end.x / STEP) + 1):
				var cell := Vector2i(x, z)
				_tops[cell] = maxf(_tops.get(cell, -INF), box.end.y)


func cells() -> int:
	return _tops.size()


# Each held place as {"seats", "at" (one of its seats), "box" (in x and z)}, the largest first.
func find() -> Array:
	for cell: Vector2i in _tops:
		_drop(Vector3(cell.x * STEP, _tops[cell] + SKY_M, cell.y * STEP), cell)
	var into: Array[PackedInt32Array] = []
	var free := PackedInt32Array()
	var i := 0
	while i < _seats.size():
		for to in _hops(i):
			if to == AWAY:
				free.append(i)
				continue
			while into.size() <= to:
				into.append(PackedInt32Array())
			into[to].append(i)
		i += 1
	into.resize(_seats.size())
	var held := {}
	for seat in _seats.size():
		held[seat] = true
	while not free.is_empty():
		var seat := free[-1]
		free.resize(free.size() - 1)
		if held.erase(seat):
			free.append_array(into[seat])
	return _pools(held)


func _cast(from: Vector3, motion: Vector3) -> float:
	_query.transform.origin = from
	_query.motion = motion
	return _space.cast_motion(_query)[0]


# The seat a ball let go at `from` comes to, or AWAY over a net or nothing at all.
func _drop(from: Vector3, cell: Vector2i) -> int:
	var share := _cast(from, Vector3.DOWN * DROP_M)
	var y := from.y - DROP_M * share
	if share >= 1.0 or y < _net:
		return AWAY
	var here: PackedInt32Array = _at.get(cell, PackedInt32Array())
	for seat in here:
		if absf(_seats[seat].y - y) < SAME_M:
			return seat
	here.append(_seats.size())
	_at[cell] = here
	_seats.append(Vector3(from.x, y, from.z))
	_cells.append(cell)
	return _seats.size() - 1


func _hops(seat: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var from := _seats[seat] + Vector3.UP * SEAT_M
	var up := HOP_M * _cast(from, Vector3.UP * HOP_M)
	for side in SIDES:
		var cell := _cells[seat] + side
		if not _tops.has(cell):
			# Out of the solids' reach the way is the ground's own, if none of them stands in it.
			if _cast(from + Vector3.UP * up, Vector3(side.x, 0.0, side.y) * STEP) >= 1.0:
				return PackedInt32Array([AWAY])
			continue
		for hop: float in [up] + LOW_HOPS:
			if hop > up or _cast(from + Vector3.UP * hop, Vector3(side.x, 0.0, side.y) * STEP) < 1.0:
				continue
			out.append(_drop(from + Vector3(side.x * STEP, hop, side.y * STEP), cell))
			break
	return out


func _pools(held: Dictionary) -> Array:
	var out := []
	while not held.is_empty():
		var first: int = held.keys()[0]
		held.erase(first)
		var pool := PackedInt32Array([first])
		var box := Rect2(_seats[first].x, _seats[first].z, 0.0, 0.0)
		var i := 0
		while i < pool.size():
			box = box.expand(Vector2(_seats[pool[i]].x, _seats[pool[i]].z))
			for side in SIDES:
				for seat: int in _at.get(_cells[pool[i]] + side, PackedInt32Array()):
					if absf(_seats[seat].y - _seats[pool[i]].y) < HOP_M and held.erase(seat):
						pool.append(seat)
			i += 1
		if pool.size() >= LEAST_SEATS:
			@warning_ignore("integer_division")
			out.append({"seats": pool.size(), "at": _seats[pool[pool.size() / 2]], "box": box})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["seats"] > b["seats"])
	return out
