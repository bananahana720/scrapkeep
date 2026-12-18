extends Control

const Icons := preload("res://src/ui/icons.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")


const ICON := 24.0
const RADIUS := 17.0
const GAP := 6.0
const FONT := UiTokens.BODY
const SWING := 9.0
const FLASH_SECONDS := 0.9
const PLATE_PAD_X := 10.0
const PLATE_PAD_Y := 6.0
const SETTLE_EPS := 0.001

var classes := 5
var heft_class := 1
var progress := 0.0
var numeral := "I"
var prefix := ""
var color := Palette.AMBER
var needle := 0.0
var _flash := 0.0
var _flash_color := Color.WHITE


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resize_to_fit()


func set_prefix(next: String) -> void:
	if next == prefix:
		return
	prefix = next
	_resize_to_fit()
	queue_redraw()


func _resize_to_fit() -> void:
	var label_w := UiDraw.width((prefix + " " if prefix != "" else "") + "VV", FONT)
	custom_minimum_size = Vector2(PLATE_PAD_X * 2.0 + ICON + GAP + RADIUS * 2.0 + GAP + label_w, PLATE_PAD_Y * 2.0 + RADIUS * 2.0)
	size = custom_minimum_size


func set_reading(class_now: int, class_count: int, share: float, shown: String, tint: Color) -> void:
	var next_classes := maxi(class_count, 2)
	if class_now == heft_class and next_classes == classes and is_equal_approx(share, progress) and shown == numeral and tint == color:
		return
	heft_class = class_now
	classes = next_classes
	progress = share
	numeral = shown
	color = tint
	queue_redraw()


func target() -> float:
	return clampf((heft_class - 1 + progress) / float(classes - 1), 0.0, 1.0)


func flash(tint: Color) -> void:
	_flash_color = tint
	_flash = FLASH_SECONDS
	queue_redraw()


func drawn_words() -> PackedStringArray:
	if prefix != "":
		return PackedStringArray([prefix, numeral])
	return PackedStringArray([numeral])


func _process(delta: float) -> void:
	var want := target()
	var dirty := false
	if absf(needle - want) > SETTLE_EPS:
		needle = lerpf(needle, want, 1.0 - exp(-SWING * delta))
		if absf(needle - want) <= SETTLE_EPS:
			needle = want
		dirty = true
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		dirty = true
	if dirty:
		queue_redraw()


func _draw() -> void:
	var fleet_fill := UiTokens.hand_fill(UiTokens.Hand.FLEET)
	var brass := UiTokens.hand_edge(UiTokens.Hand.FLEET)
	var raw_tint := color.lerp(_flash_color, FlashGuard.info(_flash / FLASH_SECONDS)) if _flash > 0.0 else color
	var tint := UiTokens.lift_contrast(raw_tint, fleet_fill, 4.5)
	UiDraw.hand_plate(self, Rect2(Vector2.ZERO, size), UiTokens.Hand.FLEET)
	var mid := size.y * 0.5
	UiDraw.icon(self, Icons.texture("res_heft"), Rect2(Vector2(PLATE_PAD_X, mid - ICON * 0.5), Vector2(ICON, ICON)), Icons.tint("res_heft", tint))
	var hub := Vector2(PLATE_PAD_X + ICON + GAP + RADIUS, size.y - PLATE_PAD_Y - 2.0)
	var dial_pts := PackedVector2Array([hub])
	for k in 17:
		var a := PI + PI * float(k) / 16.0
		dial_pts.append(hub + Vector2(cos(a), sin(a)) * RADIUS)
	draw_colored_polygon(dial_pts, UiDraw.TRACK)
	draw_arc(hub, RADIUS, PI, TAU, 24, UiDraw.OUTLINE, 5.2, true)
	draw_arc(hub, RADIUS, PI, TAU, 24, Color(brass, 0.8), 2.4, true)
	for i in classes:
		var a := PI + PI * i / float(classes - 1)
		var dir := Vector2(cos(a), sin(a))
		draw_line(hub + dir * (RADIUS - 5.0), hub + dir * (RADIUS + 1.0), UiDraw.OUTLINE, 3.6, true)
		draw_line(hub + dir * (RADIUS - 5.0), hub + dir * (RADIUS + 1.0), tint, 2.0, true)
	var angle := PI + PI * needle
	var tip := hub + Vector2(cos(angle), sin(angle)) * (RADIUS - 2.0)
	draw_line(hub, tip, UiDraw.OUTLINE, 4.5, true)
	draw_line(hub, tip, Palette.SAND, 2.2, true)
	draw_circle(hub, 4.2, UiDraw.OUTLINE)
	draw_circle(hub, 3.0, brass)
	draw_circle(hub, 1.4, Palette.LEDGER_CREAM)
	UiDraw.text(self, hub.x + RADIUS + GAP, mid, (prefix + " " + numeral) if prefix != "" else numeral, FONT, tint)
