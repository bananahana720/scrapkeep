extends MeshInstance3D

const RollResponse := preload("res://src/presentation/roll_response.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GLASS := preload("res://assets/shaders/roll_glass.gdshader")

var _strength := 0.0
var _finish := -1
var _trim := Vector4.ZERO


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


# The parent is the actual rolling mount. The coating reads motion and kit without steering it.
func show_speed(speed: float, reduced: bool, roll: RollResponse = null) -> void:
	var strength := 0.0 if reduced else FlashGuard.info(smoothstep(3.0, 10.0, speed))
	if strength != _strength:
		_strength = strength
		visible = strength > 0.0
		set_instance_shader_parameter("strength", strength)
	if not visible or roll == null:
		return
	if _finish != roll.kind:
		_finish = roll.kind
		mesh.material.set_shader_parameter("enamel", RollResponse.GLASS[_finish])
	var flare := maxf(roll.boost, roll.vault)
	var down := 1.0 if roll.diving else roll.slam
	var trim := Vector4(roll.weight, float(roll.gear), FlashGuard.info(flare), FlashGuard.info(down))
	if _trim != trim:
		_trim = trim
		set_instance_shader_parameter("fittings", trim)
