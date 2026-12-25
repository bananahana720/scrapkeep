extends RefCounted

const Tuning := preload("res://src/movement/tuning.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")


static func make_probe(owner_body: CollisionObject3D) -> ShapeCast3D:
	var probe := ShapeCast3D.new()
	var shape := SphereShape3D.new()
	shape.radius = Tuning.RADIUS * 0.92
	probe.shape = shape
	probe.target_position = Vector3(0.0, -(Tuning.RADIUS * 0.08 + Tuning.SKIN + 0.06), 0.0)
	probe.max_results = 6
	probe.collision_mask = 0
	probe.set_collision_mask_value(1, true)
	probe.set_collision_mask_value(3, true)
	probe.add_exception(owner_body)
	# The cast must point at the world's down, not the ball's: as a plain child of the
	# rolling body it turned with the spin and found the ground on only 38% of ticks
	# rolling on flat ground. The owner places it every step instead.
	probe.top_level = true
	return probe


static func tick_grip(state, tuning, delta: float) -> void:
	if state.velocity.length() >= tuning.f("cruise") * SpeedTier.MULTIPLES[SpeedTier.FAST]:
		state.grip_hold = Tuning.GRIP_PEEL_S
	else:
		state.grip_hold = maxf(0.0, state.grip_hold - delta)


static func gripping(state, tuning) -> bool:
	return state.grip_hold > 0.0 and tuning.grip_on()


static func ground_dot(state, tuning) -> float:
	return Tuning.GRIP_SLOPE_DOT if gripping(state, tuning) else Tuning.MAX_SLOPE_DOT


static func aim_probe(probe: ShapeCast3D, state, tuning) -> void:
	var dir := Vector3.DOWN
	if gripping(state, tuning) and state.grounded and state.contact_normal.y < Tuning.GRIP_FORCE_FROM:
		dir = -state.contact_normal
	probe.target_position = dir * (Tuning.RADIUS * 0.08 + Tuning.SKIN + 0.06)


static func downforce(state, tuning) -> Vector3:
	if not state.grounded or not gripping(state, tuning):
		return Vector3.ZERO
	var n: Vector3 = state.contact_normal
	var weight := clampf((Tuning.GRIP_FORCE_FROM - n.y) / (Tuning.GRIP_FORCE_FROM - Tuning.MAX_SLOPE_DOT), 0.0, 1.0)
	return -n * Tuning.GRIP_DOWNFORCE * state.velocity.length() * weight


static func carve_spin(state, tuning):
	if not state.grounded or not gripping(state, tuning) or state.contact_normal.y > Tuning.MAX_SLOPE_DOT:
		return null
	return state.contact_normal.cross(state.velocity) / Tuning.RADIUS


static func grip_speed(state, tuning) -> float:
	return tuning.f("cruise") * SpeedTier.MULTIPLES[SpeedTier.FAST] if gripping(state, tuning) else INF


static func _takes(state, n: Vector3, floor_dot: float, take_speed: float, on_wall: bool, world: bool) -> bool:
	if n.y <= floor_dot:
		return false
	if n.y > Tuning.MAX_SLOPE_DOT:
		return true
	if not world:
		return false
	return on_wall or (state.velocity - n * state.velocity.dot(n)).length() >= take_speed


static func probe_ground(probe: ShapeCast3D, state, floor_dot := Tuning.MAX_SLOPE_DOT, take_speed := INF) -> void:
	probe.force_shapecast_update()
	var on_wall: bool = state.grounded and state.contact_normal.y <= Tuning.MAX_SLOPE_DOT
	var best := -INF
	var normal := Vector3.UP
	if probe.is_colliding():
		for i in probe.get_collision_count():
			var n: Vector3 = probe.get_collision_normal(i)
			if n.y > best and _takes(state, n, floor_dot, take_speed, on_wall, world_face(probe.get_collider(i))):
				best = n.y
				normal = n
	_set_ground(state, normal if best > -INF else null)


static func grip_contact(state, tuning, body_state: PhysicsDirectBodyState3D, take_speed: float) -> void:
	if state.grounded or not gripping(state, tuning):
		return
	var best := -INF
	var found = null
	for i in body_state.get_contact_count():
		if not world_face(body_state.get_contact_collider_object(i)):
			continue
		var n := body_state.get_contact_local_normal(i)
		if (n.y > best or (n.y == best and _faced_first(n, found, state.velocity))) \
				and _takes(state, n, Tuning.GRIP_SLOPE_DOT, take_speed, false, true):
			best = n.y
			found = n
	if found != null:
		_set_ground(state, found)


# PhysicsServer3D lists contacts in worker-thread order, so tie-break deterministically.
static func _faced_first(n: Vector3, other, velocity: Vector3) -> bool:
	if other == null:
		return true
	var into := velocity.dot(n)
	var other_into := velocity.dot(other)
	if into != other_into:
		return into < other_into
	return n.x < other.x if n.x != other.x else n.z < other.z


static func world_face(collider) -> bool:
	return collider is StaticBody3D and not (collider as Node).is_in_group("enemy")


static func _set_ground(state, normal) -> void:
	if normal != null:
		state.grounded = true
		state.contact_normal = normal
		state.coyote = Tuning.COYOTE_TIME
		state.air_actions = 1
	else:
		state.grounded = false
		state.contact_normal = Vector3.UP
	state.carving = state.grounded and state.grip_hold > 0.0 and state.contact_normal.y < Tuning.CARVE_DOT


# The level way the keys ask for, whatever the ball rolls on: up to length 1, zero with no key held.
static func level_way(intent, drive_basis: Basis) -> Vector3:
	var flat: Vector3 = (drive_basis.x * intent.move.x) - (drive_basis.z * intent.move.y)
	flat.y = 0.0
	return flat


# A stick that is barely touched asks for nothing, on the ground and in the air.
static func at_rest(move: Vector2) -> bool:
	return move.length_squared() < 0.02


static func wish_direction(intent, drive_basis: Basis, state) -> Vector3:
	if at_rest(intent.move):
		return Vector3.ZERO
	var flat := level_way(intent, drive_basis)
	if flat.length_squared() < 0.0001:
		return Vector3.ZERO
	var dir: Vector3 = flat.normalized()
	if state.grounded:
		var n: Vector3 = state.contact_normal
		dir = dir - n * dir.dot(n)
		if dir.length_squared() < 0.0001:
			return Vector3.ZERO
		dir = dir.normalized()
	return dir


static func drive_head(state, tuning, wish: Vector3) -> float:
	if wish == Vector3.ZERO:
		return 0.0
	return clampf(1.0 - state.velocity.dot(wish) / (tuning.f("cruise") * state.cruise_boost), 0.0, 1.0)


static func drive_scale(state, tuning, intent) -> float:
	if not state.grounded:
		return tuning.f("air_control")
	return Tuning.BRAKE_TURN_BOOST if intent.brake_held else 1.0


static func drive_accel(state, tuning, wish: Vector3, intent) -> Vector3:
	if wish == Vector3.ZERO:
		return Vector3.ZERO
	return wish * tuning.f("drive_accel") * drive_head(state, tuning, wish) * drive_scale(state, tuning, intent)


# drive_head() fades the whole push with the speed along it, so above cruise a hand on W+D lost its
# turn together with its drive. This gives the part across the travel back. It is zero up to cruise and
# then grows until the keys push across as hard as they ask, never harder than D alone. It belongs to W
# on the ground: a push without a forward part stays the old one, and so does a fall.
# `held` is level_way(). The angle to the travel is taken from above, so on any slope a look along the
# path steers nothing, and the push then lies on the slope, square to the travel. While a tight rope swings the
# ball, the rope alone turns it: W by itself steers nothing, A and D do.
static func side_push(state, tuning, wish: Vector3, held: Vector3, move: Vector2) -> Vector3:
	if wish == Vector3.ZERO or move.y <= 0.0 or not state.grounded or not tuning.on("steer_at_speed"):
		return Vector3.ZERO
	var n: Vector3 = state.contact_normal
	var travel: Vector3 = state.velocity - n * state.velocity.dot(n)
	var speed := travel.length()
	var cruise: float = tuning.f("cruise") * state.steer_boost
	if speed <= cruise:
		return Vector3.ZERO
	travel /= speed
	var level := Vector3(travel.x, 0.0, travel.z)
	if level.length_squared() < 0.0001 or held.dot(level) <= 0.0:
		return Vector3.ZERO
	var across := held.normalized().dot(Vector3.UP.cross(level.normalized()))
	var full := minf(Tuning.STEER_GAIN, 1.0 / maxf(absf(across), 0.001))
	var back := maxf(0.0, full - drive_head(state, tuning, wish)) * smoothstep(1.0, Tuning.STEER_FULL_AT, speed / cruise)
	# Straight up a wall the travel has no heading from above, so the push lets go on the way there.
	var upright := minf(1.0, level.length() * 2.0)
	var reach := move.length() * Tuning.STEER_KEY
	var share := minf(1.0, move.y / reach) * lerpf(tuning.f("steer_look") * (1.0 - state.swing), 1.0, minf(1.0, absf(move.x) / reach))
	return n.cross(travel) * across * back * upright * share


# cruise_boost jumps when a sprint starts or ends. The part across follows it, so the turn does not.
static func tick_steer(state, delta: float) -> void:
	state.steer_boost = move_toward(state.steer_boost, state.cruise_boost, Tuning.STEER_FOLLOW * delta)


# Under an open sail a hand on W flies where it looks. The push stands across the travel, so it bends
# the line and never brakes it, and it lets go as the flight comes round. It belongs to W, alone or
# with A or D: it fades with the forward part of the stick and is gone at A, D and S.
static func sail_push(state, tuning, held: Vector3, move: Vector2) -> Vector3:
	var travel := Vector3(state.velocity.x, 0.0, state.velocity.z)
	if at_rest(move) or move.y <= 0.0 or held.length_squared() < 0.0001 or travel.length_squared() < 1.0:
		return Vector3.ZERO
	travel = travel.normalized()
	var way := held.normalized()
	var share := minf(1.0, move.y / (move.length() * Tuning.STEER_KEY))
	return (way - travel * way.dot(travel)) * tuning.f("sail_turn") * share


static func slope_gravity(state, tuning) -> Vector3:
	var g: Vector3 = Vector3.DOWN * tuning.f("gravity")
	if not state.grounded:
		return g
	var n: Vector3 = state.contact_normal
	return g - n * g.dot(n)


static func resistance(state, tuning, intent, delta: float) -> Vector3:
	var speed: float = state.velocity.length()
	if speed <= 0.001:
		return Vector3.ZERO
	var dir: Vector3 = state.velocity / speed
	var loss := _over_speed_loss(speed, tuning, delta)
	if state.grounded:
		var rate: float = Tuning.BRAKE_RESISTANCE if intent.brake_held else tuning.f("rolling_resistance")
		loss += rate * delta
	return -dir * minf(speed, loss)


static func over_speed_drag(state, tuning, delta: float) -> Vector3:
	var speed: float = state.velocity.length()
	if speed <= 0.001:
		return Vector3.ZERO
	return -state.velocity / speed * minf(speed, _over_speed_loss(speed, tuning, delta))


# How hard the air slows a ball at this speed, in m/s².
static func air_drag(speed: float, fast: float) -> float:
	var excess := maxf(0.0, speed - fast)
	return Tuning.QUAD_DRAG * excess * excess


static func _over_speed_loss(speed: float, tuning, delta: float) -> float:
	return air_drag(speed, tuning.f("cruise") * SpeedTier.MULTIPLES[SpeedTier.FAST]) * delta


static func stick(state, delta: float) -> Vector3:
	if not state.grounded:
		return Vector3.ZERO
	var n: Vector3 = state.contact_normal
	var outward: float = state.velocity.dot(n)
	if outward > 0.0:
		if state.velocity.length() < Tuning.STICK_SPEED:
			return -n * minf(outward, Tuning.STICK_ACCEL * delta)
		return Vector3.ZERO
	return -n * Tuning.STICK_ACCEL * delta * 0.12


# `guided` is ground that turns the ball by its own rule, such as a water tube.
static func boost(state, tuning, intent, wish: Vector3, fallback: Vector3, guided := false) -> Vector3:
	if intent.boost_pressed and state.boost_cooldown > 0.0:
		state.boost_buffer = Tuning.BOOST_BUFFER
	if state.boost_cooldown > 0.0 or not (intent.boost_pressed or state.boost_buffer > 0.0):
		return Vector3.ZERO
	state.boost_buffer = 0.0
	var dir: Vector3
	if tuning.on("boost_steer") and not guided and boost_steers(state, intent.move, wish):
		dir = steered_boost(state.velocity, wish)
	elif state.velocity.length() > 2.5:
		dir = state.velocity.normalized()
	elif wish != Vector3.ZERO:
		dir = wish
	else:
		dir = fallback
	if dir == Vector3.ZERO:
		state.boost_refused = true
		return Vector3.ZERO
	state.boost_cooldown = tuning.boost_cooldown()
	return dir * Tuning.BOOST_IMPULSE


# Whether the held key points the boost: on ground that is level or nearly so, and not with W alone. A slope, a wall,
# a loop and the air keep the boost along the roll, so that no climb and no flight loses by it.
static func boost_steers(state, move: Vector2, wish: Vector3) -> bool:
	if wish == Vector3.ZERO or not state.grounded or state.contact_normal.y < Tuning.BOOST_LEVEL_DOT:
		return false
	return move.y <= 0.0 or absf(move.x) >= move.length() * Tuning.STEER_KEY


# Towards the key, less the part that would brake a rolling ball. Zero with the key straight back: there is nothing to
# give. A slow ball has no roll worth keeping, and is pushed back.
static func steered_boost(velocity: Vector3, wish: Vector3) -> Vector3:
	var speed := velocity.length()
	if speed < Tuning.BOOST_BACK_UNDER:
		return wish
	var roll := velocity / speed
	var along := wish.dot(roll)
	if along >= 0.0:
		return wish
	var across := wish - roll * along
	return across if across.length() >= Tuning.BOOST_KEY_LEAST else Vector3.ZERO


static func jump(state, tuning) -> Vector3:
	if state.jump_buffer <= 0.0:
		return Vector3.ZERO
	var from_ground: bool = state.grounded or state.coyote > 0.0
	if not from_ground and state.air_actions <= 0:
		return Vector3.ZERO
	var n: Vector3 = state.contact_normal if from_ground else Vector3.UP
	var dir := (n + Vector3.UP).normalized()
	if from_ground and n.y < Tuning.MAX_SLOPE_DOT:
		dir = n
	if not from_ground:
		state.air_actions -= 1
	state.jump_buffer = 0.0
	state.coyote = 0.0
	state.grounded = false
	state.carving = false
	var along: float = state.velocity.dot(dir)
	return dir * maxf(0.0, tuning.f("jump_speed") - along)


static func roll_axis(velocity: Vector3, normal: Vector3) -> Vector3:
	var tangential := velocity - normal * velocity.dot(normal)
	if tangential.length_squared() < 0.0001:
		return Vector3.ZERO
	return normal.cross(tangential)
