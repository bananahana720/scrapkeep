extends Control

const Icons := preload("res://src/ui/icons.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")


const ICON := 30.0
const FONT := UiTokens.BODY
const GAP := 12.0
const PLATE_PAD := 4.0
const PLATE_SIDE := 20.0
const PAST_STEP_MIX := 0.75
const DETOUR_ICON := 24.0
const DETOUR_GAP := float(UiTokens.GAP_S)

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


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_objective(icon: String, text: String, tint: Color, broken := -1.0, distance := -1, finished := "", live := 0) -> void:
	if icon == icon_id and text == words and tint == color and broken == progress and distance == metres and finished == done and live == step:
		return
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


func extent() -> Vector2:
	if not _detour_shown():
		return Vector2(_row_width() + PLATE_SIDE * 2.0, ICON + PLATE_PAD * 2.0)
	return Vector2(maxf(_row_width(), _detour_width()) + PLATE_SIDE * 2.0, ICON + PLATE_PAD * 2.0 + DETOUR_GAP + DETOUR_ICON)


func distance_text() -> String:
	return _metres_text(metres)


static func _metres_text(m: int) -> String:
	return "%dm" % m if m >= 0 else ""


func _row_width() -> float:
	var w := ICON + GAP + UiDraw.width(words, FONT)
	if metres >= 0:
		w += GAP + UiDraw.width(distance_text(), FONT, true)
	return w


func _detour_shown() -> bool:
	return words != "" and detour_words != ""


func _detour_width() -> float:
	var w := DETOUR_ICON + GAP + UiDraw.width(detour_words, FONT)
	if detour_metres >= 0:
		w += GAP + UiDraw.width(_metres_text(detour_metres), FONT, true)
	return w


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	if words != "":
		out.append(words)
		if metres >= 0:
			out.append(distance_text())
	if _detour_shown():
		out.append(detour_words)
		if detour_metres >= 0:
			out.append(_metres_text(detour_metres))
	return out


static func past_step_ink(tint: Color) -> Color:
	return Color(tint.lerp(Palette.STEEL, PAST_STEP_MIX), 1.0)


func word_colors() -> Array[Color]:
	if words == "":
		return []
	var out: Array[Color] = [color]
	if step > 0:
		var past := past_step_ink(color)
		if not out.any(func(c: Color): return c.is_equal_approx(past)):
			out.append(past)
	if _detour_shown():
		var q := detour_ink()
		var blended := Color(UiTokens.INK.lerp(q, q.a), 1.0)
		if not out.any(func(c: Color): return c.is_equal_approx(blended)):
			out.append(blended)
	return out


func _draw() -> void:
	if words == "":
		return
	var works_fill := UiTokens.hand_fill(UiTokens.Hand.OLD_WORKS)
	var works_edge := UiTokens.hand_edge(UiTokens.Hand.OLD_WORKS)
	var main_ink := UiTokens.lift_contrast(color, works_fill, 4.5, UiTokens.hand_ink(UiTokens.Hand.OLD_WORKS))
	var box := extent()
	var plate_w := box.x
	var plate := Rect2(Vector2((size.x - plate_w) * 0.5, 0.0), Vector2(plate_w, box.y))
	UiDraw.hand_plate(self, plate, UiTokens.Hand.OLD_WORKS)
	var oy := PLATE_PAD
	if _detour_shown():
		var rule_y := oy + ICON + DETOUR_GAP * 0.5
		draw_line(Vector2(plate.position.x + PLATE_SIDE, rule_y), Vector2(plate.end.x - PLATE_SIDE, rule_y), Color(works_edge, 0.45), 1.0)
		_draw_detour(oy + ICON + DETOUR_GAP)
	var x := (size.x - _row_width()) * 0.5
	var mid := oy + ICON * 0.5
	var icon_rect := Rect2(Vector2(x, oy), Vector2(ICON, ICON))
	UiDraw.badge_circle(self, icon_rect.get_center(), 12.0, works_fill.darkened(0.25), works_edge)
	if done != "":
		_draw_done(icon_rect.grow(-2.5), done, main_ink)
	else:
		UiDraw.icon(self, Icons.texture(icon_id), icon_rect.grow(-5.5), Icons.tint(icon_id, main_ink))
	if progress >= 0.0:
		draw_arc(icon_rect.get_center(), 13.5, 0.0, TAU, 32, UiDraw.OUTLINE, 4.6, true)
		draw_arc(icon_rect.get_center(), 13.5, 0.0, TAU, 32, Color(main_ink, 0.25), 2.5, true)
		if progress > 0.0:
			draw_arc(icon_rect.get_center(), 13.5, -PI * 0.5, -PI * 0.5 + TAU * clampf(progress, 0.0, 1.0), 32, main_ink, 2.8, true)
	x += ICON + GAP
	var parts := words.split(", ")
	for i in parts.size():
		x += UiDraw.text(self, x, mid, parts[i] + (", " if i < parts.size() - 1 else ""), FONT, past_step_ink(main_ink) if i < step else main_ink)
	x += GAP
	if metres >= 0:
		UiDraw.text(self, x, mid, distance_text(), FONT, main_ink, true)


func detour_ink() -> Color:
	return Color(detour_color, detour_color.a * UiTokens.QUIET_ALPHA)


func _draw_detour(top: float) -> void:
	var quiet := detour_ink()
	var x := (size.x - _detour_width()) * 0.5
	var mid := top + DETOUR_ICON * 0.5
	var icon_rect := Rect2(Vector2(x, top), Vector2(DETOUR_ICON, DETOUR_ICON))
	if detour_done != "":
		_draw_done(icon_rect, detour_done, quiet)
	else:
		draw_texture_rect(Icons.texture(detour_icon), icon_rect.grow(-3.0), false, Icons.tint(detour_icon, quiet))
	x += DETOUR_ICON + GAP
	x += UiDraw.text(self, x, mid, detour_words, FONT, quiet)
	if detour_metres >= 0:
		UiDraw.text(self, x + GAP, mid, _metres_text(detour_metres), FONT, quiet, true)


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
