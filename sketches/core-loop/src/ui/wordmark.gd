extends RefCounted


const PATH := "res://assets/ui/wordmark.svg"
const NAME := "Scrapkeep"
const ASPECT := 900.0 / 240.0
const COLUMN := 0.37
const POSTER_WIDTH := 0.53
const BACKDROP := Color("0a212bf5")
const BUTTON := Vector2(384.0, 60.0)
const THUMP := 0.035

static var _texture: Texture2D


class Sparks extends Control:
	var _clock := 0.0
	var _calm: bool

	func _init(calm := false) -> void:
		_calm = calm
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)

	func advance(delta: float) -> void:
		var previous := _clock
		_clock += delta
		var rate := 30.0 if _calm else 60.0
		if int(_clock * rate) != int(previous * rate):
			queue_redraw()

	func _draw() -> void:
		var streaks := PackedVector2Array()
		var colors := PackedColorArray()
		var wind := _clock * 0.34 if _calm else _clock
		var count := 30 if _calm else 84
		for index in count:
			var depth := fmod(index * 0.618, 1.0)
			var phase := fmod(index * 0.391 + wind * (0.14 + 0.42 * depth), 1.0)
			var height := fmod(index * 0.717, 1.0) + 0.21 - phase * 0.28
			var point := size * Vector2(phase, height)
			var trail := Vector2(1.0, -0.28) * (3.0 + 20.0 * depth * depth)
			var alpha := sin(phase * PI) * (0.3 + depth * 0.7)
			if _calm:
				trail *= 0.45
				alpha *= 0.6 * smoothstep(0.07, 0.27, absf(height - 0.49))
			streaks.append(point - trail)
			streaks.append(point)
			colors.append(Color(1.0, 0.48 + depth * 0.38, 0.2, alpha))
		draw_multiline_colors(streaks, colors, 2.5, true)


class MoreChoices extends Button:
	func _init() -> void:
		name = "MoreChoices"
		text = "More"
		accessibility_name = "More choices"
		add_theme_font_size_override("font_size", 20)
		add_theme_color_override("font_color", Color("ffedc9cc"))
		add_theme_color_override("font_hover_color", Color("ffcb70"))
		custom_minimum_size = Vector2(112.0, 52.0)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		flat = true
		for state in ["hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	func _draw() -> void:
		if has_focus() or is_hovered():
			draw_line(Vector2(24, 43), Vector2(size.x - 24, 43), Color("ffcb70"), 3.0)


class PlayPlate extends Node2D:
	var host: Button
	var _clock := 0.0

	func _init(button: Button) -> void:
		host = button
		show_behind_parent = true
		host.draw.connect(queue_redraw)

	func breathe(delta: float, still: bool) -> void:
		var previous := _clock
		_clock = 0.0 if still else _clock + delta
		if int(previous * 30.0) != int(_clock * 30.0):
			queue_redraw()

	func _draw() -> void:
		var width := host.size.x
		var height := host.size.y
		if width < 100.0 or height < 24.0:
			return
		var pulse := 0.5 - 0.5 * cos(_clock * 3.0)
		var lit := host.has_focus() or host.is_hovered()
		var fill: Color = host.get_theme_stylebox("hover" if lit else "normal").bg_color
		var ink := Color("09202b")
		var edge := Color("fff2c1") if lit else Color("ffcd6c")
		if host.disabled:
			fill = Color("284550")
			edge = Color("557680")
		elif host.button_pressed:
			fill = fill.darkened(0.12)
		var points := PackedVector2Array([Vector2(0, 13), Vector2(13, 0), Vector2(width - 25, 0),
			Vector2(width, height * 0.5), Vector2(width - 25, height), Vector2(0, height), Vector2(0, 13)])
		draw_polyline(points, ink, 9.0, true)
		draw_colored_polygon(points.slice(0, 6), fill.lerp(edge, pulse * 0.26))
		draw_polyline(points, edge, 3.0 if lit else 1.5, true)
		draw_line(Vector2(3, height - 3), Vector2(width - 26, height - 3), Color(ink, 0.27), 4.0)
		for index in 2:
			var tip := Vector2(width - 21.0 - index * 14.0 + 6.0 * pulse, height * 0.5)
			draw_polyline(PackedVector2Array([tip + Vector2(-12, -15), tip, tip + Vector2(-12, 15)]),
				Color(ink, 1.0 - index * 0.5), 6.0, true)


static func sidebar() -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = Shader.new()
	surface.shader.code = """shader_type canvas_item;
render_mode unshaded;
uniform bool compact = false;
uniform sampler2D yard : source_color, filter_linear, repeat_disable;
uniform float poster_width;
void fragment() {
	float cut = UV.x + 0.076 * UV.y;
	if (compact) {
		vec3 paint = texture(yard, UV * vec2(poster_width, 1.0)).rgb;
		COLOR.rgb = mix(COLOR.rgb, paint, 0.84 - 0.53 * smoothstep(0.48, 1.0, UV.x));
		COLOR.a *= 1.0 - smoothstep(0.835, 1.0, cut);
	} else {
		float grain = fract((UV.x + 1.7 * UV.y) * 2.0);
		COLOR.rgb += vec3(0.018, 0.066, 0.072) * grain * UV.x;
		float lip = smoothstep(0.977, 0.979, cut);
		vec3 rim = mix(vec3(0.12, 0.3, 0.35), vec3(1.0, 0.66, 0.22), step(0.88, grain));
		COLOR.rgb = mix(COLOR.rgb, rim, lip);
		COLOR.a *= 1.0 - smoothstep(0.985, 0.988, cut);
	}
}
"""
	surface.set_shader_parameter("yard", load("res://assets/ui/yard_dawn.svg"))
	surface.set_shader_parameter("poster_width", POSTER_WIDTH)
	return surface


static func texture() -> Texture2D:
	if _texture == null:
		_texture = load(PATH) as Texture2D if ResourceLoader.exists(PATH) else null
	return _texture


# One slot for the name and first action, even while the main scene loads.
static func fit_menu(column: VBoxContainer, title: Control, compact := true) -> void:
	var pixels := column.get_viewport_rect().size
	var height := minf(149.0, minf(pixels.y * 0.165, pixels.x * 0.093))
	if compact:
		height = minf(pixels.y * 0.235, pixels.x * 0.132)
	title.custom_minimum_size = Vector2(height * ASPECT, height)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.anchor_right = 0.5 if compact else COLUMN
	var stack := height + BUTTON.y + 76.0 if compact else 690.0
	column.offset_top = maxf(10.0, (pixels.y - stack) * 0.5)
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	column.add_theme_constant_override("separation", 8)


static func play_button(button: Button, amber: Color, ink: Color) -> PlayPlate:
	button.custom_minimum_size = BUTTON
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 25)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var plate := StyleBoxFlat.new()
		plate.bg_color = amber.lightened(0.15) if state == "hover" else amber
		plate.draw_center = false
		button.add_theme_stylebox_override(state, plate)
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color, ink)
	var arrow := PlayPlate.new(button)
	button.add_child(arrow)
	return arrow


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
