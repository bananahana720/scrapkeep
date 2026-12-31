extends "res://src/ui/choice_button.gd"


const NONE := -1
const OFF := 0
const ON := 1
const PIP_R := 9.0
const LABEL_H := 28.0
const SWITCH := Vector2(44.0, 24.0)
const CHEVRON := 7.0
const CHEVRON_W := 44.0

var words := ""
var value := ""
var pip := NONE
var stacked := false
var _lower := false


func _init(action_id := "", key_id := "", row_words := "") -> void:
	super(action_id, key_id, row_words)
	words = row_words


func stack() -> void:
	stacked = true
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_theme_font_size_override("font_size", UiTokens.BODY)
	custom_minimum_size.y = LABEL_H + UiTokens.TARGET
	_plates()
	if _backing != null:
		_backing.sync()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_lower = chevron_rect(-1).has_point(click.position)
		elif not Rect2(Vector2.ZERO, size).has_point(click.position):
			_lower = false


# True once after a click on the left chevron: the row goes down a step instead of up.
func take_lower() -> bool:
	var was := _lower
	_lower = false
	return was


func chevron_rect(direction: int) -> Rect2:
	if not stacked or value == "" or disabled:
		return Rect2()
	var field := field_rect()
	var right := field.end.x - _inset() + CHEVRON
	return Rect2(right - CHEVRON_W * (2.0 if direction < 0 else 1.0), field.position.y, CHEVRON_W, field.size.y)


func _inset() -> float:
	return float(UiTokens.GAP_XXL) + 4.0 if hand == UiTokens.Hand.ROGUE else float(UiTokens.GAP_XL)


func plate_rect() -> Rect2:
	return field_rect()


func field_rect() -> Rect2:
	if not stacked:
		return Rect2(Vector2.ZERO, size)
	return Rect2(0.0, LABEL_H, size.x, size.y - LABEL_H)


func _plates() -> void:
	if stacked:
		for pair in [["normal", _edge(), 0, false],
				["hover", UiTokens.TEXT if _edge() == UiTokens.LINE else _edge(), 0, false],
				["pressed", UiTokens.ACCENT, 0, false],
				["focus", UiTokens.TEXT, 0, false],
				["disabled", UiTokens.disabled(UiTokens.LINE), 0, false]]:
			var box := UiTokens.plate(pair[1], pair[2], pair[3])
			box.border_color = Color.TRANSPARENT
			box.expand_margin_top = -LABEL_H
			box.content_margin_left = 0.0
			box.content_margin_right = 0.0
			box.content_margin_top = 0.0
			box.content_margin_bottom = UiTokens.TARGET
			add_theme_stylebox_override(pair[0], box)
		return
	if key != "":
		super()
		return
	var left := PAD * 1.5
	add_theme_stylebox_override("normal", _transparent_plate(UiTokens.LINE, left))
	add_theme_stylebox_override("hover", _transparent_plate(Palette.SAND, left))
	add_theme_stylebox_override("pressed", _transparent_plate(Palette.AMBER, left))
	add_theme_stylebox_override("focus", _transparent_plate(UiTokens.TEXT, left))
	add_theme_stylebox_override("disabled", _transparent_plate(UiTokens.disabled(UiTokens.LINE), left))


func show_row(row_words: String, shown_value := "", pip_state := NONE) -> void:
	words = row_words
	text = row_words
	value = shown_value
	pip = pip_state
	accessibility_name = row_words
	accessibility_description = value if pip == NONE else ("on" if pip == ON else "off")
	queue_redraw()


func data() -> Dictionary:
	return {"label": words, "value": value, "pip": pip}


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray([words])
	if value != "":
		out.append(value)
	return out


func _draw() -> void:
	if stacked:
		_draw_field()
		return
	if key != "":
		super()
	if pip == NONE and value == "":
		return
	var ink := UiTokens.disabled(UiTokens.TEXT) if disabled else (UiTokens.TEXT if is_hovered() or has_focus() else Palette.SAND)
	var right_pad := float(UiTokens.GAP_XXL) + 4.0 if hand == UiTokens.Hand.ROGUE else PAD * 1.5
	var edge := size.x - right_pad
	if pip != NONE:
		var centre := Vector2(edge - PIP_R, size.y * 0.5)
		if pip == ON:
			draw_circle(centre, PIP_R, ink)
		else:
			draw_arc(centre, PIP_R - 1.5, 0.0, TAU, 24, ink, 3.0)
		if value != "":
			var vfont := UiFonts.bold()
			var vbase := size.y * 0.5 + (vfont.get_ascent(UiTokens.LABEL) - vfont.get_descent(UiTokens.LABEL)) * 0.5
			draw_string(vfont, Vector2(centre.x - PIP_R - 10.0 - UiFonts.width(value, UiTokens.LABEL), vbase), value, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.LABEL, ink)
		return
	var font := UiFonts.bold()
	var baseline := size.y * 0.5 + (font.get_ascent(UiTokens.LABEL) - font.get_descent(UiTokens.LABEL)) * 0.5
	draw_string(font, Vector2(edge - UiFonts.width(value, UiTokens.LABEL), baseline), value, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.LABEL, ink)


func _draw_field() -> void:
	var field := field_rect()
	var mid := field.position.y + field.size.y * 0.5
	var ink := UiTokens.disabled(UiTokens.TEXT) if disabled else UiTokens.TEXT
	var inset := _inset()
	var x := inset
	if pip != NONE:
		var track := Rect2(Vector2(x, mid - SWITCH.y * 0.5), SWITCH)
		var r := SWITCH.y * 0.5
		var on := pip == ON
		_capsule(track, ink if on else Color(UiTokens.INK, 0.0), ink)
		var knob := Vector2(track.end.x - r if on else track.position.x + r, mid)
		draw_circle(knob, r - 5.0, UiTokens.INK if on else ink)
		var sfont := UiFonts.bold()
		var sbase := mid + (sfont.get_ascent(UiTokens.BODY) - sfont.get_descent(UiTokens.BODY)) * 0.5
		draw_string(sfont, Vector2(track.end.x + 12.0, sbase), "On" if on else "Off", HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.BODY, ink)
		return
	if waiting:
		_draw_dots_at(Vector2(x, mid))
		return
	var font := UiFonts.bold()
	var baseline := mid + (font.get_ascent(UiTokens.LABEL) - font.get_descent(UiTokens.LABEL)) * 0.5
	if value != "":
		draw_string(font, Vector2(x, baseline), value, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.LABEL, ink)
	if disabled:
		_padlock(Vector2(field.end.x - inset - 16.0, mid - 9.0), ink)
	elif value != "":
		for direction: int in [-1, 1]:
			_chevron(Vector2(chevron_rect(direction).get_center().x + CHEVRON * 0.5 * direction, mid), direction, ink)


func _capsule(rect: Rect2, fill: Color, edge: Color) -> void:
	var r := rect.size.y * 0.5
	var points := PackedVector2Array()
	for i in 13:
		points.append(Vector2(rect.end.x - r, rect.position.y + r) + Vector2.from_angle(-PI * 0.5 + PI * i / 12.0) * r)
	for i in 13:
		points.append(Vector2(rect.position.x + r, rect.position.y + r) + Vector2.from_angle(PI * 0.5 + PI * i / 12.0) * r)
	if fill.a > 0.0:
		draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, edge, 2.0)


func _chevron(tip: Vector2, direction: int, ink: Color) -> void:
	var back := tip - Vector2(CHEVRON * direction, 0.0)
	draw_polyline(PackedVector2Array([back + Vector2(0.0, -CHEVRON), tip, back + Vector2(0.0, CHEVRON)]), ink, 2.5)


func _padlock(at: Vector2, ink: Color) -> void:
	draw_arc(at + Vector2(8.0, 7.0), 5.0, PI, TAU, 12, ink, 2.5)
	draw_rect(Rect2(at + Vector2(1.0, 7.0), Vector2(14.0, 11.0)), ink)


func _draw_dots_at(at: Vector2) -> void:
	var lit := 3 if _less_motion() else int(_dots * 3.0) % 3 + 1
	for i in 3:
		draw_circle(at + Vector2(6.0 + i * 14.0, 0.0), 4.0, UiTokens.ACCENT if i < lit else UiTokens.disabled(UiTokens.ACCENT))
