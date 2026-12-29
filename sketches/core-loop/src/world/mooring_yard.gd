extends Node3D

# Barges that hang on two ropes. Hook the taut one while rolling, or ram it, and that barge swings on the other
# and stays where it ends. A line still on when the pin gives rides the loose end round, and lets go at the end. It can sweep a machine away, ring the next barge loose, split open, or lay a gangway.
# The swing is animated (mooring_swing.gd), each barge on its own clock, and the clock only runs while the next
# pose is clear of the ball. Nothing here writes the ball's velocity: the only force pushes a still ball out of the
# way at its centre, a hooked rope pays out with the ball until its pin gives, and after that it is a swing line.

const Swing := preload("res://src/world/mooring_swing.gd")
const Augments := preload("res://src/movement/augments.gd")

const BALL_RADIUS_M := 1.0
const CLEAR_M := 0.4
const CHECK_RAD := 0.01
const PUSH_MPS2 := 32.0
const STILL_MPS := 3.0
const ROLL_MPS := 4.0
const RAM_MPS := 6.0
# Ball and rope together, with a little over: the rope leaves its bollard above the ball's middle.
const RAM_REACH_M := 1.7
# Hooked and rolling this long, the pin gives.
const GIVE_S := 0.25
# The line comes off at this share of the swing's time, with the barge still coming round: the ball is slung on.
const LET_GO_SHARE := 0.75
# How far round the rope the grapple's ray finds it.
const HOLD_RADIUS_M := 0.9
const PAY_SLACK_M := 0.5
const BECKON_CAST_M := 200.0
# A rope with a ball on it drags its barge over this far and no more; the post under load creaks this often.
const LEAN_RAD := deg_to_rad(3.0)
const LEAN_IN_S := 0.2
const STRAIN_EVERY_S := 1.1
# A taut rope creaks while the ball is this near it, and a capstan that still winds clicks its pawls.
const CREAK_NEAR_M := 16.0
const CREAK_EVERY_S := 2.1
const PAWL_NEAR_M := 55.0
const PAWL_EVERY_S := 0.8
const SPLIT_GAP_M := 4.3
const RAMP_WIDTH_M := 8.0
const RAMP_THICK_M := 0.5
# The gunwale, over the barge's origin. A gangway reaches it, and runs a little into the ground at its foot.
const TOP_M := 2.0
const FOOT_SUNK_M := 0.15
const BANK_STEP_M := 2.0
# The bank curves up as the side of a 7 m pipe does, the shape its ribs are cut to.
const BANK_RADIUS_M := 7.0
const BANK_ARC := deg_to_rad(50.0)
const BANK_ARC_STEPS := 16


# The taut rope as the grapple sees it. While hooked it goes where the ball goes, so it never holds the ball back.
class Handle extends StaticBody3D:
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var ball := Vector3.INF
	var ball_velocity := Vector3.ZERO
	var held_rope_m := 0.0
	# Once the pin has given: where the barge's end of the rope is now, and how it is moving.
	var eye := Vector3.INF
	var eye_velocity := Vector3.ZERO

	func swings_only() -> bool:
		return true

	# The point of the taut rope nearest the line of sight.
	func beckon_point(eye_at: Vector3, forward: Vector3) -> Vector3:
		return Geometry3D.get_closest_points_between_segments(eye_at, eye_at + forward * BECKON_CAST_M, from, to)[1]

	func anchor_velocity() -> Vector3:
		return eye_velocity if eye != Vector3.INF else ball_velocity

	func anchor_point(point: Vector3, _from: Variant = null) -> Vector3:
		if eye != Vector3.INF:
			return eye
		var on := Geometry3D.get_closest_point_to_segment(point, from, to)
		if ball == Vector3.INF or held_rope_m <= PAY_SLACK_M:
			return on
		return ball + (on - ball).limit_length(held_rope_m - PAY_SLACK_M)


var swing: Swing

var _ctx: Variant = null
var _row := {}
var _view: Node3D
var _clock := PackedFloat32Array()
var _loose := PackedByteArray()
var _done := PackedByteArray()
var _held := PackedFloat32Array()
var _drawn_pin := PackedByteArray()
var _ridden := PackedByteArray()
var _strain := PackedFloat32Array()
var _pull := PackedVector3Array()
var _fired: Array[Dictionary] = []
var _bodies: Array[AnimatableBody3D] = []
var _handles: Array[Handle] = []
var _last_ball := Vector3.INF
var _creak := PackedFloat32Array()
var _pawl := PackedFloat32Array()
var _bank_faces := PackedVector3Array()
var _bank_foot := PackedVector3Array()
var _bank_inward := PackedVector3Array()


# `ctx_ref` may be null: the rules and the bodies need only the ground. `view` draws, if anything is to be seen.
func setup(ctx_ref: Variant, row: Dictionary, ground: Callable, view: Node3D = null) -> void:
	name = "MooringYard"
	top_level = true
	transform = Transform3D.IDENTITY
	_ctx = ctx_ref
	_row = row
	swing = Swing.new(row, ground)
	var count := swing.barges.size()
	_clock.resize(count)
	_loose.resize(count)
	_done.resize(count)
	_held.resize(count)
	_drawn_pin.resize(count)
	_ridden.resize(count)
	_strain.resize(count)
	_pull.resize(count)
	_creak.resize(count)
	_pawl.resize(count)
	for i in count:
		_fired.append({})
		_bodies.append(_build_body(i, ground))
		_handles.append(_build_handle(i))
	if row.has("bank"):
		_build_bank(row["bank"], ground)
	_view = view
	if _view != null:
		add_child(_view)
		_view.build(swing, ground)


func count() -> int:
	return swing.barges.size()


func loose(i: int) -> bool:
	return _loose[i] == 1


func done(i: int) -> bool:
	return _done[i] == 1


func turn_of(i: int) -> float:
	return swing.angle(i, _clock[i])


func transform_of(i: int) -> Transform3D:
	return swing.pose(i, turn_of(i))


func body_of(i: int) -> AnimatableBody3D:
	return _bodies[i]


func handle_of(i: int) -> StaticBody3D:
	return _handles[i]


# Which way a rope is dragging barge `i`, level, and how hard from 0 to 1.
func pull_of(i: int) -> Vector3:
	return _pull[i]


# The barge as it is drawn: leaning over toward a rope that pulls on it. The solid hull does not tip.
func shown_pose(i: int) -> Transform3D:
	var pose := transform_of(i)
	var pull := _pull[i]
	if pull.length_squared() < 0.0001:
		return pose
	var keel := pose.origin + Vector3.DOWN * Swing.KEEL_M
	var tip := Basis(Vector3.UP.cross(pull).normalized(), LEAN_RAD * pull.length())
	return Transform3D(tip * pose.basis, keel + tip * (pose.origin - keel))


# Lets barge `i` go; false if it already has.
func release(i: int) -> bool:
	if _loose[i] == 1:
		return false
	_loose[i] = 1
	var handle := _handles[i]
	handle.collision_layer = 0
	(handle.get_child(0) as CollisionShape3D).set_deferred("disabled", true)
	handle.remove_from_group(Augments.BECKON_GROUP)
	var barge := swing.barges[i]
	handle.eye = swing.rope(i, 0.0, false)[1]
	_sound("cable_snap", barge.goes + Vector3.UP * 2.0)
	_sound("rock_grind_dust_hiss", barge.home.origin)
	_shake(0.2, barge.home.origin)
	if _view != null:
		_view.snap(i)
		_view.puff(barge.home.origin + Vector3.DOWN * Swing.KEEL_M, 0.8)
	return true


func _physics_process(delta: float) -> void:
	if _ctx == null or _ctx.player == null:
		return
	var player: Variant = _ctx.player
	var accel := step(delta, player.shown_position(), player.state.velocity, player.kit)
	if accel != Vector3.ZERO:
		player.add_external_accel(accel)


# One tick. Returns the push that gets a still ball out of a barge's way, or zero.
func step(delta: float, ball: Vector3, velocity: Vector3, kit: Variant = null) -> Vector3:
	var from := _last_ball if _last_ball != Vector3.INF and _last_ball.distance_to(ball) < 10.0 else ball
	_last_ball = ball
	var push := Vector3.ZERO
	for i in swing.barges.size():
		if _loose[i] == 0:
			_tell(i, delta, ball)
			_watch(i, delta, from, ball, velocity, kit)
		if _loose[i] == 1 and _done[i] == 0:
			push += _move(i, delta, ball, velocity)
		if _loose[i] == 1:
			_tow(i, delta, kit)
	if _view != null:
		_view.show_yard(self, delta)
	return push.limit_length(PUSH_MPS2)


# What a hung barge says to a ball nearby: its rope creaks, and the capstan it will sweep away clicks.
func _tell(i: int, delta: float, ball: Vector3) -> void:
	if _ctx == null:
		return
	var barge := swing.barges[i]
	_creak[i] -= delta
	var rope := swing.rope(i, 0.0, false)
	var on := Geometry3D.get_closest_point_to_segment(ball, rope[0], rope[1])
	if _creak[i] <= 0.0 and on.distance_to(ball) <= CREAK_NEAR_M:
		_creak[i] = CREAK_EVERY_S
		_sound("guard_creak", on)
	_pawl[i] -= delta
	if _pawl[i] > 0.0:
		return
	var pieces: Variant = _ctx.get("destructibles")
	for mark: Dictionary in barge.row.get("breaks", []):
		var id := String(mark["piece"])
		if not is_instance_valid(pieces) or pieces.state_of(id) != "intact":
			continue
		var at: Vector3 = (pieces.bounds_of(id) as AABB).get_center()
		if at.distance_to(ball) <= PAWL_NEAR_M:
			_pawl[i] = PAWL_EVERY_S
			_sound("seal_ratchet", at)


# The pull is felt: the barge tips toward the ball and the post under the rope creaks.
func _lean(i: int, delta: float, ball: Vector3, hooked: bool) -> void:
	var want := Vector3.ZERO
	if hooked:
		var to := ball - swing.barges[i].home.origin
		want = Vector3(to.x, 0.0, to.z).normalized()
	_pull[i] = _pull[i].move_toward(want, delta / LEAN_IN_S)
	if not hooked:
		_strain[i] = 0.0
		return
	_strain[i] -= delta
	if _strain[i] <= 0.0:
		_strain[i] = STRAIN_EVERY_S
		_sound("guard_creak", swing.barges[i].goes + Vector3.UP * Swing.ROPE_UP_M)


func _on_line(i: int, kit: Variant) -> bool:
	return kit != null and bool(kit.hooked) and kit.anchor_body == _handles[i]


# The loose end of a hooked rope goes where the barge takes it. Before the swing ends, the line comes off by itself.
func _tow(i: int, delta: float, kit: Variant) -> void:
	var handle := _handles[i]
	var eye: Vector3 = swing.rope(i, turn_of(i), false)[1]
	handle.eye_velocity = (eye - handle.eye) / delta if handle.eye != Vector3.INF and delta > 0.0 else Vector3.ZERO
	handle.eye = eye
	if not _on_line(i, kit):
		return
	_ridden[i] = 1
	if _clock[i] >= swing.barges[i].seconds * LET_GO_SHARE:
		kit.drop_line("let_go")


func _watch(i: int, delta: float, from: Vector3, ball: Vector3, velocity: Vector3, kit: Variant) -> void:
	var handle := _handles[i]
	var hooked := _on_line(i, kit)
	if hooked:
		handle.ball = ball
		handle.ball_velocity = velocity
		handle.held_rope_m = float(kit.rope)
		# A ball that is rolling or winding in draws the pin; one that only hangs there does not. Once drawn it
		# comes out whether the line is kept on or not, so a tap on the button is enough.
		if velocity.length() >= ROLL_MPS or bool(kit.winching):
			_drawn_pin[i] = 1
	else:
		handle.ball = Vector3.INF
		handle.held_rope_m = 0.0
	_lean(i, delta, ball, hooked)
	if _drawn_pin[i] == 1:
		_held[i] += delta
		if _held[i] >= float(swing.barges[i].row.get("give_s", GIVE_S)):
			release(i)
			if hooked:
				Augments.take_up(kit, ball)
		return
	if hooked:
		return
	if velocity.length() < RAM_MPS:
		return
	var rope := swing.rope(i, 0.0, false)
	var near := Geometry3D.get_closest_points_between_segments(from, ball, rope[0], rope[1])
	if near[0].distance_to(near[1]) <= RAM_REACH_M:
		release(i)


func _move(i: int, delta: float, ball: Vector3, velocity: Vector3) -> Vector3:
	var next := minf(_clock[i] + delta, swing.rest_time(i))
	if _blocked(i, next, ball):
		return _way_out(i, ball, velocity)
	_clock[i] = next
	_bodies[i].global_transform = transform_of(i)
	_reach_marks(i)
	if next >= swing.rest_time(i):
		_come_to_rest(i, ball)
	return Vector3.ZERO


# Whether moving barge i's clock on to `next` would bring it onto the ball.
func _blocked(i: int, next: float, ball: Vector3) -> bool:
	var a := turn_of(i)
	var b := swing.angle(i, next)
	var reach := BALL_RADIUS_M + CLEAR_M
	var steps := maxi(1, ceili(absf(b - a) / CHECK_RAD))
	var now := swing.distance(i, ball, a)
	for k in range(1, steps + 1):
		var d := swing.distance(i, ball, lerpf(a, b, float(k) / steps))
		if d < reach and d < now - 0.0001:
			return true
		now = d
	return false


# Level, away from the barge's middle; never against the way a rolling ball goes.
func _way_out(i: int, ball: Vector3, velocity: Vector3) -> Vector3:
	var away := ball - transform_of(i).origin
	var way := Vector3(away.x, 0.0, away.z).normalized()
	if velocity.length() > STILL_MPS and velocity.dot(way) < 0.0:
		return Vector3.ZERO
	return way * PUSH_MPS2


# What the swing does on its way round: each mark is a share of the whole turn, and fires once.
func _reach_marks(i: int) -> void:
	var barge := swing.barges[i]
	var share := turn_of(i) / barge.swing if barge.swing != 0.0 else 1.0
	for mark: Dictionary in barge.row.get("breaks", []):
		var id := String(mark["piece"])
		if share >= float(mark["share"]) and not _fired[i].has(id):
			_fired[i][id] = true
			_smash(id, i)
	for mark: Dictionary in barge.row.get("frees", []):
		var id := String(mark["barge"])
		if share >= float(mark["share"]) and not _fired[i].has(id):
			_fired[i][id] = true
			var other := swing.index_of(id)
			if other >= 0 and release(other):
				var at := transform_of(i).origin
				_sound("sunken_bell", at)
				_shake(0.35, at)
				if _view != null:
					_view.puff(at + Vector3.DOWN * Swing.KEEL_M, 1.0)


func _come_to_rest(i: int, ball: Vector3) -> void:
	_done[i] = 1
	var at := transform_of(i).origin
	# A gangway that has to wait for the ball brings the barge back here; it lands only once.
	if not _fired[i].has("landed"):
		_fired[i]["landed"] = true
		_sound("slam_boom", at)
		_shake(0.4, at)
		if _view != null:
			_view.puff(at + Vector3.DOWN * Swing.KEEL_M, 1.4)
	var row := swing.barges[i].row
	if bool(row.get("opens", false)):
		_open(i)
	if row.has("gangway"):
		_lay_gangway(i, ball)
	if _view != null:
		_view.rest(i, transform_of(i))


func _smash(id: String, i: int) -> void:
	var pieces: Variant = _ctx.get("destructibles") if _ctx != null else null
	if is_instance_valid(pieces) and pieces.has_piece(id):
		var pose := transform_of(i)
		pieces.hit_piece(id, "slam", 100000.0, pose.origin, pose.basis.x, 30.0, false, "mooring")


# The hull box gives way to two halves and a back wall, and what was inside is now to be had.
func _open(i: int) -> void:
	var shapes := _bodies[i].get_children()
	(shapes[0] as CollisionShape3D).disabled = true
	for k in range(1, shapes.size()):
		(shapes[k] as CollisionShape3D).disabled = false
	_sound("rockfall_boom", transform_of(i).origin)
	var pieces: Variant = _ctx.get("destructibles") if _ctx != null else null
	if not is_instance_valid(pieces):
		return
	var pose := transform_of(i)
	for spec: Dictionary in swing.barges[i].row.get("rewards", []):
		var piece := spec.duplicate(true)
		var local: Array = spec["at"]
		var at := pose * Vector3(float(local[0]), float(local[1]) - Swing.KEEL_M, float(local[2]))
		piece["at"] = [at.x, at.y, at.z]
		piece["yaw_deg"] = rad_to_deg(pose.basis.get_euler().y) + float(spec.get("yaw_deg", 0.0))
		if not pieces.has_piece(String(piece["id"])):
			pieces.add_piece(piece)


func _lay_gangway(i: int, ball: Vector3) -> void:
	var holder := _gangway_shape(i)
	var box := holder.shape as BoxShape3D
	var local := (transform_of(i) * holder.transform).affine_inverse() * ball
	# A ball standing where the planks come down keeps its place; the planks wait for the next look.
	if (local.abs() - box.size * 0.5).max(Vector3.ZERO).length() < BALL_RADIUS_M + CLEAR_M:
		_done[i] = 0
		return
	holder.disabled = false
	if _view != null:
		_view.lay(_bodies[i], holder)


func _gangway_shape(i: int) -> CollisionShape3D:
	return _bodies[i].get_node("Gangway") as CollisionShape3D


func _build_body(i: int, ground: Callable) -> AnimatableBody3D:
	var barge := swing.barges[i]
	var row := barge.row
	var body := AnimatableBody3D.new()
	body.name = "Barge_" + barge.id
	body.sync_to_physics = false
	body.collision_mask = 0
	var tall := TOP_M + Swing.KEEL_M
	var hull: Array = [[Vector3(Swing.HULL.x, tall, Swing.HULL.z), Vector3(0.0, TOP_M - tall * 0.5, 0.0)]]
	if bool(row.get("opens", false)):
		var side := (Swing.HULL.x - SPLIT_GAP_M) * 0.5
		var x := (SPLIT_GAP_M + side) * 0.5
		var y := TOP_M - tall * 0.5
		hull.append([Vector3(side, tall, Swing.HULL.z), Vector3(-x, y, 0.0)])
		hull.append([Vector3(side, tall, Swing.HULL.z), Vector3(x, y, 0.0)])
		hull.append([Vector3(SPLIT_GAP_M, tall, 1.0), Vector3(0.0, y, Swing.HULL.z * 0.5 - 0.5)])
	for k in hull.size():
		var box := BoxShape3D.new()
		box.size = hull[k][0]
		var holder := CollisionShape3D.new()
		holder.shape = box
		holder.position = hull[k][1]
		holder.disabled = k > 0
		body.add_child(holder)
	if row.has("gangway"):
		body.add_child(_build_gangway(row["gangway"], swing.pose(i, barge.swing), ground))
	add_child(body)
	body.global_transform = swing.pose(i, 0.0)
	return body


# The bank's faces, its foot line and the level direction toward the ball at each point of that line.
func bank_faces() -> PackedVector3Array:
	return _bank_faces


func bank_foot() -> PackedVector3Array:
	return _bank_foot


func bank_inward() -> PackedVector3Array:
	return _bank_inward


# A curved wall of planks, one smooth face, so a ball runs up its side and is turned without a knock. The row's
# `face` is a point on the side the ball comes from.
func _build_bank(spec: Dictionary, ground: Callable) -> void:
	_bank_foot = _bank_line(spec, ground)
	var face: Array = spec["face"]
	var toward := Vector2(float(face[0]), float(face[1]))
	for k in _bank_foot.size():
		var along := _bank_foot[mini(k + 1, _bank_foot.size() - 1)] - _bank_foot[maxi(k - 1, 0)]
		var side := Vector3(-along.z, 0.0, along.x).normalized()
		var at := Vector2(_bank_foot[k].x, _bank_foot[k].z)
		_bank_inward.append(side if Vector2(side.x, side.z).dot(toward - at) >= 0.0 else -side)
	for k in _bank_foot.size() - 1:
		for n in BANK_ARC_STEPS:
			var a := _bank_point(k, n)
			var b := _bank_point(k + 1, n)
			var c := _bank_point(k, n + 1)
			var d := _bank_point(k + 1, n + 1)
			_bank_faces.append_array([a, b, c, b, d, c])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(_bank_faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.name = "Bank"
	body.add_child(holder)
	add_child(body)


func _bank_point(k: int, n: int) -> Vector3:
	var turn := BANK_ARC * n / BANK_ARC_STEPS
	return _bank_foot[k] - _bank_inward[k] * BANK_RADIUS_M * sin(turn) + Vector3.UP * BANK_RADIUS_M * (1.0 - cos(turn))


# A smooth curve through the row's points, on the ground.
func _bank_line(spec: Dictionary, ground: Callable) -> PackedVector3Array:
	var at: Array[Vector2] = []
	for p: Array in spec["points"]:
		at.append(Vector2(float(p[0]), float(p[1])))
	var out := PackedVector3Array()
	for k in at.size() - 1:
		var before := at[maxi(k - 1, 0)]
		var after := at[mini(k + 2, at.size() - 1)]
		var steps := maxi(1, ceili(at[k].distance_to(at[k + 1]) / BANK_STEP_M))
		for n in steps + (1 if k == at.size() - 2 else 0):
			var p := at[k].cubic_interpolate(at[k + 1], before, after, float(n) / steps)
			out.append(Vector3(p.x, float(ground.call(p.x, p.y)), p.y))
	return out


# Planks from one side of the deck down to the ground the barge comes to rest on.
func _build_gangway(spec: Dictionary, rest: Transform3D, ground: Callable) -> CollisionShape3D:
	var way := Basis(Vector3.UP, deg_to_rad(float(spec["side_deg"])))
	var length := float(spec["length_m"])
	var lip := way * Vector3(0.0, TOP_M, -Swing.HULL.z * 0.5)
	var rise := TOP_M + Swing.KEEL_M
	var slope := 0.0
	# Where the foot lands depends on the slope and the slope on the ground at the foot; two looks settle it.
	for look in 3:
		slope = asin(clampf(rise / length, 0.0, 1.0))
		var foot := rest * (lip + way * Vector3(0.0, 0.0, -length * cos(slope)))
		rise = rest.origin.y + TOP_M - float(ground.call(foot.x, foot.z)) + FOOT_SUNK_M
	var box := BoxShape3D.new()
	box.size = Vector3(RAMP_WIDTH_M, RAMP_THICK_M, length)
	var holder := CollisionShape3D.new()
	holder.name = "Gangway"
	holder.shape = box
	holder.disabled = true
	# Local -Z of the planks runs down and away from the hull.
	var tilt := way * Basis(Vector3.RIGHT, -slope)
	holder.transform = Transform3D(tilt, lip + tilt * Vector3(0.0, -RAMP_THICK_M * 0.5, -length * 0.5))
	return holder


func _build_handle(i: int) -> Handle:
	var rope := swing.rope(i, 0.0, false)
	var handle := Handle.new()
	handle.name = "Rope_" + swing.barges[i].id
	handle.collision_layer = Augments.GRAPPLE_HANDLE_MASK
	handle.collision_mask = 0
	handle.from = rope[0]
	handle.to = rope[1]
	handle.add_to_group(Augments.ANCHOR_GROUP)
	handle.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	handle.add_to_group(Augments.BECKON_GROUP)
	var capsule := CapsuleShape3D.new()
	capsule.radius = HOLD_RADIUS_M
	capsule.height = rope[0].distance_to(rope[1])
	var holder := CollisionShape3D.new()
	holder.shape = capsule
	handle.add_child(holder)
	add_child(handle)
	var along := (rope[1] - rope[0]).normalized()
	handle.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, along)), rope[0].lerp(rope[1], 0.5))
	return handle


func _sound(kind: String, at: Vector3) -> void:
	var presentation: Variant = _ctx.root.get("presentation") if _ctx != null else null
	if presentation != null and presentation.audio != null:
		presentation.audio.play_at(kind, at)


# The camera scales this by the player's own shake and reduced-motion settings.
func _shake(strength: float, at: Vector3) -> void:
	if _ctx == null or _ctx.camera == null:
		return
	var near := 1.0 - clampf(_ctx.camera.global_position.distance_to(at) / 260.0, 0.0, 1.0)
	_ctx.camera.shake(strength * near, 0.35)
