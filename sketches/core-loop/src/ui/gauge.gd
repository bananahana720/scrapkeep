extends Control

const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Icons := preload("res://src/ui/icons.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")


const VITALS := preload("res://assets/ui/hud_vitals.svg")
const ICON := 42.0
const BAR_H := 30.0
const FONT := UiTokens.HEADING
const ARMOR_FONT := UiTokens.LABEL
const GAP := 2.0
const PULSE_HZ := 1.0
const TICKS := 4
const LOSS_HOLD := 0.35
const LOSS_DRAIN := 0.45
const LOW_HEALTH := 0.25
const CAPTION_FONT := UiTokens.BODY
const WELD_INSET := 3.0
const PLATE_PAD_X := 4.0
const PLATE_PAD_Y := 2.0
const GUTTER := PLATE_PAD_X * 2.0 + ICON + GAP
const HEART := Color("f34846")
const TRACK := Color("181c1c")
const RIM := Color("ac8257")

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
var _health := Vector3.INF
var _preferred_width := 0.0
var _plate := UiDraw.instrument_plate(TRACK, RIM)


func _init(icon := "", width_of_bar := 0.0, quarter_ticks := false, word := "") -> void:
	icon_id = icon
	bar_width = width_of_bar
	_preferred_width = width_of_bar
	ticks = quarter_ticks
	caption = word if width_of_bar > 0.0 else ""
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(GUTTER, PLATE_PAD_Y * 2.0 + ICON)
	size = extent()


func fit_width(room: float) -> void:
	var width := minf(_preferred_width, maxf(0.0, floorf(room - GUTTER)))
	if bar_width == width:
		return
	bar_width = width
	size = extent()
	queue_redraw()


func set_health(current: float, available: float, held: float) -> void:
	var reading := Vector3(current, available, held)
	if reading == _health:
		return
	_health = reading
	# Measure the weld against the whole hull, but only promise HP that can be healed.
	var full := maxf(1.0, available + held)
	var share := clampf(current / full, 0.0, 1.0)
	set_cap(available / full, EventKinds.color("warden_engaged"))
	set_reading(share, Palette.LEDGER_CREAM, "%d/%d" % [ceili(current), ceili(available)],
		share <= LOW_HEALTH, EventKinds.color("player_hit"))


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
	if bar_width <= 0.0:
		size = extent()
	queue_redraw()


func set_cap(share: float, edge := UiTokens.LINE) -> void:
	share = clampf(share, 0.0, 1.0)
	if share == cap and edge == cap_edge:
		return
	cap = share
	cap_edge = edge
	queue_redraw()


func extent() -> Vector2:
	var reading_width := bar_width if bar_width > 0.0 else UiDraw.width(label, FONT, true)
	return Vector2(GUTTER + reading_width, PLATE_PAD_Y * 2.0 + ICON)


func bar_mid() -> float:
	return PLATE_PAD_Y + ICON * 0.5


func clear() -> void:
	_health = Vector3.INF
	fraction = -1.0
	label = ""
	warn = false
	_clock = 0.0
	_gauge_accum = 0.0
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
	if not warn and _lost_left <= 0.0:
		return
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	if root != null and bool(root.get_meta("horde_active", false)) and delta > 0.0:
		_gauge_accum += delta
		if _gauge_accum < 0.032:
			return
		delta = _gauge_accum
	_gauge_accum = 0.0
	_clock += delta
	var draining := _lost_left > 0.0
	_lost_left = maxf(0.0, _lost_left - delta)
	if draining or not UiTokens.reduced_motion:
		queue_redraw()


func _draw() -> void:
	var mid := bar_mid()
	var heart := icon_id == "res_health"
	var fill := HEART if heart else color
	var beat := 0.5 + 0.5 * cos(_clock * TAU * PULSE_HZ) if warn and not UiTokens.reduced_motion else 0.0
	var edge := warn_color.lerp(Palette.LEDGER_CREAM, 0.6 * beat) if warn else RIM
	var x := PLATE_PAD_X + ICON + GAP
	var height := BAR_H if heart else BAR_H - 8.0
	var bar := Rect2(x, mid - height * 0.5, bar_width, height)
	var casing := Rect2(ICON * 0.5, bar.position.y - 2.0, size.x - ICON * 0.5 - 1.0, height + 4.0)
	_plate.border_color = edge if warn else Color(RIM, 0.55)
	_plate.set_border_width_all(2 if warn else 1)
	_plate.shadow_size = 1
	draw_style_box(_plate, casing)
	if bar_width > 0.0 and fraction >= 0.0:
		_draw_track(bar, fill)
		if cap < 1.0:
			_draw_weld(bar)
		if warn:
			var tip := Vector2(bar.end.x - 9.0, mid)
			draw_polyline(PackedVector2Array([tip + Vector2(5, -6), tip + Vector2(-1, 0), tip + Vector2(5, 6)]), edge, 3.0, true)
		if caption != "":
			# Place caption cleanly beside the right-aligned readout so thin low-% fill slivers stay unobstructed.
			var fs_lbl := FONT if heart else ARMOR_FONT
			var num_w := UiDraw.width(label, fs_lbl, true) if label != "" else 0.0
			var cap_w := UiDraw.width(caption, CAPTION_FONT)
			var cx := bar.get_center().x - cap_w * 0.5 if label == "" else (x + maxf(GAP, bar_width * cap - num_w - cap_w - 10.0))
			UiDraw.text(self, cx, mid, caption, CAPTION_FONT, Color(color, 0.88))
	if label != "":
		var fs := FONT if heart else ARMOR_FONT
		var word_w := UiDraw.width(label, fs, true)
		var left := x + maxf(0.0, bar_width * cap - word_w) * (0.5 if caption == "" else 1.0)
		UiDraw.text(self, left, mid, label, fs, color, true)
	var at := Vector2(ICON * 0.5 + 1.0, mid)
	if heart or icon_id == "res_mass":
		var tile := float(VITALS.get_height())
		var src := Rect2(0.0 if heart else tile, 0.0, tile, tile)
		var radius := 24.0 * (1.0 + 0.08 * beat if heart else 1.0)
		draw_texture_rect_region(VITALS, Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), src)
	else:
		UiDraw.icon(self, Icons.texture(icon_id), Rect2(at - Vector2.ONE * 16.0, Vector2.ONE * 32.0), Icons.tint(icon_id, color))


func _draw_track(bar: Rect2, fill: Color) -> void:
	var lit := Rect2(bar.position, Vector2(bar.size.x * clampf(fraction, 0.0, 1.0), bar.size.y))
	draw_rect(bar, Color("0b0e10"))
	var lost := lost_edge() - fraction
	if lost > 0.0:
		draw_rect(Rect2(lit.end.x, bar.position.y, bar.size.x * lost, bar.size.y), Palette.LEDGER)
	if lit.size.x > 0.0:
		draw_rect(lit, fill.darkened(0.18))
		draw_rect(Rect2(lit.position, Vector2(lit.size.x, lit.size.y * 0.46)), fill)
		draw_rect(Rect2(lit.position, Vector2(lit.size.x, 2.0)), fill.lightened(0.42))
		draw_rect(Rect2(lit.position.x, lit.end.y - 3.0, lit.size.x, 3.0), fill.darkened(0.43))
		if fraction < 1.0:
			draw_rect(Rect2(lit.end.x - 1.0, lit.position.y, 2.0, lit.size.y), Palette.LEDGER_CREAM)
	if ticks:
		var cuts := PackedVector2Array()
		for i in range(1, TICKS):
			if i * 2 == TICKS:
				continue
			var notch := Vector2(bar.position.x + bar.size.x * i / TICKS, bar.position.y)
			cuts.append(notch)
			cuts.append(notch + Vector2(-2, 6))
			notch.y = bar.end.y
			cuts.append(notch)
			cuts.append(notch + Vector2(2, -6))
		draw_multiline(cuts, RIM, 2.0, true)


func _draw_weld(bar: Rect2) -> void:
	var at := bar.position.x + bar.size.x * cap
	var plate := Rect2(Vector2(at, bar.position.y), Vector2(bar.end.x - at, bar.size.y))
	draw_rect(plate, UiTokens.INK)
	draw_rect(plate, cap_edge, false, 1.5)
	var mark := weld_mark(plate)
	if mark.size.x > 0.0:
		draw_line(mark.position, mark.end, UiTokens.TEXT, 2.0)
		draw_line(Vector2(mark.position.x, mark.end.y), Vector2(mark.end.x, mark.position.y), UiTokens.TEXT, 2.0)
	var reach := 3.0
	draw_rect(Rect2(Vector2(at - 2.0, bar.position.y - reach), Vector2(4.0, bar.size.y + reach * 2.0)), UiTokens.ACCENT)


static func weld_mark(plate: Rect2) -> Rect2:
	var side := minf(plate.size.x, plate.size.y) - WELD_INSET * 2.0
	if side < 6.0:
		return Rect2()
	return Rect2(plate.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
