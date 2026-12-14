extends Node3D

const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SHADER := preload("res://assets/shaders/impact_spray.gdshader")

const POOL := 3
const LIFE := 0.78
const PIECES := 64
const PRIORITY := -3

var _next := 0
var _slots: Array[MultiMeshInstance3D] = []
var _ages := PackedFloat32Array()
var _rates := PackedFloat32Array()


static func contact_point(enemy: Node3D, ball: Vector3) -> Vector3:
	if not enemy.is_inside_tree():
		return ball
	# The enemy origin is the middle of its capsule. Find the nearest point
	# on the spine, then the seam between the two surfaces, even in overlap.
	var centre := enemy.global_position
	var radius = enemy.get("radius")
	if radius == null or radius <= 0.0:
		return centre
	var height = enemy.get("half_height")
	var segment := maxf(0.0, float(height) - float(radius)) if height != null else 0.0
	centre.y += clampf(ball.y - centre.y, -segment, segment)
	var axis := ball - centre
	return centre + axis * (float(radius) / maxf(axis.length(), float(radius) + Tuning.RADIUS))


func _init() -> void:
	name = "ImpactSpray"
	# A reused slot jumps straight to its new contact. The shader animates the flight.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = PRIORITY
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_custom_data = true
	mesh.mesh = QuadMesh.new()
	mesh.instance_count = PIECES
	mesh.custom_aabb = AABB(Vector3(-12, -10, -12), Vector3(24, 24, 24))
	var rng := RandomNumberGenerator.new()
	rng.seed = 173
	for i in PIECES:
		var a := i * 2.399963 + rng.randf_range(-0.15, 0.15)
		var speed := rng.randf_range(5.0, 10.0)
		var v := Vector3(cos(a) * speed, rng.randf_range(7.0, 15.5), sin(a) * speed * 0.65 - 3.0)
		if i % 4 == 1:
			v = Vector3(cos(a), sin(a) * 0.9 + 0.32, rng.randf_range(-0.6, 0.25)) * 16.0
		mesh.set_instance_transform(i, Transform3D.IDENTITY)
		mesh.set_instance_custom_data(i, Color(v.x, v.y, v.z, rng.randf()))
	for i in POOL:
		var node := MultiMeshInstance3D.new()
		node.multimesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		_slots.append(node)
		_ages.append(LIFE)
		_rates.append(1.0)


func _ready() -> void:
	set_process(false)


func fire(at: Vector3, direction: Vector3, power: float, tint: Color, governed: Vector3) -> void:
	var node := _slots[_next]
	var along := Vector3(direction.x, 0.0, direction.z)
	var turn := Basis.looking_at(along.normalized(), Vector3.UP) if along.length_squared() > 0.0001 else Basis.IDENTITY
	node.global_transform = Transform3D(turn, at)
	node.set_instance_shader_parameter("age", 0.0)
	node.set_instance_shader_parameter("power", power)
	node.set_instance_shader_parameter("size", power * governed.y)
	node.set_instance_shader_parameter("opacity", FlashGuard.alpha(governed.x))
	node.set_instance_shader_parameter("heat", FlashGuard.whiten(1.0))
	node.set_instance_shader_parameter("paint", tint)
	node.visible = true
	_ages[_next] = 0.0
	_rates[_next] = 1.0 / maxf(0.5, governed.z)
	_next = (_next + 1) % POOL
	set_process(true)


func clear() -> void:
	for node in _slots:
		node.visible = false
	_next = 0
	set_process(false)


func _process(delta: float) -> void:
	var active := false
	for i in POOL:
		var node := _slots[i]
		if not node.visible:
			continue
		_ages[i] += delta * _rates[i]
		if _ages[i] >= LIFE:
			node.visible = false
			continue
		node.set_instance_shader_parameter("age", _ages[i])
		active = true
	set_process(active)
