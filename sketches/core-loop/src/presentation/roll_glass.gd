extends MeshInstance3D

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GLASS := preload("res://assets/shaders/roll_glass.gdshader")

var _strength := 0.0


func _init() -> void:
	name = "RollGlass"
	var shell := SphereMesh.new()
	shell.radius = Tuning.RADIUS
	shell.height = shell.radius * 2.0
	shell.radial_segments = 48
	shell.rings = 24
	var coat := ShaderMaterial.new()
	coat.shader = GLASS
	shell.material = coat
	mesh = shell
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


# The parent is the actual rolling mount. Only the tint changes with speed.
func show_speed(speed: float, reduced: bool) -> void:
	var strength := 0.0 if reduced else FlashGuard.info(smoothstep(3.0, 10.0, speed))
	if strength == _strength:
		return
	_strength = strength
	visible = strength > 0.0
	set_instance_shader_parameter("strength", strength)
