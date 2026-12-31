extends Node3D

const FlashGuard := preload("res://src/core/flash_guard.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const SHADER := preload("res://assets/shaders/impact_spray.gdshader")

const POOL := 3
const LIFE := 0.78
const PIECES := 64
const ROWS := 6
const PRIORITY := -3
const STRIPE_GLOBAL := &"impact_stripe_focus"
const STRIPE_LIFE := 0.22

var _next := 0
var _slots: Array[MultiMeshInstance3D] = []
var _ages := PackedFloat32Array()
var _rates := PackedFloat32Array()
var _focus_slot := -1
var _focus := Vector4.ZERO


static func contact_point(enemy: Node3D, ball: Vector3) -> Vector3:
	return ImpactLook.contact_point(enemy, ball)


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
	mesh.mesh = _card()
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


# Two halves and six rows, so that a sheet can fold and a strip can roll. One half after the other: row by row the two
# would show through each other in teeth.
static func _card() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for half in 2:
		for row in ROWS:
			for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
				var at := Vector2((half + corner.x) / 2.0, (row + corner.y) / ROWS)
				tool.set_uv(at)
				tool.add_vertex(Vector3(at.x - 0.5, 0.5 - at.y, 0.0))
	return tool.commit()


func _ready() -> void:
	set_process(false)


func fire(at: Vector3, direction: Vector3, power: float, tint: Color, governed: Vector3, finish := {}, brief := false) -> void:
	# A small proc can spend an idle slot but never cuts a heavy spray short.
	if brief or finish.get("idle_only", false):
		var available := -1
		for i in POOL:
			var slot := (_next + i) % POOL
			if not _slots[slot].visible:
				available = slot
				break
		if available < 0:
			return
		_next = available
	var node := _slots[_next]
	var along := Vector3(direction.x, 0.0, direction.z)
	var turn := Basis.looking_at(along.normalized(), Vector3.UP) if along.length_squared() > 0.0001 else Basis.IDENTITY
	node.global_transform = Transform3D(turn, at)
	node.set_instance_shader_parameter("age", 0.0)
	node.set_instance_shader_parameter("power", power)
	node.set_instance_shader_parameter("size", power * governed.y)
	node.set_instance_shader_parameter("opacity", FlashGuard.alpha(governed.x))
	node.set_instance_shader_parameter("heat", FlashGuard.whiten(1.0))
	node.set_instance_shader_parameter("paint", finish.get("bare", finish.get("skin", tint)))
	node.set_instance_shader_parameter("bare", finish.has("bare"))
	node.set_instance_shader_parameter("form", int(finish.get("form", 0)))
	node.set_instance_shader_parameter("accent", finish.get("color", Color.WHITE))
	node.set_instance_shader_parameter("brief", brief)
	node.visible = true
	_ages[_next] = 0.0
	_rates[_next] = (3.6 if brief else 1.0) / maxf(0.5, governed.z)
	if not brief:
		var radius := clampf(2.1 * power, 1.7, 3.15)
		_focus_slot = _next
		_focus = Vector4(at.x, at.z, 1.0 / (radius * radius), 0.0)
		_publish_focus()
	_next = (_next + 1) % POOL
	set_process(true)


func stripe_focus() -> Vector4:
	return _focus


func _publish_focus() -> void:
	if _focus_slot < 0:
		return
	var age := _ages[_focus_slot]
	if age >= STRIPE_LIFE or not _slots[_focus_slot].visible:
		_focus_slot = -1
		_focus = Vector4.ZERO
	else:
		_focus.w = 0.58 * (1.0 - smoothstep(0.055, STRIPE_LIFE, age))
	RenderingServer.global_shader_parameter_set(STRIPE_GLOBAL, _focus)


func _exit_tree() -> void:
	clear()


func clear() -> void:
	for node in _slots:
		node.visible = false
	_next = 0
	_publish_focus()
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
	_publish_focus()
	set_process(active)
