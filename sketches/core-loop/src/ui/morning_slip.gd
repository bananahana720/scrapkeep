extends CanvasLayer

# What the morning card said, on a small slip at the right edge while the new run already rolls: the line, what
# went with the old run and what stayed. It lies under the hud, so every sign draws over it.

const Paper := preload("res://src/ui/morning_card.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")

const LAYER := 0
# Seconds of play, not of a pause.
const READ_S := 10.0
const FADE_S := 0.4
const WIDE := 330.0
const PAD := 18.0
const LINE_SIZE := 26
const LEAD := 32.0
# From the top right corner, in the 1600 by 900 of Paper.frame.
const CORNER := Vector2(28.0, 150.0)
const KEY_H := 22.0

var said := {}
var left := 0.0
var _slip: Control
var _rows := PackedStringArray()


func _init() -> void:
	name = "MorningSlip"
	layer = LAYER
	visible = false
	_slip = Control.new()
	_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slip.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slip.draw.connect(_draw_slip)
	add_child(_slip)


# `words` as Paper.draw_ledger takes it, with the `line` over it.
func open(words: Dictionary) -> void:
	said = words
	left = READ_S
	_rows = Paper.wrapped(words.get("line", ""), WIDE - PAD * 2.0, LINE_SIZE)
	_slip.modulate.a = 1.0
	_slip.queue_redraw()


func close() -> void:
	left = 0.0
	visible = false


# `shown` is false while something else has the screen.
func step(delta: float, shown: bool) -> void:
	if shown:
		left = maxf(0.0, left - delta)
	visible = shown and left > 0.0
	_slip.modulate.a = minf(1.0, left / FADE_S)


func box() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(WIDE, PAD * 2.0 + LEAD * _rows.size() + Paper.ledger_height(said)))


func _draw_slip() -> void:
	var screen := _slip.size
	var fit := Paper.frame(screen).get_scale().x
	var paper := box()
	_slip.draw_set_transform(Vector2(screen.x - (CORNER.x + paper.size.x) * fit, CORNER.y * fit), Paper.TILT, Vector2.ONE * fit)
	Paper.draw_paper(_slip, paper)
	for i in _rows.size():
		_slip.draw_string(UiFonts.handwriting(), Vector2(PAD, PAD + LEAD * (i + 0.75)), _rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, LINE_SIZE, Paper.PENCIL)
	Paper.draw_ledger(_slip, Vector2(PAD, PAD + LEAD * _rows.size()), said)
	var key := Glyphs.notes()
	Keycap.draw(_slip, Vector2(paper.end.x - Keycap.size_of(key, KEY_H).x * 0.5 - 8.0, paper.end.y), key, Palette.SAND, KEY_H)
	_slip.draw_set_transform_matrix(Transform2D.IDENTITY)
