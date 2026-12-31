extends Control

# One line of the departures board in Camp: where the next shift goes, and what can be done about it, on split
# flaps that fall whenever one of them changes. It lies over a button of the page, which keeps its words for
# readers and takes the press.

const Makers := preload("res://src/ui/makers.gd")
const Flaps := preload("res://src/ui/flaps.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")

const WHERE_CELLS := 21
const STATE_CELLS := 8
const PICTURE := 84.0
const LAMP_PX := 28.0
const EDGE := 14.0
const FLAP_H := 54.0
const LETTER := 38

var host: Button
var open := true
var _where := Flaps.new(WHERE_CELLS)
var _state := Flaps.new(STATE_CELLS)
var _detail := ""
var _picture: Texture2D
var _lit := false


static func on(button: Button) -> Control:
	var row: Control = button.get_node_or_null("Departure")
	if row == null:
		var made := new()
		made.host = button
		row = made
		row.name = "Departure"
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.set_anchors_preset(PRESET_FULL_RECT)
		var plain := StyleBoxEmpty.new()
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(state, plain)
		for word: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_disabled_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(word, Color.TRANSPARENT)
		for word: String in ["icon_normal_color", "icon_hover_color", "icon_focus_color", "icon_pressed_color", "icon_disabled_color"]:
			button.add_theme_color_override(word, Color.TRANSPARENT)
		button.add_child(row)
	return row


func announce(where: String, state: String, detail: String, picture: Texture2D, is_open: bool) -> void:
	_where.put(where.to_upper())
	_state.put(state.to_upper())
	_detail = detail
	_picture = picture
	open = is_open
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var lit := host.has_focus() or (host.is_hovered() and not host.disabled)
	var moved := lit != _lit
	_lit = lit
	moved = _where.step(delta) or moved
	moved = _state.step(delta) or moved
	if moved:
		queue_redraw()


func _draw() -> void:
	var light := 1.18 if _lit else (0.98 if open else 0.66)
	var body := Rect2(Vector2.ZERO, size)
	Makers.draw(self, "well", body, Color(light, light, light))
	if _picture != null:
		draw_texture_rect(_picture, Rect2(EDGE, (size.y - PICTURE) * 0.5, PICTURE, PICTURE), false, Color(light, light, light, 1.0 if open else 0.55))
	var left := EDGE * 2.0 + PICTURE
	var cell := (size.x - left - EDGE * 2.0) / float(WHERE_CELLS + STATE_CELLS)
	_where.draw(self, Rect2(left, EDGE, cell * WHERE_CELLS, FLAP_H), LETTER, light)
	_state.draw(self, Rect2(left + cell * WHERE_CELLS + EDGE, EDGE, cell * STATE_CELLS, FLAP_H), LETTER, light,
		Makers.LAMP if open else Makers.FLAP_INK)
	var font := UiFonts.bold()
	var y := EDGE + FLAP_H + 24.0
	for line in _detail.split("\n"):
		draw_string(font, Vector2(left + 2.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, size.x - left - EDGE, Makers.CAPTION, Color(Makers.FLAP_INK, 1.0 if open else 0.72))
		y += 23.0
	_draw_lamp(Vector2(size.x - EDGE * 2.0 - LAMP_PX * 0.5, (EDGE + FLAP_H + size.y) * 0.5), light)
	if _lit:
		Makers.draw_focus(self, body.grow(-3.0), 7.0)


# A lamp burns under the word of a row that can be taken; a closed row has an empty socket.
func _draw_lamp(at: Vector2, light: float) -> void:
	if not open:
		draw_circle(at, LAMP_PX * 0.32, Color(0.0, 0.0, 0.0, 0.55))
		draw_arc(at, LAMP_PX * 0.32, 0.0, TAU, 24, Color(Makers.FLAP_INK, 0.35), 2.0, true)
		return
	for i in 4:
		draw_circle(at, LAMP_PX * (0.6 + 0.22 * i), Color(Makers.LAMP, 0.09))
	Makers.draw(self, "lamp", Rect2(at - Vector2.ONE * LAMP_PX * 0.5, Vector2.ONE * LAMP_PX), Color(light, light, light))
