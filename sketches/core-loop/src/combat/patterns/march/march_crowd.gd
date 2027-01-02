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

const PatternSystem := preload("res://src/combat/patterns/pattern_system.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const Danger := preload("res://src/combat/patterns/danger.gd")
const Clock := preload("res://src/combat/patterns/march/march_clock.gd")
const Figures := preload("res://src/combat/patterns/march/figures.gd")
const STEPPING := preload("res://src/combat/patterns/march/marchers.gdshader")
const DUST := preload("res://src/combat/patterns/march/march_dust.gdshader")
const MARKS := preload("res://src/combat/patterns/march/march_marks.gdshader")

const LIMIT := 120
const FLOATS := 16
const MARK_FLOATS := 12
# The same share of a beat as MOVE_FROM in marchers.gdshader.
const MOVE_FROM := 0.62
# They run to their posts on these beats before the first two with the blades up.
const GATHER := 4
const GATHER_M := 14.0
const GATHER_LINE := [1.0, 0.7, 0.4, 0.15, 0.0]
const BLADE_AHEAD_M := 1.05
const BLADE_HALF_M := 0.8
const BLADE_UP_M := 0.8
const BLADE_THICK_M := 0.12
const BODY_M := 0.55
# The ball meets the edge when it comes at the blade at least this straight.
const EDGE := 0.3
const BOWL_MPS := 5.0
const CUT_REST_S := 0.8
const LOOSE_BEATS := 8
# A ball this near to the figure's rim in time keeps it from turning, for three bars at most.
const HOLD_FOR_S := 1.8
const HOLD_BEATS := 14
const REACH_M := 30.0
const LOOSE_MPS := 9.0
const GRAVITY := 24.0
const DOWN_S := 0.9
# What lies round a ball and a blade, the hardest push of the keys and the share of its speed a ball loses in a second.
const NEAR_M := 3.0
const PUSH_MPS2 := 21.0
const DRAG := 0.15
# A post whose ground lies farther from the middle's than this stays empty.
const UNEVEN_M := 3.0
const WALLS := 1

# So many are written for the coming beat in each step, so that the beat itself has nothing to work out.
const AT_ONCE := 9


# Everybody in the figure from one beat to the next: where they stand, the way to the next post, and the same for the picture.
class Pose:
	var beat := 0
	var next := 0
	var x := PackedFloat32Array()
	var y := PackedFloat32Array()
	var z := PackedFloat32Array()
	var dx := PackedFloat32Array()
	var dy := PackedFloat32Array()
	var dz := PackedFloat32Array()
	var yaw := PackedFloat32Array()
	var turn := PackedFloat32Array()
	var buf := PackedFloat32Array()
	var marks := PackedFloat32Array()
	# How many of them are written.
	var done := 0

	func _init() -> void:
		for field: String in ["x", "y", "z", "dx", "dy", "dz", "yaw", "turn"]:
			var column: PackedFloat32Array = get(field)
			var _sized := column.resize(LIMIT)
			set(field, column)
		var _wide := buf.resize(LIMIT * FLOATS)
		var _narrow := marks.resize(LIMIT * MARK_FLOATS)


enum { NONE, MARCHES, LOOSE, FLIES, LIES }

var clock := Clock.new()
var figure: int = Figures.FILES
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
# The one who beats time is off his feet: nobody knows the next step.
var _falters := false
var _many := 0
var _fell := 0
var _fell_at := Vector3.ZERO

# Where those are who are off their feet or run loose.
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
# The figure now, and as it will be from the next beat on.
var _now := Pose.new()
var _then := Pose.new()

var _bodies := MultiMeshInstance3D.new()
var _blades := MultiMeshInstance3D.new()
var _marks := MultiMeshInstance3D.new()
var _dust := MultiMeshInstance3D.new()
var _wild := MultiMeshInstance3D.new()
var _paint := ShaderMaterial.new()
var _steel := ShaderMaterial.new()
var _ground_paint := ShaderMaterial.new()
var _dust_paint := ShaderMaterial.new()
var _wild_now := PackedFloat32Array()
var _wild_before := PackedFloat32Array()


func _init() -> void:
	name = "MarchCrowd"
	for field: String in ["_x", "_y", "_z", "_dx", "_dy", "_dz", "_yaw", "_turn", "_spin", "_left"]:
		var column: PackedFloat32Array = get(field)
		var _sized := column.resize(LIMIT)
		set(field, column)
	var _modes := _mode.resize(LIMIT)
	var _wild_sized := _wild_now.resize(LIMIT * FLOATS)
	var _before_sized := _wild_before.resize(LIMIT * FLOATS)
	_paint.shader = STEPPING
	_steel.shader = STEPPING
	_steel.set_shader_parameter("is_blade", true)
	_ground_paint.shader = MARKS
	for paint: ShaderMaterial in [_steel, _ground_paint]:
		paint.set_shader_parameter("hot", PatternSystem.tint(false))
	var coats := PackedColorArray(WornPaint.PAINTS)
	_paint.set_shader_parameter("paints", coats)
	_dust_paint.shader = DUST
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.1)
	_raise(_bodies, box, _paint, true)
	_raise(_wild, box, _paint.duplicate(), true)
	_raise(_blades, blade(), _steel, true)
	_raise(_marks, _mark(), _ground_paint, false)
	var puff := PlaneMesh.new()
	puff.size = Vector2(3.4, 3.4)
	_raise(_dust, puff, _dust_paint, true)
	# They are moved by the shader between two beats, so the engine must not do it a second time.
	for still: MultiMeshInstance3D in [_bodies, _blades, _marks, _dust]:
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
	for view: MultiMeshInstance3D in [_bodies, _blades, _marks, _dust, _wild]:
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
	_falters = false
	cuts = 0
	fallen = 0
	_rest = 0.0
	for i: int in _many:
		_mode[i] = MARCHES
	var open := _open_posts()
	for i: int in _many:
		if open[i] == 0:
			_mode[i] = NONE
		_now.y[i] = _y[i]
		_now.dy[i] = 0.0
	_begin(_then, _local, _next)
	_take_beat()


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
	# They come up before anybody turns.
	return holds() and not _falters and _local >= 0 and Figures.blades_down(_local) \
		and (Figures.blades_down(_next) or clock.share() < MOVE_FROM)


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
			_take_beat()
	elif holds():
		if _then.done == 0:
			_begin(_then, _next, _next if _falters or _waits(ball, speed) else _next + 1)
		_prepare(_then, AT_ONCE)
	if holds():
		_meet_ball(ball, speed)
	_run_wild(delta, ball, speed)
	_tell(speed.length())


# The picture runs on the same clock as the steps, and a frame lies between two of them.
func draw(_delta: float) -> void:
	if not holds():
		return
	var early := Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	var share := clampf(clock.share() + early / clock.long, 0.0, 1.0)
	var at := _local
	var up := 0.0
	if _falters or at < 0 or not Figures.blades_down(at):
		up = 1.0
		if not _falters and at >= 0 and Figures.blades_down(_next):
			up = 1.0 - smoothstep(MOVE_FROM, 1.0, share)
	elif not Figures.blades_down(_next):
		up = smoothstep(MOVE_FROM - 0.15, MOVE_FROM, share)
	_paint.set_shader_parameter("beat_share", share)
	for paint: ShaderMaterial in [_steel, _ground_paint, _dust_paint]:
		paint.set_shader_parameter("beat_share", share)
	_steel.set_shader_parameter("blade_up", up)


## The leader is struck: they stay where they are with the blades up until the figure breaks.
func falter() -> void:
	_falters = true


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
	for view: MultiMeshInstance3D in [_bodies, _blades, _marks, _dust]:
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


## Every blade that can cut a ball at `ball` going `speed` within so many seconds: each pose, and each step between two.
## A machine met from behind or from the side is no danger, so it is left out, and so is what the ball can't reach by then.
func dangers(within_s: float, ball: Vector3, speed: Vector3) -> Array[Danger]:
	var out: Array[Danger] = []
	if not holds() or _falters:
		return out
	var from := -clock.share() * clock.long
	var here := _local
	var next := _next
	while from < within_s:
		if here >= 0 and Figures.blades_down(here):
			var starts := ball + speed * maxf(from, 0.0)
			var ends := ball + speed * (from + clock.long)
			var later := from + clock.long
			# As far as the keys and the drag can have taken it off its way by then.
			var strays := NEAR_M + Figures.STEP_M + PUSH_MPS2 * 0.5 * later * later + speed.length() * DRAG * later
			for i: int in _many:
				if _mode[i] == MARCHES and _far_from(starts, ends, _post(i, here)) < strays:
					_tell_blade(out, i, here, next, from, speed)
		from += clock.long
		here = next
		next = next if _nobody_turns(next, ball, speed) else next + 1
	return out


static func _far_from(a: Vector3, b: Vector3, post: Vector3) -> float:
	var at := Vector2(post.x, post.y)
	return at.distance_to(Geometry2D.get_closest_point_to_segment(at, Vector2(a.x, a.z), Vector2(b.x, b.z)))


func _tell_blade(out: Array[Danger], i: int, beat: int, beat_after: int, from: float, speed: Vector3) -> void:
	var here := _post(i, beat)
	var next := _post(i, beat_after)
	var moves := from + clock.long * MOVE_FROM
	var ends := from + clock.long
	var edge := _edge(here, _now.y[i])
	if moves > 0.0 and _meets_edge(speed, edge[2]):
		out.append(_danger(i, edge, Vector3.ZERO, 0.0, maxf(from, 0.0), moves))
	var pace := Vector3(next.x - here.x, 0.0, next.y - here.y) / (ends - moves)
	if Figures.blades_down(beat_after) and ends > 0.0 and _meets_edge(speed - pace, edge[2]):
		out.append(_danger(i, edge, pace, moves, maxf(moves, 0.0), ends))


static func _meets_edge(against: Vector3, face: Vector3) -> bool:
	return against.is_zero_approx() or against.dot(face) < -EDGE * against.length()


# A danger says where it would be now if it had always gone at its pace.
func _danger(i: int, edge: Array[Vector3], pace: Vector3, sets_off: float, from: float, until: float) -> Danger:
	var one := Danger.make(i, edge[0] - pace * sets_off, edge[1] - pace * sets_off, BLADE_THICK_M, pace)
	one.height = BLADE_THICK_M
	one.live_from = from
	one.live_until = until
	one.owner = leader if is_instance_valid(leader) else null
	return one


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
		var _put := spots.append(Vector2(post.x, post.y))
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


func _begin(pose: Pose, beat: int, next: int) -> void:
	pose.beat = beat
	pose.next = next
	pose.done = 0


# Writes the next `most` of a pose: everybody stands where the step before brings them, and learns the one after it.
func _prepare(pose: Pose, most: int) -> void:
	var from := pose.done
	var until := mini(from + most, _many)
	if from >= until:
		return
	var spots := PackedVector2Array()
	for i: int in range(from, until):
		var next := _post(i, pose.next)
		var _put := spots.append(Vector2(next.x, next.y))
	var grounds: PackedFloat64Array = _heights.call(spots)
	var swept := Figures.blades_down(pose.next) and pose.next != pose.beat
	for i: int in range(from, until):
		var here := _post(i, pose.beat)
		var next := _post(i, pose.next)
		var turn := wrapf(next.z - here.z, -PI, PI)
		var y := _now.y[i] + _now.dy[i]
		var size := 1.0 if _mode[i] == MARCHES else 0.0
		pose.x[i] = here.x
		pose.y[i] = y
		pose.z[i] = here.y
		pose.dx[i] = next.x - here.x
		pose.dy[i] = grounds[i - from] - y
		pose.dz[i] = next.y - here.y
		pose.yaw[i] = here.z
		pose.turn[i] = turn
		var o := i * FLOATS
		_write(pose.buf, o, here.x, y, here.y, cos(here.z) * size, sin(here.z) * size, size)
		pose.buf[o + 12] = pose.dx[i]
		pose.buf[o + 13] = pose.dy[i]
		pose.buf[o + 14] = pose.dz[i]
		pose.buf[o + 15] = turn
		_write_mark(pose, i, next, size if swept else 0.0)
	pose.done = until


# A beat falls, and what was prepared for it is shown.
func _take_beat() -> void:
	_prepare(_then, _many)
	var old := _now
	_now = _then
	_then = old
	_then.done = 0
	_local = _now.beat
	_next = _now.next
	for view: MultiMeshInstance3D in [_bodies, _blades, _dust]:
		_show(view, _now.buf)
	_show(_marks, _now.marks)


func _show(view: MultiMeshInstance3D, buf: PackedFloat32Array) -> void:
	view.multimesh.visible_instance_count = _many
	view.multimesh.custom_aabb = AABB(_at - Vector3(60.0, 20.0, 60.0), Vector3(120.0, 40.0, 120.0))
	view.multimesh.buffer = buf


# The ground from the edge where it stands now to where it will stand.
func _write_mark(pose: Pose, i: int, next: Vector3, size: float) -> void:
	var fx := sin(next.z)
	var fz := cos(next.z)
	var long := maxf(1.2, Vector2(pose.dx[i], pose.dz[i]).length()) * size
	var off := BLADE_AHEAD_M + 0.25 - long * 0.5
	_write(pose.marks, i * MARK_FLOATS, next.x + fx * off, pose.y[i] + pose.dy[i] + 0.06, next.y + fz * off, fz * size, fx * size, size)
	pose.marks[i * MARK_FLOATS + 2] = fx * long
	pose.marks[i * MARK_FLOATS + 10] = fz * long


static func _write(buf: PackedFloat32Array, o: int, x: float, y: float, z: float, c: float, s: float, size: float) -> void:
	buf[o] = c
	buf[o + 1] = 0.0
	buf[o + 2] = s
	buf[o + 3] = x
	buf[o + 4] = 0.0
	buf[o + 5] = size
	buf[o + 6] = 0.0
	buf[o + 7] = y
	buf[o + 8] = -s
	buf[o + 9] = 0.0
	buf[o + 10] = c
	buf[o + 11] = z


# How much of the step to the next post is made.
func _eased() -> float:
	var go := clampf((clock.share() - MOVE_FROM) / (1.0 - MOVE_FROM), 0.0, 1.0)
	return go * (0.5 + 0.5 * go)


# Nobody turns in the ball's face. While it is about to ride in, or is among them, they hold the last pose before the
# turn and step on the spot, so what the player has read stays true until they are through.
func _waits(ball: Vector3, speed: Vector3) -> bool:
	if _held >= HOLD_BEATS or not _nobody_turns(_next, ball, speed):
		_held = 0
		return false
	_held += 1
	return true


func _nobody_turns(beat: int, ball: Vector3, speed: Vector3) -> bool:
	if beat < 0 or not Figures.blades_down(beat) or Figures.blades_down(beat + 1):
		return false
	var off := Vector3(ball.x - _at.x, 0.0, ball.z - _at.z)
	var flat := Vector3(speed.x, 0.0, speed.z)
	return off.length() < REACH_M or off.dot(flat) < 0.0 and off.length() < REACH_M + flat.length() * HOLD_FOR_S


func _standing(i: int) -> bool:
	return _mode[i] == MARCHES or _mode[i] == LOOSE


func _place(i: int, go: float) -> Vector3:
	if _mode[i] == MARCHES:
		return Vector3(_now.x[i] + _now.dx[i] * go, _now.y[i] + _now.dy[i] * go, _now.z[i] + _now.dz[i] * go)
	return Vector3(_x[i], _y[i], _z[i])


func _settle(i: int, go: float) -> void:
	var at := _place(i, go)
	_x[i] = at.x
	_y[i] = at.y
	_z[i] = at.z
	_yaw[i] = _now.yaw[i] + _now.turn[i] * go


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
		var x := _now.x[i] + _now.dx[i] * go - bx
		if x > far or x < -far:
			continue
		var z := _now.z[i] + _now.dz[i] * go - bz
		if z > far or z < -far or _mode[i] != MARCHES:
			continue
		var y := _now.y[i] + _now.dy[i] * go - ball.y
		var ahead := x * speed.x + z * speed.z >= 0.0 or pace < 4.0
		if sharp and ahead:
			var yaw := _now.yaw[i] + _now.turn[i] * go
			var fx := sin(yaw)
			var fz := cos(yaw)
			var against := Vector2(speed.x - _now.dx[i] * moved, speed.z - _now.dz[i] * moved)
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


# Its drawing in the figure shrinks to nothing, and it is left out from the next beat on.
func _hide(i: int) -> void:
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), _place(i, 0.0))
	for view: MultiMeshInstance3D in [_bodies, _blades, _marks, _dust]:
		view.multimesh.set_instance_transform(i, gone)
	# It may stand in the coming beat already.
	for at: int in [0, 2, 5, 8, 10]:
		_then.buf[i * FLOATS + at] = 0.0
		_then.marks[i * MARK_FLOATS + at] = 0.0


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
			# A few of them in each step look where the ground is.
			if (i + Engine.get_physics_frames()) % 8 == 0:
				_y[i] = _floor_at(i)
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
		for corner: Vector2 in [Vector2(-half, 0.15), Vector2(half, 0.15), Vector2(half, 1.15), Vector2(-half, 0.15), Vector2(half, 1.15), Vector2(-half, 1.15)]:
			tool.add_vertex(Vector3(corner.x, corner.y, z))
		for n: int in teeth:
			var from := -half + 2.0 * half * n / teeth
			for corner: Vector2 in [Vector2(from, 1.15), Vector2(from + 2.0 * half / teeth, 1.15), Vector2(from + half / teeth, 1.7)]:
				tool.add_vertex(Vector3(corner.x, corner.y, z))
	return tool.commit()


static func _mark() -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0 * BLADE_HALF_M + 0.3, 1.0)
	return plane
