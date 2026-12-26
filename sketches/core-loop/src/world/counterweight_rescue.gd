extends Node3D

# A rescue worked by the Pit's own machine: one rope over a wheel, a lit cage on one end over the last edge
# and an empty ore skip on the other, level with the edge. A ball that comes down on the skip drives it down,
# and the cage comes up by exactly as much. The skip's floor tips into a chute as it goes, so the ball leaves
# the bottom rolling. This is the machine and its iron: the ball meets the bodies and nothing here writes its
# velocity. CounterweightDress gives it its looks and sounds.

const Hoist := preload("res://src/combat/pit_hoist.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const BY := "counterweight"

# The blow landed on the skip, and the cage came to its stop.
signal struck(at: Vector3)
signal arrived

const WHEEL_RADIUS := 2.5
# A ball passes under the hanging cage, so no sinking cage can pin one.
const CAGE_CLEAR := 2.4
const CAGE_HALF := 2.0
const CAGE_TOP := 5.0
const SILL_THICK_M := 0.5
const SILL_RUN_M := 1.0
const SILL_SINK_M := 0.07
const SKIP_HALF := 3.0
# Wide enough that a ball a lane off the middle jumps in past the walls without touching them.
const SKIP_WALL := 3.3
# Low enough that a ball jumping in a lane or two off the middle clears them.
const WALL_TOP := 2.1
const FLOOR_THICK := 0.34
const PLANK_WIDE := 2.0 * SKIP_WALL - 0.3
const RING_UP := 6.0
const GATE_TALL := 1.25
const GATE_WIDE := 2.0 * SKIP_WALL - 0.4
# The chute's front lip rests this high over the mine floor: a ball on the floor fits under the skip, so it
# is never squeezed there, and the cage comes level with the bench.
const LIP_REST := 2.5

# An empty skip has no drum to drag, so the same blow drives it harder than one of the Warden's.
const GEARING := 3.0
const TOUCH_RISE := 1.6
# Once the machine is moving, only a blow this hard drives it on: a ball rattling in the skip does not.
const REAL_BLOW := 8.0
const HANG := 0.6
# A struck machine takes up its rope before it runs, and waits as long as the slam still holds the ball down.
const TAKE_UP := 0.05
# The gallows stands astride the run-up: two posts a ball can hit, well outside the line onto the skip.
const POST_BACK := 13.0
const POST_SPREAD := 6.5
const POST_THICK := 0.9
const SINK := 2.5
const HOME_SPEED := 6.0
const TOUCH := 1.25
const CLEAR_SECONDS := 0.2
const GATE_SECONDS := 0.12
# How fast the tipping floor may press into a ball lying on it: slow enough to roll it on, never to swallow it.
const EASE := 4.0
# The boss's rail: how much of a ball's speed along the chute and downward drives the skip.
const RAIL := Vector2(0.45, 0.893)

var quest := ""
var spent := false
# No marker, no prompt: the cage speaks for itself.
var quiet := true

# The chute's slope from the lip backwards, one wedge each, once the skip is home: a curve that takes the
# ball's fall at the back and lets it out at the lip.
var chute_deg: Array = [25.0, 40.0, 52.0, 62.0, 68.0, 70.0, 70.0, 70.0, 70.0, 70.0, 70.0, 70.0]
# The share of the travel over which the floor tips up.
var tip_from := 0.35
var tip_to := 1.0
# Fast enough that the skip leaves the ball behind, so the ball lands on a stopped, tipped floor with its whole fall.
var top_speed := 32.0
var chute_friction := 1.0
# The floor takes up the ball's own rebound: a ball that hops off the curve misses it and lands flat on the lip.
var chute_absorbs := true

var rise := 0.0
var speed := 0.0
var travel := 0.0
var last_punch := 0.0
var blows := 0
# How far the front lip has dropped, 0 to 1.
var gate_open := 0.0

var _ctx
var _site
var _spec := {}
var _hang := 0.0
var _take_up := 0.0
var _waiting := false
var _homing := false
var _forward := Vector3.BACK
var _side := Vector3.RIGHT
var _skip_at := Vector3.ZERO
var _cage_at := Vector3.ZERO
var _wheel_at := Vector3.ZERO
var _ledge := Vector3.ZERO
var _last_velocity := Vector3.ZERO
var _clear := CLEAR_SECONDS
var _armed := true
# The skip's own speed downward in the last step: a ball that only falls along with it has struck nothing.
var _going := 0.0
# How far the floor has tipped up, 0 to 1.
var _tip := 0.0

var _frame: AnimatableBody3D
var _floor: AnimatableBody3D
var _wedges: Array[CollisionShape3D] = []
var _smooth: CollisionShape3D
var _gate: AnimatableBody3D
var _cage: AnimatableBody3D
var _sill: StaticBody3D
var _door_shape: CollisionShape3D
var _tipped := -1.0


func setup(ctx, site, spec: Dictionary) -> void:
	_ctx = ctx
	_site = site
	_spec = spec
	quest = String(spec["quest"])
	name = "CounterweightRescue"
	var yaw := deg_to_rad(float(spec["skip_yaw_deg"]))
	_forward = Vector3(sin(yaw), 0.0, cos(yaw))
	_side = Vector3(cos(yaw), 0.0, -sin(yaw))
	var at: Vector2 = spec["skip"]
	var cage_at: Vector2 = spec["at"]
	var wheel_spot: Vector2 = spec["wheel"]
	var floor_y: float = ctx.terrain.height(at.x, at.y)
	_ledge = Vector3(at.x, 0.0, at.y) - _forward * (SKIP_HALF + 6.0)
	_ledge.y = ctx.terrain.height(_ledge.x, _ledge.z)
	travel = _ledge.y - floor_y - LIP_REST
	_skip_at = Vector3(at.x, _ledge.y, at.y)
	_cage_at = Vector3(cage_at.x, floor_y + CAGE_CLEAR, cage_at.y)
	_wheel_at = Vector3(wheel_spot.x, _cage_at.y + travel + CAGE_TOP + WHEEL_RADIUS + 0.8, wheel_spot.y)
	_build_skip()
	_build_sill()
	_build_cage()
	_build_posts()
	if site.is_done(quest):
		rise = travel
		spent = true
		gate_open = 1.0
	_tip = _wanted_tip()
	_pose()
	if spent:
		_smooth_over()


func pilot_id() -> String:
	return String(_spec.get("pilot", ""))


func forward() -> Vector3:
	return _forward


func side() -> Vector3:
	return _side


# The bench level behind the skip.
func ledge() -> Vector3:
	return _ledge


# Where the two gallows posts stand, on whatever ground is under each.
func post_feet() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for hand: float in [-1.0, 1.0]:
		var foot := _skip_at - _forward * POST_BACK + _side * hand * POST_SPREAD
		foot.y = _ctx.terrain.height(foot.x, foot.z)
		out.append(foot)
	return out


# The middle of the skip's floor at its front lip's height.
func skip_top() -> Vector3:
	return _skip_at + Vector3.DOWN * rise


func cage_base() -> Vector3:
	return _cage_at + Vector3.UP * rise


func wheel_at() -> Vector3:
	return _wheel_at


func skip_body() -> AnimatableBody3D:
	return _frame


func cage_body() -> AnimatableBody3D:
	return _cage


func gate_body() -> AnimatableBody3D:
	return _gate


func sill_body() -> StaticBody3D:
	return _sill


func floor_body() -> AnimatableBody3D:
	return _floor


# Both drops and the half turn over the wheel.
func rope_length() -> float:
	return (_wheel_at.y - (cage_base().y + CAGE_TOP)) + PI * WHEEL_RADIUS + (_wheel_at.y - (skip_top().y + RING_UP))


# A blow on the skip, in the Warden machine's own arithmetic.
func strike(punch: float, heft: float) -> float:
	if spent:
		return 0.0
	var resting := rise <= 0.0 and speed <= 0.0
	if not resting and punch < REAL_BLOW:
		return 0.0
	var thrown := Hoist.throw_of(punch, heft) * GEARING
	var next := maxf(speed, 0.0) + thrown
	# The ball's weight alone moves a machine at rest a little, so a player who only rolls on sees it give.
	if resting:
		next = maxf(next, sqrt(2.0 * Hoist.SAG * TOUCH_RISE))
		_take_up = TAKE_UP
		_waiting = true
	# A drive that will reach the top runs away with the skip: all the way in one go, with the ball left to fall.
	if next * next >= 2.0 * Hoist.SAG * (travel * Hoist.CATCH_SHARE - rise):
		next = top_speed
	speed = minf(next, top_speed)
	_hang = 0.0
	blows += 1
	last_punch = punch
	_say("hoist_struck", skip_top())
	struck.emit(skip_top())
	return thrown


func _physics_process(delta: float) -> void:
	if _ctx == null:
		return
	_read_ball(delta)
	var was := rise
	step(delta)
	_going = (rise - was) / delta
	if spent:
		gate_open = minf(1.0, gate_open + delta / GATE_SECONDS)
	_tip_floor(delta)
	_pose()
	if spent and _smooth.disabled and _tip >= 1.0:
		var spot := _ball_in_skip()
		if not spot.is_finite() or _room(_tip, spot) > Tuning.RADIUS + 0.3:
			_smooth_over()


func _read_ball(delta: float) -> void:
	var player = _ctx.player
	if player == null or player.body() == null:
		return
	var before := _last_velocity
	_last_velocity = player.body().linear_velocity
	if not touches(player.shown_position()):
		_clear += delta
		_armed = _armed or _clear >= CLEAR_SECONDS
		return
	_clear = 0.0
	if not _armed:
		return
	_armed = false
	var down := maxf(0.0, -before.y - _going)
	var along := maxf(0.0, before.dot(_forward))
	strike(Hoist.punch_of(down, down * RAIL.y + along * RAIL.x), player.heft())


# Whether the slam still has the ball held down on the floor.
func _planted() -> bool:
	var player = _ctx.player
	return player != null and player.kit != null and player.kit.plant_time > 0.0 and touches(player.shown_position())


# Whether a ball here is down on the skip's floor.
func touches(ball: Vector3) -> bool:
	var local := ball - skip_top()
	var along := local.dot(_forward)
	if absf(local.dot(_side)) > SKIP_WALL or absf(along) > SKIP_HALF:
		return false
	var above := local.y - floor_height(along)
	return above <= TOUCH and above > -0.4


# How high the floor stands over the lip at `along` metres from the skip's middle, forward positive.
func floor_height(along: float) -> float:
	return _height(profile(), along)


func _height(corners: Array[Vector2], along: float) -> float:
	for i in range(1, corners.size()):
		if along >= corners[i].x:
			var t := inverse_lerp(corners[i - 1].x, corners[i].x, along)
			return lerpf(corners[i - 1].y, corners[i].y, t)
	return corners[-1].y


# The floor's corners as (along, up), from the lip backwards.
func profile() -> Array[Vector2]:
	return _profile_at(_tip)


func _profile_at(tip: float) -> Array[Vector2]:
	var out: Array[Vector2] = [Vector2(SKIP_HALF, 0.0)]
	var run := 2.0 * SKIP_HALF / chute_deg.size()
	for deg: float in chute_deg:
		out.append(out[-1] + Vector2(-run, run * tan(deg_to_rad(deg) * tip)))
	return out


func step(delta: float) -> void:
	if spent:
		return
	if _waiting:
		_take_up -= delta
		if _take_up > 0.0 or _planted():
			return
		_waiting = false
	if _homing:
		rise = minf(travel, rise + maxf(speed, HOME_SPEED) * delta)
	elif speed > 0.0:
		var next := Hoist.climb(rise, speed, delta)
		rise = minf(travel, next.x)
		speed = next.y
		if speed <= 0.0:
			_homing = rise >= travel * Hoist.CATCH_SHARE
			_hang = HANG
	elif _hang > 0.0:
		_hang = maxf(0.0, _hang - delta)
	else:
		rise = maxf(0.0, rise - SINK * delta)
	if rise >= travel:
		_arrive()


func _arrive() -> void:
	rise = travel
	speed = 0.0
	spent = true
	_say("hoist_level", cage_base() + Vector3.UP * CAGE_TOP)
	arrived.emit()
	_site.complete(quest)


func _wanted_tip() -> float:
	return smoothstep(tip_from * travel, tip_to * travel, rise)


# The floor tips up as the skip goes down, but never up into a ball: it waits for the ball to be out of its way,
# or eases it along.
func _tip_floor(delta: float) -> void:
	var want := _wanted_tip()
	var spot := _ball_in_skip()
	if want <= _tip or not spot.is_finite():
		_tip = want
		return
	var room := minf(_room(_tip, spot), Tuning.RADIUS) - EASE * delta
	if _room(want, spot) >= room:
		_tip = want
		return
	var high := want
	for i in 8:
		var mid := (_tip + high) * 0.5
		if _room(mid, spot) >= room:
			_tip = mid
		else:
			high = mid


# The ball as (along, up) from the lip, or infinity when it is nowhere near the floor.
func _ball_in_skip() -> Vector2:
	var player = _ctx.player
	if player == null or player.body() == null:
		return Vector2.INF
	var local: Vector3 = player.shown_position() - skip_top()
	var along := local.dot(_forward)
	if absf(local.dot(_side)) > SKIP_WALL + Tuning.RADIUS or absf(along) > SKIP_HALF + Tuning.RADIUS or local.y < -FLOOR_THICK:
		return Vector2.INF
	return Vector2(along, local.y)


# How far the middle of a ball at `spot` is from the floor tipped this far; below zero when it is under it.
func _room(tip: float, spot: Vector2) -> float:
	var corners := _profile_at(tip)
	var near := INF
	for i in range(1, corners.size()):
		near = minf(near, spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, corners[i - 1], corners[i])))
	return near if spot.y > _height(corners, spot.x) else -near


# Once the skip is home, its floor up and no ball against it, the wedges become one skin with no seam for a
# falling ball to catch on. Until then the wedges stay, which push a ball out and never hold one.
func _smooth_over() -> void:
	(_smooth.shape as ConcavePolygonShape3D).set_faces(chute(profile()))
	_smooth.disabled = false
	for solid in _wedges:
		solid.disabled = true


func _say(fact: String, at: Vector3) -> void:
	if _ctx.events != null:
		_ctx.events.world_fact.emit(fact, at)


func _pose() -> void:
	var basis := Basis(_side, Vector3.UP, _forward)
	var top := skip_top()
	_frame.global_transform = Transform3D(basis, top)
	_floor.global_transform = Transform3D(basis, top)
	var corners := profile()
	if corners[-1].y != _tipped:
		_tipped = corners[-1].y
		for i in _wedges.size():
			(_wedges[i].shape as ConvexPolygonShape3D).points = wedge(corners[i], corners[i + 1])
	_gate.global_transform = Transform3D(basis * Basis(Vector3.RIGHT, PI * 0.5 * gate_open), top + _forward * SKIP_HALF)
	_cage.global_transform = Transform3D(Basis(-_side, Vector3.UP, -_forward), cage_base())
	_door_shape.disabled = spent


func _animated(node_name: String) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	return body


func _shape(body: Node3D, size: Vector3, at: Vector3) -> CollisionShape3D:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = at
	body.add_child(shape)
	return shape


# One length of the chute, solid down to the skip's floor. Across, up and along the skip; `front` and `back`
# are profile corners.
static func wedge(front: Vector2, back: Vector2) -> PackedVector3Array:
	var out := PackedVector3Array()
	for x: float in [-PLANK_WIDE * 0.5, PLANK_WIDE * 0.5]:
		out.append_array([Vector3(x, front.y, front.x), Vector3(x, back.y, back.x),
			Vector3(x, -FLOOR_THICK, back.x), Vector3(x, -FLOOR_THICK, front.x)])
	return out


# The whole chute as one closed skin; `corners` is the profile.
static func chute(corners: Array[Vector2]) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var half := PLANK_WIDE * 0.5
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		faces.append_array([a, b, c, a, c, d])
	for i in corners.size() - 1:
		var front := corners[i]
		var back := corners[i + 1]
		quad.call(Vector3(-half, front.y, front.x), Vector3(half, front.y, front.x), Vector3(half, back.y, back.x), Vector3(-half, back.y, back.x))
		quad.call(Vector3(-half, -FLOOR_THICK, back.x), Vector3(half, -FLOOR_THICK, back.x), Vector3(half, -FLOOR_THICK, front.x), Vector3(-half, -FLOOR_THICK, front.x))
		for x: float in [-half, half]:
			quad.call(Vector3(x, front.y, front.x), Vector3(x, back.y, back.x), Vector3(x, -FLOOR_THICK, back.x), Vector3(x, -FLOOR_THICK, front.x))
	for end in [corners[0], corners[-1]]:
		quad.call(Vector3(-half, end.y, end.x), Vector3(-half, -FLOOR_THICK, end.x), Vector3(half, -FLOOR_THICK, end.x), Vector3(half, end.y, end.x))
	return faces


func _build_skip() -> void:
	_frame = _animated("Skip")
	_gate = _animated("SkipGate")
	for hand in [-1.0, 1.0]:
		_shape(_frame, Vector3(0.4, WALL_TOP + FLOOR_THICK, 2.0 * SKIP_HALF - 0.1), Vector3(hand * SKIP_WALL, (WALL_TOP - FLOOR_THICK) * 0.5, 0.0))
	_shape(_gate, Vector3(GATE_WIDE, GATE_TALL, 0.24), Vector3(0.0, GATE_TALL * 0.5, 0.12))
	_floor = _animated("SkipFloor")
	var steel := PhysicsMaterial.new()
	steel.friction = chute_friction
	steel.absorbent = chute_absorbs
	steel.bounce = 0.25 if chute_absorbs else 0.0
	_floor.physics_material_override = steel
	for i in chute_deg.size():
		var solid := CollisionShape3D.new()
		solid.shape = ConvexPolygonShape3D.new()
		_floor.add_child(solid)
		_wedges.append(solid)
	var skin := ConcavePolygonShape3D.new()
	skin.backface_collision = true
	_smooth = CollisionShape3D.new()
	_smooth.shape = skin
	_smooth.disabled = true
	_floor.add_child(_smooth)


# The corners of the iron apron from the bench out to the skip's back edge: nothing to fall down between them.
func sill_quad() -> Array:
	var back := _skip_at - _forward * (SKIP_HALF + 0.25)
	var corners := [back - _side * SKIP_HALF, back + _side * SKIP_HALF]
	for i in 2:
		var at: Vector3 = corners[i]
		var run := maxf(0.5, (at.z - _ledge.z) / maxf(0.2, _forward.z))
		corners.append(at - _forward * run)
	var top := Vector3.UP * 0.03
	return [corners[0] + top, corners[1] + top, corners[3] + top, corners[2] + top]


# The apron with its edges run out into the bench: a fast ball leaps off a standing edge of 3 cm. One closed skin round all of
# it, so no face stands between two pieces for the ball to catch on.
func sill_faces() -> PackedVector3Array:
	var quad := sill_quad()
	var a: Vector3 = quad[0]
	var b: Vector3 = quad[1]
	var c: Vector3 = quad[2]
	var d: Vector3 = quad[3]
	var sink := Vector3.DOWN * SILL_SINK_M
	var near := sink - _forward * SILL_RUN_M
	var right := sink + _side * SILL_RUN_M
	var left := sink - _side * SILL_RUN_M
	var faces := PackedVector3Array()
	for flat: Array in [[a, b, c, d], [d, c, c + near, d + near], [c, b, b + right, c + right], [a, d, d + left, a + left],
			[c + near, c, c + right], [d + left, d, d + near]]:
		for i in range(2, flat.size()):
			faces.append_array([flat[0], flat[i - 1], flat[i]])
	var low := Vector3.DOWN * SILL_THICK_M
	var rim := [a, b, b + right, c + right, c + near, d + near, d + left, a + left]
	for i in rim.size():
		var from: Vector3 = rim[i]
		var to: Vector3 = rim[(i + 1) % rim.size()]
		faces.append_array([from, from + low, to + low, from, to + low, to])
	return faces


func _build_sill() -> void:
	_sill = StaticBody3D.new()
	_sill.name = "Sill"
	_sill.collision_layer = 1
	_sill.collision_mask = 0
	add_child(_sill)
	var skin := ConcavePolygonShape3D.new()
	skin.backface_collision = true
	skin.set_faces(sill_faces())
	var shape := CollisionShape3D.new()
	shape.shape = skin
	_sill.add_child(shape)


func _build_posts() -> void:
	for foot in post_feet():
		var post := StaticBody3D.new()
		post.name = "GallowsPost"
		post.collision_layer = 1
		post.collision_mask = 0
		add_child(post)
		var tall := _wheel_at.y - foot.y
		_shape(post, Vector3(POST_THICK, tall, POST_THICK), Vector3.ZERO)
		post.global_transform = Transform3D(Basis(_side, Vector3.UP, _forward), foot + Vector3.UP * tall * 0.5)


func _build_cage() -> void:
	_cage = _animated("Cage")
	_shape(_cage, Vector3(4.0, 0.3, 4.0), Vector3(0.0, 0.15, 0.0))
	_shape(_cage, Vector3(4.0, 0.4, 4.0), Vector3(0.0, CAGE_TOP - 0.3, 0.0))
	for hand in [-1.0, 1.0]:
		_shape(_cage, Vector3(0.28, CAGE_TOP, 4.0), Vector3(hand * (CAGE_HALF - 0.14), CAGE_TOP * 0.5, 0.0))
	_shape(_cage, Vector3(4.0, CAGE_TOP, 0.28), Vector3(0.0, CAGE_TOP * 0.5, -(CAGE_HALF - 0.14)))
	_door_shape = _shape(_cage, Vector3(3.6, CAGE_TOP - 0.6, 0.2), Vector3(0.0, CAGE_TOP * 0.5, CAGE_HALF - 0.1))
