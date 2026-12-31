extends CanvasLayer

# For eyes that see red and green alike: vivid danger red turns to violet and the player's teal to light blue. Sand,
# brick, firelight and the amber of a goal stay as they are. The reddest rock in evening light still takes a tinge: a
# warning in the shade is just as red, and no warning may be missed. It stands in the tree only while it is on: reading
# the screen back costs time.

const SHADER := preload("res://src/presentation/colour_help.gdshader")
# Over every page and mark, under the boot card.
const LAYER := 120
# In linear light. How far red stands over the other two, as a share of itself and as it is: from nothing to all.
const PURE := Vector2(0.87, 0.915)
const VIVID := Vector2(0.73, 0.80)
# The same for teal over red, and how bright it must be: the dark teal of a panel is no sign.
const COOL := Vector2(0.36, 0.44)
const BRIGHT := Vector2(0.25, 0.45)
# A violet clear of the magenta of a gift, and light enough for small words on a dark board.
const DANGER := Vector3(0.54, 0.14, 1.0)
const MINE := Vector3(0.45, 0.72, 1.53)


func _init() -> void:
	name = "ColourHelp"
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("pure", PURE)
	paint.set_shader_parameter("vivid", VIVID)
	paint.set_shader_parameter("cool", COOL)
	paint.set_shader_parameter("bright", BRIGHT)
	paint.set_shader_parameter("danger", DANGER)
	paint.set_shader_parameter("mine", MINE)
	var sheet := ColorRect.new()
	sheet.material = paint
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sheet)


# The colour a sign gets, without a picture.
static func shown(sign_colour: Color) -> Color:
	var c := sign_colour.srgb_to_linear()
	var over := c.r - maxf(c.g, c.b)
	var red := maxf(smoothstep(PURE.x, PURE.y, over / maxf(c.r, 0.001)) * smoothstep(0.04, 0.12, c.r), smoothstep(VIVID.x, VIVID.y, over))
	var most := maxf(c.g, c.b)
	var teal := smoothstep(COOL.x, COOL.y, (minf(c.g, c.b) - c.r) / maxf(most, 0.001)) * smoothstep(BRIGHT.x, BRIGHT.y, most)
	c = c.lerp(Color(c.r * DANGER.x, c.r * DANGER.y, c.r * DANGER.z), red)
	c = c.lerp(Color(c.r * MINE.x, c.g * MINE.y, c.b * MINE.z), teal)
	return c.clamp().linear_to_srgb()
