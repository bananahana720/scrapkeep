extends RefCounted

const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Palette := preload("res://src/core/palette.gd")
const InstrumentKit := preload("res://src/ui/instruments/instrument_kit.gd")


const MOUSE := ["key_lmb", "key_rmb"]
const SIDES := {"key_lmb": "Left", "key_rmb": "Right"}
const LABELS := {"key_ctrl": "Ctrl", "key_space": "Space", "key_shift": "Shift", "key_tab": "Tab",
	"pad_a": "A", "pad_b": "B", "pad_x": "X", "pad_y": "Y", "pad_lb": "LB", "pad_rb": "RB",
	"pad_lt": "LT", "pad_rt": "RT", "pad_ls": "L", "pad_rs": "R", "pad_start": "Start", "pad_back": "Back",
	"pad_p1": "P1", "pad_p2": "P2", "pad_p3": "P3", "pad_p4": "P4", "pad_misc": "Misc", "pad_touch": "Touch",
	"key_l3": "L3", "key_r3": "R3",
	"pad_btn": "Pad", "key_mmb": "MMB", "key_mb4": "MB4", "key_mb5": "MB5", "key_bind": "Bind",
	"key_comma": ",", "key_period": ".", "key_slash": "/", "key_semicolon": ";",
	"pad_dl": "D-pad left", "pad_du": "D-pad up", "pad_dr": "D-pad right", "pad_dd": "D-pad down"}
const PAD_ROUND := ["pad_a", "pad_b", "pad_x", "pad_y", "pad_ls", "pad_rs", "key_l3", "key_r3"]
const PAD := 7.0
# The mouse at this share of the key's height, and beside it the word for the button, on the side where that button is. A bare R reads as the R key.
const MOUSE_W := 0.66
const MOUSE_GAP := 2.0
const MOUSE_CORNER := 6
const DPAD := {"pad_dl": Vector2.LEFT, "pad_du": Vector2.UP, "pad_dr": Vector2.RIGHT, "pad_dd": Vector2.DOWN}


# A test hears of every cap that is drawn: on what, and which key.
static var witness := Callable()


static func is_mouse(key: String) -> bool:
	return key in MOUSE


static func label(key: String) -> String:
	return LABELS.get(key, key.trim_prefix("key_").trim_prefix("pad_").to_upper())


const LETTER := 0.68
const ROOM := 5.0
const MIN_H := UiTokens.CAPTION + ROOM


static func cap_height(height: float) -> float:
	return maxf(height, MIN_H)


static func font_size(height: float) -> int:
	return maxi(UiTokens.CAPTION, int(height * LETTER))


static func size_of(key: String, height := 24.0) -> Vector2:
	if not DPAD.has(key):
		height = cap_height(height)
	if is_mouse(key):
		return Vector2(height * MOUSE_W + MOUSE_GAP + UiFonts.width(SIDES[key], font_size(height)), height)
	if key in PAD_ROUND or DPAD.has(key):
		return Vector2(height, height)
	var w := UiFonts.width(label(key), font_size(height))
	return Vector2(maxf(height, w + PAD * 2.0), height)


static func draw(canvas: CanvasItem, at: Vector2, key: String, color: Color, height := 24.0,
		fill_color := Color(-1.0, 0.0, 0.0), border_color := Color(-1.0, 0.0, 0.0)) -> Rect2:
	if witness.is_valid():
		witness.call(canvas, key)
	var size := size_of(key, height)
	var rect := Rect2(at - size * 0.5, size)
	if is_mouse(key):
		_draw_mouse(canvas, rect, key, color.a)
		return rect
	if not DPAD.has(key):
		_draw_made(canvas, rect, key, color.a)
		return rect
	var fill := fill_color if fill_color.r >= 0.0 else Color(UiTokens.INK, UiTokens.PLATE_ALPHA)
	var border := border_color if border_color.r >= 0.0 else color
	var c := clampf(height * 0.2, 3.0, 6.0)
	var outer := UiDraw.chamfer_poly(rect.grow(1.5), c + 1.0)
	canvas.draw_colored_polygon(outer, UiDraw.OUTLINE)
	var body := UiDraw.chamfer_poly(rect, c)
	canvas.draw_colored_polygon(body, border.darkened(0.25))
	var face := Rect2(rect.position + Vector2(2.0, 2.0), Vector2(rect.size.x - 4.0, rect.size.y - 6.0))
	if face.size.x > 2.0 and face.size.y > 2.0:
		canvas.draw_colored_polygon(UiDraw.chamfer_poly(face, maxf(1.5, c - 1.5)), fill)
	var closed := body.duplicate()
	closed.append(body[0])
	canvas.draw_polyline(closed, border, 1.8, false)
	if rect.size.x > 10.0:
		canvas.draw_line(rect.position + Vector2(c + 1.5, 2.5),
			Vector2(rect.end.x - c - 1.5, rect.position.y + 2.5),
			Color(border.lightened(0.35), 0.38), 1.0)
	_draw_dpad(canvas, at, DPAD[key], color, height)
	return rect


# A typewriter's key: brass rim, card, the letter printed on it.
static func _draw_made(canvas: CanvasItem, rect: Rect2, key: String, alpha: float) -> void:
	# A key is read in a hurry, so it is never as dark as the shade it stands in.
	var tint := InstrumentKit.tint().lerp(Color.WHITE, 0.55)
	var tex := InstrumentKit.flat("key_cap")
	var ends := tex.get_height() * 0.48
	InstrumentKit.stretched(canvas, tex, rect.grow(rect.size.y * 0.10), Rect2(Vector2.ZERO, tex.get_size()), Vector2(ends, ends), Color(tint, alpha))
	var fs := font_size(rect.size.y)
	var text := label(key)
	var font := UiFonts.bold()
	var at := rect.get_center()
	canvas.draw_string(font, Vector2(at.x - UiFonts.width(text, fs) * 0.5, at.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5 - 1.0),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(InstrumentKit.PRINT_DARK, alpha))
	if text == "Q":
		var tail := q_tail(at, fs)
		canvas.draw_line(tail[0], tail[1], Color(InstrumentKit.PRINT_DARK, alpha), maxf(2.0, fs * 0.15), true)


# The face's own tail is a speck at this size, and the letter read as a zero: a stroke from inside the bowl to beyond it.
static func q_tail(at: Vector2, fs: int) -> Array[Vector2]:
	return [at + Vector2(0.02, 0.10) * fs, at + Vector2(0.34, 0.46) * fs]


# Two buttons, the one to press filled to its edge and the other dark, and its word outside on the same side.
static func _draw_mouse(canvas: CanvasItem, rect: Rect2, key: String, alpha: float) -> void:
	var left := key == "key_lmb"
	var cream := Color(Palette.LEDGER_CREAM, alpha)
	var dark := Color(UiTokens.INK, alpha)
	var fs := font_size(rect.size.y)
	var font := UiFonts.bold()
	var letter := UiFonts.width(SIDES[key], fs)
	var body := Rect2(rect.position + Vector2(letter + MOUSE_GAP if left else 0.0, 0.0), Vector2(rect.size.y * MOUSE_W, rect.size.y)).grow(-1.0)
	canvas.draw_colored_polygon(_mouse_shape(body.grow(1.5)), Color(UiDraw.OUTLINE, UiDraw.OUTLINE.a * alpha))
	canvas.draw_colored_polygon(_mouse_shape(body), cream)
	canvas.draw_colored_polygon(_mouse_shape(body.grow(-1.8)), dark)
	var button := Rect2(body.position, Vector2(body.size.x * 0.5 - 0.5, body.size.y * 0.52))
	button.position.x = body.position.x if left else body.end.x - button.size.x
	canvas.draw_colored_polygon(_button_shape(button, left), cream)
	var at := Vector2(rect.position.x if left else rect.end.x - letter, rect.get_center().y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5 - 1.0)
	canvas.draw_string_outline(font, at, SIDES[key], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(UiDraw.OUTLINE, UiDraw.OUTLINE.a * alpha))
	canvas.draw_string(font, at, SIDES[key], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, cream)


static func _mouse_shape(box: Rect2) -> PackedVector2Array:
	var r := box.size.x * 0.5
	var out := PackedVector2Array()
	for half in 2:
		var hub := Vector2(box.get_center().x, box.position.y + r if half == 0 else box.end.y - r)
		for i in MOUSE_CORNER * 2 + 1:
			out.append(hub + Vector2.from_angle(PI * (half + 1 + float(i) / (MOUSE_CORNER * 2))) * r)
	return out


static func _button_shape(box: Rect2, left: bool) -> PackedVector2Array:
	var r := box.size.x
	var inner := box.end.x if left else box.position.x
	var out := PackedVector2Array([Vector2(inner, box.end.y)])
	out.append(Vector2(box.position.x if left else box.end.x, box.end.y))
	for i in MOUSE_CORNER + 1:
		var turn := float(i) / MOUSE_CORNER * PI * 0.5
		out.append(Vector2(inner, box.position.y + r) + Vector2(-cos(turn) if left else cos(turn), -sin(turn)) * r)
	return out


static func _draw_dpad(canvas: CanvasItem, at: Vector2, lit: Vector2, color: Color, height: float) -> void:
	var arm := height * 0.18
	var lit_arm := height * 0.32
	var reach := height * 0.38
	var dim := Color(color, 0.18)
	canvas.draw_rect(Rect2(at - Vector2(reach, arm * 0.5), Vector2(reach * 2.0, arm)), dim)
	canvas.draw_rect(Rect2(at - Vector2(arm * 0.5, reach), Vector2(arm, reach * 2.0)), dim)
	var tip := at + lit * reach
	var across := Vector2(lit.y, lit.x).abs()
	canvas.draw_rect(Rect2(at.min(tip) - across * lit_arm * 0.5, lit.abs() * reach + across * lit_arm), color)


static func words(key: String) -> PackedStringArray:
	return PackedStringArray() if DPAD.has(key) else PackedStringArray([SIDES.get(key, label(key))])
