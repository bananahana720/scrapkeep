extends RefCounted


const PATH := "res://assets/ui/wordmark.svg"
const NAME := "Scrapkeep"
const ASPECT := 900.0 / 240.0
const COLUMN := 0.37
const POSTER_WIDTH := 0.53
const BACKDROP := Color("0a212bf5")
const BUTTON := Vector2(384.0, 60.0)
const THUMP := 0.035
const HERO_SCALE := 1.14
const HERO_TILT := -0.054
const FORGE := """shader_type canvas_item;
render_mode unshaded;
uniform float beat = 3.0;
uniform float impact = 0.0;
uniform float height;
uniform float crown = 1.0;
varying vec4 veil;

void vertex() {
	veil = COLOR;
	if (beat < 1.32) {
		VERTEX.y += (UV.y - 0.5) * height;
		UV.y = UV.y * 2.0 - 0.5;
	}
}

vec4 enamel(vec4 metal, vec2 paper, float heat) {
	float face = smoothstep(0.37, 0.59, metal.g);
	float bevel = smoothstep(0.66, 0.81, metal.g);
	float cut = paper.y + paper.x * 0.1;
	vec3 gold = mix(vec3(1.0, 0.87, 0.43), vec3(0.95, 0.39, 0.09), smoothstep(0.28, 0.76, cut));
	gold += (1.0 - smoothstep(0.49, 0.50, cut)) * vec3(0.04, 0.11, 0.13);
	gold += crown * vec3(0.05, 0.075, 0.055);
	gold = mix(gold, vec3(1.0, 0.98, 0.77), max(bevel, heat));
	float sweep = cut * 0.15 + paper.x - (beat - 1.43) * 1.64;
	gold += (1.0 - smoothstep(0.0, 0.13, abs(sweep))) * vec3(0.40, 0.48, 0.36);
	float idle_glint = step(2.2, beat) * (cut * 0.18 + paper.x - mod(beat - 2.2, 4.6) * 0.62 + 0.35);
	gold += (1.0 - smoothstep(0.0, 0.085, abs(idle_glint))) * vec3(0.24, 0.28, 0.20) * crown;
	gold += bevel * crown * vec3(0.08, 0.07, 0.03);
	vec3 rim = mix(vec3(0.035, 0.095, 0.12), vec3(0.84, 0.34, 0.14), smoothstep(0.18, 0.53, metal.r));
	return vec4(mix(rim, gold, face), metal.a);
}

void fragment() {
	if (beat >= 1.32) {
		COLOR = enamel(texture(TEXTURE, UV), UV, impact);
	} else {
		vec2 point = UV * vec2(900.0, 240.0);
		float cell = clamp(floor((point.x - 81.0) / 80.0), 0.0, 8.0);
		vec4 stamp = vec4(0.0);
		for (int offset = -1; offset <= 1; offset++) {
			float plate = cell + float(offset);
			if (plate < 0.0 || plate > 8.0) continue;
			float order = plate;
			float age = beat - order * 0.068;
			if (age <= 0.0) continue;
			float side = mod(plate, 2.0) * 2.0 - 1.0;
			float drop = 1.0 - smoothstep(0.0, 0.44, age);
			float recoil = 1.0 - smoothstep(0.0, 0.114, abs(age - 0.51));
			float angle = side * (drop * 0.42 - recoil * 0.075);
			vec2 pivot = vec2(121.0 + plate * 80.0, 119.0);
			vec2 local = point - pivot - vec2((plate - 4.0) * 14.0, side * 68.0) * drop;
			local.y += side * recoil * 6.0;
			local = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * local;
			if (abs(local.y) > 86.0 || abs(local.x) > 75.0) continue;
			float turn = side * (0.90 * (1.0 - smoothstep(0.10, 0.49, age)) - 0.22 * recoil);
			vec2 thickness = vec2(41.0 * turn, 12.0 * abs(turn));
			float width = max(0.28, sqrt(1.0 - turn * turn));
			for (int layer = 0; layer <= 5; layer++) {
				if (layer > 0 && abs(turn) < 0.03) break;
				float depth = float(layer) * 0.2;
				vec2 slice = local + (0.5 - depth) * thickness;
				slice.x /= width;
				if ((slice.x < -40.0 && plate > 0.0) || (slice.x >= 40.0 && plate < 8.0)) continue;
				vec2 paper = (slice + pivot) / vec2(900.0, 240.0);
				vec4 metal = textureLod(TEXTURE, paper, 0.0);
				if (metal.a < 0.05) continue;
				metal.a *= smoothstep(0.0, 0.07, age);
				if (metal.a > stamp.a) {
					if (layer == 0) {
						stamp = enamel(metal, paper, max(drop * 0.72, impact));
					} else {
						float light = 1.0 - smoothstep(-16.0, -9.0, slice.y - 0.23 * slice.x + 54.0 * abs(turn) - 29.0);
						vec3 copper = mix(vec3(0.86, 0.36, 0.11), vec3(1.0, 0.88, 0.50), light);
						copper += vec3(0.42, 0.30, 0.12) * smoothstep(0.06, 0.40, abs(turn)) * (1.0 - depth * 0.85);
						stamp = vec4(mix(copper, vec3(0.08, 0.18, 0.22), depth * depth * 0.75), metal.a);
					}
				}
				break;
			}
		}
		COLOR = stamp;
	}
	COLOR *= veil;
}
"""

static var _texture: Texture2D


class Sparks extends Control:
	const CABLE := Vector2(760.0, -152.0)
	const ANCHOR := Vector2(0.0, 152.0)
	var _clock := 0.0
	var _calm: bool
	var _hoist: Texture2D

	func _init(calm := false) -> void:
		_calm = calm
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
		if calm:
			name = "SpillwayHaul"
			anchor_right = 1.0 / POSTER_WIDTH
			_hoist = load("res://assets/ui/skyhook.svg")

	func advance(delta: float) -> void:
		var previous := _clock
		_clock += delta
		var rate := 30.0 if _calm else 60.0
		if int(_clock * rate) != int(previous * rate):
			queue_redraw()

	func carriage_at() -> Vector2:
		return ANCHOR + CABLE * (0.44 - 0.275 * cos(0.55 + _clock * 0.32))

	func _draw_haul() -> void:
		var unit := Vector2.ONE * minf(size.x / 1600.0, size.y / 900.0)
		var iron := Color("071921")
		var rig := unit * 1.34
		var pulley := carriage_at()
		var swing := sin(_clock * 2.2) * 0.13 + sin(_clock * 0.45 + 0.55) * 0.065
		draw_set_transform(Vector2.ZERO, 0.0, unit)
		draw_line(ANCHOR, ANCHOR + CABLE, iron, 5.0, true)
		draw_line(ANCHOR + Vector2.DOWN * 11.0, ANCHOR + CABLE, iron, 2.0, true)
		draw_line(pulley - CABLE * 0.08 + Vector2.UP, pulley + CABLE * 0.22 + Vector2.UP, Color("d58c49"), 1.5, true)
		draw_set_transform((pulley + Vector2(3, 17)) * unit, swing, rig)
		draw_texture_rect_region(_hoist, Rect2(-80, 0, 160, 112), Rect2(0, 112, 320, 224))
		var lantern := 0.68 + 0.32 * sin(_clock * 3.1)
		draw_circle(Vector2(-2, 68), 26.0, Color(1.0, 0.72, 0.26, 0.16 * lantern))
		draw_circle(Vector2(-2, 68), 11.0, Color(1.0, 0.90, 0.56, 0.38 * lantern))
		draw_polyline(PackedVector2Array([Vector2(13, 40), Vector2(33, 58), Vector2(38, 78), Vector2(29, 92)]), Color("ffb751"), 2.6, true)
		draw_arc(Vector2(-4, 72), 22.0, -1.45, 0.15, 14, Color("ffd381"), 2.6, true)
		draw_set_transform(pulley * unit, CABLE.angle(), rig)
		draw_texture_rect_region(_hoist, Rect2(-80, -22, 160, 56), Rect2(0, 0, 320, 112))
		draw_line(Vector2(-25, -4), Vector2(55, -4), Color("ffce72"), 2.8, true)
		draw_set_transform(Vector2.ZERO)

	func _draw_sunshafts() -> void:
		var source := Vector2(size.x * 1.02, -size.y * 0.08)
		for idx in 4:
			var sway := sin(_clock * (0.58 + idx * 0.16) + idx * 1.7)
			var spread_deg := 148.0 + idx * 11.5 + sway * 2.4
			var half_w := deg_to_rad(3.4 + idx * 1.7)
			var ang := deg_to_rad(spread_deg)
			var reach := size.x * (0.95 + 0.14 * idx)
			var p1 := source + Vector2.from_angle(ang - half_w) * reach
			var p2 := source + Vector2.from_angle(ang + half_w) * reach
			var breathe := 0.65 + 0.35 * sin(_clock * (0.85 + idx * 0.25) + idx * 2.1)
			var col := Color(1.0, 0.74 - idx * 0.05, 0.36 - idx * 0.04, 0.068 * breathe)
			draw_polygon(PackedVector2Array([source, p1, p2]), PackedColorArray([col, Color(col, 0.0), Color(col, 0.0)]))

	func _draw() -> void:
		if size.y <= 0.0:
			return
		if _calm:
			_draw_sunshafts()
			_draw_haul()
		var streaks := PackedVector2Array()
		var colors := PackedColorArray()
		var wind := _clock * 0.46 if _calm else _clock
		var count := 58 if _calm else 84
		var glows := PackedColorArray()
		for index in count:
			var depth := fmod(index * 0.618, 1.0)
			var phase := fmod(index * 0.391 + wind * (0.14 + 0.42 * depth), 1.0)
			var height := fmod(index * 0.717, 1.0) + 0.21 - phase * 0.28
			var point := size * Vector2(phase, height)
			var trail := Vector2(1.0, -0.28) * (3.0 + 20.0 * depth * depth)
			var alpha := sin(phase * PI) * (0.3 + depth * 0.7)
			if _calm:
				var curl := sin(_clock * (0.72 + depth * 0.85) + index * 1.7)
				point.y += (curl * 0.038 - 0.08 * phase) * size.y
				var away := smoothstep(0.06, 0.22, absf(point.y / size.y - 0.45))
				var shaft := 1.0 - smoothstep(0.02, 0.16, absf(point.y / size.y + phase * 0.32 - 0.25))
				var mote_a := minf(0.85, alpha * (0.72 + 0.28 * curl) * away * (0.85 + 2.4 * shaft))
				var r := (1.5 + 3.6 * depth * depth) * (size.y / 900.0)
				draw_circle(point, r * 2.4, Color(1.0, 0.68, 0.26, mote_a * 0.18))
				draw_circle(point, r, Color(1.0, 0.88, 0.56, mote_a * 0.72))
				continue
			streaks.append(point - trail)
			streaks.append(point)
			colors.append(Color(1.0, 0.48 + depth * 0.38, 0.2, alpha))
		if not _calm:
			draw_multiline_colors(streaks, colors, 2.5, true)


class MoreChoices extends Button:
	func _init() -> void:
		name = "MoreChoices"
		text = "More"
		accessibility_name = "More choices"
		add_theme_color_override("font_color", Color("fff7df"))
		add_theme_color_override("font_hover_color", Color("ffd47e"))
		add_theme_color_override("font_outline_color", Color("09202b"))
		add_theme_constant_override("outline_size", 4)
		custom_minimum_size = Vector2(192.0, 56.0)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		flat = true
		for state in ["hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	func _draw() -> void:
		var lit := has_focus() or is_hovered()
		var gold := Color("ffd47e", 0.9 if lit else 0.55)
		for side in [-1.0, 1.0]:
			var inner := size * 0.5 + Vector2(side * 54.0, 0.0)
			var outer := inner + Vector2(side * 34.0, 0.0)
			draw_line(inner, outer, gold, 1.5, true)
			draw_circle(inner, 2.0, gold)
		if lit:
			draw_line(Vector2(56, 48), Vector2(size.x - 56, 48), Color("ffd47e", 0.85), 2.0, true)


class PlayPlate extends Node2D:
	const PASS_S := 2.4
	var host: Button
	var _ready_fraction := 1.0
	var _clock := 0.0

	func _init(button: Button) -> void:
		host = button
		show_behind_parent = true
		host.draw.connect(queue_redraw)

	func show_progress(amount: float) -> void:
		if _ready_fraction != amount:
			_ready_fraction = amount
			queue_redraw()

	func breathe(delta: float, still: bool) -> void:
		var previous := _clock
		var live := not still and not host.disabled and host.modulate.a > 0.0 and (host.has_focus() or host.is_hovered())
		_clock = fmod(_clock + delta, PASS_S) if live else 0.0
		if int(previous * 30.0) != int(_clock * 30.0):
			queue_redraw()

	func invite(amount: float) -> void:
		host.pivot_offset = host.size * 0.5
		var recoil := sin(amount * PI)
		host.scale = Vector2(0.78, 0.66).lerp(Vector2.ONE, amount) + Vector2(0.19, 0.14) * recoil
		host.modulate.a = smoothstep(0.0, 0.32, amount)

	func sheen() -> float:
		return clampf((_clock - 0.08) / 0.54, 0.0, 1.0)

	func _burnish(width: float, height: float) -> void:
		var phase := sheen()
		if phase <= 0.0 or phase >= 1.0:
			return
		var centre := Vector2(lerpf(44.0, width - 128.0, phase), height * 0.5)
		var slant := Vector2(18.0, 3.0 - centre.y)
		var light := Color(1.0, 0.996, 0.88, 0.42 * sin(phase * PI))
		for span: float in [26.0, 7.0]:
			var lip := Vector2.RIGHT * span
			draw_colored_polygon(PackedVector2Array([centre - slant, centre + slant, centre + slant + lip, centre - slant + lip]), light)
			centre.x += span + 7.0

	func _draw() -> void:
		var width := host.size.x
		var height := host.size.y
		if width < 100.0 or height < 24.0:
			return
		var pulse := 0.5 - 0.5 * cos(TAU * _clock / PASS_S)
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
		if lit and not host.disabled:
			var halo_a := 0.13 + 0.13 * pulse
			for ring in 3:
				var pad := float(ring + 1) * 5.5
				var halo := PackedVector2Array([Vector2(-pad, 13 - pad * 0.4), Vector2(13 - pad * 0.4, -pad),
					Vector2(width - 25 + pad * 0.4, -pad), Vector2(width + pad * 1.15, height * 0.5),
					Vector2(width - 25 + pad * 0.4, height + pad), Vector2(-pad, height + pad)])
				draw_colored_polygon(halo, Color(1.0, 0.74, 0.28, halo_a * (1.0 - float(ring) * 0.28)))
		draw_polyline(points, ink, 9.0, true)
		draw_colored_polygon(points.slice(0, 6), fill.lerp(Color("f2b24e"), 0.24).lerp(edge, pulse * 0.22))
		draw_colored_polygon(PackedVector2Array([points[0], points[1], points[2], Vector2(width - 84, 0),
			Vector2(width - 84, height * 0.28), Vector2(0, height * 0.28)]), Color(edge, 0.22))
		_burnish(width, height)
		draw_colored_polygon(PackedVector2Array([Vector2(width - 84, 0), points[2], points[3], points[4],
			Vector2(width - 84, height), Vector2(width - 60, height * 0.5)]), ink)
		draw_polyline(points, edge, 3.2 if lit else 1.5, true)
		draw_line(Vector2(3, height - 4), Vector2(width - 82, height - 4), Color(ink, 0.27), 5.0)
		if _ready_fraction < 1.0:
			draw_line(Vector2(4, height - 4), Vector2(4 + (width - 86) * _ready_fraction, height - 4), edge, 5.0)
		for index in 2:
			var flash := 1.0 - smoothstep(0.0, 0.23, absf(_clock - 0.80 + index * 0.16))
			var tip := Vector2(width - 21.0 - index * 19.0 + 6.0 * pulse + 3.0 * flash, height * 0.5)
			var glass := Color("6cdcc9") if lit else Color("4c988f")
			draw_polyline(PackedVector2Array([tip + Vector2(-12, -15), tip, tip + Vector2(-12, 15)]),
				Color(glass, 0.28 * (0.4 + 0.6 * pulse)), 13.0, true)
			draw_polyline(PackedVector2Array([tip + Vector2(-12, -15), tip, tip + Vector2(-12, 15)]),
				glass.lerp(edge, flash), 7.0 + 2.0 * flash, true)


static func draw_latch(host: Control) -> void:
	if host is Button and (host.disabled or not (host.has_focus() or host.is_hovered())):
		return
	var centre := Vector2(host.size.x - 32.0, host.size.y * 0.5)
	var brass := Color("ffbf5d")
	var steel := Color("10333f")
	var wing := Vector2(0.0, minf(centre.y - 8.0, 22.0))
	host.draw_colored_polygon(PackedVector2Array([centre - wing + Vector2(-21, 0), centre - wing + Vector2(12, 0),
		centre + Vector2(24, 0), centre + wing + Vector2(12, 0), centre + wing + Vector2(-21, 0), centre + Vector2(-10, 0)]), brass)
	for offset in [-4.0, 8.0]:
		var tip := centre + Vector2(offset, 0.0)
		host.draw_polyline(PackedVector2Array([tip - wing * 0.57, tip + Vector2(7, 0), tip + wing * 0.57]), steel, 4.0, true)


static func forge() -> ShaderMaterial:
	var ink := ShaderMaterial.new()
	ink.shader = Shader.new()
	ink.shader.code = FORGE
	return ink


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
		float calm_floor = smoothstep(0.58, 0.90, UV.y) * (1.0 - smoothstep(0.45, 0.92, UV.x));
		paint = mix(paint, vec3(0.035, 0.105, 0.135), calm_floor * 0.88);
		COLOR.rgb = mix(COLOR.rgb, paint, 0.84 - 0.53 * smoothstep(0.48, 1.0, UV.x));
		float shaft = UV.y + UV.x * 0.17;
		float haze = (1.0 - smoothstep(0.025, 0.15, abs(shaft - 0.25))) * smoothstep(-0.1, 0.56, UV.x);
		float rays = smoothstep(0.18, 0.184, shaft) - smoothstep(0.185, 0.23, shaft)
			+ smoothstep(0.263, 0.265, shaft) - smoothstep(0.27, 0.29, shaft);
		COLOR.rgb += vec3(0.42, 0.26, 0.11) * haze * (0.76 + 0.38 * rays);
		COLOR.rgb += vec3(0.18, 0.10, 0.04) * smoothstep(0.35, 0.92, UV.x) * (1.0 - smoothstep(0.0, 0.65, UV.y));
		COLOR.a *= 1.0 - smoothstep(0.71, 0.90, cut);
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
	var stack := height + BUTTON.y + 88.0 if compact else 690.0
	column.offset_top = maxf(10.0, (pixels.y - stack) * 0.5)
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	column.add_theme_constant_override("separation", 8)


static func play_button(button: Button, amber: Color, ink: Color) -> PlayPlate:
	button.custom_minimum_size = BUTTON
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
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


static func thump(rect: TextureRect, amount: float, compact: bool) -> void:
	rect.pivot_offset = rect.size * 0.5
	rect.rotation = HERO_TILT if compact else 0.0
	var beat := clampf(amount, 0.0, 1.0)
	rect.scale = Vector2.ONE * ((HERO_SCALE + THUMP * beat) if compact else (1.0 - THUMP * (1.0 - beat)))


static func _picture() -> TextureRect:
	var rect := TextureRect.new()
	rect.name = "Wordmark"
	rect.texture = texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func sign_active() -> bool:
	var makers := load("res://src/ui/makers.gd") as Script
	return makers != null and String(makers.get("title")) != ""


static func fit_sign(card: Control, column: VBoxContainer, slot: Control, play: Button, bar: ProgressBar) -> Control:
	var sign_script := load("res://src/ui/title_sign.gd") as Script
	sign_script.call("fit", column, slot)
	sign_script.call("dress", play, true)
	bar.custom_minimum_size = Vector2(float(sign_script.get("WIDTH")), 6.0)
	var sign: Control = sign_script.new()
	card.add_child(sign)
	sign.call("carry", column, null)
	return sign
