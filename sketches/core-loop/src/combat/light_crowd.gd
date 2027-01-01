extends Node3D
@warning_ignore_start("return_value_discarded")
## A crowd of light machines: plain numbers in packed arrays and one batch of drawings for each kind, no body and no
## node for any of them. They run for the ball, heap up where it is tight, climb over what stands in their way on each
## other's backs, come down when the foot of a heap is hit, and fly when the ball ploughs through them. The ball is only
## ever read here: nothing in this file can slow or turn it.

## Where the crowd was mown down in this step, how many fell, and how fast the ball or the blow was.
signal mown(at: Vector3, count: int, speed: float)
## So many stand upright at the ball and are still closing in on it. Said once for every DECIDE_EVERY steps.
signal touched_ball(at: Vector3, count: int)

## As many as there is room for. `limit` may be set lower for a weaker machine.
const LIMIT := 600

const CELL_M := 1.2
const SIDE := 128
const WRAP := SIDE - 1
const SQUARES := SIDE * SIDE
const ABREAST := 2
const STOREY_M := 0.62
const HIGHEST := 7
const RUN_MPS := 12.5
const AWAY_MPS := 16.0
const SPREAD := 1.7
const TURN_RATE := 9.0
const DECIDE_EVERY := 3
const STEP_UP_M := 1.0
const CLIMB_MPS := 5.5
const GRAVITY := 24.0
const HALF_WIDTH_M := 0.5
# Around the ball a heap may only rise this steeply, so that the ball stays in sight.
const DISH := 0.75
const DISH_FROM_M := 2.6
const MOW_FROM_MPS := 5.0
const BOWL_FROM_MPS := 8.0
const BOWL_KEEP := 0.72
const TOUCH_M := 0.35
const DOWN_S := 0.9
const FLIGHT_S := 4.0
const LEAVE_S := 5.0
const SINK_S := 0.8
const ARRIVED_M := 3.0
const STATIC_MASK := 1
# Looks at the park's solid things, a few squares of the grid in every step.
const LOOKS_A_STEP := 32
const KNEE_M := 0.7
const OVER_M := 7.0
const FLOATS := 16
# A run: they lean into it and hop from step to step, each in a time of its own.
const STRIDES_PER_S := 2.6
const LEAN := 0.16
const ROCK := 0.13
const HOP_M := 0.16
# What flies knocks this far around itself.
const WRECK_REACH_M := 1.4

enum { NONE, RUNS, FLIES, LIES, LEAVES }


# The drawings of one kind. A machine's place in the batch moves only when another one leaves it.
class Batch:
	var view := MultiMeshInstance3D.new()
	var mesh := MultiMesh.new()
	var now := PackedFloat32Array()
	var before := PackedFloat32Array()
	var who := PackedInt32Array()


var limit := LIMIT:
	set(value):
		limit = clampi(value, 0, LIMIT)

## How much they hop and rock as they run: 1 on legs, little on tracks.
var gait := 1.0

var _heights := Callable()
var _space: PhysicsDirectSpaceState3D
var _ball_radius := 1.0
# Ground lower than this is the open sky. Nobody runs out over it, but who is thrown there falls.
var _sky := -INF
var _rng := RandomNumberGenerator.new()
var _batches: Dictionary[String, Batch] = {}
var _kinds: Array[Batch] = []
var _free := PackedInt32Array()
var _end := 0
var _alive := 0
var _tick := 0
var _clock := 0.0
var _ball := Vector3.ZERO
var _ball_was := Vector3.INF
var _place := Vector3.ZERO
var _share := 0.0
var _fell := 0
var _closing := 0
var _fell_at := Vector3.ZERO

var _state := PackedByteArray()
var _x := PackedFloat32Array()
var _y := PackedFloat32Array()
var _z := PackedFloat32Array()
var _vx := PackedFloat32Array()
var _vy := PackedFloat32Array()
var _vz := PackedFloat32Array()
var _wx := PackedFloat32Array()
var _wz := PackedFloat32Array()
var _floor := PackedFloat32Array()
var _fx := PackedFloat32Array()
var _fz := PackedFloat32Array()
var _turn := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _left := PackedFloat32Array()
var _lot := PackedFloat32Array()
var _storey := PackedInt32Array()
var _next := PackedInt32Array()
var _kind := PackedInt32Array()
var _slot := PackedInt32Array()

var _count := PackedInt32Array()
var _head := PackedInt32Array()
var _solid := PackedFloat32Array()
var _solid_of := PackedInt32Array()
var _ask := PackedInt32Array()
var _shape := SphereShape3D.new()


func _init() -> void:
	for floats: PackedFloat32Array in [_x, _y, _z, _vx, _vy, _vz, _wx, _wz, _floor, _fx, _fz, _turn, _spin, _left, _lot]:
		floats.resize(LIMIT)
	for ints: PackedInt32Array in [_storey, _next, _kind, _slot]:
		ints.resize(LIMIT)
	_state.resize(LIMIT)
	_count.resize(SQUARES)
	_head.resize(SQUARES)
	_solid.resize(SQUARES)
	_solid_of.resize(SQUARES)
	_shape.radius = 0.4
	_empty()


## `heights` answers the ground under many points at once: PackedVector2Array -> PackedFloat64Array. Without `space`
## the crowd knows no walls.
func setup(heights: Callable, space: PhysicsDirectSpaceState3D, ball_radius: float, seed_value := 1, sky_below := -INF) -> void:
	_heights = heights
	_sky = sky_below
	_space = space
	_ball_radius = ball_radius
	_rng.seed = seed_value
	_empty()


## What a kind looks like. Without a look it is a plain box.
func dress(kind: String, look: Mesh, paint: Material = null) -> void:
	var batch := _batch(kind)
	batch.mesh.mesh = look
	batch.view.material_override = paint


## Sets down `count` of a kind along the line from `at - spread` to `at + spread`; answers how many there was room for.
func pour(at: Vector3, count: int, kind: String, spread := Vector3.ZERO) -> int:
	var many := clampi(count, 0, limit - _alive)
	if many == 0:
		return 0
	var batch := _batch(kind)
	var kind_index := _kinds.find(batch)
	var spots := PackedVector2Array()
	for n: int in many:
		var along := _rng.randf_range(-1.0, 1.0)
		var off := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * sqrt(maxf(1.0, many * 0.3 - spread.length()))
		spots.append(Vector2(at.x + spread.x * along + off.x, at.z + spread.z * along + off.y))
	var grounds: PackedFloat64Array = _heights.call(spots)
	for n: int in many:
		var i := _free[-1]
		_free.remove_at(_free.size() - 1)
		_end = maxi(_end, i + 1)
		_state[i] = RUNS
		_x[i] = spots[n].x
		_z[i] = spots[n].y
		_floor[i] = grounds[n]
		_y[i] = maxf(grounds[n], at.y)
		_vx[i] = 0.0
		_vy[i] = 0.0
		_vz[i] = 0.0
		_wx[i] = 0.0
		_wz[i] = 0.0
		_fx[i] = 0.0
		_fz[i] = 1.0
		_turn[i] = 0.0
		_spin[i] = 0.0
		_left[i] = 0.0
		_lot[i] = _rng.randf()
		_storey[i] = 0
		_kind[i] = kind_index
		_slot[i] = batch.who.size()
		batch.who.append(i)
		_draw_one(i, batch)
	batch.mesh.visible_instance_count = batch.who.size()
	_alive += many
	return many


## Upright or running away, not those already knocked down.
func alive() -> int:
	return _alive


func near(at: Vector3, radius: float) -> int:
	var found := 0
	for i: int in _end:
		if _state[i] == RUNS and Vector2(_x[i] - at.x, _z[i] - at.z).length_squared() <= radius * radius:
			found += 1
	return found


## How many stand there, and how high the topmost stands over its ground.
func pile_at(at: Vector3, radius: float) -> Vector2:
	var found := Vector2.ZERO
	for i: int in _end:
		if _state[i] == RUNS and Vector2(_x[i] - at.x, _z[i] - at.z).length_squared() <= radius * radius:
			found.x += 1.0
			found.y = maxf(found.y, _y[i] - _floor[i])
	return found


## That part of the crowd heads for a place instead of the ball and heaps up there. 0 calls it off.
func draw_to(at: Vector3, share: float) -> void:
	_place = at
	_share = clampf(share, 0.0, 1.0)


## Whoever still stands runs off and is gone within LEAVE_S + SINK_S.
func leave() -> void:
	for i: int in _end:
		if _state[i] == RUNS:
			_state[i] = LEAVES
			_left[i] = LEAVE_S + SINK_S


## Takes away, without a trace, whoever runs farther than `radius` from `at`, or than `behind` in the back of one that
## goes `way`. Answers how many, so that they can come in again where the ball is now.
func take_strays(at: Vector3, radius: float, way := Vector3.ZERO, behind := INF) -> int:
	var gone := 0
	for i: int in range(_end - 1, -1, -1):
		if _state[i] != RUNS:
			continue
		var off := Vector2(_x[i] - at.x, _z[i] - at.z)
		var far := radius if off.x * way.x + off.y * way.z >= 0.0 else minf(radius, behind)
		if off.length() > far:
			_alive -= 1
			_remove(i)
			gone += 1
	return gone


func clear() -> void:
	_empty()


## A blow: whoever is within `radius` is thrown by `push` and away from `at`. Answers how many fell, those that lose
## their footing included.
func blast(at: Vector3, radius: float, push: Vector3) -> int:
	var before := _fell
	for i: int in _end:
		if _state[i] != RUNS and _state[i] != LEAVES:
			continue
		var off := Vector3(_x[i], _y[i] + HALF_WIDTH_M, _z[i]) - at
		var far := off.length()
		if far <= radius:
			_throw(i, push + off / maxf(far, 0.1) * (radius - far + 2.0) + Vector3.UP * 3.0)
	var down := _fell - before
	_tell(push.length())
	return down


## A shot that flew from `from` to `to`: it goes through the first `most` it meets, the nearest first. Answers how many
## those were. Whoever stood on the back of one falls too and is not in that number: the foot of a heap is the place to aim at.
func shot(from: Vector3, to: Vector3, wide: float, most: int) -> int:
	var met := 0
	var way := to - from
	var long := way.length()
	if long < 0.01 or most <= 0 or _alive == 0:
		return 0
	var steps := ceili(long / CELL_M)
	for n: int in steps + 1:
		var at := from + way * (float(n) / steps)
		for i in _those_around(at, wide + HALF_WIDTH_M):
			if _state[i] != RUNS and _state[i] != LEAVES:
				continue
			var off := Vector3(_x[i] - at.x, _y[i] + HALF_WIDTH_M - at.y, _z[i] - at.z)
			if off.length() > wide + HALF_WIDTH_M + CELL_M * 0.5:
				continue
			_throw(i, way / long * 9.0 + Vector3.UP * 4.0)
			met += 1
			if met >= most:
				return met
	return met


## A full machine that was thrown goes through the crowd like a ball of its own. Answers how many it took along.
func run_over(at: Vector3, speed: Vector3) -> int:
	var before := _fell
	for i in _those_around(at, WRECK_REACH_M + HALF_WIDTH_M):
		var off := Vector3(_x[i] - at.x, _y[i] + HALF_WIDTH_M - at.y, _z[i] - at.z)
		if (_state[i] == RUNS or _state[i] == LEAVES) and off.length() <= WRECK_REACH_M + HALF_WIDTH_M:
			_throw(i, speed * _rng.randf_range(0.7, 1.1) + Vector3.UP * _rng.randf_range(2.0, 5.0))
	return _fell - before


## One step of `delta` seconds. The caller says where the ball is and how fast it goes.
func step(delta: float, ball: Vector3, ball_velocity: Vector3) -> void:
	_tick += 1
	_clock += delta
	_ball_was = ball if _ball_was == Vector3.INF or _ball_was.distance_squared_to(ball) > 400.0 else _ball
	_ball = ball
	if _end == 0:
		return
	_look_around()
	_stack()
	_plough(delta, ball_velocity)
	_decide(ball_velocity)
	_move(delta)
	_show()
	_tell(ball_velocity.length())


func _batch(kind: String) -> Batch:
	if _batches.has(kind):
		return _batches[kind]
	var batch := Batch.new()
	batch.mesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh.use_custom_data = true
	batch.mesh.instance_count = LIMIT
	batch.mesh.visible_instance_count = 0
	var box := BoxMesh.new()
	box.size = Vector3.ONE * HALF_WIDTH_M * 2.0
	batch.mesh.mesh = box
	batch.now.resize(LIMIT * FLOATS)
	batch.before.resize(LIMIT * FLOATS)
	batch.view.multimesh = batch.mesh
	batch.view.name = kind.to_pascal_case()
	batch.view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch.view)
	_batches[kind] = batch
	_kinds.append(batch)
	return batch


func _empty() -> void:
	_state.fill(NONE)
	_free.resize(LIMIT)
	for i: int in LIMIT:
		_free[i] = LIMIT - 1 - i
	_end = 0
	_alive = 0
	_fell = 0
	_fell_at = Vector3.ZERO
	_closing = 0
	_share = 0.0
	_ball_was = Vector3.INF
	_ask.clear()
	_solid.fill(-INF)
	_solid_of.fill(-1)
	_count.fill(0)
	_head.fill(-1)
	for batch in _kinds:
		batch.who.clear()
		batch.mesh.visible_instance_count = 0


static func _square(x: float, z: float) -> int:
	return (floori(z / CELL_M) & WRAP) * SIDE + (floori(x / CELL_M) & WRAP)


# Which square of the whole park a square of the wrapped grid stands for now.
static func _name_of(x: float, z: float) -> int:
	return (floori(z / CELL_M) + 4096) * 8192 + floori(x / CELL_M) + 4096


# How high the top of a fixed thing lies in the squares the crowd comes near. An unknown square counts as open until it was seen.
func _look_around() -> void:
	if _space == null or _ask.is_empty():
		return
	var some := mini(LOOKS_A_STEP, _ask.size())
	var spots := PackedVector2Array()
	for n: int in some:
		var name_of := _ask[n]
		spots.append(Vector2((name_of & 8191) - 4096 + 0.5, (name_of >> 13) - 4096 + 0.5) * CELL_M)
	var grounds: PackedFloat64Array = _heights.call(spots)
	var knee := PhysicsShapeQueryParameters3D.new()
	knee.shape = _shape
	knee.collision_mask = STATIC_MASK
	for n: int in some:
		var foot := Vector3(spots[n].x, grounds[n], spots[n].y)
		knee.transform = Transform3D(Basis.IDENTITY, foot + Vector3.UP * (KNEE_M + _shape.radius))
		var top := 0.0
		var blocked := _space.intersect_shape(knee, 4).any(func(hit: Dictionary) -> bool: return hit.collider is StaticBody3D)
		if blocked:
			var ray := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * OVER_M, foot + Vector3.UP * 0.2, STATIC_MASK)
			var hit := _space.intersect_ray(ray)
			var roof: Vector3 = hit.get("position", foot + Vector3.UP * OVER_M)
			top = roof.y - foot.y
		if top > 0.35:
			_solid[_square(foot.x, foot.z)] = foot.y + top
	_ask = _ask.slice(some)


# Who stands in which square, and on whose back.
func _stack() -> void:
	_count.fill(0)
	_head.fill(-1)
	for i: int in _end:
		if _state[i] != RUNS and _state[i] != LEAVES:
			continue
		var x := _x[i]
		var z := _z[i]
		var c := (floori(z / CELL_M) & WRAP) * SIDE + (floori(x / CELL_M) & WRAP)
		var below := _count[c]
		@warning_ignore("integer_division")
		_storey[i] = mini(below / ABREAST, HIGHEST)
		_count[c] = below + 1
		_next[i] = _head[c]
		_head[c] = i


# The ball's way in this step, and whoever flies fast, knock down what they meet.
func _plough(delta: float, ball_velocity: Vector3) -> void:
	var pace := ball_velocity.length()
	var reach := _ball_radius + HALF_WIDTH_M
	var way := _ball - _ball_was
	var steps := maxi(1, ceili(way.length() / CELL_M))
	for n: int in steps:
		var at := _ball_was + way * (float(n + 1) / steps)
		for i in _those_around(at, reach):
			var up := _y[i] + HALF_WIDTH_M - at.y
			if _state[i] == FLIES or absf(up) > reach:
				continue
			var side := Vector3(_x[i] - at.x, 0.0, _z[i] - at.z)
			var far := side.length()
			if far * far + up * up > reach * reach:
				continue
			var out := side / far if far > 0.05 else Vector3(-ball_velocity.z, 0.0, ball_velocity.x).normalized()
			if pace >= MOW_FROM_MPS:
				var lift := 2.0 + pace * _rng.randf_range(0.12, 0.3)
				_throw(i, ball_velocity * _rng.randf_range(0.7, 1.15) + out * pace * 0.35 + Vector3.UP * lift)
			else:
				# Too slow to throw anyone: they are the ones who step aside.
				_x[i] = at.x + out.x * reach
				_z[i] = at.z + out.z * reach
	for i: int in _end:
		if _state[i] != FLIES or _y[i] - _floor[i] > 1.4:
			continue
		var fast := Vector3(_vx[i], 0.0, _vz[i])
		if fast.length_squared() < BOWL_FROM_MPS * BOWL_FROM_MPS:
			continue
		var c := _square(_x[i] + fast.x * delta, _z[i] + fast.z * delta)
		var hit := _head[c]
		if hit < 0 or absf(_y[hit] - _y[i]) > 1.6:
			continue
		_throw(hit, fast * BOWL_KEEP + Vector3.UP * _rng.randf_range(2.0, 4.0))
		_vx[i] *= BOWL_KEEP
		_vz[i] *= BOWL_KEEP


func _those_around(at: Vector3, reach: float) -> PackedInt32Array:
	var found := PackedInt32Array()
	var from_x := floori((at.x - reach) / CELL_M)
	var to_x := floori((at.x + reach) / CELL_M)
	for cz: int in range(floori((at.z - reach) / CELL_M), floori((at.z + reach) / CELL_M) + 1):
		for cx: int in range(from_x, to_x + 1):
			var i := _head[(cz & WRAP) * SIDE + (cx & WRAP)]
			while i >= 0:
				found.append(i)
				i = _next[i]
	return found


# Off its feet. Whoever stood on its back loses their footing and falls too.
func _throw(i: int, speed: Vector3) -> void:
	if _state[i] != RUNS and _state[i] != LEAVES:
		return
	_state[i] = FLIES
	_vx[i] = speed.x
	_vy[i] = speed.y
	_vz[i] = speed.z
	_spin[i] = _rng.randf_range(6.0, 14.0)
	_left[i] = FLIGHT_S
	_alive -= 1
	_fell += 1
	_fell_at += Vector3(_x[i], _y[i], _z[i])
	var height := _y[i]
	var other := _head[_square(_x[i], _z[i])]
	var asked := 0
	while other >= 0 and asked < ABREAST * (HIGHEST + 1):
		if _y[other] > height + STOREY_M * 0.5:
			_throw(other, Vector3(speed.x * 0.35 + _rng.randf_range(-3.0, 3.0), 1.5, speed.z * 0.35 + _rng.randf_range(-3.0, 3.0)))
		other = _next[other]
		asked += 1


# Every few steps each one looks where it wants to go, and round what stands there.
func _decide(ball_velocity: Vector3) -> void:
	var spots := PackedVector2Array()
	var whose := PackedInt32Array()
	var touch := _ball_radius + HALF_WIDTH_M + TOUCH_M
	for i: int in range(_tick % DECIDE_EVERY, _end, DECIDE_EVERY):
		var state := _state[i]
		if state == NONE:
			continue
		var x := _x[i]
		var z := _z[i]
		spots.append(Vector2(x + _vx[i] * 0.02, z + _vz[i] * 0.02))
		whose.append(i)
		if state != RUNS and state != LEAVES:
			continue
		var to_x := _ball.x - x
		var to_z := _ball.z - z
		var pace := RUN_MPS * (0.85 + 0.3 * _lot[i])
		var far := sqrt(to_x * to_x + to_z * to_z) + 0.001
		if state == LEAVES:
			pace = -AWAY_MPS
		elif _lot[i] < _share:
			to_x = _place.x - x
			to_z = _place.z - z
			far = sqrt(to_x * to_x + to_z * to_z) + 0.001
			if far < ARRIVED_M:
				pace *= far / ARRIVED_M
		elif far < touch and absf(_y[i] + HALF_WIDTH_M - _ball.y) < touch:
			if (_wx[i] - ball_velocity.x) * to_x + (_wz[i] - ball_velocity.z) * to_z > 0.0:
				_closing += 1
			pace = 0.0
		var cx := floori(x / CELL_M)
		var cz := floori(z / CELL_M)
		var row := (cz & WRAP) * SIDE
		var col := cx & WRAP
		var push_x := _count[row + ((col + 1) & WRAP)] - _count[row + ((col - 1) & WRAP)]
		var push_z := _count[((cz + 1) & WRAP) * SIDE + col] - _count[((cz - 1) & WRAP) * SIDE + col]
		# Each keeps a little to a side of its own, or they would come in single file.
		var lean := (_lot[i] - 0.5) * 0.7
		var want_x := (to_x - to_z * lean) / far * pace - push_x * SPREAD
		var want_z := (to_z + to_x * lean) / far * pace - push_z * SPREAD
		var most := absf(pace) + 3.0
		var fast := sqrt(want_x * want_x + want_z * want_z)
		if fast > most:
			want_x *= most / fast
			want_z *= most / fast
		if _solid_ahead(x + signf(want_x) * CELL_M, z, _y[i]):
			want_x = 0.0
		if _solid_ahead(x, z + signf(want_z) * CELL_M, _y[i]):
			want_z = 0.0
		_wx[i] = want_x
		_wz[i] = want_z
	if not spots.is_empty():
		var grounds: PackedFloat64Array = _heights.call(spots)
		for n: int in whose.size():
			var i := whose[n]
			var ground := grounds[n]
			# A cliff is a wall too: who meets one stays below it until a heap reaches its edge.
			if (_state[i] == RUNS and ground > _y[i] + STEP_UP_M) or (ground < _sky and _state[i] != FLIES):
				_wx[i] = -_vx[i]
				_wz[i] = -_vz[i]
			else:
				_floor[i] = maxf(ground, _solid[_square(spots[n].x, spots[n].y)])
	if _tick % DECIDE_EVERY == 0 and _closing > 0:
		var many := _closing
		_closing = 0
		touched_ball.emit(_ball, many)


func _solid_ahead(x: float, z: float, feet: float) -> bool:
	var c := _square(x, z)
	var name_of := _name_of(x, z)
	if _solid_of[c] != name_of:
		_solid_of[c] = name_of
		_solid[c] = -INF
		_ask.append(name_of)
	return _solid[c] > feet + STEP_UP_M


func _move(delta: float) -> void:
	var turn := 1.0 - exp(-TURN_RATE * delta)
	var climb := CLIMB_MPS * delta
	for i: int in _end:
		var state := _state[i]
		if state == RUNS or state == LEAVES:
			var vx := _vx[i] + (_wx[i] - _vx[i]) * turn
			var vz := _vz[i] + (_wz[i] - _vz[i]) * turn
			_vx[i] = vx
			_vz[i] = vz
			var x := _x[i] + vx * delta
			var z := _z[i] + vz * delta
			_x[i] = x
			_z[i] = z
			var stand := _storey[i] * STOREY_M
			if stand > 0.0:
				var off_x := x - _ball.x
				var off_z := z - _ball.z
				stand = clampf((sqrt(off_x * off_x + off_z * off_z) - DISH_FROM_M) * DISH, 0.0, stand)
			stand += _floor[i]
			var y := _y[i]
			if y <= stand:
				_vy[i] = 0.0
				y = minf(stand, y + climb)
			else:
				_vy[i] -= GRAVITY * delta
				y = maxf(stand, y + _vy[i] * delta)
			_y[i] = y
			if vx * vx + vz * vz > 0.5:
				_fx[i] += (vx - _fx[i]) * turn
				_fz[i] += (vz - _fz[i]) * turn
			if state == LEAVES:
				_left[i] -= delta
				if _left[i] <= 0.0:
					_alive -= 1
					_remove(i)
		elif state == FLIES:
			_vy[i] -= GRAVITY * delta
			_x[i] += _vx[i] * delta
			_y[i] += _vy[i] * delta
			_z[i] += _vz[i] * delta
			_turn[i] += _spin[i] * delta
			_left[i] -= delta
			if _y[i] <= _floor[i] and _vy[i] < 0.0:
				_y[i] = _floor[i]
				if _vy[i] < -7.0:
					_vy[i] *= -0.35
					_vx[i] *= 0.7
					_vz[i] *= 0.7
				else:
					_state[i] = LIES
					_left[i] = DOWN_S
			elif _left[i] <= 0.0:
				_remove(i)
		elif state == LIES:
			var drag := exp(-5.0 * delta)
			_vx[i] *= drag
			_vz[i] *= drag
			_x[i] += _vx[i] * delta
			_z[i] += _vz[i] * delta
			_y[i] = _floor[i]
			_left[i] -= delta
			if _left[i] <= 0.0:
				_remove(i)


func _remove(i: int) -> void:
	_state[i] = NONE
	_free.append(i)
	var batch := _kinds[_kind[i]]
	var gap := _slot[i]
	var last := batch.who.size() - 1
	if gap != last:
		var moved := batch.who[last]
		batch.who[gap] = moved
		_slot[moved] = gap
		for f: int in FLOATS:
			batch.now[gap * FLOATS + f] = batch.now[last * FLOATS + f]
	batch.who.resize(last)
	while _end > 0 and _state[_end - 1] == NONE:
		_end -= 1


func _show() -> void:
	for batch in _kinds:
		var many := batch.who.size()
		if many == 0:
			if batch.mesh.visible_instance_count != 0:
				batch.mesh.visible_instance_count = 0
			continue
		var old := batch.before
		batch.before = batch.now
		batch.now = old
		var low := Vector3.INF
		var high := -Vector3.INF
		for n: int in many:
			var i := batch.who[n]
			_draw_one(i, batch)
			var at := Vector3(_x[i], _y[i], _z[i])
			low = low.min(at)
			high = high.max(at)
		# Said here, or the engine works it out anew from every drawing.
		batch.mesh.custom_aabb = AABB(low, high - low).grow(3.0)
		batch.mesh.set_buffer_interpolated(batch.now, batch.before)
		batch.mesh.visible_instance_count = many


func _draw_one(i: int, batch: Batch) -> void:
	var o := _slot[i] * FLOATS
	var fx := _fx[i]
	var fz := _fz[i]
	var fast := sqrt(fx * fx + fz * fz) + 0.0001
	fx /= fast
	fz /= fast
	var size := 1.0
	var state := _state[i]
	if state == LIES:
		size = minf(1.0, _left[i] * 3.0)
	elif state == LEAVES:
		size = clampf(_left[i] / SINK_S, 0.01, 1.0)
	var up := size
	var tip := 0.0
	var hop := 0.0
	if state == FLIES or state == LIES:
		up = cos(_turn[i]) * size
		tip = sin(_turn[i]) * size
	else:
		var vigour := minf(fast / RUN_MPS, 1.0)
		var stride := (_clock * STRIDES_PER_S * (0.85 + 0.3 * _lot[i]) + _lot[i] * 7.0) * PI
		var lean := (LEAN + ROCK * gait * sin(stride * 2.0)) * vigour
		up = cos(lean) * size
		tip = sin(lean) * size
		hop = absf(sin(stride)) * HOP_M * gait * vigour
	var now := batch.now
	now[o] = fz * size
	now[o + 1] = fx * tip
	now[o + 2] = fx * up
	now[o + 3] = _x[i]
	now[o + 4] = 0.0
	now[o + 5] = up
	now[o + 6] = -tip
	now[o + 7] = _y[i] + hop
	now[o + 8] = -fx * size
	now[o + 9] = fz * tip
	now[o + 10] = fz * up
	now[o + 11] = _z[i]
	now[o + 12] = _lot[i]
	now[o + 13] = minf(fast / RUN_MPS, 1.5) if state == RUNS or state == LEAVES else 0.0
	now[o + 14] = 1.0 if state == FLIES or state == LIES else 0.0
	now[o + 15] = 1.0


func _tell(speed: float) -> void:
	if _fell > 0:
		var many := _fell
		var at := _fell_at / many
		_fell = 0
		_fell_at = Vector3.ZERO
		mown.emit(at, many, speed)
