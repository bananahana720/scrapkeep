extends RefCounted
# The one material of everything the crews built and wore out: assets/shaders/worn_surface.gdshader.
# A mesh from tools/blender/machines says what each face is made of; this says what that looks like here.

const SHADER := preload("res://assets/shaders/worn_surface.gdshader")
# Rows of PAINTS in tools/blender/machines/kit.py.
const PAINTS := [Color("3f8a84"), Color("8f3b24"), Color("2b2d30"), Color("ddcb9a"), Color("c07c26"), Color("46525a")]
const DUST := Color("9c6b48")

static var _material: ShaderMaterial
static var _glass: StandardMaterial3D


static func reset_for_tests() -> void:
	_material = null
	_glass = null


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.resource_name = "worn"
		_material.set_shader_parameter("surface_ah", load("res://assets/textures/surfaces/worn_ah.webp"))
		_material.set_shader_parameter("surface_nr", load("res://assets/textures/surfaces/worn_nr.webp"))
		_material.set_shader_parameter("digits", load("res://assets/textures/surfaces/worn_digits.webp"))
		var paints := PackedColorArray(PAINTS)
		paints.resize(8)
		_material.set_shader_parameter("paints", paints)
		_material.set_shader_parameter("dust_color", DUST)
	return _material


# Dead glass. Whoever draws the warning lights it.
static func glass() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.resource_name = "lamp_glass"
		_glass.albedo_color = Color("2a0806")
		_glass.roughness = 0.35
		_glass.metallic_specular = 0.4
	return _glass


# The ground the machines stand on, and how wet it is.
static func set_ground(dust: Color, amount: float, wet: float) -> void:
	var mat := material()
	mat.set_shader_parameter("dust_color", dust)
	mat.set_shader_parameter("dust_amount", amount)
	mat.set_shader_parameter("wet", wet)
