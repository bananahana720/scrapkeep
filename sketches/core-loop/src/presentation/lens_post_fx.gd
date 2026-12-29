extends CanvasLayer

# Unified camera & lens post-processing layer strictly below HUD/PauseMenu/Screens (layer = -1)
# so P3 HUD contrast and crisp text are never blurred or tinted.
const SHADER := preload("res://assets/shaders/lens_post.gdshader")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const LAYER := -1
const DEFAULT_MODE := "standard"
const DEFAULT_PRESET := "high"
const DEFAULT_TINT := Color(0.06, 0.09, 0.13)
const IMPACT_DECAY_PER_S := 5.5
const MAX_IMPACT := 1.0

const MODE_ORDER: Array[String] = [
	"standard",
	"clean",
	"dreamscape",
	"field_tape",
	"film_16mm",
]

const MODES := {
	"standard": {
		"index": 0,
		"label": "Standard",
		"strength": 1.0,
		"grain": 0.018,
		"vignette": 0.22,
		"aberration": 0.65,
		"halation": 0.18,
		"stylized": false,
		"base_tint": Color(0.06, 0.09, 0.13),
	},
	"clean": {
		"index": 1,
		"label": "Clean",
		"strength": 0.0,
		"grain": 0.0,
		"vignette": 0.0,
		"aberration": 0.0,
		"halation": 0.0,
		"stylized": false,
		"base_tint": Color(0.0, 0.0, 0.0),
	},
	"dreamscape": {
		"index": 2,
		"label": "Dreamscape",
		"strength": 1.0,
		"grain": 0.014,
		"vignette": 0.28,
		"aberration": 0.85,
		"halation": 0.55,
		"stylized": true,
		"base_tint": Color(0.11, 0.08, 0.15),
	},
	"field_tape": {
		"index": 3,
		"label": "Field tape",
		"strength": 1.0,
		"grain": 0.032,
		"vignette": 0.34,
		"aberration": 1.35,
		"halation": 0.10,
		"stylized": true,
		"base_tint": Color(0.06, 0.09, 0.08),
	},
	"film_16mm": {
		"index": 4,
		"label": "16mm film",
		"strength": 1.0,
		"grain": 0.042,
		"vignette": 0.32,
		"aberration": 0.80,
		"halation": 0.58,
		"stylized": true,
		"base_tint": Color(0.12, 0.08, 0.06),
	},
}

var _mode := DEFAULT_MODE
var _preset := DEFAULT_PRESET
var _world_tint := DEFAULT_TINT
var _clock := 0.0
var _speed_impulse := 0.0
var _impact_impulse := 0.0
var _pulse_cooldown := 0.0
var _material: ShaderMaterial
var _rect: ColorRect


func _init() -> void:
	name = "LensPostFX"
	layer = LAYER
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group(MotionPrefs.FOLLOWERS)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect = ColorRect.new()
	_rect.name = "LensPostRect"
	_rect.color = Color.WHITE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _material
	add_child(_rect)
	_sync_all()


func _ready() -> void:
	if not is_in_group(MotionPrefs.FOLLOWERS):
		add_to_group(MotionPrefs.FOLLOWERS)
	_sync_all()


func _process(delta: float) -> void:
	step_clock(delta)


func set_mode(id: String) -> bool:
	if not MODES.has(id):
		return false
	_mode = id
	if _mode == "clean":
		_impact_impulse = 0.0
		_speed_impulse = 0.0
	_sync_all()
	return true


func mode() -> String:
	return _mode


func modes() -> Array:
	return MODE_ORDER.duplicate()


func apply_world_look(look: Dictionary) -> void:
	if look.is_empty():
		_world_tint = DEFAULT_TINT
	else:
		_world_tint = _shadow_tint_from_look(look)
	_push_mode_uniforms()


func pulse_impact(amount: float) -> void:
	var clamped := clampf(amount, 0.0, MAX_IMPACT)
	if clamped <= 0.0 or MotionPrefs.reduced_motion or _mode == "clean":
		return
	if FlashGuard.on:
		if _pulse_cooldown > 0.0:
			return
		_pulse_cooldown = FlashGuard.MIN_PERIOD
		clamped = FlashGuard.spike(0.0, clamped)
	_impact_impulse = maxf(_impact_impulse, clamped)
	_push_motion_uniforms()


func set_speed_fraction(fraction: float) -> void:
	var target := 0.0 if MotionPrefs.reduced_motion or _mode == "clean" else smoothstep(0.68, 1.0, clampf(fraction, 0.0, 1.0))
	if not is_equal_approx(_speed_impulse, target):
		_speed_impulse = target
		_push_motion_uniforms()


func set_preset(preset_id: String) -> void:
	if preset_id.is_empty():
		return
	_preset = preset_id
	_sync_visibility()


func comfort_changed() -> void:
	if MotionPrefs.reduced_motion:
		_speed_impulse = 0.0
		_impact_impulse = 0.0
	if FlashGuard.on:
		_impact_impulse = minf(_impact_impulse, FlashGuard.SPIKE_SHARE)
	_push_motion_uniforms()


func step_clock(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	if dt <= 0.0:
		return
	if _pulse_cooldown > 0.0:
		_pulse_cooldown = maxf(0.0, _pulse_cooldown - dt)
	if MotionPrefs.reduced_motion:
		_speed_impulse = 0.0
		_impact_impulse = 0.0
		_push_motion_uniforms()
		return
	_clock += dt
	if _impact_impulse > 0.0:
		_impact_impulse = maxf(0.0, _impact_impulse - dt * IMPACT_DECAY_PER_S)
	_push_motion_uniforms()


func reset_for_tests() -> void:
	_mode = DEFAULT_MODE
	_preset = DEFAULT_PRESET
	_world_tint = DEFAULT_TINT
	_clock = 0.0
	_speed_impulse = 0.0
	_impact_impulse = 0.0
	_pulse_cooldown = 0.0
	layer = LAYER
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_sync_all()


func clock() -> float:
	return _clock


func impact_impulse() -> float:
	return _impact_impulse


func speed_impulse() -> float:
	return _speed_impulse


func preset() -> String:
	return _preset


func vignette_tint() -> Color:
	return _resolved_tint()


func overlay_rect() -> ColorRect:
	return _rect


func shader_material() -> ShaderMaterial:
	return _material


func _sync_all() -> void:
	_sync_visibility()
	_push_mode_uniforms()
	_push_motion_uniforms()


func _sync_visibility() -> void:
	if process_mode == Node.PROCESS_MODE_DISABLED:
		visible = false
		return
	var row: Dictionary = MODES[_mode]
	if _mode == "clean":
		visible = false
		return
	if _preset == "low" and not bool(row.get("stylized", false)):
		visible = false
		return
	visible = true


func _push_mode_uniforms() -> void:
	if _material == null:
		return
	var row: Dictionary = MODES[_mode]
	var tint := _resolved_tint()
	_material.set_shader_parameter("mode", int(row["index"]))
	_material.set_shader_parameter("strength", float(row["strength"]))
	_material.set_shader_parameter("grain_amount", float(row["grain"]))
	_material.set_shader_parameter("vignette_strength", float(row["vignette"]))
	_material.set_shader_parameter("vignette_tint", Vector3(tint.r, tint.g, tint.b))
	_material.set_shader_parameter("aberration_amount", float(row["aberration"]))
	_material.set_shader_parameter("halation_amount", float(row["halation"]))


func _push_motion_uniforms() -> void:
	if _material == null:
		return
	var calm := MotionPrefs.reduced_motion
	_material.set_shader_parameter("clock", _clock)
	_material.set_shader_parameter("motion_scale", 0.0 if calm else 1.0)
	_material.set_shader_parameter("speed_impulse", 0.0 if calm else _speed_impulse)
	_material.set_shader_parameter("impact_impulse", 0.0 if calm else _impact_impulse)
	_material.set_shader_parameter("flash_guard", 1.0 if FlashGuard.on else 0.0)


func _resolved_tint() -> Color:
	var row: Dictionary = MODES[_mode]
	var base_tint: Color = row.get("base_tint", DEFAULT_TINT)
	return _world_tint.lerp(base_tint, 0.35)


static func _shadow_tint_from_look(look: Dictionary) -> Color:
	var shadow := DEFAULT_TINT
	var bg = look.get("background")
	var grade = look.get("grade")
	var ambient = look.get("ambient")
	var fog = look.get("fog")
	if bg is Color:
		shadow = bg
	elif grade is Dictionary and grade.get("top") is Color:
		shadow = grade["top"]
	elif ambient is Color:
		shadow = (ambient as Color).darkened(0.65)
	if fog is Dictionary and fog.get("color") is Color:
		shadow = shadow.lerp(fog["color"], 0.25)
	elif ambient is Color:
		shadow = shadow.lerp(ambient, 0.20)
	var peak := maxf(shadow.r, maxf(shadow.g, shadow.b))
	if peak > 0.22:
		var gain := 0.22 / peak
		shadow = Color(shadow.r * gain, shadow.g * gain, shadow.b * gain, 1.0)
	return Color(clampf(shadow.r, 0.02, 0.24), clampf(shadow.g, 0.02, 0.24), clampf(shadow.b, 0.02, 0.24), 1.0)
