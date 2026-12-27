extends Control
# The run's pilot beside its results, large, on a pool of their colour: cheering a win, slumped at a loss. It sits in the
# margin left of the results, so it moves nothing and takes no input.

const ClassDef := preload("res://src/core/class_def.gd")
const ClassPreview := preload("res://src/ui/class_preview.gd")

const SIDE_FADE := preload("res://assets/shaders/ui_side_fade.gdshader")

const WIDTH := 250.0
const HEIGHT := 320.0
const EDGE := 16.0

var preview: ClassPreview
var _tint := Color.WHITE
var _clip := ""


func _init(def: Resource, won: bool, profile = null) -> void:
	name = "ResultsPilot"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint = ClassDef.screen_color(def.color)
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = EDGE
	offset_right = EDGE + WIDTH
	offset_top = -HEIGHT - EDGE
	offset_bottom = -EDGE
	preview = ClassPreview.new(def, Vector2(WIDTH, HEIGHT), true)
	if ClassPreview.SHELL_PORTRAITS.has(def.id):
		# The guns on the ball are longer than the picture is wide.
		var fade := ShaderMaterial.new()
		fade.shader = SIDE_FADE
		preview.material = fade
	add_child(preview)
	preview.wear(profile)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clip = "big_cheer" if won else "slump"


# The pilot's animator only takes a clip once it is in the scene.
func _ready() -> void:
	preview.react(_clip)


func _draw() -> void:
	var centre := Vector2(size.x * 0.5, size.y * 0.52)
	for i in 6:
		draw_circle(centre, size.x * 0.56 * (1.0 - i * 0.14), Color(_tint, 0.05))
