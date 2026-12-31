extends RefCounted

const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SEGMENTS := 16
const SPOKES := 8
const SHADER: Shader = preload("res://assets/shaders/fusion_dynamo.gdshader")

var _mesh: ArrayMesh
var _material := ShaderMaterial.new()
var _focus := Vector4.INF


func _init() -> void:
	_material.shader = SHADER
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in SPOKES * 2 + 2:
		var steps := SEGMENTS if part < SPOKES + 2 else 6
		for segment in steps:
			for corner in [0, 1, 2, 2, 1, 3]:
				var along := (segment + float(corner >> 1)) / steps
				surface.set_uv(Vector2(along, 2.0 * (corner % 2) - 1.0))
				surface.add_vertex(Vector3(part, along, corner % 2))
	surface.index()
	_mesh = surface.commit()
	_mesh.custom_aabb = AABB(Vector3(-1.2, -5.0, -1.2), Vector3(2.4, 15.0, 2.4))


func focus(ball: Vector4) -> void:
	if ball != _focus:
		_focus = ball
		_material.set_shader_parameter(&"focus_ball", ball)


func light(node: MeshInstance3D, forms: Vector2, primary: Color, secondary: Color) -> void:
	node.mesh = _mesh
	node.material_override = _material
	node.set_instance_shader_parameter(&"forms", forms)
	node.set_instance_shader_parameter(&"primary", primary)
	node.set_instance_shader_parameter(&"secondary", secondary)
	node.set_instance_shader_parameter(&"strike", Vector3.ZERO)


static func pose(fusion: Dictionary) -> void:
	var node: MeshInstance3D = fusion["preview"]
	var left: float = fusion["left"]
	var elapsed: float = fusion["seconds"] - left
	var since: float = fusion["interval"] - fusion["beat"] if fusion["interval"] > 0.0 else elapsed
	var beat := 1.0 - smoothstep(0.09, 0.36, since)
	var charge := 1.0 - smoothstep(0.0, 0.20, fusion["beat"]) if fusion["interval"] > 0.0 else 0.0
	var expiry := 0.0 if MotionPrefs.reduced_motion else 1.0 - smoothstep(0.0, 0.28, left)
	if expiry != fusion.get("expiry", -1.0):
		fusion["expiry"] = expiry
		node.set_instance_shader_parameter(&"expiry", expiry)
	var opacity := FlashGuard.info(smoothstep(0.0, 0.08, left))
	var cycle := Vector4(elapsed * 1.75, beat, charge, opacity)
	if MotionPrefs.reduced_motion:
		cycle = Vector4(0.0, 0.0, 0.5, opacity)
	if cycle != fusion.get("cycle"):
		fusion["cycle"] = cycle
		node.set_instance_shader_parameter(&"cycle", cycle)
