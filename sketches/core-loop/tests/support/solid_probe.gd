extends RigidBody3D

const Watch := preload("res://src/movement/solid_watch.gd")
const ExceptionHold := preload("res://src/movement/exception_hold.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# A ball-sized contact sampler. Only this test body is driven. Keep the
# machine's collision layers, movement and contact solver intact.
var class_def = null
var machine: PhysicsBody3D
# The one shape of a stacked machine this ball aims at; none aims at them all together.
var only: CollisionShape3D
var label: String
var hits := [0, 0, 0]
var peak := 0.0
var worst := ""
var mode := 0
var seated := false
var shown := Vector3.ZERO
var travel := Vector3.ZERO
var heft_of := Callable(self, "heft")
var tuning := Tuning.new()
var state := preload("res://src/movement/ball_state.gd").new()
var kit := preload("res://src/movement/augment_kit.gd").new()
# Null for a bare stand-in. Enemies that find one here ask the whole ball, so only a test that needs it sets it.
var exceptions: ExceptionHold
var _center := Vector3.ZERO
var _size := Vector3.ZERO
var _lift := 0.0
var _way := Basis.IDENTITY


func setup(body_ref: PhysicsBody3D, id: String) -> void:
	machine = body_ref
	position = machine.global_position + Vector3.UP * 12.0
	shown = position
	state.grounded = true
	label = id
	collision_layer = 2
	collision_mask = 5
	mass = 6.0
	gravity_scale = 0.0
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 8
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = Tuning.RADIUS
	add_child(shape)
	locate()


func locate() -> void:
	var bounds := AABB()
	for part in machine.get_children():
		if part is CollisionShape3D and part.shape != null and not part.disabled and (only == null or part == only):
			var box: AABB = part.transform * part.shape.get_debug_mesh().get_aabb()
			bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
			if machine is AnimatableBody3D:
				break
	_center = bounds.get_center()
	_size = bounds.size * 0.5


func hold_like_the_ball() -> void:
	exceptions = ExceptionHold.new(self, Tuning.RADIUS)


# A plate that slopes lies far below the top of the box around it. The ball then rolls over the middle of its face.
func roll_over_face() -> void:
	var middle := machine.global_transform * _center
	var query := PhysicsRayQueryParameters3D.create(middle + Vector3.UP * 20.0, middle + Vector3.DOWN * 20.0, machine.collision_layer)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.get("collider") == machine:
		var at: Vector3 = hit["position"]
		_center = machine.global_transform.affine_inverse() * at
		_size.y = 0.0
		# A ball on a slope sits higher over the point below its middle.
		var normal: Vector3 = hit["normal"]
		_lift = Tuning.RADIUS / maxf(normal.y, 0.2) - Tuning.RADIUS
		_way = Basis(Vector3.UP.cross(normal).normalized(), Vector3.UP.angle_to(normal)) if normal.y < 0.999 else Basis.IDENTITY


func ball_position() -> Vector3:
	return global_position


func shown_position() -> Vector3:
	return shown


func planar_velocity() -> Vector3:
	return travel


func held_heading() -> Vector3:
	return Vector3.ZERO


func speed_tier() -> int:
	return state.tier


func crowd_control(_kind: String, _push: Vector3, _snap := false) -> bool:
	return false


func add_external_accel(_accel: Vector3) -> void:
	pass


func body() -> RigidBody3D:
	return self


func heft() -> float:
	return 1.0


func sample(tick: int, hz: int) -> void:
	if not is_instance_valid(machine):
		return
	# Repeat short passes from alternating sides. Turn the target across
	# the machine while both are close, including during wind-up.
	var interval := roundi(hz * 0.5)
	mode = 0 if seated else (tick / interval) % hits.size()
	var side := 1.0 if seated or (tick / interval) % 2 == 0 else -1.0
	var time := (float(tick % interval) - interval * 0.5) / hz
	var centre := machine.global_transform * _center
	var radius := minf(_size.x, _size.z) + Tuning.RADIUS
	var offset := Vector3.RIGHT * (radius - 0.3) * side
	travel = Vector3.ZERO
	if mode == 1:
		travel = Vector3.FORWARD * 14.0 * side
	elif mode == 2:
		travel = Vector3.LEFT * 24.0 * side
		offset.z = radius * 0.5
	if machine is StaticBody3D and _size.x > 3.0:
		offset = Vector3.UP * (_size.y + Tuning.RADIUS + _lift - 0.25)
		travel = _way * travel
	shown = centre + offset + travel * time
	global_position = shown
	linear_velocity = travel
	angular_velocity = Vector3.UP.cross(travel) / Tuning.RADIUS
	# Hop at the edge of the pass to draw anti-air attacks. Land before
	# contact so the brush does not kill an airborne enemy on approach.
	state.grounded = mode != 1 or absf(time) < 0.19
	state.velocity = travel
	state.refresh_tier(tuning.f("cruise"))


func _integrate_forces(bs: PhysicsDirectBodyState3D) -> void:
	for i in bs.get_contact_count():
		if bs.get_contact_collider_object(i) != machine:
			continue
		hits[mode] += 1
		var speed := bs.get_contact_collider_velocity_at_position(i).length()
		if speed > peak:
			peak = speed
			if speed > Watch.LIMIT_MPS:
				worst = Watch.fault(bs, i, speed)


func combine(other: RigidBody3D) -> void:
	for i in hits.size():
		hits[i] += other.hits[i]
	if other.peak > peak:
		peak = other.peak
		worst = other.worst


func report(t, hz: int) -> void:
	print("SOLID %d %s %.4f %s %s" % [hz, label, peak, hits, worst])
	t.check("%s %d Hz sit, brush, roll" % [label, hz], hits.min() > 0 and worst.is_empty(), worst)
