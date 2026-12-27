extends Control

# The controller's side of the Controls page: the pad drawn once, and one line from each button to what it does.
# The words and buttons are the live bindings, so a rebound button moves its line.

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Bindings := preload("res://src/core/bindings.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")

const VERBS := ["harpoon", "ultimate", "roll", "fire", "interact", "boost", "jump", "haul", "look", "winch", "active"]
const SLOTS := ["cl_bay_1", "cl_bay_2", "cl_bay_3"]

# Where each button lies, from the pad's middle.
const SPOTS := {
	"pad_lt": Vector2(-176, -196), "pad_lb": Vector2(-176, -150), "pad_ls": Vector2(-182, -52), "key_l3": Vector2(-182, -52),
	"pad_back": Vector2(-50, -72), "pad_du": Vector2(-94, 16), "pad_dl": Vector2(-124, 46), "pad_dr": Vector2(-64, 46), "pad_dd": Vector2(-94, 76),
	"pad_rt": Vector2(176, -196), "pad_rb": Vector2(176, -150), "pad_start": Vector2(50, -72),
	"pad_y": Vector2(182, -96), "pad_x": Vector2(138, -52), "pad_b": Vector2(226, -52), "pad_a": Vector2(182, -8),
	"pad_rs": Vector2(94, 46), "key_r3": Vector2(94, 46),
}
const RIGHT_HALF := [Vector2(0, -118), Vector2(90, -122), Vector2(176, -130), Vector2(248, -104), Vector2(286, -30), Vector2(312, 70),
	Vector2(318, 160), Vector2(282, 200), Vector2(236, 180), Vector2(188, 116), Vector2(120, 108), Vector2(0, 108)]
const ROW := 52.0
const COLUMN := 372.0
const CAP := 28.0
const FACE := 36.0
const ARM := 30.0
const FONT := UiTokens.BODY

var _outline := PackedVector2Array()


func _init(board := Vector2.ZERO) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = board
	_outline = _pad_outline()


# Every row as {cap, words, spot, left}, each side from the top down. A button with no place on the drawn pad
# (a paddle) has spot INF, stands last and has no line.
static func rows() -> Array:
	var out := []
	for verb in VERBS:
		out.append(_row(Glyphs.of(verb), String(Bindings.display_name(verb)).to_lower()))
	for i in SLOTS.size():
		out.append(_row(Glyphs.of_action(SLOTS[i], "pad_btn"), String(Bindings.display_name(SLOTS[i])).to_lower()))
	out.append(_row(Glyphs.consumable(), String(Bindings.display_name("cl_consumable")).to_lower()))
	out.append(_row(Glyphs.notes(), "notes"))
	out.append(_row(Glyphs.of_action("cl_pause", "pad_start"), String(Bindings.display_name("cl_pause")).to_lower()))
	out.sort_custom(func(a, b): return a.spot.y < b.spot.y if a.spot.y != b.spot.y else a.spot.x * (1.0 if a.left else -1.0) < b.spot.x * (1.0 if b.left else -1.0))
	return out


static func _row(cap: String, words: String) -> Dictionary:
	var spot: Vector2 = SPOTS.get(cap, Vector2.INF)
	return {"cap": cap, "words": words, "spot": spot, "left": spot.x < 0.0}


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	for row in rows():
		out.append_array(Keycap.words(row.cap))
		out.append(row.words)
	return out


# The rows with their places on the page: "at" is the cap's middle.
func placed() -> Array:
	var out := rows()
	for left in [true, false]:
		var side := out.filter(func(row): return row.left == left)
		var top := (size.y - ROW * (side.size() - 1)) * 0.5
		for i in side.size():
			side[i]["at"] = Vector2(size.x * 0.5 + (-COLUMN if left else COLUMN), top + ROW * i)
	return out


func _draw() -> void:
	var middle := size * 0.5
	var ink := Color(Palette.SAND, 0.8)
	draw_set_transform(middle)
	_draw_pad(ink)
	draw_set_transform(Vector2.ZERO)
	var font := UiFonts.bold()
	for row in placed():
		var away := -1.0 if row.left else 1.0
		var cap := Keycap.size_of(row.cap, CAP)
		if row.spot.is_finite():
			var bend: Vector2 = row.at - Vector2(away * 30.0, 0.0)
			draw_polyline(PackedVector2Array([middle + row.spot + (bend - middle - row.spot).normalized() * 20.0, bend, row.at - Vector2(away * 6.0, 0.0)]), Color(Palette.SAND, 0.45), 2.0, true)
		Keycap.draw(self, row.at + Vector2(away * cap.x * 0.5, 0.0), row.cap, ink, CAP)
		var wide := UiFonts.width(row.words, FONT)
		var x: float = row.at.x + away * (cap.x + 12.0) - (wide if row.left else 0.0)
		draw_string(font, Vector2(x, row.at.y + (font.get_ascent(FONT) - font.get_descent(FONT)) * 0.5), row.words, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, Palette.SAND)


func _draw_pad(ink: Color) -> void:
	for side in [-1.0, 1.0]:
		for y in [-196.0, -150.0]:
			var plate := Rect2(side * 176.0 - 52.0, y - 20.0, 104.0, 40.0)
			draw_style_box(ScrapFrame.plate(ink, int(y + side), Color(Palette.CHARCOAL, 0.9), 2), plate)
	draw_colored_polygon(_outline, Color(Palette.CHARCOAL, 0.95))
	var closed := _outline.duplicate()
	closed.append(closed[0])
	draw_polyline(closed, ink, 3.0, true)
	for stick in ["pad_ls", "pad_rs"]:
		draw_circle(SPOTS[stick], 40.0, Color(Palette.SAND, 0.12))
		draw_arc(SPOTS[stick], 40.0, 0.0, TAU, 40, ink, 2.0, true)
		draw_arc(SPOTS[stick], 26.0, 0.0, TAU, 32, ink, 2.0, true)
	var hub: Vector2 = (SPOTS["pad_dl"] + SPOTS["pad_dr"]) * 0.5
	var across := Vector2(ARM * 3.0, ARM)
	for arm in [across, Vector2(across.y, across.x)]:
		draw_rect(Rect2(hub - arm * 0.5, arm), ink, false, 2.0)
	for arm in [across, Vector2(across.y, across.x)]:
		draw_rect(Rect2(hub - arm * 0.5, arm).grow(-1.0), Color(Palette.CHARCOAL, 1.0).lerp(Palette.SAND, 0.12))
	for cap in ["pad_y", "pad_x", "pad_b", "pad_a"]:
		Keycap.draw(self, SPOTS[cap], cap, ink, FACE)
	# A shoulder that does nothing is drawn faint.
	var used := rows().map(func(row): return row.cap)
	for cap in ["pad_lt", "pad_rt", "pad_lb", "pad_rb"]:
		Keycap.draw(self, SPOTS[cap], cap, ink if cap in used else Color(ink, 0.25), 24.0)
	for cap in ["pad_back", "pad_start"]:
		draw_circle(SPOTS[cap], 11.0, ink)


static func _pad_outline() -> PackedVector2Array:
	var points: Array = RIGHT_HALF.duplicate()
	for i in range(RIGHT_HALF.size() - 2, 0, -1):
		points.append(RIGHT_HALF[i] * Vector2(-1.0, 1.0))
	var out := PackedVector2Array()
	var n := points.size()
	for i in n:
		for k in 6:
			out.append((points[i] as Vector2).cubic_interpolate(points[(i + 1) % n], points[(i - 1 + n) % n], points[(i + 2) % n], k / 6.0))
	return out
