extends Node3D

# The crowd as a drill team: the small machines of a horde stand in one figure, step together on the beat, and each holds
# one blade before it. The blade cuts a ball that meets its edge. From behind and from the side a machine is an ordinary
# small one and is mown down. No body and no node for any of them: where they stand is a sum (figures.gd), the picture is
# written once a beat and moved by one number in between, and the ball is only ever read here.

## Fell in this step: where, how many, and how fast the ball or the blow was.
signal mown(at: Vector3, count: int, speed: float)
## A blade met the ball. `from` is the machine that held it.
signal cut(from: Vector3)
## The leader fell or flew: the figure is broken and runs loose.
signal broken(at: Vector3)

const Clock := preload("res://src/combat/patterns/march/march_clock.gd")
const Figures := preload("res://src/combat/patterns/march/figures.gd")
const STEPPING := preload("res://src/combat/patterns/march/marchers.gdshader")
const MARKS := preload("res://src/combat/patterns/march/march_marks.gdshader")

const LIMIT := 120
const FLOATS := 16
# The same share of a beat as MOVE_FROM in marchers.gdshader.
const MOVE_FROM := 0.62
# They run to their posts on these beats before the first two with the blades up.
const GATHER := 4
const GATHER_M := 14.0
const GATHER_LINE := [1.0, 0.7, 0.4, 0.15, 0.0]
const BLADE_AHEAD_M := 1.05
const BLADE_HALF_M := 0.8
const BLADE_UP_M := 0.55
const BLADE_THICK_M := 0.12
const BODY_M := 0.55
# The ball meets the edge when it comes at the blade at least this straight.
const EDGE := 0.3
const BOWL_MPS := 5.0
const CUT_REST_S := 0.8
const LOOSE_BEATS := 8
# A ball this near to the figure's rim in time keeps it from turning, for two bars at most.
const HOLD_FOR_S := 1.3
const HOLD_BEATS := 8
const REACH_M := 30.0
const LOOSE_MPS := 9.0
const GRAVITY := 24.0
const DOWN_S := 0.9
# A post whose ground lies farther from the middle's than this stays empty.
const UNEVEN_M := 3.0
const WALLS := 1

enum { NONE, MARCHES, LOOSE, FLIES, LIES }

var clock := Clock.new()
var figure := Figures.FILES
## The heavy machine that beats time, or null. The figure stands round it and breaks when it goes.
var leader: Node3D
## Counted since the figure was called.
var cuts := 0
var fallen := 0

var _heights := Callable()
var _space: PhysicsDirectSpaceState3D
var _ball_radius := 1.0
var _rng := RandomNumberGenerator.new()
var _at := Vector3.ZERO
var _way := Vector3.FORWARD
var _right := Vector3.RIGHT
# The beat of the figure: below 0 while they gather. And the one that comes next, the same again while they hold a pose.
var _local := 0
var _next := 0
var _held := 0
var _loose_until := -1
var _rest := 0.0
var _many := 0
var _fell := 0
var _fell_at := Vector3.ZERO

var _mode := PackedByteArray()
var _x := PackedFloat32Array()
var _y := PackedFloat32Array()
var _z := PackedFloat32Array()
var _dx := PackedFloat32Array()
var _dy := PackedFloat32Array()
var _dz := PackedFloat32Array()
var _yaw := PackedFloat32Array()
var _turn := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _left := PackedFloat32Array()
# The place of each one's drawing in the figure, -1 for none.
var _slot := PackedInt32Array()

var _bodies := MultiMeshInstance3D.new()
var _blades := MultiMeshInstance3D.new()
var _marks := MultiMeshInstance3D.new()
var _wild := MultiMeshInstance3D.new()
var _paint := ShaderMaterial.new()
var _steel := ShaderMaterial.new()
var _ground_paint := ShaderMaterial.new()
var _buf := PackedFloat32Array()
var _mark_buf := PackedFloat32Array()
var _wild_now := PackedFloat32Array()
var _wild_before := PackedFloat32Array()


func _init() -> void:
	name = "MarchCrowd"
	for field: String in ["_x", "_y", "_z", "_dx", "_dy", "_dz", "_yaw", "_turn", "_spin", "_left"]:
		var column: PackedFloat32Array = get(field)
		column.resize(LIMIT)
		set(field, column)
	_mode.resize(LIMIT)
	_slot.resize(LIMIT)
	_buf.resize(LIMIT * FLOATS)
	_wild_now.resize(LIMIT * FLOATS)
	_wild_before.resize(LIMIT * FLOATS)
	_mark_buf.resize(LIMIT * 12)
	_paint.shader = STEPPING
	_steel.shader = STEPPING
	_steel.set_shader_parameter("is_blade", true)
	_ground_paint.shader = MARKS
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.1)
	_raise(_bodies, box, _paint, true)
	_raise(_wild, box, _paint.duplicate(), true)
	_raise(_blades, blade(), _steel, true)
	_raise(_marks, _mark(), _ground_paint, false)
	# They are moved by the shader between two beats, so the engine must not do it a second time.
	for still: MultiMeshInstance3D in [_bodies, _blades, _marks]:
		still.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _raise(view: MultiMeshInstance3D, mesh: Mesh, paint: Material, custom: bool) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = custom
	batch.instance_count = LIMIT
	batch.visible_instance_count = 0
	batch.mesh = mesh
	view.multimesh = batch
	view.material_override = paint
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


## `heights` answers the ground under many points at once. Without `space` the crowd knows no walls.
func setup(heights: Callable, space: PhysicsDirectSpaceState3D, ball_radius: float, seed_value := 1) -> void:
	_heights = heights
	_space = space
	_ball_radius = ball_radius
	_rng.seed = seed_value
	clear()


## What they look like. Without a look they are plain boxes.
func dress(look: Mesh, loose_paint: Material) -> void:
	_bodies.multimesh.mesh = look
	_wild.multimesh.mesh = look
	_wild.material_override = loose_paint


func clear() -> void:
	_mode.fill(NONE)
	_many = 0
	_loose_until = -1
	leader = null
	_fell = 0
	_fell_at = Vector3.ZERO
	for view: MultiMeshInstance3D in [_bodies, _blades, _marks, _wild]:
		view.multimesh.visible_instance_count = 0


## Calls a figure round `at` for a ball that comes along `way`. They run to their posts with the blades up.
func muster(what: int, at: Vector3, way: Vector3, led_by: Node3D = null) -> void:
	clear()
	figure = what
	leader = led_by
	_face(at, way)
	_many = Figures.MANY[what]
	_local = -GATHER
	_next = _local + 1
	_held = 0
	cuts = 0
	fallen = 0
	_rest = 0.0
	for i: int in _many:
		_mode[i] = MARCHES
		_dy[i] = 0.0
	var open := _open_posts()
	for i: int in _many:
		if open[i] == 0:
			_mode[i] = NONE
	_write_beat()


func _face(at: Vector3, way: Vector3) -> void:
	_at = at
	_way = Vector3(way.x, 0.0, way.z).normalized()
	_right = Vector3(-_way.z, 0.0, _way.x)


## How much of a figure would find ground to stand on there, 0 to 1.
func room_for(what: int, at: Vector3, way: Vector3) -> float:
	var was := [figure, _at, _way, _right, _many]
	figure = what
	_many = Figures.MANY[what]
	_face(at, way)
	var open := _open_posts().count(1)
	var share := float(open) / _many
	figure = was[0]
	_at = was[1]
	_way = was[2]
	_right = was[3]
	_many = was[4]
	return share


func is_on() -> bool:
	return _many > 0


## They stand in the figure, unbroken.
func holds() -> bool:
	return _many > 0 and _loose_until < 0


func middle() -> Vector3:
	return _at


func alive() -> int:
	var found := 0
	for i: int in _many:
		if _mode[i] == MARCHES or _mode[i] == LOOSE:
			found += 1
	return found


## The blades cut now.
func blades_down() -> bool:
	return holds() and _local >= 0 and Figures.blades_down(_local)


## One step. The caller says where the ball is and how fast it goes.
func step(delta: float, ball: Vector3, speed: Vector3) -> void:
	var beat := clock.step(delta)
	_rest -= delta
	if _many == 0:
		return
	if beat:
		if _loose_until >= 0 and clock.count >= _loose_until:
			clear()
			return
		if holds():
			_local = _next
			_next = _local if _waits(ball, speed) else _local + 1
			_write_beat()
	if holds():
		_meet_ball(ball, speed)
	_run_wild(delta, ball, speed)
	_tell(speed.length())


# The picture runs on the same clock as the steps, and a frame lies between two of them.
func _process(_delta: float) -> void:
	if not holds():
		return
	var early := Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	var share := clampf(clock.share() + early / clock.long, 0.0, 1.0)
	var at := _local
	var up := 0.0
	if at < 0 or not Figures.blades_down(at):
		up = 1.0
		if at >= 0 and Figures.blades_down(_next):
			up = 1.0 - smoothstep(MOVE_FROM, 1.0, share)
	_paint.set_shader_parameter("beat_share", share)
	for paint: ShaderMaterial in [_steel, _ground_paint]:
		paint.set_shader_parameter("beat_share", share)
	_steel.set_shader_parameter("blade_up", up)


## Everybody runs loose for two bars with the blade gone, then the figure is over.
func break_up(at: Vector3) -> void:
	if not holds():
		return
	var go := _eased()
	_loose_until = clock.count + LOOSE_BEATS
	for i: int in _many:
		if _mode[i] == MARCHES:
			_settle(i, go)
			_mode[i] = LOOSE
			var angle := _rng.randf() * TAU
			_dx[i] = sin(angle) * LOOSE_MPS
			_dz[i] = cos(angle) * LOOSE_MPS
			_yaw[i] = angle
	for view: MultiMeshInstance3D in [_bodies, _blades, _marks]:
		view.multimesh.visible_instance_count = 0
	leader = null
	broken.emit(at)


## Something heavy that flies goes through them and leaves a street as wide as itself. Answers how many it took along.
func run_over(at: Vector3, speed: Vector3, wide: float) -> int:
	return _sweep(at, wide + BODY_M, func(_out: Vector3) -> Vector3: return speed * _rng.randf_range(0.7, 1.1) + Vector3.UP * _rng.randf_range(2.0, 5.0))


## A blast, a slam, any blow with a middle and a reach.
func blast(at: Vector3, radius: float, push: Vector3) -> int:
	return _sweep(at, radius, func(out: Vector3) -> Vector3: return push + out * (radius + 2.0) + Vector3.UP * 3.0)


## A shot goes through the first `most` it meets.
func shot(from: Vector3, to: Vector3, wide: float, most: int) -> int:
	var way := to - from
	var long := way.length()
	if long < 0.01 or most <= 0 or _many == 0:
		return 0
	var go := _eased()
	var dir := way / long
	var met: Array[Vector2] = []
	for i: int in _many:
		if _standing(i):
			var off := _place(i, go) + Vector3.UP * BODY_M - from
			var along := clampf(off.dot(dir), 0.0, long)
			if (off - dir * along).length() <= wide + BODY_M:
				met.append(Vector2(along, i))
	met.sort()
	for n: int in mini(most, met.size()):
		_throw(int(met[n].y), dir * 9.0 + Vector3.UP * 4.0, go)
	return mini(most, met.size())


## The leader thrown on the beat: the whole rank or spoke that lies nearest to its way falls, one after the other.
func fell_row(from: Vector3, way: Vector3) -> int:
	var dir := Vector3(way.x, 0.0, way.z).normalized()
	var go := _eased()
	var best := -1
	var near := INF
	var groups: Dictionary[int, Vector2] = {}
	for i: int in _many:
		if _mode[i] == MARCHES:
			var off := _place(i, go) - from
			var along := maxf(off.dot(dir), 0.0)
			var aside := (off - dir * along).length()
			var sum: Vector2 = groups.get(Figures.row_of(figure, i), Vector2.ZERO)
			groups[Figures.row_of(figure, i)] = sum + Vector2(aside, 1.0)
	for group in groups:
		var mean := groups[group].x / groups[group].y
		if mean < near:
			near = mean
			best = group
	var many := 0
	for i: int in _many:
		if _mode[i] == MARCHES and Figures.row_of(figure, i) == best:
			# The ones next to the blow go hardest.
			var hard := clampf(1.3 - (_place(i, go) - from).length() / 60.0, 0.4, 1.0)
			_throw(i, (dir * 14.0 + Vector3.UP * 9.0) * hard, go)
			many += 1
	return many


## Every blade that can cut within so many seconds, for a robot player and for the near misses. `a` and `b` are the ends of
## the edge when it goes live, and it moves by `velocity` from then on.
func dangers(within_s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not holds():
		return out
	var from := -clock.share() * clock.long
	var here := _local
	var next := _next
	while from < within_s:
		if here >= 0 and Figures.blades_down(here):
			for i: int in _many:
				if _mode[i] == MARCHES:
					_tell_blade(out, i, here, next, from)
		from += clock.long
		here = next
		next += 1
	return out


func _tell_blade(out: Array[Dictionary], i: int, beat: int, beat_after: int, from: float) -> void:
	var here := _post(i, beat)
	var next := _post(i, beat_after)
	var moves := from + clock.long * MOVE_FROM
	var ends := from + clock.long
	var stands := _edge(here, _y[i])
	var pace := Vector3(next.x - here.x, 0.0, next.y - here.y) / (ends - moves)
	if moves > 0.0:
		out.append(_danger(i, stands, Vector3.ZERO, maxf(from, 0.0), moves))
	if Figures.blades_down(beat_after) and ends > 0.0:
		var late := pace * maxf(0.0, -moves)
		out.append(_danger(i, [stands[0] + late, stands[1] + late, stands[2]], pace, maxf(moves, 0.0), ends))


func _danger(i: int, edge: Array[Vector3], pace: Vector3, from: float, until: float) -> Dictionary:
	return {"id": i, "a": edge[0], "b": edge[1], "radius": BLADE_THICK_M, "height": BLADE_UP_M * 2.0, "velocity": pace,
		"live_from": from, "live_until": until, "owner": leader, "faces": edge[2]}


static func _edge(post: Vector3, ground: float) -> Array[Vector3]:
	var face := Vector3(sin(post.z), 0.0, cos(post.z))
	var tip := Vector3(face.z, 0.0, -face.x) * BLADE_HALF_M
	var at := Vector3(post.x, ground + BLADE_UP_M, post.y) + face * BLADE_AHEAD_M
	return [at - tip, at + tip, face]


# World x, world z and world yaw of a post.
func _post(i: int, local: int) -> Vector3:
	var at := Figures.post(figure, i, maxi(local, 0))
	var back := 0.0
	if local < 0:
		back = GATHER_M * float(GATHER_LINE[clampi(GATHER + local, 0, GATHER)]) * (1.0 + 0.5 * fposmod(i * 0.618, 1.0))
	var spot := _at + _right * at.x + _way * (at.y + back)
	return Vector3(spot.x, spot.z, atan2(_way.x, _way.z) - at.z)


# 1 for every post of the figure with even ground and room over it, and notes how high that ground lies.
func _open_posts() -> PackedByteArray:
	var open := PackedByteArray()
	var _sized := open.resize(_many)
	var spots := PackedVector2Array()
	for i: int in _many:
		var post := _post(i, 0)
		spots.append(Vector2(post.x, post.y))
	var grounds: PackedFloat64Array = _heights.call(spots)
	var knee := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.7
	knee.shape = shape
	knee.collision_mask = WALLS
	for i: int in _many:
		_y[i] = grounds[i]
		if absf(grounds[i] - _at.y) > UNEVEN_M:
			continue
		knee.transform = Transform3D(Basis.IDENTITY, Vector3(spots[i].x, grounds[i] + 1.8, spots[i].y))
		open[i] = 1 if _space == null or _space.intersect_shape(knee, 1).is_empty() else 0
	return open


# A beat falls: everybody stands where the last step brought them, and learns the next one.
func _write_beat() -> void:
	var spots := PackedVector2Array()
	for i: int in _many:
		var next := _post(i, _next)
		spots.append(Vector2(next.x, next.y))
	var grounds: PackedFloat64Array = _heights.call(spots)
	var swept := Figures.blades_down(_next)
	var shown := 0
	var o := 0
	var m := 0
	for i: int in _many:
		_slot[i] = -1
		if _mode[i] != MARCHES:
			continue
		_slot[i] = shown
		var here := _post(i, _local)
		var next := _post(i, _next)
		var turn := wrapf(next.z - here.z, -PI, PI)
		_y[i] += _dy[i]
		_x[i] = here.x
		_z[i] = here.y
		_dx[i] = next.x - here.x
		_dz[i] = next.y - here.y
		_dy[i] = grounds[i] - _y[i]
		_yaw[i] = here.z
		_turn[i] = turn
		_write(_buf, o, _x[i], _y[i], _z[i], cos(here.z), sin(here.z))
		_buf[o + 12] = _dx[i]
		_buf[o + 13] = _dy[i]
		_buf[o + 14] = _dz[i]
		_buf[o + 15] = turn
		o += FLOATS
		shown += 1
		if swept and _next != _local:
			_write_mark(m, i, next)
			m += 12
	for view: MultiMeshInstance3D in [_bodies, _blades]:
		_show(view, _buf, shown)
	@warning_ignore("integer_division")
	_show(_marks, _mark_buf, m / 12)


func _show(view: MultiMeshInstance3D, buf: PackedFloat32Array, many: int) -> void:
	view.multimesh.visible_instance_count = many
	if many > 0:
		view.multimesh.custom_aabb = AABB(_at - Vector3(60.0, 20.0, 60.0), Vector3(120.0, 40.0, 120.0))
		view.multimesh.buffer = buf


# The ground from the edge where it stands now to where it will stand.
func _write_mark(o: int, i: int, next: Vector3) -> void:
	var face := Vector3(sin(next.z), 0.0, cos(next.z))
	var reach := BLADE_AHEAD_M + 0.25
	var long := maxf(1.2, Vector2(_dx[i], _dz[i]).length())
	var at := Vector3(next.x, _y[i] + _dy[i] + 0.06, next.y) + face * (reach - long * 0.5)
	_mark_buf[o] = cos(next.z)
	_mark_buf[o + 1] = 0.0
	_mark_buf[o + 2] = sin(next.z) * long
	_mark_buf[o + 3] = at.x
	_mark_buf[o + 4] = 0.0
	_mark_buf[o + 5] = 1.0
	_mark_buf[o + 6] = 0.0
	_mark_buf[o + 7] = at.y
	_mark_buf[o + 8] = -sin(next.z)
	_mark_buf[o + 9] = 0.0
	_mark_buf[o + 10] = cos(next.z) * long
	_mark_buf[o + 11] = at.z


static func _write(buf: PackedFloat32Array, o: int, x: float, y: float, z: float, c: float, s: float) -> void:
	buf[o] = c
	buf[o + 1] = 0.0
	buf[o + 2] = s
	buf[o + 3] = x
	buf[o + 4] = 0.0
	buf[o + 5] = 1.0
	buf[o + 6] = 0.0
	buf[o + 7] = y
	buf[o + 8] = -s
	buf[o + 9] = 0.0
	buf[o + 10] = c
	buf[o + 11] = z


# How much of the step to the next post is made.
func _eased() -> float:
	var go := clampf((clock.share() - MOVE_FROM) / (1.0 - MOVE_FROM), 0.0, 1.0)
	return go * go * (3.0 - 2.0 * go)


# Nobody turns in the ball's face. While it is about to ride in, or is among them, they hold the last pose before the
# turn and step on the spot, so what the player has read stays true until they are through.
func _waits(ball: Vector3, speed: Vector3) -> bool:
	if _local < 0 or not Figures.blades_down(_local) or Figures.blades_down(_local + 1) or _held >= HOLD_BEATS:
		_held = 0
		return false
	var off := Vector3(ball.x - _at.x, 0.0, ball.z - _at.z)
	var flat := Vector3(speed.x, 0.0, speed.z)
	var nears := off.dot(flat) < 0.0 and off.length() < REACH_M + flat.length() * HOLD_FOR_S
	if not (nears or off.length() < REACH_M):
		_held = 0
		return false
	_held += 1
	return true


func _standing(i: int) -> bool:
	return _mode[i] == MARCHES or _mode[i] == LOOSE


func _place(i: int, go: float) -> Vector3:
	if _mode[i] == MARCHES:
		return Vector3(_x[i] + _dx[i] * go, _y[i] + _dy[i] * go, _z[i] + _dz[i] * go)
	return Vector3(_x[i], _y[i], _z[i])


func _settle(i: int, go: float) -> void:
	_x[i] += _dx[i] * go
	_y[i] += _dy[i] * go
	_z[i] += _dz[i] * go
	_yaw[i] += _turn[i] * go


func _meet_ball(ball: Vector3, speed: Vector3) -> void:
	var go := _eased()
	var sharp := blades_down()
	var pace := speed.length()
	var reach := _ball_radius + BODY_M
	var far := reach + BLADE_AHEAD_M + 0.5
	var bx := ball.x
	var bz := ball.z
	var moved := 1.5 / clock.long / (1.0 - MOVE_FROM) if clock.share() > MOVE_FROM else 0.0
	for i: int in _many:
		var x := _x[i] + _dx[i] * go - bx
		if x > far or x < -far:
			continue
		var z := _z[i] + _dz[i] * go - bz
		if z > far or z < -far or _mode[i] != MARCHES:
			continue
		var y := _y[i] + _dy[i] * go - ball.y
		var ahead := x * speed.x + z * speed.z >= 0.0 or pace < 4.0
		if sharp and ahead:
			var yaw := _yaw[i] + _turn[i] * go
			var fx := sin(yaw)
			var fz := cos(yaw)
			var against := Vector2(speed.x - _dx[i] * moved, speed.z - _dz[i] * moved)
			if against.x * fx + against.y * fz < -EDGE * against.length():
				var ex := x + fx * BLADE_AHEAD_M
				var ez := z + fz * BLADE_AHEAD_M
				var along := clampf(-(ex * fz - ez * fx), -BLADE_HALF_M, BLADE_HALF_M)
				ex += fz * along
				ez -= fx * along
				var ey := y + BLADE_UP_M
				if ex * ex + ey * ey + ez * ez <= (_ball_radius + BLADE_THICK_M) * (_ball_radius + BLADE_THICK_M):
					_cut(i, ball, speed, go)
					continue
		y += BODY_M
		if x * x + y * y + z * z <= reach * reach:
			var out := Vector3(x, 0.0, z).normalized()
			_throw(i, speed * _rng.randf_range(0.7, 1.15) + out * (pace * 0.35 + 3.0) + Vector3.UP * (2.0 + pace * _rng.randf_range(0.12, 0.3)), go)


# The blade breaks on the ball: it hurts, and the one who held it flies. The ball keeps its way.
func _cut(i: int, ball: Vector3, speed: Vector3, go: float) -> void:
	_throw(i, speed * 0.6 + Vector3.UP * 7.0, go)
	if _rest > 0.0:
		return
	_rest = CUT_REST_S
	cuts += 1
	cut.emit(Vector3(_x[i], ball.y, _z[i]))


func _sweep(at: Vector3, reach: float, push: Callable) -> int:
	if _many == 0:
		return 0
	var go := _eased()
	var met := 0
	for i: int in _many:
		if _standing(i):
			var off := _place(i, go) + Vector3.UP * BODY_M - at
			if off.length_squared() <= reach * reach:
				_throw(i, push.call(off.normalized()), go)
				met += 1
	return met


# Off its feet, and out of the figure for good: the gap stays.
func _throw(i: int, speed: Vector3, go: float) -> void:
	if _mode[i] == MARCHES:
		_settle(i, go)
		_hide(i)
	_mode[i] = FLIES
	_dx[i] = speed.x
	_dy[i] = speed.y
	_dz[i] = speed.z
	_turn[i] = 0.0
	_spin[i] = _rng.randf_range(6.0, 14.0)
	_left[i] = 4.0
	fallen += 1
	_fell += 1
	_fell_at += Vector3(_x[i], _y[i], _z[i])


# Its drawing in the figure shrinks to nothing until the next beat leaves it out.
func _hide(i: int) -> void:
	var slot := _slot[i]
	if slot < 0:
		return
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(_x[i], _y[i], _z[i]))
	_bodies.multimesh.set_instance_transform(slot, gone)
	_blades.multimesh.set_instance_transform(slot, gone)
	if _marks.multimesh.visible_instance_count > slot:
		_marks.multimesh.set_instance_transform(slot, gone)


func _run_wild(delta: float, ball: Vector3, speed: Vector3) -> void:
	var reach := _ball_radius + BODY_M
	var shown := 0
	var old := _wild_before
	_wild_before = _wild_now
	_wild_now = old
	for i: int in _many:
		var mode := _mode[i]
		if mode != LOOSE and mode != FLIES and mode != LIES:
			continue
		var tip := 0.0
		var size := 1.0
		if mode == LOOSE:
			_x[i] += _dx[i] * delta
			_z[i] += _dz[i] * delta
			var off := Vector3(_x[i], _y[i] + BODY_M, _z[i]) - ball
			if off.length_squared() <= reach * reach and speed.length() > BOWL_MPS:
				_throw(i, speed * _rng.randf_range(0.7, 1.15) + off * 4.0 + Vector3.UP * 5.0, 0.0)
			tip = sin(clock.share() * PI) * 0.25
			size = clampf((_loose_until - clock.count - clock.share()) * 1.5, 0.01, 1.0)
		elif mode == FLIES:
			_dy[i] -= GRAVITY * delta
			_x[i] += _dx[i] * delta
			_y[i] += _dy[i] * delta
			_z[i] += _dz[i] * delta
			_turn[i] += _spin[i] * delta
			_left[i] -= delta
			tip = _turn[i]
			if (_y[i] <= _floor_at(i) and _dy[i] < 0.0) or _left[i] <= 0.0:
				_mode[i] = LIES
				_y[i] = _floor_at(i)
				_left[i] = DOWN_S
		else:
			var drag := exp(-5.0 * delta)
			_dx[i] *= drag
			_dz[i] *= drag
			_x[i] += _dx[i] * delta
			_z[i] += _dz[i] * delta
			_left[i] -= delta
			tip = _turn[i]
			size = clampf(_left[i] * 3.0, 0.01, 1.0)
			if _left[i] <= 0.0:
				_mode[i] = NONE
				continue
		var turned := Basis(Vector3.UP, _yaw[i]) * Basis(Vector3.RIGHT, tip) * size
		var o := shown * FLOATS
		for row: int in 3:
			_wild_now[o + row * 4] = turned.x[row]
			_wild_now[o + row * 4 + 1] = turned.y[row]
			_wild_now[o + row * 4 + 2] = turned.z[row]
		_wild_now[o + 3] = _x[i]
		_wild_now[o + 7] = _y[i]
		_wild_now[o + 11] = _z[i]
		shown += 1
	_wild.multimesh.visible_instance_count = shown
	if shown > 0:
		_wild.multimesh.custom_aabb = AABB(_at - Vector3(140.0, 30.0, 140.0), Vector3(280.0, 80.0, 280.0))
		_wild.multimesh.buffer = _wild_now


func _floor_at(i: int) -> float:
	var level: PackedFloat64Array = _heights.call(PackedVector2Array([Vector2(_x[i], _z[i])]))
	return level[0]


func _tell(speed: float) -> void:
	if _fell > 0:
		var many := _fell
		var at := _fell_at / many
		_fell = 0
		_fell_at = Vector3.ZERO
		mown.emit(at, many, speed)


## The blade: a plate that stands up before its machine, with a row of teeth on top and its red side to the front.
static func blade() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var teeth := 4
	var half := BLADE_HALF_M + 0.15
	for side: float in [1.0, -1.0]:
		var z := BLADE_AHEAD_M + side * 0.05
		tool.set_normal(Vector3(0.0, 0.0, side))
		for corner: Vector2 in [Vector2(-half, 0.15), Vector2(half, 0.15), Vector2(half, 0.85), Vector2(-half, 0.15), Vector2(half, 0.85), Vector2(-half, 0.85)]:
			tool.add_vertex(Vector3(corner.x, corner.y, z))
		for n: int in teeth:
			var from := -half + 2.0 * half * n / teeth
			for corner: Vector2 in [Vector2(from, 0.85), Vector2(from + 2.0 * half / teeth, 0.85), Vector2(from + half / teeth, 1.3)]:
				tool.add_vertex(Vector3(corner.x, corner.y, z))
	return tool.commit()


static func _mark() -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0 * BLADE_HALF_M + 0.3, 1.0)
	return plane
