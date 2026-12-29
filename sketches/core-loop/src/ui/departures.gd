extends Control

# One line of the departures board in Camp: where the next shift goes, and what can be done about it, on split
# flaps that fall whenever one of them changes. It lies over a button of the page, which keeps its words for
# readers and takes the press.

const Makers := preload("res://src/ui/makers.gd")
const Flaps := preload("res://src/ui/flaps.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const WHERE_CELLS := 21
const STATE_CELLS := 8
const PICTURE := 72.0
const EDGE := 14.0
const FLAP_H := 54.0
const LETTER := 38
const FOOT := 72.0
const SLIP_W := 330.0
const SHUT_FOOT := 44.0

var host: Button
var open := true
var _where := Flaps.new(WHERE_CELLS)
var _state := Flaps.new(STATE_CELLS)
var _detail := ""
var _pays := ""
var _picture: Texture2D
var _lit := false


static func on(button: Button) -> Control:
	var row: Control = button.get_node_or_null("Departure")
	if row == null:
		row = new()
		row.name = "Departure"
		row.host = button
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.set_anchors_preset(PRESET_FULL_RECT)
		var plain := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(state, plain)
		for word in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_disabled_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(word, Color.TRANSPARENT)
		for word in ["icon_normal_color", "icon_hover_color", "icon_focus_color", "icon_pressed_color", "icon_disabled_color"]:
			button.add_theme_color_override(word, Color.TRANSPARENT)
		button.add_child(row)
	return row


# `pays` goes on a slip under the state; a line that is not open yet has none and stands lower.
func announce(where: String, state: String, detail: String, pays: String, picture: Texture2D, is_open: bool) -> void:
	_where.put(where.to_upper())
	_state.put(state.to_upper())
	_detail = detail
	_pays = pays if is_open else ""
	host.custom_minimum_size.y = EDGE + FLAP_H + (FOOT if is_open else SHUT_FOOT)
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
	var slip := Rect2(left + cell * WHERE_CELLS + EDGE - SLIP_W + cell * STATE_CELLS, EDGE + FLAP_H + 8.0, SLIP_W, FOOT - 18.0)
	if _pays != "":
		Makers.draw(self, "note", slip, Color(light, light, light))
		draw_string(font, slip.position + Vector2(14.0, 19.0), "PAYS", HORIZONTAL_ALIGNMENT_LEFT, -1, Makers.CAPTION, Makers.PRINT_SOFT)
		draw_string(font, slip.position + Vector2(14.0, 40.0), _pays, HORIZONTAL_ALIGNMENT_LEFT, SLIP_W - 28.0, UiTokens.LABEL, Makers.PRINT)
	var y := EDGE + FLAP_H + 24.0
	for line in _detail.split("\n"):
		draw_string(font, Vector2(left + 2.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, (slip.position.x if _pays != "" else size.x) - left - EDGE, Makers.CAPTION, Color(Makers.FLAP_INK, 1.0 if open else 0.72))
		y += 23.0
	if _lit:
		Makers.draw_focus(self, body.grow(-3.0), 7.0)
