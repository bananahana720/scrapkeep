extends ColorRect

# The spray of a ride's crest over the whole picture. It moves by its own clock, which goes on by one picture at most:
# after a stop the water moves on from where it stood.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const LOOK := preload("res://assets/shaders/crest_spray.gdshader")
const PICTURE_MOST_S := 1.0 / 30.0

var _clock := 0.0
var _paint := ShaderMaterial.new()


func _init() -> void:
	name = "CrestSpray"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paint.shader = LOOK
	material = _paint


func _ready() -> void:
	if not (MotionPrefs.reduced_motion or FlashGuard.on):
		var _hooked := get_tree().process_frame.connect(func() -> void: flow_on(get_process_delta_time()))


# The water of the next picture, `seconds` after the last one.
func flow_on(seconds: float) -> void:
	_clock += minf(seconds, PICTURE_MOST_S)
	_paint.set_shader_parameter("clock", _clock)


# Seconds of water that were shown.
func moved() -> float:
	return _clock
