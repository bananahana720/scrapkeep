extends Control

# The one gauge: how the ball is doing. Everything on its face is one picture drawn in one go.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const SHADER := preload("res://assets/shaders/instrument_gauge.gdshader")
# The picture reaches past the rim, to where the armour is bolted on.
const REACH := 1.32
# The flag, in rims: how large it is and how far out its hinge sits.
const FLAG := Vector2(1.16, 1.20)
const FLAG_AT := 0.80
const FOLDED := 2.5

var radius := 84.0
var _mat := ShaderMaterial.new()
var _flag := ToolFace.Layer.new(_draw_flag)
var _told := []
var _hand := INF
var _shut := INF
var _pane := INF
var _lamp := INF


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
	_flag.material = Kit.lit()
	_flag.show_behind_parent = true
	_flag.visible = false
	_flag.position = size * 0.5 - Vector2(-0.10, FLAG_AT) * radius
	add_child(_flag)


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
	mat.set_shader_parameter("needle", clampf(reading.hand(), -0.03, 1.03))
	mat.set_shader_parameter("held", reading.cap)
	mat.set_shader_parameter("lost", reading.lost)
	mat.set_shader_parameter("gift", reading.gift)
	mat.set_shader_parameter("low", 1.0 if reading.low else 0.0)
	mat.set_shader_parameter("crack", reading.crack)
	mat.set_shader_parameter("beds", float(reading.beds))
	mat.set_shader_parameter("plates_on", float(reading.plates))
	mat.set_shader_parameter("lamp", _lamp_told(reading))
	mat.set_shader_parameter("wake", reading.wake)


static func _lamp_told(reading: Reading) -> float:
	return lamp_of(reading) * lerpf(0.4, 1.0, reading.wake)


# With little left the gauge's own lamps give out: two dips and a rest.
static func lamp_of(reading: Reading) -> float:
	if not reading.low or reading.reduced:
		return 0.8
	var t := fmod(reading.clock, 1.3)
	return 0.8 - 0.55 * maxf(exp(-pow((t - 0.12) * 16.0, 2.0)), exp(-pow((t - 0.36) * 16.0, 2.0)))


func show_reading(reading: Reading) -> void:
	var now := [reading.cap, reading.lost, reading.gift, reading.low, reading.crack, reading.beds, reading.plates, snappedf(reading.wake, 0.01)]
	if now != _told:
		_told = now
		tell(_mat, reading)
	swing(reading)


# The hand, the disc behind it, the flag and the lamps, for every frame: a dip is over before the next long look.
func swing(reading: Reading) -> void:
	var hand := clampf(reading.hand(), -0.03, 1.03)
	if absf(hand - _hand) > 0.0004:
		_hand = hand
		_mat.set_shader_parameter("needle", hand)
	var shut := clampf(reading.shutter.at, 0.0, 1.0)
	if absf(shut - _shut) > 0.0004:
		_shut = shut
		_mat.set_shader_parameter("shutter", shut)
	var lamp := _lamp_told(reading)
	if absf(lamp - _lamp) > 0.004:
		_lamp = lamp
		_mat.set_shader_parameter("lamp", lamp)
	if reading.pane != _pane:
		_pane = reading.pane
		_mat.set_shader_parameter("pane", _pane)
	_flag.visible = reading.flag.at > 0.02
	_flag.rotation = lerpf(FOLDED, 0.0, reading.flag.at)


func _draw_flag(on: CanvasItem) -> void:
	var full := FLAG * radius
	Kit.part(on, "flag", Rect2(Vector2(-full.x * 0.167, -full.y), full), 0.8)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
