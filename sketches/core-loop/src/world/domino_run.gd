extends Node3D

# A wedge and the slabs it holds up. Ram the wedge and they go over one into the next and stay down.
# The fall is animated, not simulated: each slab has its own clock, and the clock only runs while the next
# pose is clear of the ball, so a slab never touches it. The ball is never stopped or slowed: the slab waits,
# and only a ball that is all but still under one is pushed out sideways by a force at its centre.

const DominoFall := preload("res://src/world/domino_fall.gd")
const DominoView := preload("res://src/world/domino_view.gd")

const BALL_RADIUS_M := 1.0
const CLEAR_M := 0.4
# No step of a slab's clock is checked coarser than this turn.
const CHECK_RAD := 0.01
const PUSH_MPS2 := 32.0
const RAM_MPS := 6.0
# Above this a ball is rolling, and nothing here ever pushes against the way it goes.
const STILL_MPS := 3.0
# The wedge goes, the slab creaks, then it starts to move.
const CREAK_S := 0.3
const WEDGE_UP_M := 4.0

var fall: DominoFall
var view: DominoView

var _ctx
var _row := {}
var _wedge := Vector3.ZERO
var _reach := Vector2.ZERO
var _knocked := false
var _since := 0.0
var _clock := PackedFloat32Array()
var _started := PackedByteArray()
var _down := PackedByteArray()
var _bodies: Array[AnimatableBody3D] = []
var _last_ball := Vector3.INF


static func sample_files() -> Array:
	return ["domino_slab", "domino_slab_fallen", "domino_num_1", "domino_num_2", "domino_wedge"].map(
		func(model: String) -> String: return DominoView.MODELS + model + ".glb")


# Two slabs, the wedge and the hut at the origin, with no body: drawing them builds the run's shaders before the
# park that holds it is entered.
static func sample(row: Dictionary, dress: Callable) -> Node3D:
	var house: Dictionary = (row["house"] as Dictionary).merged({"at": [24.0, 0.0]}, true)
	var short := row.merged({"slabs": [[0.0, 0.0], [0.0, -24.0]], "sunk": [], "alone": [], "smash": [],
		"wedge": [0.0, 0.0, 24.0], "house": house}, true)
	var run := new()
	run.setup(null, short, func(_x: float, _z: float) -> float: return 0.0, dress)
	run.name = "DominoRunSample"
	run.top_level = false
	for body in run.find_children("*", "CollisionObject3D", true, false):
		body.free()
	return run


# `ctx_ref` may be null: the rules and the bodies need only the ground. `dress` hands out the world's
# material for a surface by name; without one nothing is drawn.
func setup(ctx_ref, row: Dictionary, ground: Callable, dress: Callable) -> void:
	name = "DominoRun"
	top_level = true
	transform = Transform3D.IDENTITY
	_ctx = ctx_ref
	_row = row
	fall = DominoFall.new(row, ground)
	var wedge: Array = row["wedge"]
	_wedge = Vector3(float(wedge[0]), float(wedge[1]), float(wedge[2]))
	_reach = Vector2(float(row["wedge_reach_m"][0]), float(row["wedge_reach_m"][1]))
	var count := fall.slabs.size()
	_clock.resize(count)
	_started.resize(count)
	_down.resize(count)
	for i in count:
		_bodies.append(_build_body(i))
	if dress.is_valid():
		view = DominoView.new()
		add_child(view)
		view.build(row, fall, _wedge, ground, dress)


func _build_body(i: int) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = "Slab%d" % (i + 1)
	body.sync_to_physics = false
	body.collision_mask = 0
	var shapes := [[Vector3(DominoFall.WIDTH_M, DominoFall.HEIGHT_M, DominoFall.THICK_M), Vector3(0.0, 25.0, 2.0)],
		# The broken halves as they lie, in the frame of the slab still standing. Both sit inside the standing
		# box, so changing over to them can never shove a ball that is resting against the slab.
		[Vector3(12.0, 34.0, 4.0), Vector3(0.0, 17.0, 2.0)], [Vector3(11.6, 11.4, 3.45), Vector3(0.2, 41.6, 1.9)]]
	for k in shapes.size():
		var box := BoxShape3D.new()
		box.size = shapes[k][0]
		var holder := CollisionShape3D.new()
		holder.shape = box
		holder.position = shapes[k][1]
		holder.disabled = k > 0
		body.add_child(holder)
	add_child(body)
	body.global_transform = fall.pose(i, 0.0)
	return body


func knocked() -> bool:
	return _knocked


func seconds() -> float:
	return _since


func count() -> int:
	return fall.slabs.size()


func started(i: int) -> bool:
	return _started[i] == 1


func down(i: int) -> bool:
	return _down[i] == 1


func lying() -> int:
	var n := 0
	for flag in _down:
		n += flag
	return n


func angle_of(i: int) -> float:
	return fall.angle(i, _clock[i])


func transform_of(i: int) -> Transform3D:
	return fall.pose(i, angle_of(i))


func body_of(i: int) -> AnimatableBody3D:
	return _bodies[i]


func wedge_at() -> Vector3:
	return _wedge


# Where the fall has got to: the foot of the last slab to start moving, or the wedge before any has.
func front() -> Vector3:
	var out := _wedge
	for i in fall.slabs.size():
		if _started[i] == 1:
			out = fall.slabs[i].pivot
	return out


func creak() -> void:
	_sound("rock_grind_dust_hiss", fall.slabs[0].pivot + Vector3.UP * 20.0)


# `speed` is how hard the wedge was hit; a harder ram makes a quicker run.
func knock(speed: float, along := Vector3.FORWARD) -> void:
	if _knocked:
		return
	_knocked = true
	fall.set_ram(speed)
	if view != null:
		view.knock(speed, along)
	_sound("smash_crack", _wedge)
	_sound("rock_grind_dust_hiss", fall.slabs[0].pivot + Vector3.UP * 20.0)
	_shake(0.25, _wedge)


func _physics_process(delta: float) -> void:
	if _ctx == null or _ctx.player == null:
		return
	var ball: Vector3 = _ctx.player.shown_position()
	var accel := step(delta, ball, _ctx.player.state.velocity)
	if accel != Vector3.ZERO:
		_ctx.player.add_external_accel(accel)


# One tick. Returns the push that gets a ball out from under, or zero.
func step(delta: float, ball: Vector3, velocity: Vector3) -> Vector3:
	var from := _last_ball if _last_ball != Vector3.INF and _last_ball.distance_to(ball) < 10.0 else ball
	_last_ball = ball
	if not _knocked:
		if velocity.length() >= RAM_MPS and _rams(from, ball):
			knock(velocity.length(), velocity.normalized())
		return Vector3.ZERO
	_since += delta
	var push := Vector3.ZERO
	for i in fall.slabs.size():
		if _down[i] == 1:
			continue
		if _started[i] == 0:
			var owed := _since - CREAK_S if i == 0 else (_clock[i - 1] - fall.hit_time(i - 1) if _started[i - 1] == 1 else -1.0)
			if owed < 0.0:
				continue
			_started[i] = 1
			# The time already owed keeps every tick rate on the same beat.
			_clock[i] = maxf(0.0, owed - delta)
			if i > 0:
				_struck(i)
		var next := minf(_clock[i] + delta, fall.rest_time(i))
		if _blocked(i, next, ball):
			push += _way_out(i, ball, velocity)
			continue
		_clock[i] = next
		_bodies[i].global_transform = fall.pose(i, angle_of(i))
		if next >= fall.rest_time(i):
			_land(i)
	if view != null:
		view.show_run(self, delta, ball)
	return push.limit_length(PUSH_MPS2)


func _rams(from: Vector3, to: Vector3) -> bool:
	var near := Geometry3D.get_closest_point_to_segment(_wedge, from, to)
	return Vector2(near.x - _wedge.x, near.z - _wedge.z).length() <= _reach.x and absf(near.y - _wedge.y) <= _reach.y


# Whether moving slab i's clock on to `next` would bring it onto the ball.
func _blocked(i: int, next: float, ball: Vector3) -> bool:
	var a := angle_of(i)
	var b := fall.angle(i, next)
	var reach := BALL_RADIUS_M + CLEAR_M
	var steps := maxi(1, ceili((b - a) / CHECK_RAD))
	var now := DominoFall.distance(ball, fall.pose(i, a))
	for k in range(1, steps + 1):
		var d := DominoFall.distance(ball, fall.pose(i, lerpf(a, b, float(k) / steps)))
		# Only a slab coming closer waits: one passing beside the ball, or leaving it, carries on.
		if d < reach and d < now - 0.0001:
			return true
		now = d
	return false


# Out of the near side of the slab, level, so nothing is lifted or driven into the ground.
func _way_out(i: int, ball: Vector3, velocity: Vector3) -> Vector3:
	var pose := fall.pose(i, angle_of(i))
	var local := pose.affine_inverse() * ball
	var side := pose.basis.x
	var way := Vector3(side.x, 0.0, side.z).normalized() * (1.0 if local.x >= 0.0 else -1.0)
	if velocity.length() > STILL_MPS and velocity.dot(way) < 0.0:
		return Vector3.ZERO
	return way * PUSH_MPS2


# Slab i-1 has just reached slab i.
func _struck(i: int) -> void:
	var at := fall.pose(i, 0.0) * Vector3(0.0, 36.0, 3.0)
	_sound("slam_boom", at)
	_shake(0.3, fall.slabs[i].pivot)
	if view != null:
		view.puff(at, 0.6)


func _land(i: int) -> void:
	_down[i] = 1
	var slab := fall.slabs[i]
	if not slab.ramp:
		var shapes := _bodies[i].get_children()
		(shapes[0] as CollisionShape3D).disabled = true
		(shapes[1] as CollisionShape3D).disabled = false
		(shapes[2] as CollisionShape3D).disabled = false
	var middle := fall.pose(i, angle_of(i)) * Vector3(0.0, 30.0, 0.0)
	_sound("slam_boom", middle)
	_sound("rockfall_boom", middle)
	_shake(0.55 if slab.ramp else 0.4, middle)
	if view != null:
		view.land(i, self)
	for smash in _row.get("smash", []):
		if int(smash["slab"]) == i + 1:
			_smash(String(smash["piece"]), fall.pose(i, angle_of(i)))


func _smash(piece: String, pose: Transform3D) -> void:
	var pieces = _ctx.get("destructibles") if _ctx != null else null
	if is_instance_valid(pieces) and pieces.has_piece(piece):
		pieces.hit_piece(piece, "slam", 100000.0, pose * Vector3(0.0, 40.0, 0.0), -pose.basis.z, 30.0, false, "domino")


func _sound(kind: String, at: Vector3) -> void:
	var presentation = _ctx.root.get("presentation") if _ctx != null else null
	if presentation != null and presentation.audio != null:
		presentation.audio.play_at(kind, at)


# The camera scales this by the player's own shake and reduced-motion settings.
func _shake(strength: float, at: Vector3) -> void:
	if _ctx == null or _ctx.camera == null:
		return
	var near := 1.0 - clampf(_ctx.camera.global_position.distance_to(at) / 260.0, 0.0, 1.0)
	_ctx.camera.shake(strength * near, 0.35)
