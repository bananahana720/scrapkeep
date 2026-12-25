extends Control

const Keycap := preload("res://src/ui/keycap.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")


const CAP_H := 24.0
const FONT := UiTokens.BODY
const GAP := float(UiTokens.GAP_S)
const RING_R := 11.0
const RING_WIDTH := 4.0

var parts: Array = []
# A hint for something that is held shows a ring in front of its words, filled by this much; below 0 it has none.
var filled := -1.0:
	set(value):
		if value == filled:
			return
		filled = value
		queue_redraw()


func setup(rows: Array) -> void:
	parts = rows
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(_width(), CAP_H + 8.0)
	queue_redraw()


func text() -> String:
	var said := PackedStringArray()
	for part in parts:
		said.append(String(part["say"]))
	return " ".join(said)


func _width() -> float:
	var total := 0.0
	for part in parts:
		total += _part_width(part) + GAP
	if filled >= 0.0:
		total += RING_R * 2.0 + GAP
	return maxf(0.0, total - GAP)


func _part_width(part: Dictionary) -> float:
	if part.has("cap"):
		return Keycap.size_of(String(part["cap"]), CAP_H).x
	return UiFonts.width(String(part["say"]), FONT)


func _draw() -> void:
	var x := (size.x - _width()) * 0.5
	var mid := size.y * 0.5
	var font := UiFonts.bold()
	if filled >= 0.0:
		var centre := Vector2(x + RING_R, mid)
		draw_arc(centre, RING_R - RING_WIDTH * 0.5, 0.0, TAU, 32, Color(Palette.SAND, 0.4), RING_WIDTH * 0.5, true)
		if filled > 0.0:
			draw_arc(centre, RING_R - RING_WIDTH * 0.5, -PI * 0.5, -PI * 0.5 + TAU * filled, 32, Palette.AMBER, RING_WIDTH, true)
		x += RING_R * 2.0 + GAP
	for part in parts:
		var w := _part_width(part)
		if part.has("cap"):
			Keycap.draw(self, Vector2(x + w * 0.5, mid), String(part["cap"]), Palette.SAND, CAP_H)
		else:
			var baseline := mid + (font.get_ascent(FONT) - font.get_descent(FONT)) * 0.5
			draw_string(font, Vector2(x, baseline), String(part["say"]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, Palette.SAND)
		x += w + GAP
