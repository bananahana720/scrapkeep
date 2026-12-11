extends Control

const EventKinds := preload("res://src/core/event_kinds.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Icons := preload("res://src/ui/icons.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")


const ICON := 26.0
const BAR_H := 12.0
const FONT := UiTokens.LABEL
const GAP := 8.0
const PULSE_HZ := 1.0
const TICKS := 4
const LOSS_HOLD := 0.35
const LOSS_DRAIN := 0.45
const CAPTION_FONT := UiTokens.CAPTION
const CAPTION_LINE := 16.0
const WELD_INSET := 3.0
const PLATE_PAD_X := 10.0
const PLATE_PAD_Y := 10.0

var icon_id := ""
var color := Color.WHITE
var fraction := -1.0
var label := ""
var bar_width := 0.0
var ticks := false
var caption := ""
var warn := false
var warn_color := Color.WHITE
var cap := 1.0
var cap_edge := UiTokens.LINE
var _clock := 0.0
var _lost_from := -1.0
var _lost_left := 0.0


func _init(icon := "", width_of_bar := 0.0, quarter_ticks := false, word := "") -> void:
	icon_id = icon
	bar_width = width_of_bar
	ticks = quarter_ticks
	caption = word if width_of_bar > 0.0 else ""
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = extent()
	size = custom_minimum_size


func set_reading(value: float, tint: Color, text := "", warning := false, warning_color := Color.WHITE) -> void:
	if value == fraction and tint == color and text == label and warning == warn and warning_color == warn_color:
		return
	if bar_width > 0.0 and fraction >= 0.0 and value >= 0.0 and value < fraction:
		_lost_from = lost_edge()
		_lost_left = LOSS_HOLD + LOSS_DRAIN
	fraction = value
	color = tint
	label = text
	warn = warning
	warn_color = warning_color
	custom_minimum_size = extent()
	size = custom_minimum_size
	queue_redraw()


func set_cap(share: float, edge := UiTokens.LINE) -> void:
	share = clampf(share, 0.0, 1.0)
	if share == cap and edge == cap_edge:
		return
	cap = share
	cap_edge = edge
	queue_redraw()


func extent() -> Vector2:
	var w := PLATE_PAD_X * 2.0 + ICON + GAP
	if label != "":
		w += UiDraw.width(label, FONT, true) + GAP
	if bar_width > 0.0:
		w += bar_width
	return Vector2(w, PLATE_PAD_Y * 2.0 + ICON + (CAPTION_LINE if caption != "" else 0.0))


func bar_mid() -> float:
	return PLATE_PAD_Y + ICON * 0.5


func clear() -> void:
	fraction = -1.0
	_lost_from = -1.0
	_lost_left = 0.0
	queue_redraw()


func lost_edge() -> float:
	if _lost_left <= 0.0 or _lost_from <= fraction:
		return fraction
	return lerpf(fraction, _lost_from, clampf(_lost_left / LOSS_DRAIN, 0.0, 1.0))


func drawn_words() -> PackedStringArray:
	var words := PackedStringArray()
	if label != "":
		words.append(label)
	if caption != "" and fraction >= 0.0:
		words.append(caption)
	return words


func word_colors() -> Array[Color]:
	return [color]


var _gauge_accum := 0.0


func _process(delta: float) -> void:
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	if root != null and bool(root.get_meta("horde_active", false)) and delta > 0.0:
		_gauge_accum += delta
		if _gauge_accum < 0.032:
			return
		delta = _gauge_accum
		_gauge_accum = 0.0
	else:
		_gauge_accum = 0.0
	_clock += delta
	var draining := _lost_left > 0.0
	_lost_left = maxf(0.0, _lost_left - delta)
	if warn or draining:
		queue_redraw()


func _draw() -> void:
	var fleet_fill := UiTokens.hand_fill(UiTokens.Hand.FLEET)
	var ink := UiTokens.lift_contrast(color, fleet_fill, 4.5)
	var warn_ink := UiTokens.lift_contrast(warn_color, fleet_fill, 4.5)
	var beat := 0.5 + 0.5 * cos(_clock * TAU * PULSE_HZ) if warn else 0.0
	var accent := Color(warn_ink, 0.45 + 0.55 * beat) if warn else Color(0.0, 0.0, 0.0, 0.0)
	UiDraw.hand_plate(self, Rect2(Vector2.ZERO, size), UiTokens.Hand.FLEET, 1.0, accent)
	var mid := bar_mid()
	var icon_rect := Rect2(Vector2(PLATE_PAD_X, mid - ICON * 0.5), Vector2(ICON, ICON))
	UiDraw.badge_circle(self, icon_rect.get_center(), ICON * 0.5 + 1.0, fleet_fill.darkened(0.35),
		warn_ink if warn else UiTokens.hand_edge(UiTokens.Hand.FLEET))
	UiDraw.icon(self, Icons.texture(icon_id), icon_rect.grow(-3.0), Icons.tint(icon_id, ink))
	var x := PLATE_PAD_X + ICON + GAP
	if label != "":
		x += UiDraw.text(self, x, mid, label, FONT, ink, true) + GAP
	if bar_width <= 0.0 or fraction < 0.0:
		return
	var bar := Rect2(Vector2(x, mid - BAR_H * 0.5), Vector2(bar_width, BAR_H))
	UiDraw.bar(self, bar, fraction, ink, TICKS if ticks else 0)
	if caption != "":
		UiDraw.text(self, bar.position.x, PLATE_PAD_Y + ICON + CAPTION_LINE * 0.42, caption, CAPTION_FONT, ink)
	var lost := lost_edge() - fraction
	if lost > 0.0:
		draw_rect(Rect2(bar.position + Vector2(bar.size.x * fraction, 0.0), Vector2(bar.size.x * lost, BAR_H)), EventKinds.color("player_hit"))
	if cap < 1.0:
		_draw_weld(bar)
	if warn:
		draw_rect(bar.grow(2.5), Color(warn_ink, 0.4 + 0.6 * beat), false, 2.5)


func _draw_weld(bar: Rect2) -> void:
	var at := bar.position.x + bar.size.x * cap
	var plate := Rect2(Vector2(at, bar.position.y), Vector2(bar.end.x - at, BAR_H))
	draw_rect(plate, UiTokens.INK)
	draw_rect(plate, cap_edge, false, 1.5)
	var mark := weld_mark(plate)
	if mark.size.x > 0.0:
		draw_line(mark.position, mark.end, UiTokens.TEXT, 2.0)
		draw_line(Vector2(mark.position.x, mark.end.y), Vector2(mark.end.x, mark.position.y), UiTokens.TEXT, 2.0)
	var reach := 3.0
	draw_rect(Rect2(Vector2(at - 2.0, bar.position.y - reach), Vector2(4.0, BAR_H + reach * 2.0)), UiTokens.ACCENT)


static func weld_mark(plate: Rect2) -> Rect2:
	var side := plate.size.y - WELD_INSET * 2.0
	if side <= 0.0 or plate.size.x < side + WELD_INSET * 2.0:
		return Rect2()
	return Rect2(plate.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
