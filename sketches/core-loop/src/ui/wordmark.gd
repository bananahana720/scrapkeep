extends RefCounted


const PATH := "res://assets/ui/wordmark.svg"
const NAME := "Scrapkeep"
const ASPECT := 900.0 / 240.0
const BUTTON := Vector2(384.0, 60.0)
const THUMP := 0.035

static var _texture: Texture2D


static func texture() -> Texture2D:
	if _texture == null:
		_texture = load(PATH) as Texture2D if ResourceLoader.exists(PATH) else null
	return _texture


# One slot for the name and first action, even while the main scene loads.
static func fit_menu(column: VBoxContainer, title: Control) -> void:
	var pixels := column.get_viewport_rect().size
	var height := minf(149.0, minf(pixels.y * 0.165, pixels.x * 0.093))
	title.custom_minimum_size = Vector2(height * ASPECT, height)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.anchor_right = 0.37
	column.offset_top = maxf(10.0, (pixels.y - 690.0) * 0.5)
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	column.add_theme_constant_override("separation", 10)


static func play_button(button: Button, amber: Color, ink: Color) -> void:
	button.custom_minimum_size = BUTTON
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 22)
	for state in ["normal", "hover", "pressed"]:
		var plate := StyleBoxFlat.new()
		plate.bg_color = amber.lightened(0.15) if state == "hover" else amber
		plate.set_corner_radius_all(5)
		button.add_theme_stylebox_override(state, plate)
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color, ink)


static func shade() -> TextureRect:
	var shadow := GradientTexture2D.new()
	shadow.gradient = Gradient.new()
	shadow.gradient.offsets = PackedFloat32Array([0.0, 0.52, 0.69, 1.0])
	shadow.gradient.colors = PackedColorArray([Color("101715ed"), Color("101715e0"), Color("101715d9"), Color("10171500")])
	var rect := TextureRect.new()
	rect.texture = shadow
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func view(height: float) -> TextureRect:
	var rect := _picture()
	rect.custom_minimum_size = Vector2(height * ASPECT, height)
	rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rect.accessibility_name = NAME
	return rect


static func dress(label: Label) -> TextureRect:
	var rect := _picture()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.add_child(rect)
	return rect


static func thump(rect: TextureRect, amount: float) -> void:
	rect.pivot_offset = rect.size * 0.5
	rect.scale = Vector2.ONE * (1.0 + THUMP * clampf(amount, 0.0, 1.0))


static func _picture() -> TextureRect:
	var rect := TextureRect.new()
	rect.name = "Wordmark"
	rect.texture = texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
