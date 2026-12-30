extends Control

# One short line beside the card of the carried item: what its key does, when the item is picked up, and the same again
# with its picture when it is used. Without it the card came and went and nobody learned what had happened.

const Consumables := preload("res://src/build/consumables.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const Palette := preload("res://src/core/palette.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const PICKED_S := 5.0
const USED_S := 3.0
const FADE_S := 0.25
const ROW_H := 40.0
const PAD := 14.0
const ICON := 26.0

var line := ""
var _icon: Texture2D
var _left := 0.0
# What was carried and used when this last looked. -1 before the first look: what a run starts with is no news.
var _held := []
var _uses := -1
var _edge := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


# `uses` counts the items used in this run, `last` is what the last one did.
func step(delta: float, held: Array, uses: int, last: Dictionary) -> void:
	_left = maxf(0.0, _left - delta)
	if _uses >= 0:
		if uses > _uses and not last.is_empty():
			_say(Consumables.said_of(last["id"], last), USED_S, EquipmentMarks.for_id("consumable:" + String(last["id"])))
		elif held.size() > _held.size() or held.size() == _held.size() and held != _held:
			_say(Consumables.said_of(held.back()), PICKED_S, null)
	_uses = uses
	_held = held.duplicate()
	visible = _left > 0.0
	modulate.a = minf(1.0, _left / FADE_S)


func clear() -> void:
	_left = 0.0
	_uses = -1
	visible = false


# `right` is the left edge of the card, `middle` its middle.
func place(right: float, middle: float) -> void:
	_edge = Vector2(right, middle)
	_seat()


func _seat() -> void:
	position = (_edge - Vector2(size.x, size.y * 0.5)).round()


func showing() -> bool:
	return visible


func drawn_words() -> PackedStringArray:
	return line.split(" ") if visible else PackedStringArray()


func word_colors() -> Array[Color]:
	return [Palette.LEDGER_CREAM] if visible else []


func _say(words: String, for_s: float, icon: Texture2D) -> void:
	line = words
	_icon = icon
	_left = for_s
	size = Vector2(UiFonts.width(line, UiTokens.BODY) + PAD * 2.0 + (ICON + 8.0 if icon != null else 0.0), ROW_H)
	_seat()
	queue_redraw()


func _draw() -> void:
	UiDraw.hand_plate(self, Rect2(Vector2.ZERO, size), UiTokens.Hand.FLEET)
	var x := PAD
	if _icon != null:
		UiDraw.icon(self, _icon, Rect2(x, (ROW_H - ICON) * 0.5, ICON, ICON), Color.WHITE)
		x += ICON + 8.0
	var font := UiFonts.bold()
	draw_string(font, Vector2(x, ROW_H * 0.5 + (font.get_ascent(UiTokens.BODY) - font.get_descent(UiTokens.BODY)) * 0.5), line,
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.BODY, Palette.LEDGER_CREAM)
