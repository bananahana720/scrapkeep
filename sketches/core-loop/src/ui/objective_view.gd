extends Control

const Icons := preload("res://src/ui/icons.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")


const ICON := 34.0
const FONT := UiTokens.LABEL
const GAP := 10.0
const SIDE := 14.0
const DETOUR_ICON := 28.0
const DETOUR_FONT := 20
const DETOUR_GAP := 4.0
const INSET := 20.0
const MAIN_HEIGHT := 44.0
const COMPACT_HEIGHT := 38.0
const DETOUR_HEIGHT := 38.0
const DISTANCE_INK := Color("ffdb91")

var icon_id := ""
var words := ""
var color := Color.WHITE
var progress := -1.0
var metres := -1
var done := ""
var step := 0
var detour_icon := ""
var detour_words := ""
var detour_color := Color.WHITE
var detour_metres := -1
var detour_done := ""
# The lamp in the world says where. The words say what, once, when it changes.
const SAY_S := 4.0
const FADE_S := 0.5
var _left := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_objective(icon: String, text: String, tint: Color, broken := -1.0, distance := -1, finished := "", live := 0) -> void:
	if icon == icon_id and text == words and tint == color and broken == progress and distance == metres and finished == done and live == step:
		return
	if text != words or finished != done or live != step:
		say()
	done = finished
	step = live
	icon_id = icon
	words = text
	color = tint
	progress = broken
	metres = distance
	custom_minimum_size = extent()
	queue_redraw()


func set_detour(icon: String, text: String, tint: Color, distance := -1, finished := "") -> void:
	if icon == detour_icon and text == detour_words and tint == detour_color and distance == detour_metres and finished == detour_done:
		return
	detour_done = finished
	detour_icon = icon
	detour_words = text
	detour_color = tint
	detour_metres = distance
	custom_minimum_size = extent()
	queue_redraw()


func say() -> void:
	_left = SAY_S + FADE_S
	modulate.a = 1.0


func saying() -> bool:
	return _left > 0.0


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left = maxf(0.0, _left - delta)
	modulate.a = clampf(_left / FADE_S, 0.0, 1.0)


func extent() -> Vector2:
	var length := UiDraw.width(line(), FONT)
	var height := COMPACT_HEIGHT
	if _detour_shown():
		length = maxf(length, INSET + DETOUR_ICON + GAP + UiDraw.width(detour_words, DETOUR_FONT))
		height = MAIN_HEIGHT + DETOUR_GAP + DETOUR_HEIGHT
	return Vector2(length + _distance_column() + 2.0 * SIDE, height)


func row_rects() -> Array[Rect2]:
	var box := extent()
	var left := (size.x - box.x) * 0.5
	var out: Array[Rect2] = [Rect2(left, 0, box.x, MAIN_HEIGHT if _detour_shown() else COMPACT_HEIGHT)]
	if _detour_shown():
		out.append(Rect2(left + INSET, MAIN_HEIGHT + DETOUR_GAP, box.x - INSET, DETOUR_HEIGHT))
	return out


func distance_text() -> String:
	return _metres_text(metres)


static func _metres_text(m: int) -> String:
	return "%dm" % m if m >= 0 else ""


func _detour_shown() -> bool:
	return false


func _distance_column() -> float:
	var farthest := maxi(metres, detour_metres if _detour_shown() else -1)
	# Reserve three digits through the 100m crossing so neither line shifts.
	return 2.0 * GAP + UiDraw.width(_metres_text(maxi(farthest, 100)), FONT, true) if farthest >= 0 else 0.0


# Only the step that counts now: what is done, and what comes after, would be two lines to read.
func line() -> String:
	var steps := words.split(", ")
	var now := steps[clampi(step, 0, steps.size() - 1)].trim_prefix("then ")
	return now.left(1).to_upper() + now.substr(1)


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	if words != "":
		out.append(line())
	if _detour_shown():
		out.append(detour_words)
		if detour_metres >= 0:
			out.append(_metres_text(detour_metres))
	return out


func word_colors() -> Array[Color]:
	if words == "":
		return []
	var out: Array[Color] = [Palette.LEDGER_CREAM]
	if _detour_shown():
		out.append(_detour_text())
	if metres >= 0 or (_detour_shown() and detour_metres >= 0):
		out.append(DISTANCE_INK)
	return out


func _draw() -> void:
	if words == "":
		return
	var plate := row_rects()[0]
	UiDraw.text(self, plate.get_center().x - UiDraw.width(line(), FONT) * 0.5, plate.get_center().y, line(), FONT, Palette.LEDGER_CREAM)


func _draw_distance(plate: Rect2, value: String, px: int) -> void:
	var end := plate.end.x - SIDE
	var mid := plate.get_center().y
	var tab := Vector2(end - _distance_column() + GAP, mid)
	draw_line(tab + Vector2.UP * 10, tab + Vector2.DOWN * 10, Palette.COPPER, 1.5)
	UiDraw.text(self, end - UiDraw.width(value, px, true), mid, value, px, DISTANCE_INK, true)


func detour_ink() -> Color:
	return Color(detour_color, detour_color.a * UiTokens.QUIET_ALPHA)


func _detour_text() -> Color:
	return Palette.LEDGER_CREAM.lerp(detour_color, 0.34)


func _draw_detour(plate: Rect2) -> void:
	var mid := plate.get_center().y
	var left := plate.position.x
	var x := left + SIDE
	var badge := Vector2(x + DETOUR_ICON * 0.5, mid)
	var tab := PackedVector2Array([Vector2(left + 17, plate.position.y), Vector2(plate.end.x - 7, plate.position.y),
		Vector2(plate.end.x, mid), Vector2(plate.end.x - 7, plate.end.y), Vector2(left + 17, plate.end.y), Vector2(left, mid)])
	draw_colored_polygon(tab, UiTokens.hand_fill(UiTokens.Hand.OLD_WORKS))
	tab.append(tab[0])
	draw_polyline(tab, UiDraw.OUTLINE, 3.0, true)
	draw_polyline(tab, UiTokens.hand_edge(UiTokens.Hand.OLD_WORKS), 1.5, true)
	var diamond := PackedVector2Array([badge + Vector2.UP * 16, badge + Vector2.RIGHT * 16,
		badge + Vector2.DOWN * 16, badge + Vector2.LEFT * 16, badge + Vector2.UP * 16])
	draw_colored_polygon(diamond, Color("0b151d"))
	draw_polyline(diamond, detour_ink(), 2.0, true)
	var icon_rect := Rect2(badge - Vector2.ONE * 10, Vector2.ONE * 20)
	if detour_done != "":
		_draw_done(icon_rect.grow(3.0), detour_done, detour_color)
	else:
		UiDraw.icon(self, Icons.texture(detour_icon), icon_rect, Icons.tint(detour_icon, detour_color))
	UiDraw.text(self, x + DETOUR_ICON + GAP, mid, detour_words, DETOUR_FONT, _detour_text())
	if detour_metres >= 0:
		_draw_distance(plate, _metres_text(detour_metres), DETOUR_FONT)


func _draw_done(rect: Rect2, kind: String, ink: Color) -> void:
	var c := rect.get_center()
	var r := rect.size.x * 0.3
	var strokes: Array = [PackedVector2Array([c + Vector2(-r, 0.0), c + Vector2(-r * 0.3, r * 0.7), c + Vector2(r, -r * 0.7)])]
	if kind == "lost":
		strokes = [PackedVector2Array([c + Vector2(-r, -r), c + Vector2(r, r)]), PackedVector2Array([c + Vector2(-r, r), c + Vector2(r, -r)])]
	for stroke in strokes:
		draw_polyline(stroke, UiDraw.OUTLINE, rect.size.x * 8.0 / ICON)
	for stroke in strokes:
		draw_polyline(stroke, ink, rect.size.x * 4.0 / ICON)
