extends RefCounted

const Icons := preload("res://src/ui/icons.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const InstrumentKit := preload("res://src/ui/instruments/instrument_kit.gd")


const MOUSE := ["key_lmb", "key_rmb"]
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
const DPAD := {"pad_dl": Vector2.LEFT, "pad_du": Vector2.UP, "pad_dr": Vector2.RIGHT, "pad_dd": Vector2.DOWN}


# A test hears of every cap that is drawn: on what, and which key.
static var witness := Callable()


static func is_mouse(key: String) -> bool:
	return key in MOUSE


static func from_svg(key: String) -> bool:
	return is_mouse(key)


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
	if not is_mouse(key) and not DPAD.has(key):
		height = cap_height(height)
	if is_mouse(key):
		return Vector2(height * 0.8, height)
	if key in PAD_ROUND or DPAD.has(key):
		return Vector2(height, height)
	var w := UiFonts.width(label(key), font_size(height))
	return Vector2(maxf(height, w + PAD * 2.0), height)


static func draw(canvas: CanvasItem, at: Vector2, key: String, color: Color, height := 24.0,
		fill_color := Color(-1.0, 0.0, 0.0), border_color := Color(-1.0, 0.0, 0.0), plate: StyleBoxFlat = null) -> Rect2:
	if witness.is_valid():
		witness.call(canvas, key)
	var size := size_of(key, height)
	var rect := Rect2(at - size * 0.5, size)
	if not is_mouse(key) and not DPAD.has(key):
		height = cap_height(height)
	# Godot's SVG importer drops <text> elements, so key glyphs draw in code instead of SVG.
	if from_svg(key):
		var side := height
		UiDraw.icon(canvas, Icons.texture(key), Rect2(at - Vector2(side, height) * 0.5, Vector2(side, height)), Icons.tint(key, color))
		return rect
	if InstrumentKit.on() and not DPAD.has(key):
		_draw_made(canvas, rect, key, color.a)
		return rect
	var fill := fill_color if fill_color.r >= 0.0 else Color(UiTokens.INK, UiTokens.PLATE_ALPHA)
	var border := border_color if border_color.r >= 0.0 else color
	if key in PAD_ROUND:
		var r := height * 0.5
		canvas.draw_circle(at + Vector2(0.0, 1.0), r + 1.5, UiDraw.OUTLINE)
		canvas.draw_circle(at + Vector2(0.0, 1.5), r, border.darkened(0.28))
		canvas.draw_circle(at, r, fill)
		canvas.draw_arc(at, r - 1.0, 0.0, TAU, 24, border, 2.0, false)
	elif plate != null:
		plate.bg_color = fill
		plate.border_color = border
		canvas.draw_style_box(plate, rect)
	else:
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
	if DPAD.has(key):
		_draw_dpad(canvas, at, DPAD[key], color, height)
		return rect
	var fs := font_size(height)
	var text := label(key)
	var font := UiFonts.bold()
	var baseline := at.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5 - 1.0
	canvas.draw_string(font, Vector2(at.x - UiFonts.width(text, fs) * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
	# The typeface's own Q reads as a zero at this size.
	if text == "Q":
		var tail := Vector2(at.x, baseline)
		canvas.draw_line(tail + Vector2(0.04, -0.22) * fs, tail + Vector2(0.34, 0.12) * fs, color, maxf(2.0, fs * 0.13), true)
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
	return PackedStringArray() if is_mouse(key) or DPAD.has(key) else PackedStringArray([label(key)])
