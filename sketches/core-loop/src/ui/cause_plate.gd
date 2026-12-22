extends Control

# What was just done, as pictures: the two halves of a cause with a plus between them, or the
# one thing that was found.

const Icons := preload("res://src/ui/icons.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const PICTURE := 60.0
const BETWEEN := 34.0
const PLUS := 8.0
const FIRST_S := 0.11
const STEP_S := 0.22
const COME_S := 0.16
const QUIET := UiTokens.STEEL_QUIET

var _art: Array = []
var _marks: Array[String] = []
var _ink := Palette.LEDGER_CREAM
var _age := 0.0


static func ground() -> StyleBoxFlat:
	var box := UiDraw.instrument_plate(UiTokens.STEEL_FILL)
	box.shadow_size = 6
	box.shadow_offset = Vector2(0.0, 3.0)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	box.content_margin_left = 16
	box.content_margin_right = 20
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


# Painted pictures where there are any, else marks by their shape name.
func show_cause(art: Array, marks: Array[String], ink := Palette.LEDGER_CREAM) -> void:
	_art = art
	_marks = marks
	_ink = ink
	_age = 0.0
	var count := maxi(1, _count())
	custom_minimum_size = Vector2(PICTURE * count + BETWEEN * (count - 1), PICTURE)
	queue_redraw()


func step(age: float) -> void:
	_age = age
	queue_redraw()


func _count() -> int:
	return _art.size() if not _art.is_empty() else _marks.size()


func _draw() -> void:
	for i in _count():
		# The first half, then the second: the order in which it happened.
		var there := 1.0 if MotionPrefs.reduced_motion else smoothstep(0.0, COME_S, _age - FIRST_S - i * STEP_S)
		var mid := Vector2(PICTURE * 0.5 + i * (PICTURE + BETWEEN), size.y * 0.5)
		var half := Vector2.ONE * PICTURE * 0.5 * lerpf(1.35, 1.0, there)
		var rect := Rect2(mid - half, half * 2.0)
		if not _art.is_empty():
			draw_texture_rect(_art[i], rect, false, Color(1.0, 1.0, 1.0, there))
		else:
			draw_texture_rect(Icons.shape(_marks[i]), rect, false, Color(_ink, _ink.a * there))
		if i > 0:
			var plus := mid - Vector2((PICTURE + BETWEEN) * 0.5, 0.0)
			for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
				draw_line(plus - axis * PLUS, plus + axis * PLUS, Color(QUIET, there), 3.0, true)
