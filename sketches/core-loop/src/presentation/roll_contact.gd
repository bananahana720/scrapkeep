extends Decal

const Augments := preload("res://src/movement/augments.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WAKE := preload("res://assets/shaders/roll_wake.gdshader")

const REACH := 6.0
const SETTLE := 0.20
const EMIT := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY

var _ray := PhysicsRayQueryParameters3D.new()
var _dust: GPUParticles3D
var _min_speed: float
var _rate: float
var _air := 0.0
var _press := 0.0
var _settled := false
var _tail := 0.0
var _rolling := false
var _carry := 0.0
var _side := 1.0
var _rng := RandomNumberGenerator.new()


func _init(dust: GPUParticles3D) -> void:
	name = "RollContact"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ray.collision_mask = Augments.WORLD_MASK
	var shade := GradientTexture2D.new()
	shade.fill = GradientTexture2D.FILL_RADIAL
	shade.fill_from = Vector2(0.5, 0.5)
	shade.fill_to = Vector2(1.0, 0.5)
	shade.gradient = Gradient.new()
	shade.gradient.offsets = PackedFloat32Array([0.0, 0.28, 0.55, 0.82, 1.0])
	shade.gradient.colors = PackedColorArray([Color.BLACK, Color.BLACK, Color(0, 0, 0, 0.8), Color(0, 0, 0, 0.2), Color.TRANSPARENT])
	texture_albedo = shade
	normal_fade = 0.6
	var row := EventKinds.juice("rolling")
	_min_speed = row["min_speed"]
	_rate = row["fx"]["roll_dust"]
	_dust = dust
	_dust.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_dust.fixed_fps = 0
	_dust.draw_order = GPUParticles3D.DRAW_ORDER_INDEX
	var mat := ShaderMaterial.new()
	mat.shader = WAKE
	mat.set_shader_parameter("sand", FxLibrary.colour("roll_dust", "rolling"))
	mat.set_shader_parameter("erosion", FxLibrary.erosion_atlas())
	_dust.material_override = mat
	clear()


func clear() -> void:
	visible = false
	_air = 0.0
	_press = 0.0
	_settled = false
	_rolling = false
	_tail = 0.0
	_carry = 0.0
	_side = 1.0
	_rng.seed = FxLibrary.SEED
	_dust.restart()
	_dust.emitting = false
	_dust.visible = false


# The shadow hugs the ground. Airborne grains finish their flight in world space.
func step(delta: float, at: Vector3, state: BallState) -> bool:
	if delta <= 0.0:
		return false
	var normal := state.contact_normal
	var point := at - normal * Tuning.RADIUS
	if state.grounded:
		_press = SETTLE if _air >= 0.075 else maxf(0.0, _press - delta)
		_air = 0.0
		_shadow(point, normal, 0.0)
	else:
		_air += delta
		_press = 0.0
		_ray.from = at
		_ray.to = at + Vector3.DOWN * (Tuning.RADIUS + REACH)
		var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
		if hit.is_empty():
			visible = false
		else:
			var gap := (at - (hit.position as Vector3)).dot(hit.normal) - Tuning.RADIUS
			_shadow(hit.position, hit.normal, maxf(0.0, gap))
	return _wake(delta, point, normal, state.velocity.slide(normal) if state.grounded else Vector3.ZERO)


func _shadow(point: Vector3, normal: Vector3, gap: float) -> void:
	global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)), point)
	visible = true
	# A settled shadow moves with the shell without resizing the decal on each frame.
	var settled := gap == 0.0 and _press == 0.0
	if settled and _settled:
		return
	_settled = settled
	var weight := smoothstep(0.0, SETTLE, _press)
	var width := 2.95 - 0.65 * weight + 1.35 * smoothstep(0.0, 3.0, gap)
	var strength := (0.84 + 0.15 * weight) * (1.0 - 0.6 * smoothstep(0.0, 2.3, gap))
	strength *= 1.0 - smoothstep(1.0, REACH, gap)
	size = Vector3(width, 0.6, width)
	modulate = Color(1, 1, 1, strength)


func _wake(delta: float, point: Vector3, normal: Vector3, velocity: Vector3) -> bool:
	var speed := velocity.length()
	if speed < _min_speed:
		_rolling = false
		_tail = maxf(0.0, _tail - delta)
		_dust.visible = _tail > 0.00001
		return false
	var start := not _rolling or point.distance_to(_dust.global_position) > 2.0 * speed * delta + Tuning.RADIUS
	var previous := point if start else _dust.global_position
	_dust.global_position = point
	_dust.visible = true
	_rolling = true
	_tail = _dust.lifetime
	var across := normal.cross(velocity).normalized()
	var drive := minf(speed / (_min_speed * 2.0), 1.0)
	var count := _rate * drive * minf(delta, 0.1)
	# Space sub-frame births along the contact path, even on a slow frame.
	if start:
		_carry = 1.0
	var births := floori(_carry + count)
	for i in births:
		var t := clampf((1.0 + i - _carry + _rng.randf_range(-0.32, 0.32)) / count, 0.0, 1.0)
		var out := across * _side
		var from := previous.lerp(point, t) + out * _rng.randf_range(0.14, 0.48) + normal * 0.07
		var kick := out * _rng.randf_range(2.0, 6.0) * drive + normal * _rng.randf_range(0.5, 1.65)
		_dust.emit_particle(Transform3D(Basis.IDENTITY, from), kick, Color.WHITE, Color.WHITE, EMIT)
		_side = -_side
	_carry += count - births
	return start
