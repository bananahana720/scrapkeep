extends RefCounted

# One line of a split-flap board: a cell per letter, two leaves on an axle. New words fall in letter by letter,
# from the left. The glyphs are the font's own, so every language and every word works.

const Makers := preload("res://src/ui/makers.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const FALL_S := 0.062
const STAGGER_S := 0.020
const FLIPS := 3
# Glyphs are drawn from pictures this much larger than they show, so they stay sharp on a large screen.
const SHARP := 2
const PASSING := "ESTARNOLI"

var cells := 0
var _old := " ".repeat(32)
var _new := " ".repeat(32)
var _clock := INF
var _glyphs := {}


func _init(count: int) -> void:
	cells = count


func words() -> String:
	return _new.strip_edges()


# `fall` false puts the words there at once.
func put(line: String, fall := true) -> void:
	line = line.left(cells).rpad(cells)
	if line == _new:
		return
	_old = _new.left(cells)
	_new = line
	_clock = 0.0 if fall and not UiTokens.reduced_motion else INF


func falling() -> bool:
	return _clock < cells * STAGGER_S + FLIPS * FALL_S


func step(delta: float) -> bool:
	if not falling():
		_clock = INF
		return false
	_clock += delta
	return true


# Every letter that shows stands in the middle of its cell. `light` is how much lamp falls on the row.
func draw(canvas: CanvasItem, rect: Rect2, px: int, light := 1.0, ink := Makers.FLAP_INK) -> void:
	var tex := Makers.picture("flap")
	var w := rect.size.x / cells
	var tint := Color(light, light, light)
	var face := Color(ink.r * light, ink.g * light, ink.b * light, ink.a)
	for i in cells:
		var cell := Rect2(rect.position.x + i * w, rect.position.y, w, rect.size.y).grow_individual(-0.7, 0.0, -0.7, 0.0)
		if tex != null:
			canvas.draw_texture_rect(tex, cell, false, tint)
		var at := (_clock - i * STAGGER_S) / FALL_S
		if at >= FLIPS or _old[i] == _new[i]:
			_half(canvas, cell, _new[i], px, face, true, 1.0)
			_half(canvas, cell, _new[i], px, face, false, 1.0)
		else:
			var flip := maxi(0, floori(at))
			var t := clampf(at - flip, 0.0, 1.0)
			var here := _passing(i, flip)
			var next := _passing(i, flip + 1)
			_half(canvas, cell, next, px, face, true, 1.0)
			_half(canvas, cell, here, px, face, false, 1.0)
			var top := t < 0.5
			var open := absf(cos(t * PI))
			_leaf(canvas, cell, tex, top, open, tint)
			_half(canvas, cell, here if top else next, px, face, top, open)
		if tex != null:
			# The gap and the axle lie over the letter.
			var size := tex.get_size()
			var band := Rect2(0.0, size.y * 0.478, size.x, size.y * 0.044)
			canvas.draw_texture_rect_region(tex, Rect2(cell.position.x, cell.position.y + cell.size.y * 0.478, cell.size.x, cell.size.y * 0.044), band, Color(tint.r * 0.5, tint.g * 0.5, tint.b * 0.5))


func _passing(cell: int, flip: int) -> String:
	if flip <= 0:
		return _old[cell]
	if flip >= FLIPS:
		return _new[cell]
	return PASSING[(cell * 5 + flip * 3 + _new.hash()) % PASSING.length()]


func _leaf(canvas: CanvasItem, cell: Rect2, tex: Texture2D, top: bool, open: float, tint: Color) -> void:
	if tex == null:
		return
	var size := tex.get_size()
	var half := cell.size.y * 0.5
	var shade := Color(tint.r * (0.55 + 0.45 * open), tint.g * (0.55 + 0.45 * open), tint.b * (0.55 + 0.45 * open))
	var to := Rect2(cell.position.x, cell.get_center().y - (half * open if top else 0.0), cell.size.x, half * open)
	canvas.draw_texture_rect_region(tex, to, Rect2(0.0, 0.0 if top else size.y * 0.5, size.x, size.y * 0.5), shade)


func _half(canvas: CanvasItem, cell: Rect2, letter: String, px: int, face: Color, top: bool, open: float) -> void:
	if letter == " ":
		return
	var glyph := _glyph(letter, px)
	if glyph.is_empty():
		return
	var middle := cell.get_center()
	# Capitals sit level with the axle in their middle.
	var foot: float = middle.y + glyph.cap * 0.5
	var box := Rect2(Vector2(middle.x - glyph.advance * 0.5, foot) + glyph.offset, glyph.size)
	var from := maxf(box.position.y, cell.position.y if top else middle.y)
	var to := minf(box.end.y, middle.y if top else cell.end.y)
	if to <= from:
		return
	var uv: Rect2 = glyph.uv
	var k := uv.size.y / box.size.y
	var src := Rect2(uv.position.x, uv.position.y + (from - box.position.y) * k, uv.size.x, (to - from) * k)
	var y := middle.y + (from - middle.y) * open
	RenderingServer.canvas_item_add_texture_rect_region(canvas.get_canvas_item(), Rect2(box.position.x, y, box.size.x, (to - from) * open), glyph.sheet, src, face)


func _glyph(letter: String, px: int) -> Dictionary:
	var key := [letter, px]
	if _glyphs.has(key):
		var known: Dictionary = _glyphs[key]
		if not known.is_empty():
			known.sheet = _text().font_get_glyph_texture_rid(known.font, known.at, known.index)
		return known
	var server := _text()
	var at := Vector2i(px * SHARP, 0)
	var out := {}
	for font: RID in UiFonts.bold().get_rids():
		var index := server.font_get_glyph_index(font, at.x, letter.unicode_at(0), 0)
		if index == 0:
			continue
		server.font_render_glyph(font, at, index)
		var capital := server.font_get_glyph_index(font, at.x, "H".unicode_at(0), 0)
		server.font_render_glyph(font, at, capital)
		out = {"font": font, "at": at, "index": index, "sheet": server.font_get_glyph_texture_rid(font, at, index),
			"uv": server.font_get_glyph_uv_rect(font, at, index), "size": server.font_get_glyph_size(font, at, index) / SHARP,
			"offset": server.font_get_glyph_offset(font, at, index) / SHARP,
			"advance": server.font_get_glyph_advance(font, at.x, index).x / SHARP,
			"cap": -server.font_get_glyph_offset(font, at, capital).y / SHARP}
		break
	_glyphs[key] = out
	return out


static func _text() -> TextServer:
	return TextServerManager.get_primary_interface()
