extends RefCounted

# Where drawn words put ink, for overlap checks. A font's line box (ascent plus descent) pads
# well past its glyphs, so stacked rows whose letters never touch can share a few pixels of line
# box. This reads each glyph's own top and bottom from the TextServer instead: the rect runs
# from the pen along the advance, and from the highest glyph top to the lowest glyph foot.

const UiFonts := preload("res://src/ui/ui_fonts.gd")


# One rect per entry of a drawn-text list ({"text", "at", "px"} and, for wrapped text, "wrap"
# and "lines"), as RadioDial.drawn_texts() gives it, in the drawing control's own space.
static func rects(texts: Array[Dictionary], font: Font = null) -> Array[Rect2]:
	var face := font if font != null else UiFonts.bold()
	var out: Array[Rect2] = []
	for text in texts:
		out.append(rect(face, text["text"], text["at"], text["px"], float(text.get("wrap", -1.0)), int(text.get("lines", 1))))
	return out


static func rect(font: Font, text: String, at: Vector2, px: int, wrap := -1.0, max_lines := 1) -> Rect2:
	var ts := TextServerManager.get_primary_interface()
	var shaped := ts.create_shaped_text()
	ts.shaped_text_add_string(shaped, text, font.get_rids(), px)
	var top := INF
	var foot := -INF
	for glyph in ts.shaped_text_get_glyphs(shaped):
		var face: RID = glyph["font_rid"]
		var index: int = glyph["index"]
		ts.font_render_glyph(face, Vector2i(px, 0), index)
		var size: Vector2 = ts.font_get_glyph_size(face, Vector2i(px, 0), index)
		if size.y > 0.0:
			var offset: Vector2 = ts.font_get_glyph_offset(face, Vector2i(px, 0), index)
			top = minf(top, offset.y)
			foot = maxf(foot, offset.y + size.y)
	ts.free_rid(shaped)
	if top == INF:
		return Rect2(at, Vector2.ZERO)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var lines := 1
	if wrap > 0.0:
		var block := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, wrap, px, max_lines)
		width = block.x
		lines = roundi(block.y / font.get_height(px))
	return Rect2(at.x, at.y + top, width, foot - top + (lines - 1) * font.get_height(px))


# True when no two rects meet and each lies inside `bounds`.
static func clear(rects: Array[Rect2], bounds: Rect2) -> bool:
	for i in rects.size():
		if not bounds.grow(0.5).encloses(rects[i]):
			return false
		for j in range(i + 1, rects.size()):
			if rects[i].intersects(rects[j]):
				return false
	return true
