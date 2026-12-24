extends Control

# The one gauge: how the ball is doing. Everything on its face is one picture drawn in one go.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const SHADER := preload("res://assets/shaders/instrument_gauge.gdshader")
# The picture reaches past the rim, to where the armour is bolted on.
const REACH := 1.32

var radius := 84.0
var _mat := ShaderMaterial.new()


func _init(rim := 84.0) -> void:
	radius = rim
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * radius * REACH * 2.0
	size = custom_minimum_size
	pivot_offset = size * 0.5
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mat.shader = SHADER
	material = _mat
	fit_textures(_mat)


func _enter_tree() -> void:
	Kit.follow_light(_mat)


func _exit_tree() -> void:
	Kit.forget(_mat)


static func fit_textures(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("body", Kit.texture("gauge_body"))
	mat.set_shader_parameter("plates", Kit.texture("gauge_plates"))
	mat.set_shader_parameter("glass", Kit.texture("gauge_glass"))


static func tell(mat: ShaderMaterial, reading: Reading) -> void:
	mat.set_shader_parameter("shutter", clampf(reading.shutter.at, 0.0, 1.0))
	mat.set_shader_parameter("needle", clampf(reading.needle.at, -0.03, 1.03))
	mat.set_shader_parameter("held", reading.cap)
	mat.set_shader_parameter("lost", reading.lost)
	mat.set_shader_parameter("gift", reading.gift)
	mat.set_shader_parameter("low", 1.0 if reading.low else 0.0)
	mat.set_shader_parameter("crack", reading.crack)
	mat.set_shader_parameter("beds", float(reading.beds))
	mat.set_shader_parameter("plates_on", float(reading.plates))
	mat.set_shader_parameter("lamp", lamp_of(reading))


# With little left the gauge's own lamps give out: two dips and a rest.
static func lamp_of(reading: Reading) -> float:
	if not reading.low or reading.reduced:
		return 0.8
	var t := fmod(reading.clock, 1.3)
	return 0.8 - 0.55 * maxf(exp(-pow((t - 0.12) * 16.0, 2.0)), exp(-pow((t - 0.36) * 16.0, 2.0)))


func show_reading(reading: Reading) -> void:
	tell(_mat, reading)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
