extends AnimatableBody3D

# On a taut rope the load works loose. `share` runs to 1 as it tears off.
signal strained(at: Vector3, share: float)

const Augments := preload("res://src/movement/augments.gd")
const BUNDLE := preload("res://assets/models/world_one/fd_bundle.glb")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const HANDLE_RADIUS := 2.05
const RAM_REACH := HANDLE_RADIUS + Tuning.RADIUS
const SURGE := 0.75
const SWING := 3.4
const CLUTCH_TRAVEL := 0.3
const FLIGHT := 1.05
# Seconds on a taut rope until the load tears off by itself. Time counts, not force: he follows the ball's pull.
const STRAIN := 1.0
const CREAKS := 4
# A rope this much shorter than its length hangs through.
const TAUT_M := 0.35
const SHAKE_FIRST_M := 0.14
const SHAKE_M := 0.36
# With reduced motion the magnet over it swings this much of its way.
const CALM_SHARE := 0.5
const DROP_GRAVITY := 34.0
enum { EMPTY, LIFT, HANG, FLUNG, SPENT, DROPPED }

var hooked := false
var hooks := 0
var stolen := 0
var _released := false
var _strain := 0.0
var _taut := false
var _state := EMPTY
var _time := 0.0
var _velocity := Vector3.ZERO
var _swing := 0.0
var _turn := 0.0
var _start := Vector3.ZERO
var _duration := FLIGHT
var _bearing := Vector3.ZERO
var _slack := Vector3.ZERO
var _floor := 0.0
var _landed: Callable
var _lash: MeshInstance3D
var _bundle: Node3D


func _line_changed(state: String, target: Node3D, _at: Vector3, _cause: String) -> void:
	if target == self and state == "let_go" and _state == HANG:
		_released = true


func build(events, dress := Callable()) -> void:
	events.line_state_changed.connect(_line_changed)
	name = "StolenArmour"
	sync_to_physics = false
	collision_layer = 0
	collision_mask = 0
	add_to_group(Augments.WORLD_ANCHOR_GROUP)
	add_to_group(Augments.ANCHOR_GROUP)
	var bite := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = HANDLE_RADIUS
	bite.shape = sphere
	add_child(bite)
	_bundle = BUNDLE.instantiate()
	if dress.is_valid():
		dress.call(_bundle)
	add_child(_bundle)
	var eye := _bundle.find_child("Eye", true, false) as MeshInstance3D
	eye.material_override = Palette.unshaded(Palette.ARC)
	_lash = MeshInstance3D.new()
	var rope := CylinderMesh.new()
	rope.top_radius = 0.08
	rope.bottom_radius = 0.08
	rope.height = 1.0
	_lash.mesh = rope
	_lash.material_override = Palette.solid(Palette.CHARCOAL)
	add_child(_lash)
	hide()


func anchor_point(_point: Vector3, _from = null) -> Vector3:
	return global_position


func anchor_velocity() -> Vector3:
	return _velocity


func retire() -> void:
	_state = EMPTY
	_released = false
	_strain = 0.0
	_taut = false
	_bundle.position = Vector3.ZERO
	hooked = false
	hide()
	collision_layer = 0


func is_dead() -> bool:
	return _state != HANG


func airborne() -> bool:
	return _state == FLUNG


func extension() -> float:
	if _state == LIFT:
		return smoothstep(0.08, SURGE, _time)
	return 1.0


# Slew the suspended bundle around the outside of the ship, never through
# the deck. Once the rope takes tension it owns the line until release.
func offer(head: Vector3, centre: Vector3, ball: Vector3, dt: float, side: float) -> Vector3:
	var radial := (head - centre).slide(Vector3.UP)
	if radial.length() < 8.0 or _state == LIFT:
		return head
	if _bearing.is_zero_approx():
		_bearing = radial.normalized()
	var aim := (ball - centre).slide(Vector3.UP).normalized()
	if _state == HANG and not hooked and not aim.is_zero_approx():
		var want := aim.rotated(Vector3.UP, side * 0.39)
		var turn := _bearing.signed_angle_to(want, Vector3.UP)
		var rate := lerpf(0.22, 1.05, smoothstep(1.0, 4.0, _time))
		_bearing = _bearing.rotated(Vector3.UP, clampf(turn, -rate * dt, rate * dt))
	return Vector3(centre.x, head.y, centre.z) + _bearing * radial.length()


func rattle() -> void:
	_turn += 1.4


func droppable() -> bool:
	return _state == HANG and not hooked


# The magnet lets go. The load falls where it hangs and frees the crane.
func drop(floor_y: float, landed: Callable) -> void:
	_state = DROPPED
	_velocity = Vector3.ZERO
	_floor = floor_y + HANDLE_RADIUS * 0.6
	_landed = landed
	collision_layer = 0
	_lash.hide()


func busy() -> bool:
	return _state != EMPTY


func lift(ball: Vector3, amount: int) -> void:
	stolen += amount
	_start = ball
	_bearing = Vector3.ZERO
	_slack = Vector3.ZERO
	_swing = 0.0
	_turn = 0.0
	_strain = 0.0
	_state = LIFT
	_time = 0.0
	global_position = ball
	reset_physics_interpolation()
	show()


func step(dt: float, magnet: Vector3, mouth: Vector3, ball: Vector3, velocity: Vector3, kit) -> bool:
	if _state == EMPTY:
		return false
	_time += dt
	if _state == DROPPED:
		_velocity.y -= DROP_GRAVITY * dt
		global_position += _velocity * dt
		_bundle.rotate_x(2.0 * dt)
		if global_position.y <= _floor:
			_landed.call(global_position)
			retire()
		return false
	if _state == SPENT:
		if _time >= 4.0:
			_state = EMPTY
		return false
	var before := global_position
	var out := mouth.direction_to(magnet).slide(Vector3.UP).normalized()
	var across := out.cross(Vector3.UP)
	if _state == LIFT or _state == HANG:
		var attached: bool = kit.hooked and kit.anchor_body == self
		if attached and not hooked:
			hooks += 1
		var pull := clampf(velocity.dot(across) * 0.09, -1.5, 1.5) if attached else 0.0
		_turn += (pull - 3.0 * sin(_swing) - 0.4 * _turn) * dt
		_swing += _turn * dt
		var angle := clampf(_swing + 0.24 * sin(1.7 * _time), -1.0, 1.0)
		var hang := magnet + (across * sin(angle) + Vector3.DOWN * cos(angle)) * SWING
		# The ramp can trap the ball while the crane crosses to the far
		# side. Let the winch pay out cable under tension, then wind it
		# back at walking speed. A rigid hook stores the whole crossing
		# in the grapple spring and launches the ball off the ramp.
		_slack = _slack.move_toward(Vector3.ZERO, 3.0 * dt)
		if attached:
			var line := hang + _slack - ball
			var stretch: float = line.length() - kit.rope - CLUTCH_TRAVEL
			if stretch > 0.0:
				_slack -= line.normalized() * stretch
		hang += _slack
		var f := smoothstep(0.0, SURGE, _time)
		global_position = _start.lerp(hang, f) + Vector3.UP * 6.0 * f * (1.0 - f)
		_bundle.scale = Vector3.ONE * lerpf(0.18, 1.0, f)
		_bundle.rotation = Vector3(angle, _time * 0.8, 0.0)
		_velocity = (global_position - before) / dt
		_cable(magnet)
		_work_loose(dt, attached and f >= 1.0, ball, kit)
		if f >= 1.0:
			_state = HANG
			collision_layer = Augments.GRAPPLE_HANDLE_MASK
			var ram := not attached and _rams(ball, velocity, dt)
			var torn := _strain >= STRAIN
			if _released or ram or torn:
				_start = global_position
				_duration = FLIGHT if _released or torn else FLIGHT + 1.6
				if torn and attached:
					# The hook comes away with nothing left to hold it. The ball rolls on as it was.
					kit.drop_line()
				_released = false
				_strain = 0.0
				_bundle.position = Vector3.ZERO
				_time = 0.0
				_state = FLUNG
				collision_layer = 0
				_lash.hide()
		hooked = attached
		return false
	var t := clampf(_time / _duration, 0.0, 1.0)
	global_position = _start.lerp(mouth, t) + (Vector3.UP * 5.2 + _velocity.limit_length(8.0) * 0.22) * 4.0 * t * (1.0 - t)
	_bundle.rotate_x(5.0 * dt)
	if t < 1.0:
		return false
	_state = SPENT
	_time = 0.0
	hide()
	return true


func _work_loose(dt: float, attached: bool, ball: Vector3, kit) -> void:
	var was := _strain
	_taut = attached and ball.distance_to(global_position) >= kit.rope - TAUT_M
	if _taut:
		_strain = minf(STRAIN, _strain + dt)
		# The first sign comes with the first pull, so that it is felt at once.
		if ceili(_strain / STRAIN * CREAKS) > ceili(was / STRAIN * CREAKS):
			strained.emit(global_position, _strain / STRAIN)
	else:
		_strain = maxf(0.0, _strain - 0.5 * dt)
	_bundle.position = Vector3.ZERO if MotionPrefs.reduced_motion or _strain <= 0.0 else _shake()


func _shake() -> Vector3:
	return Vector3(sin(_time * 61.0), sin(_time * 47.0 + 1.0), sin(_time * 53.0 + 2.0)) * lerpf(SHAKE_FIRST_M, SHAKE_M, _strain / STRAIN)


# The magnet over it rattles along while the rope is taut, where the ball does not cover it. Only drawn:
# magnet, hook and load are where they were.
func magnet_shake() -> Vector3:
	if not _taut or _state != HANG:
		return Vector3.ZERO
	return _shake() * (CALM_SHARE if MotionPrefs.reduced_motion else 1.0)


# Count contact at the two surfaces. Sweep the next tick so a fast
# approach can release the handle before the rigid body meets it.
func _rams(ball: Vector3, velocity: Vector3, dt: float) -> bool:
	if velocity.length_squared() < 25.0:
		return false
	var closest := Geometry3D.get_closest_point_to_segment(global_position, ball, ball + velocity * dt)
	return closest.distance_squared_to(global_position) <= RAM_REACH * RAM_REACH


func _cable(at: Vector3) -> void:
	var span := at - global_position
	_lash.visible = span.length() > 0.1 and _state == HANG
	if _lash.visible:
		var y := span.normalized()
		var x := y.cross(Vector3.BACK if absf(y.z) < 0.95 else Vector3.RIGHT).normalized()
		_lash.global_transform = Transform3D(Basis(x, span, x.cross(y)), global_position + span * 0.5)
