extends AnimatableBody3D

const Augments := preload("res://src/movement/augments.gd")
const Palette := preload("res://src/core/palette.gd")
const SURGE := 0.75
const SWING := 3.4
const FLIGHT := 1.05
enum { EMPTY, LIFT, HANG, FLUNG, SPENT }

var hooked := false
var hooks := 0
var stolen := 0
var _released := false
var _state := EMPTY
var _time := 0.0
var _velocity := Vector3.ZERO
var _swing := 0.0
var _turn := 0.0
var _start := Vector3.ZERO
var _duration := FLIGHT
var _lash: MeshInstance3D
var _bundle: Node3D


func _line_changed(state: String, target: Node3D, _at: Vector3, _cause: String) -> void:
	if target == self and state == "let_go" and _state == HANG:
		_released = true


func build(events) -> void:
	events.line_state_changed.connect(_line_changed)
	name = "StolenArmour"
	sync_to_physics = false
	collision_layer = 0
	collision_mask = 0
	add_to_group(Augments.WORLD_ANCHOR_GROUP)
	add_to_group(Augments.ANCHOR_GROUP)
	var bite := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 2.05
	bite.shape = sphere
	add_child(bite)
	_bundle = Node3D.new()
	add_child(_bundle)
	for i in 8:
		var plate := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.1, 1.65, 0.38)
		plate.mesh = box
		plate.material_override = Palette.solid(Palette.BRASS if i % 2 == 0 else Palette.COPPER)
		plate.rotation.y = TAU * i / 8.0
		plate.position = plate.basis.z * 1.2
		_bundle.add_child(plate)
	var eye := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 1.35
	ring.outer_radius = 1.65
	eye.mesh = ring
	eye.material_override = Palette.unshaded(Palette.ARC)
	_bundle.add_child(eye)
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
	hooked = false
	hide()
	collision_layer = 0


func is_dead() -> bool:
	return _state != HANG


func extension() -> float:
	if _state == LIFT:
		return smoothstep(0.08, SURGE, _time)
	return 1.0


func rattle() -> void:
	_turn += 1.4


func busy() -> bool:
	return _state != EMPTY


func lift(ball: Vector3, amount: int) -> void:
	stolen += amount
	_start = ball
	_state = LIFT
	_time = 0.0
	global_position = ball
	reset_physics_interpolation()
	show()


func step(dt: float, magnet: Vector3, mouth: Vector3, ball: Vector3, velocity: Vector3, kit) -> bool:
	if _state == EMPTY:
		return false
	_time += dt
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
		var f := smoothstep(0.0, SURGE, _time)
		global_position = _start.lerp(hang, f) + Vector3.UP * 6.0 * f * (1.0 - f)
		_bundle.scale = Vector3.ONE * lerpf(0.18, 1.0, f)
		_bundle.rotation = Vector3(angle, _time * 0.8, 0.0)
		_velocity = (global_position - before) / dt
		_cable(magnet)
		if f >= 1.0:
			_state = HANG
			collision_layer = Augments.GRAPPLE_HANDLE_MASK
			var ram := not attached and velocity.length() >= 5.0 and ball.distance_squared_to(global_position) < 8.41
			if _released or ram:
				_start = global_position
				_duration = FLIGHT if _released else FLIGHT + 1.6
				_released = false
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


func _cable(at: Vector3) -> void:
	var span := at - global_position
	_lash.visible = span.length() > 0.1 and _state == HANG
	if _lash.visible:
		var y := span.normalized()
		var x := y.cross(Vector3.BACK if absf(y.z) < 0.95 else Vector3.RIGHT).normalized()
		_lash.global_transform = Transform3D(Basis(x, span, x.cross(y)), global_position + span * 0.5)
