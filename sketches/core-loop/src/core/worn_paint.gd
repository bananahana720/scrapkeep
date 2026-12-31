extends RefCounted
# The one material of everything the crews built and wore out: assets/shaders/worn_surface.gdshader.
# A mesh from tools/blender/machines says what each face is made of; this says what that looks like here.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const SHADER := preload("res://assets/shaders/worn_surface.gdshader")
const LAMP := preload("res://assets/shaders/machine_lamp.gdshader")
const LAMP_WARM := Color("ffe2a6")
const LAMP_RED := Color("ff3420")
# Rows of PAINTS in tools/blender/machines/kit.py.
const PAINTS := [Color("3f8a84"), Color("6b3d2c"), Color("2b2d30"), Color("ddcb9a"), Color("c07c26"), Color("46525a"), Color("b9d3dc"), Color("3a5f95")]
const DUST := Color("9c6b48")
# A machine between the camera and the ball fades from the second distance to the first.
const LENS_FADE := Vector2(2.75, 4.5)

static var _material: ShaderMaterial
static var _glass: ShaderMaterial
static var _on_ball: ShaderMaterial


static func reset_for_tests() -> void:
	_material = null
	_glass = null
	_on_ball = null


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.resource_name = "worn"
		_material.set_shader_parameter("surface_ah", BackgroundLoads.scan("res://assets/textures/surfaces/worn_ah.webp"))
		_material.set_shader_parameter("surface_nr", BackgroundLoads.scan("res://assets/textures/surfaces/worn_nr.webp"))
		_material.set_shader_parameter("digits", load("res://assets/textures/surfaces/worn_digits.webp"))
		var paints := PackedColorArray(PAINTS)
		paints.resize(8)
		_material.set_shader_parameter("paints", paints)
		_material.set_shader_parameter("dust_color", DUST)
		_material.set_shader_parameter("lamp_warm", LAMP_WARM)
		_material.set_shader_parameter("lens_fade", LENS_FADE)
	return _material


# On the ball itself: what stands in front of the ball opens, but a part of the ball must not.
static func on_ball() -> ShaderMaterial:
	if _on_ball == null:
		_on_ball = material().duplicate()
		_on_ball.resource_name = "worn_on_ball"
		_on_ball.set_shader_parameter("on_ball", true)
	share_ground(_on_ball)
	return _on_ball


# The burning glass of a lamp. Each lamp says for itself how it burns: inst_lamp.
static func glass() -> ShaderMaterial:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = LAMP
		_glass.resource_name = "lamp_glass"
		_glass.set_shader_parameter("warm", LAMP_WARM)
		_glass.set_shader_parameter("warning", LAMP_RED)
		_glass.set_shader_parameter("lens_fade", LENS_FADE)
	return _glass


# The ground the machines stand on, and how wet it is.
static func set_ground(dust: Color, amount: float, wet: float) -> void:
	var mat := material()
	mat.set_shader_parameter("dust_color", dust)
	mat.set_shader_parameter("dust_amount", amount)
	mat.set_shader_parameter("wet", wet)


# A copy of the paint, such as one that thins further off, stands on the same ground.
static func share_ground(copy: ShaderMaterial) -> void:
	for field: StringName in [&"dust_color", &"dust_amount", &"wet"]:
		copy.set_shader_parameter(field, material().get_shader_parameter(field))
