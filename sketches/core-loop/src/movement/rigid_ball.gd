extends RigidBody3D

const BallStep := preload("res://src/movement/ball_step.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const GroundTouch := preload("res://src/movement/ground_touch.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const Rules := preload("res://src/movement/ball_rules.gd")
const Augments := preload("res://src/movement/augments.gd")
const Contact := preload("res://src/movement/contact.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")

signal enemy_touched(enemy: Node3D, normal: Vector3)
signal slammed(at: Vector3, speed: float, flatness: float)
signal pylon_planted(at: Vector3, banked_speed: float)
signal pylon_ejected(velocity: Vector3)
signal jumped(air: bool)
signal boosted(direction: Vector3)
signal kit_fact(kind: String, args: Array)
signal landed(impact: float)
signal bumped(at: Vector3, normal: Vector3, speed: float)

# The ball looks this many steps ahead for a wall.
const LOOK_STEPS := 1.5
const LOOK_LIFT_M := 0.04

var tuning
var state
var drive_basis := Basis.IDENTITY
# The view's frame where it is not the keys' frame.
var seen_basis: Variant = null
signal velocity_setting
signal teleporting
var intent
var kit
var external_accel := Vector3.ZERO
# True for a tick in which the ground under the ball turns it by its own rule.
var ground_steers := false
var _submitted := Vector3.INF
var _look := PhysicsTestMotionParameters3D.new()
var _seen := PhysicsTestMotionResult3D.new()
var _seen_ahead := 1.0
var _submitted_spin := Vector3.ZERO
var _incoming := Vector3.INF
var _solved := Vector3.ZERO
var _launched := false
var _solid_blocked := false
var drives_contact: Callable
var contact_velocity := Vector3.INF

var _probe: ShapeCast3D
var _pending_position = null
var _pending_velocity = null
var _active := false
var _last_fall_speed := 0.0
var _settle_interpolation := 0
var _placed_at := -1
var placing: bool:
	get: return _placed_at == Engine.get_physics_frames()
const CARVE_MIN_S := 0.3
var _carve_s := 0.0
var _bump_wait := 0.0
var _touching := {}
var _met: Array = []
var _told := {}
# The large machines whose speed was kept from the ball in this tick, and whether the ball came at them.
var _swept_by := {}
var _face_normals := {}
var _held_landing: Node3D = null
# In the air the spin is left to itself. For the test's planted fault.
var free_spin := false
# The spin on top of the one that suits its flat speed: what it brought from the ground, such as up a slope, and what
# the stick has turned since.
var _more_spin := Vector3.ZERO
var _flew := false
# What it touched last has no friction.
var _slick := false
# This long after a wall or a roof with grip the spin stays as that face left it. What suits a floor is the wrong way
# round under a lip, and the next touch there took up to four fifths of the speed.
const STEEP_SPIN_S := 0.1
# For the test's planted faults.
var steep_spin_s := STEEP_SPIN_S
var _steep_left := 0.0


func setup(tuning_ref, state_ref) -> void:
	tuning = tuning_ref
	state = state_ref
	mass = 6.0
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	custom_integrator = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.25
	var physics_material := PhysicsMaterial.new()
	physics_material.friction = 0.9
	physics_material.bounce = 0.25
	physics_material_override = physics_material
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(2, true)
	set_collision_mask_value(1, true)
	set_collision_mask_value(3, true)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS
	shape.shape = sphere
	add_child(shape)
	_probe = Rules.make_probe(self)
	add_child(_probe)
	body_entered.connect(_on_body_entered)


func set_active(active: bool) -> void:
	_active = active
	_carve_s = 0.0
	_held_landing = null
	if not active:
		_touching.clear()
		_face_normals.clear()
		_solid_blocked = false
	freeze = not active
	set_collision_layer_value(2, active)
	_probe.enabled = active
	sleeping = false


# A resting ball may still drop onto the ground under it; no slope sets it rolling.
func set_resting(resting: bool) -> void:
	axis_lock_linear_x = resting
	axis_lock_linear_z = resting


static func _finite(v: Vector3) -> Vector3:
	return v if v.is_finite() else Vector3.ZERO


# An impulse reaches the solver immediately, unlike a queued velocity replacement.
# A replacement already queued would wipe the impulse, so the push joins it.
func add_velocity(push: Vector3) -> void:
	if not push.is_finite():
		return
	if _pending_velocity != null:
		_pending_velocity += push
	else:
		apply_central_impulse(push * mass)
	if _submitted.is_finite():
		_submitted += push


func set_live_velocity(new_velocity: Vector3) -> void:
	linear_velocity = _finite(new_velocity)
	state.velocity = linear_velocity
	_pending_velocity = null
	if _submitted.is_finite():
		_submitted = linear_velocity


func set_velocity_now(new_velocity: Vector3) -> void:
	velocity_setting.emit()
	new_velocity = _finite(new_velocity)
	_pending_velocity = new_velocity
	state.velocity = new_velocity


func teleport(to: Vector3, new_velocity: Vector3) -> void:
	teleporting.emit()
	_carve_s = 0.0
	_held_landing = null
	new_velocity = _finite(new_velocity)
	_pending_velocity = new_velocity
	state.velocity = new_velocity
	if not to.is_finite():
		push_warning("rigid_ball: teleport to a non-finite point refused")
		return
	_touching.clear()
	_face_normals.clear()
	_submitted = Vector3.INF
	_incoming = Vector3.INF
	_solid_blocked = false
	_pending_position = to
	# A frozen RigidBody3D acts like a static body and reads linear_velocity as a conveyor speed.
	# Deferred reset_physics_interpolation prevents a streak from the old spot before the next draw.
	if is_inside_tree():
		global_position = to
	else:
		position = to
	if not freeze:
		linear_velocity = new_velocity
	_placed_at = Engine.get_physics_frames()
	reset_physics_interpolation.call_deferred()


# The probe for the ground does not know whom the ball goes through.
func look_past(body: RID, past: bool) -> void:
	if past:
		_probe.add_exception_rid(body)
	else:
		_probe.remove_exception_rid(body)


func has_floor_contact(min_normal_y: float) -> bool:
	for i in _probe.get_collision_count():
		if _probe.get_collision_normal(i).y > min_normal_y:
			return true
	return false


# A teleport must not be drawn as a streak from the old spot. _integrate_forces sets the point
# again on the tick after the call, so the reset is repeated on the ticks that follow it.
func _physics_process(_delta: float) -> void:
	if _settle_interpolation > 0:
		_settle_interpolation -= 1
		reset_physics_interpolation()


func _integrate_forces(body_state: PhysicsDirectBodyState3D) -> void:
	# The entire probe, including its arguments, disappears in release exports.
	assert(SolidWatch.verify(body_state, get_tree()))
	_note_enemies(body_state)
	_take_big_touch(body_state)
	# Jolt has already resolved this step. All contacts it reports share the motion we handed it.
	_incoming = _submitted
	if _pending_position != null:
		body_state.transform = Transform3D(body_state.transform.basis, _pending_position)
		_pending_position = null
		_settle_interpolation = 2
	if not body_state.linear_velocity.is_finite():
		body_state.linear_velocity = Vector3.ZERO
		body_state.angular_velocity = Vector3.ZERO
	_solved = body_state.linear_velocity
	_launched = _pending_velocity != null
	_solid_blocked = false
	if _pending_velocity != null:
		body_state.linear_velocity = _pending_velocity
		var axis := Rules.roll_axis(_pending_velocity, Vector3.UP)
		body_state.angular_velocity = axis / Tuning.RADIUS if axis != Vector3.ZERO else Vector3.ZERO
		_flew = false
		_slick = false
		_steep_left = 0.0
		_pending_velocity = null
	if not _active or intent == null:
		return

	var delta := body_state.step
	gravity_scale = tuning.physics.gravity / 9.8
	state.velocity = body_state.linear_velocity
	var origin := body_state.transform.origin
	_watch_bumps(body_state, origin, delta)
	Rules.tick_grip(state, tuning, delta)
	Rules.tick_steer(state, delta)
	_probe.global_transform = Transform3D(Basis.IDENTITY, origin)
	Rules.aim_probe(_probe, state, tuning)
	var take_speed := Rules.grip_speed(state, tuning)
	if not state.grounded and state.coyote <= 0.0 and kit != null and (kit.on(Augments.VAULT) or kit.motion is MotionMode.Slamming):
		take_speed = INF
	Rules.probe_ground(_probe, state, Rules.ground_dot(state, tuning), take_speed)
	Rules.grip_contact(state, tuning, body_state, take_speed)
	_track_carve(origin, delta)

	_mark_face(body_state, delta)
	var spin = Rules.carve_spin(state, tuning)
	var slides := _slides(body_state)
	if spin != null and not slides:
		body_state.angular_velocity = spin

	var wish := Vector3.ZERO
	var held: bool = Augments.holding(kit)
	var flying := not held and (slides or _flies_free(body_state))
	if flying:
		# Left to itself the spin dies down or stays behind a change of heading, and the landing pays for it in speed.
		_spin_with_travel(body_state, slides or not _flew, delta)
	_flew = flying
	if not held:
		wish = Rules.wish_direction(intent, drive_basis, state)
		if wish != Vector3.ZERO:
			var head := Rules.drive_head(state, tuning, wish) * Rules.drive_scale(state, tuning, intent)
			_turn_up(body_state, Vector3.UP.cross(wish) * tuning.physics.rigid_torque * head, flying)
			body_state.apply_central_force(wish * tuning.physics.drive_accel * 0.3 * mass * head)
			var side := Rules.side_push(state, tuning, wish, Rules.level_way(intent, drive_basis), intent.move) * Rules.drive_scale(state, tuning, intent)
			if side != Vector3.ZERO and not ground_steers:
				_turn_up(body_state, Vector3.UP.cross(side) * tuning.physics.rigid_torque, flying)
				body_state.apply_central_force(side * tuning.physics.drive_accel * 0.3 * mass)

		if intent.brake_held and state.grounded:
			body_state.apply_central_force(-state.velocity.normalized() * FeelTuning.live().brake_resistance * mass)
			body_state.angular_velocity *= pow(0.92, delta * 90.0)
		elif state.grounded:
			body_state.apply_central_force(-state.velocity.normalized() * tuning.physics.rolling_resistance * mass)

		if not state.grounded:
			body_state.apply_central_impulse(Rules.over_speed_drag(state, tuning, delta) * mass)

		if external_accel != Vector3.ZERO:
			body_state.apply_central_force(external_accel * mass)

		var press := Rules.downforce(state, tuning)
		if press != Vector3.ZERO and external_accel.dot(state.contact_normal) <= 0.0:
			body_state.apply_central_force(press * mass)
	external_accel = Vector3.ZERO
	ground_steers = false

	# Passive drag isn't a change of heading chosen by a launch.
	if not _launched:
		_solved = body_state.linear_velocity
	var contact_travel := _contact_travel(body_state)
	if contact_travel.is_finite():
		body_state.linear_velocity = contact_travel
		state.velocity = contact_travel
	var view: Basis = drive_basis if seen_basis == null else seen_basis
	Augments.apply(kit, state, tuning, intent, view, body_state, drive_basis)
	if kit != null and kit.motion is MotionMode.Gliding:
		body_state.apply_central_force(Rules.sail_push(state, tuning, Rules.level_way(intent, drive_basis), intent.move) * mass)
	_launched = _launched or held or (kit != null and kit.line is LineState.SmashCommitted)
	if not body_state.linear_velocity.is_finite():
		body_state.linear_velocity = Vector3.ZERO
	state.swing_on_rope(Augments.swings(kit, origin, state.swing > 0.0), delta)
	_publish_kit(body_state)

	if Augments.holding(kit):
		_last_fall_speed = 0.0
		state.velocity = body_state.linear_velocity
		_submitted = state.velocity
		_submitted_spin = body_state.angular_velocity
		return

	var boost := Rules.boost(state, tuning, intent, wish, -view.z)
	if boost != Vector3.ZERO:
		body_state.apply_central_impulse(boost * mass)
		_launched = true
		boosted.emit(boost.normalized())

	var was_grounded: bool = state.grounded or state.coyote > 0.0
	# A slam is not jumped out of in the air. The press waits for the landing, where it ends the slam's hold.
	var jump := Vector3.ZERO if kit != null and kit.motion is MotionMode.Slamming else Rules.jump(state, tuning, Rules.about_to_land.bind(body_state.get_space_state(), _probe, self, origin, state, tuning))
	if jump != Vector3.ZERO:
		body_state.apply_central_impulse(jump * mass)
		_launched = true
		jumped.emit(not was_grounded)

	var falling := maxf(0.0, -body_state.linear_velocity.y)
	if state.grounded and _last_fall_speed > 4.0 and falling < _last_fall_speed * 0.5:
		state.impact = maxf(state.impact, _last_fall_speed)
		landed.emit(_last_fall_speed)
	_last_fall_speed = falling
	state.velocity = body_state.linear_velocity
	GroundTouch.meet(state.grounded, state.velocity, state.contact_normal, _face_ahead(body_state))
	_submitted = state.velocity
	_submitted_spin = body_state.angular_velocity
	_land_held(body_state)


# How much the normal of the steepest face rises that the ball drives into within the coming step.
func _face_ahead(body_state: PhysicsDirectBodyState3D) -> float:
	var way := body_state.linear_velocity
	_look.max_collisions = 8
	_look.from = body_state.transform
	if state.grounded:
		# Along the ground and a little above it, so that the ground it rolls on does not end the look.
		_look.from.origin += state.contact_normal * LOOK_LIFT_M
		way -= state.contact_normal * minf(0.0, way.dot(state.contact_normal))
	_look.motion = way * body_state.step * LOOK_STEPS
	var least := 1.0
	if PhysicsServer3D.body_test_motion(get_rid(), _look, _seen):
		for i in _seen.get_collision_count():
			var n := _seen.get_collision_normal(i)
			if Rules.world_face(_seen.get_collider(i)) and body_state.linear_velocity.dot(n) < -Contact.MIN_CLOSING:
				least = minf(least, n.y)
	# In the step in which the ball first touches the face it already lies a little in it, and the look sees nothing.
	var held := minf(least, _seen_ahead)
	_seen_ahead = least
	return held


# Turns the ball the way it moves over the ground. `anew` reads what it spins on top of that from the ball itself.
func _spin_with_travel(body_state: PhysicsDirectBodyState3D, anew: bool, delta: float) -> void:
	var suits := Vector3.UP.cross(state.velocity) / Tuning.RADIUS
	if anew:
		_more_spin = suits.normalized() * maxf(0.0, body_state.angular_velocity.dot(suits.normalized()) - suits.length())
	else:
		_more_spin *= maxf(0.0, 1.0 - angular_damp * delta)
	body_state.angular_velocity = suits + _more_spin + Vector3.UP * body_state.angular_velocity.y


# What the ball touches says what its spin is worth. While it touches nothing, the last touch counts.
func _mark_face(body_state: PhysicsDirectBodyState3D, delta: float) -> void:
	var touches := false
	var grips := false
	var up: float = state.contact_normal.y if state.grounded else -INF
	for i in body_state.get_contact_count():
		var face := body_state.get_contact_collider_object(i)
		if not Rules.world_face(face):
			continue
		var made: PhysicsMaterial = face.get("physics_material_override")
		touches = true
		grips = grips or made == null or made.friction > 0.0
		if not state.grounded:
			up = maxf(up, body_state.get_contact_local_normal(i).y)
	if touches:
		_slick = not grips
	if up == -INF:
		_steep_left = maxf(0.0, _steep_left - delta)
	else:
		_steep_left = 0.0 if _slick or up > Tuning.MAX_SLOPE_DOT else steep_spin_s


# Off the ground, touching nothing, not fresh from a wall or a roof, and not in a slam, which has its own landing.
func _flies_free(body_state: PhysicsDirectBodyState3D) -> bool:
	return not free_spin and _steep_left <= 0.0 and not state.grounded and body_state.get_contact_count() == 0 and (kit == null or not (kit.motion is MotionMode.Slamming))


# On ground or a wall without friction, which can't turn the ball: a spin that suited it would brake the ball on the
# ground after it.
func _slides(body_state: PhysicsDirectBodyState3D) -> bool:
	return _slick and not free_spin and (state.grounded or body_state.get_contact_count() > 0) and (kit == null or not (kit.motion is MotionMode.Slamming))


func _turn_up(body_state: PhysicsDirectBodyState3D, torque: Vector3, flying: bool) -> void:
	body_state.apply_torque(torque)
	if flying:
		_more_spin += body_state.inverse_inertia_tensor * torque * body_state.step


# Launches on an enemy-contact tick read pre-contact travel unless a world wall blocked it.
func _contact_travel(body_state: PhysicsDirectBodyState3D) -> Vector3:
	if _launched or _met.is_empty() or not _incoming.is_finite() or not drives_contact.is_valid():
		return Vector3.INF
	for body in _met:
		if not is_instance_valid(body):
			return Vector3.INF
		var normal := _contact_normal(body_state.transform.origin, body)
		if not drives_contact.call(body, _incoming, normal):
			_solid_blocked = true
			return Vector3.INF
	var faces: Array[Vector3] = []
	for i in body_state.get_contact_count():
		if not Rules.world_face(body_state.get_contact_collider_object(i)):
			continue
		var n := body_state.get_contact_local_normal(i)
		var into := _incoming.dot(n)
		if into >= 0.0:
			continue
		if n.y <= Tuning.MAX_SLOPE_DOT and into < -Contact.MIN_CLOSING:
			_solid_blocked = true
			return Vector3.INF
		faces.append(n)
	if faces.size() > 1:
		faces.sort_custom(func(a: Vector3, b: Vector3): return a.y > b.y if a.y != b.y else (a.x < b.x if a.x != b.x else a.z < b.z))
	var travel := _incoming
	for n in faces:
		var into := travel.dot(n)
		if into < 0.0:
			travel -= n * into
	return travel


# A Warden or a boss is solid however fast it moves, and the solver would hand the ball all of that speed. The ball keeps
# the place the solver gave it, outside the hull. Its speed is worked out anew from what it brought: off the hull as if
# that stood still, or carried along at SolidWatch.THROWS_MPS, no more than a written shove.
func _take_big_touch(body_state: PhysicsDirectBodyState3D) -> void:
	_swept_by.clear()
	if not _submitted.is_finite():
		return
	var shoves := {}
	var floors: Array[Vector3] = []
	for i in body_state.get_contact_count():
		var body = body_state.get_contact_collider_object(i)
		var n := body_state.get_contact_local_normal(i)
		if Rules.world_face(body):
			floors.append(n)
		if body == null or not body.has_method("is_big_body") or not body.is_big_body():
			continue
		var moves := body_state.get_contact_collider_velocity_at_position(i)
		if moves.length() > SolidWatch.THROWS_MPS:
			shoves[n] = minf(maxf(moves.dot(n), shoves.get(n, 0.0)), SolidWatch.THROWS_MPS)
			_swept_by[body.get_instance_id()] = _swept_by.get(body.get_instance_id(), false) or _submitted.dot(n) < -Contact.MIN_CLOSING
	if shoves.is_empty():
		return
	var out: Vector3 = _submitted + Vector3.DOWN * tuning.physics.gravity * body_state.step
	var ways := shoves.keys()
	ways.sort()
	for n in ways:
		var into: float = out.dot(n)
		out += n * maxf(0.0, maxf(shoves[n], -into * physics_material_override.bounce) - into)
	floors.sort()
	for n in floors:
		out -= n * minf(0.0, out.dot(n))
	body_state.linear_velocity = out
	body_state.angular_velocity = _submitted_spin


func swept_by(body: Node) -> bool:
	return _swept_by.has(body.get_instance_id())


func came_at(body: Node) -> bool:
	return _swept_by.get(body.get_instance_id(), false)


func _contact_launch() -> bool:
	return _launched and contact_velocity.is_finite() and _submitted.is_finite()


# A light body cannot take a launch, wall bounce or an earlier rebound away.
func bowl_restores() -> bool:
	return not contact_velocity.is_finite() or (is_unlaunched() and not _solid_blocked)


# Nothing else has given the ball a way of its own in this step.
func is_unlaunched() -> bool:
	return _pending_velocity == null and not _launched


func stomp_exit(before: Vector3, lift: float) -> Vector3:
	if bowl_restores():
		return Vector3(before.x, lift, before.z)
	var out: Vector3 = state.velocity
	out.y = maxf(out.y, lift)
	return out


# A launch applied after Jolt solved the contact can already be carrying the ball clear.
func launched_clear(normal: Vector3) -> bool:
	return _contact_launch() and _submitted.dot(normal) > maxf(0.0, _solved.dot(normal))


func _watch_bumps(body_state: PhysicsDirectBodyState3D, origin: Vector3, delta: float) -> void:
	_bump_wait = maxf(0.0, _bump_wait - delta)
	if _bump_wait > 0.0 or not _submitted.is_finite():
		return
	var handed := _submitted
	var best := 0.0
	var normal := Vector3.ZERO
	var at := origin
	for i in body_state.get_contact_count():
		if not Rules.world_face(body_state.get_contact_collider_object(i)):
			continue
		var n := body_state.get_contact_local_normal(i)
		var closing := Contact.bump_closing(handed, n)
		if closing > best:
			best = closing
			normal = n
			at = body_state.get_contact_local_position(i)
	if best < Contact.BUMP_MIN_SPEED:
		return
	_bump_wait = Contact.BUMP_GAP_S
	var ball: BallState = state
	ball.bounce_off(normal, Contact.BUMP_GAP_S)
	bumped.emit(at, normal, best)


func _track_carve(at: Vector3, delta: float) -> void:
	if state.carving:
		_carve_s += delta
		return
	if _carve_s >= CARVE_MIN_S and kit != null:
		kit.facts.append(["carved", [at, _carve_s, state.velocity.length()]])
	_carve_s = 0.0


func _publish_kit(body_state: PhysicsDirectBodyState3D) -> void:
	if kit == null:
		return
	if kit.slam_landed > 0.0:
		if not Augments.holding(kit):
			_launched = true
		slammed.emit(body_state.transform.origin, kit.slam_landed, kit.slam_flat)
		kit.slam_landed = 0.0
	if kit.mount_planted:
		pylon_planted.emit(kit.mount_point, kit.mount_banked)
		kit.mount_planted = false
	if kit.dismount_fired:
		pylon_ejected.emit(kit.dismount_velocity)
		kit.dismount_fired = false
	if not kit.facts.is_empty():
		var facts: Array = kit.facts.duplicate()
		kit.facts.clear()
		for fact in facts:
			if fact[0] == "dashed":
				_launched = true
			if fact[0] == "blink_used":
				# On the far side, the old approach would score a hit as we leave.
				_incoming = Vector3.INF
				var ends: Array = fact[1]
				BallStep.blinked(ends[0], ends[1])
			kit_fact.emit(fact[0], fact[1])


# A ball can run along the face of a machine and still head for its centre. The face
# decides what the ball pays, so keep the normal Jolt solved throughout the tick.
func _contact_normal(at: Vector3, enemy: Node3D) -> Vector3:
	if _face_normals.has(enemy):
		return _face_normals[enemy]
	return Contact.normal_between(at, enemy.global_position)


# PhysicsServer3D reports contacts and body_entered in worker-thread order; sort deterministically.
func _note_enemies(body_state: PhysicsDirectBodyState3D) -> void:
	var now := {}
	var landing = Augments.landing_body(kit)
	_met.clear()
	_told.clear()
	_face_normals.clear()
	_held_landing = null
	for i in body_state.get_contact_count():
		var body = body_state.get_contact_collider_object(i)
		if not (body is CollisionObject3D and body.is_in_group("enemy")):
			continue
		var id := body.get_instance_id()
		var normal := body_state.get_contact_local_normal(i)
		# Two hulls with one middle have no face between them.
		var is_face := normal.length_squared() > 0.5
		var best: Vector3 = _face_normals.get(body, Vector3.ZERO)
		var speed := normal.dot(_submitted) if _submitted.is_finite() else 0.0
		var previous := best.dot(_submitted) if _submitted.is_finite() else 0.0
		if is_face and (best == Vector3.ZERO or speed < previous or (speed == previous and normal < best)):
			_face_normals[body] = normal
		if now.has(id):
			continue
		now[id] = body
		if not _touching.has(id):
			_met.append(body)
		elif body == landing:
			_held_landing = body
		elif body.has_method("is_hitstop_frozen") and body.is_hitstop_frozen():
			_told[id] = true
	# During hitstop a moving ball can separate from a frozen hull for a single Jolt step.
	for id in _touching:
		if now.has(id):
			continue
		var last = _touching[id]
		if is_instance_valid(last) and last.has_method("is_hitstop_frozen") and last.is_hitstop_frozen():
			now[id] = last
			_told[id] = true
	_touching = now
	if _met.size() > 1:
		_met.sort_custom(Contact.meets_first.bind(body_state.transform.origin, landing))


# True while the solver reports this body against the ball. No radius: a long box
# meets the ball farther from its centre at a corner than on a face.
func touching(other: Node) -> bool:
	return is_instance_valid(other) and _touching.has(other.get_instance_id())


func _land_held(body_state: PhysicsDirectBodyState3D) -> void:
	var enemy := _held_landing
	_held_landing = null
	if not _active or enemy == null or not is_instance_valid(enemy) or Augments.landing_body(kit) != enemy:
		return
	var id := enemy.get_instance_id()
	if _told.has(id):
		return
	contact_velocity = _submitted
	_told[id] = true
	enemy_touched.emit(enemy, _contact_normal(body_state.transform.origin, enemy))
	contact_velocity = Vector3.INF


func _on_body_entered(body: Node) -> void:
	contact_velocity = _incoming if _incoming.is_finite() else state.velocity
	var met := _met.duplicate()
	_met.clear()
	if not _told.has(body.get_instance_id()) and not met.has(body):
		met.append(body)
	for enemy in met:
		if not _active or not is_instance_valid(enemy) or not enemy.is_in_group("enemy"):
			continue
		_told[enemy.get_instance_id()] = true
		enemy_touched.emit(enemy, _contact_normal(global_position, enemy))
	contact_velocity = Vector3.INF
