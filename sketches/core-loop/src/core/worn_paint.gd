extends RefCounted
# The one material of everything the crews built and wore out: assets/shaders/worn_surface.gdshader.
# A mesh from tools/blender/machines says what each face is made of; this says what that looks like here.

const SHADER := preload("res://assets/shaders/worn_surface.gdshader")
const LAMP := preload("res://assets/shaders/machine_lamp.gdshader")
const LAMP_WARM := Color("ffe2a6")
const LAMP_RED := Color("ff3420")
# Rows of PAINTS in tools/blender/machines/kit.py.
const PAINTS := [Color("3f8a84"), Color("6b3d2c"), Color("2b2d30"), Color("ddcb9a"), Color("c07c26"), Color("46525a")]
const DUST := Color("9c6b48")
const DUST_AMOUNT := 0.6
# Where the ground is as brown as rust and timber, the machines are not. The cave's lime has bleached their iron and their
# wood, and its white floor swallows a thin red line, so a danger mark there lies on a dark edge of "mark_edge_m".
# "paints" goes by the row in PAINTS, a place without a row here has all as it is above.
const BLEACHED := {
	"park_sinkhole": {"iron": Vector3(2.0, 2.8, 4.2), "timber": Vector3(2.4, 3.6, 6.4), "paints": {5: Color("b4cad6")},
		"dust": Color("7f756b"), "dust_amount": 0.45, "mark_edge_m": 0.32},
}
# A machine between the camera and the ball fades from the second distance to the first.
const LENS_FADE := Vector2(2.75, 4.5)

static var _material: ShaderMaterial
static var _glass: ShaderMaterial
static var _here := {}


static func reset_for_tests() -> void:
	_material = null
	_glass = null
	_here = {}


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.resource_name = "worn"
		_material.set_shader_parameter("surface_ah", load("res://assets/textures/surfaces/worn_ah.webp"))
		_material.set_shader_parameter("surface_nr", load("res://assets/textures/surfaces/worn_nr.webp"))
		_material.set_shader_parameter("digits", load("res://assets/textures/surfaces/worn_digits.webp"))
		stand_in("")
		_material.set_shader_parameter("lamp_warm", LAMP_WARM)
		_material.set_shader_parameter("lens_fade", LENS_FADE)
	return _material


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


# The park whose ground the machines stand on.
static func stand_in(map: String) -> void:
	var here: Dictionary = BLEACHED.get(map, {})
	var paints := PackedColorArray(PAINTS)
	paints.resize(8)
	for row: int in here.get("paints", {}):
		paints[row] = here.paints[row]
	var mat := material()
	# After the material, whose making starts from the usual look.
	_here = here
	mat.set_shader_parameter("paints", paints)
	mat.set_shader_parameter("dust_color", here.get("dust", DUST))
	mat.set_shader_parameter("dust_amount", here.get("dust_amount", DUST_AMOUNT))
	mat.set_shader_parameter("iron_bleach", here.get("iron", Vector3.ONE))
	mat.set_shader_parameter("timber_bleach", here.get("timber", Vector3.ONE))


# A copy of the paint, such as one that thins further off, stands on the same ground.
static func share_ground(copy: ShaderMaterial) -> void:
	for field: StringName in [&"paints", &"dust_color", &"dust_amount", &"wet", &"iron_bleach", &"timber_bleach"]:
		copy.set_shader_parameter(field, material().get_shader_parameter(field))


# How far the dark edge under a danger mark stands out here. `usual` is what does on every other ground.
static func mark_edge(usual: float) -> float:
	return _here.get("mark_edge_m", usual)
