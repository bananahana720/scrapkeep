extends MeshInstance3D

const Metal := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const Density := preload("res://src/presentation/density.gd")
const SHADER := preload("res://assets/shaders/shell_burst.gdshader")
const CARDS := 26
const LIFE := 0.29

var _phase := 1.0
var _rate := 1.0


func _init() -> void:
	name = "ShellBurst"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = Metal.cached_mesh("shell_burst", _cards)
	custom_aabb = AABB(Vector3.ONE * -5.0, Vector3.ONE * 10.0)
	set_meta("no_ink", true)
	hide()
	set_physics_process(false)


func fire(at: Vector3, weight: float, landing: bool, finish := {}) -> void:
	var budget := Density.live().apply(Density.class_of_kind("enemy_killed"), 1.0, 1.0, LIFE)
	_phase = 0.0
	_rate = 1.0 / budget.z
	global_position = at
	set_instance_shader_parameter("phase", _phase)
	set_instance_shader_parameter("power", weight * budget.y)
	set_instance_shader_parameter("dust", landing)
	set_instance_shader_parameter("form", int(finish.get("form", 0)))
	set_instance_shader_parameter("accent", finish.get("color", Color.WHITE))
	set_instance_shader_parameter("opacity", FlashGuard.alpha(budget.x))
	set_instance_shader_parameter("heat", FlashGuard.whiten(1.0))
	show()
	set_physics_process(true)


func land(at: Vector3, weight: float, finish: Dictionary, velocity: Vector3, ground: Callable) -> void:
	# One card lies on the landing plane. The rest kick forward with the
	# sliding part. Sample the slope once, even while the dust is drifting.
	var step := 0.5
	var dx := (float(ground.call(at.x + step, at.z)) - at.y) / step
	var dz := (float(ground.call(at.x, at.z + step)) - at.y) / step
	var slope := Vector2(dx, dz).limit_length(0.8)
	var drive := Vector2(velocity.x, velocity.z).limit_length(9.0) / 9.0
	set_instance_shader_parameter("skid", Vector4(drive.x, drive.y, slope.x, slope.y))
	fire(at, weight, true, finish)


func _physics_process(delta: float) -> void:
	_phase += delta * _rate
	if _phase >= 1.0:
		hide()
		set_physics_process(false)
	else:
		set_instance_shader_parameter("phase", _phase)


# Each quad carries its own direction and timing in UV2. All the metal
# flecks and smoke at one contact share one draw and one physics clock.
static func _cards() -> ArrayMesh:
	var brush := ShaderMaterial.new()
	brush.shader = SHADER
	brush.render_priority = -4
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(brush)
	for i in CARDS:
		tool.set_uv2(Vector2(i, fposmod(i * 0.75488 + 0.21, 1.0)))
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ONE, Vector2.DOWN, Vector2.ZERO]:
			tool.set_uv(corner)
			tool.add_vertex(Vector3(corner.x - 0.5, corner.y - 0.5, 0.0))
	return tool.commit()
