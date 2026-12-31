extends Control

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")


# The one line that says what to do. Where it is shows in the world, and so do the side places.
const FONT := UiTokens.LABEL
const SIDE := 14.0
const HEIGHT := 38.0

var icon_id := ""
var words := ""
var color := Color.WHITE
var progress := -1.0
var metres := -1
var done := ""
var step := 0
# The lamp in the world says where. The words say what, once, when it changes.
const SAY_S := 4.0
const FADE_S := 0.5
var _left := 0.0
# While this holds, a line taken away and given back unchanged is no news: it goes on where it was and is not read twice.
var remembers := false:
	set(on):
		if remembers and not on:
			_last = [words, done, step]
		remembers = on
var _last := []
# While nobody can see the line, on a ride or behind a card, its time does not run out.
var unseen := false
# While something else on the screen could be taken for the goal, the line stays, and is read once more after it.
var stays := false:
	set(on):
		if on == stays:
			return
		stays = on
		say()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_objective(icon: String, text: String, tint: Color, broken := -1.0, distance := -1, finished := "", live := 0) -> void:
	if icon == icon_id and text == words and tint == color and broken == progress and distance == metres and finished == done and live == step:
		return
	var asked := [text, finished, live]
	if text != "" or not remembers:
		if asked != _last:
			say()
		_last = asked
	done = finished
	step = live
	icon_id = icon
	words = text
	color = tint
	progress = broken
	metres = distance
	custom_minimum_size = extent()
	queue_redraw()


func say() -> void:
	_left = SAY_S + FADE_S
	modulate.a = 1.0


# Whatever comes next is new, the same words too.
func forget() -> void:
	_last = []


func saying() -> bool:
	return _left > 0.0


func _process(delta: float) -> void:
	if _left <= 0.0 or unseen or words == "" and remembers or not is_visible_in_tree():
		return
	_left = maxf(0.0, _left - delta)
	_show()


func _show() -> void:
	modulate.a = 1.0 if stays else clampf(_left / FADE_S, 0.0, 1.0)


func extent() -> Vector2:
	return Vector2(UiDraw.width(line(), FONT) + 2.0 * SIDE, HEIGHT)


# Only the step that counts now: what is done, and what comes after, would be two lines to read.
func line() -> String:
	if step < 0:
		return words
	var steps := words.split(", ")
	var now := steps[clampi(step, 0, steps.size() - 1)].trim_prefix("then ")
	return now.left(1).to_upper() + now.substr(1)


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	if words != "":
		out.append(line())
	return out


func word_colors() -> Array[Color]:
	var out: Array[Color] = []
	if words != "":
		out.append(Palette.LEDGER_CREAM)
	return out


func _draw() -> void:
	if words != "":
		UiDraw.steel_plate(self, Rect2(Vector2.ZERO, extent()))
		UiDraw.text(self, SIDE, HEIGHT * 0.5, line(), FONT, Palette.LEDGER_CREAM)
