extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")


const OUTLINE := Color(0.07, 0.055, 0.043, 0.92)
const TRACK := Color(0.09, 0.11, 0.11, 0.92)
const ICON_EDGE := 1.6
const CHAMFER := 6.0
const COMPACT_PLATE_PX := 88.0
const COMPACT_PLATE_MIN := 0.46


static func width(text: String, font_size: int, numbers := false) -> float:
	return UiFonts.width(text, font_size, numbers)


static func text(canvas: CanvasItem, x: float, y: float, value: String, font_size: int, color: Color, numbers := false) -> float:
	var font := UiFonts.mono() if numbers else UiFonts.bold()
	var at := Vector2(x, y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	canvas.draw_string_outline(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, OUTLINE)
	canvas.draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return width(value, font_size, numbers)


static func label(font_size: int, color: Color, words := "", align := HORIZONTAL_ALIGNMENT_CENTER, font: Font = null) -> Label:
	var node := Label.new()
	node.horizontal_alignment = align
	node.add_theme_font_override("font", UiFonts.bold() if font == null else font)
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.text = words
	return node


static func icon(canvas: CanvasItem, texture: Texture2D, rect: Rect2, tint: Color) -> void:
	var d := ICON_EDGE * 0.85
	canvas.draw_texture_rect(texture, Rect2(rect.position + Vector2(-d, -d), rect.size), false, OUTLINE)
	canvas.draw_texture_rect(texture, Rect2(rect.position + Vector2(d, d), rect.size), false, OUTLINE)
	canvas.draw_texture_rect(texture, rect, false, tint)


static func bar(canvas: CanvasItem, rect: Rect2, fraction: float, color: Color, segments := 0) -> void:
	canvas.draw_rect(rect.grow(2.0), OUTLINE)
	canvas.draw_rect(rect, TRACK)
	var sh_h := minf(2.0, rect.size.y * 0.25)
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, sh_h)), Color(0.0, 0.0, 0.0, 0.42))
	var clamped := clampf(fraction, 0.0, 1.0)
	var fill := Rect2(rect.position, Vector2(rect.size.x * clamped, rect.size.y))
	if fill.size.x > 0.5:
		canvas.draw_rect(fill, color)
		var hi_h := minf(3.0, fill.size.y * 0.28)
		var lo_h := minf(2.5, fill.size.y * 0.24)
		canvas.draw_rect(Rect2(fill.position, Vector2(fill.size.x, hi_h)), color.lightened(0.28))
		canvas.draw_rect(Rect2(Vector2(fill.position.x, fill.end.y - lo_h), Vector2(fill.size.x, lo_h)), color.darkened(0.28))
		if clamped > 0.02 and clamped < 0.99:
			canvas.draw_rect(Rect2(Vector2(fill.end.x - 1.5, fill.position.y), Vector2(1.5, fill.size.y)), color.lightened(0.45))
	if segments > 1:
		for i in range(1, segments):
			var x := rect.position.x + rect.size.x * (float(i) / float(segments))
			canvas.draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), OUTLINE, 1.6)


static func hand_plate_scale(rect: Rect2) -> float:
	var side := minf(rect.size.x, rect.size.y)
	return clampf(side / COMPACT_PLATE_PX, COMPACT_PLATE_MIN, 1.0)


static func draw_nine_patch_rid(item: RID, rect: Rect2, which: int = UiTokens.Hand.FLEET, alpha := 1.0, tilt := 0.0, draw_center := true, base_xform := Transform2D.IDENTITY) -> float:
	var tex := UiTokens.nine_patch_texture(which)
	if tex == null or rect.size.x <= 2.0 or rect.size.y <= 2.0:
		return 1.0
	var s := hand_plate_scale(rect)
	var m := UiTokens.NINE_PATCH_MARGIN
	if is_zero_approx(tilt) and is_equal_approx(s, 1.0) and base_xform == Transform2D.IDENTITY:
		RenderingServer.canvas_item_add_nine_patch(item, rect, Rect2(Vector2.ZERO, tex.get_size()), tex.get_rid(),
			Vector2(m, m), Vector2(m, m), RenderingServer.NINE_PATCH_STRETCH, RenderingServer.NINE_PATCH_STRETCH,
			draw_center, Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0)))
		return s
	var local := Rect2(Vector2.ZERO, rect.size / s)
	var xform := Transform2D(0.0, Vector2(s, s), 0.0, rect.position) if is_zero_approx(tilt) \
		else Transform2D(tilt, rect.get_center()) * Transform2D(0.0, Vector2(s, s), 0.0, -rect.size * 0.5)
	RenderingServer.canvas_item_add_set_transform(item, base_xform * xform)
	RenderingServer.canvas_item_add_nine_patch(item, local, Rect2(Vector2.ZERO, tex.get_size()), tex.get_rid(),
		Vector2(m, m), Vector2(m, m), RenderingServer.NINE_PATCH_STRETCH, RenderingServer.NINE_PATCH_STRETCH,
		draw_center, Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0)))
	RenderingServer.canvas_item_add_set_transform(item, base_xform)
	return s


static func hand_plate(canvas: CanvasItem, rect: Rect2, which: int = UiTokens.Hand.FLEET, alpha := 1.0, accent := Color(0.0, 0.0, 0.0, 0.0), base_xform := Transform2D.IDENTITY) -> float:
	var s := draw_nine_patch_rid(canvas.get_canvas_item(), rect, which, alpha, 0.0, true, base_xform)
	if accent.a > 0.0:
		var inset := 15.0 * s
		if rect.size.x > inset * 2.0 + 4.0 and rect.size.y > inset * 2.0 + 4.0:
			canvas.draw_rect(rect.grow(-inset), Color(accent, accent.a * alpha), false, 1.8)
	return s


# A single mesh for the repeated HUD plates, including the rim and shadow.
static func instrument_plate(fill := TRACK, edge := UiTokens.STEEL_EDGE) -> StyleBoxFlat:
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(fill, 0.99)
	plate.border_color = edge
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(UiTokens.RADIUS)
	plate.shadow_size = 2
	plate.shadow_color = OUTLINE
	return plate


static func pill(canvas: CanvasItem, rect: Rect2, fill: Color, border: Color, alpha := 1.0) -> void:
	var c := clampf(minf(rect.size.x, rect.size.y) * 0.24, 3.0, CHAMFER)
	var outer := chamfer_poly(rect.grow(1.5), c + 1.0)
	var inner := chamfer_poly(rect, c)
	canvas.draw_colored_polygon(outer, Color(OUTLINE, OUTLINE.a * alpha))
	canvas.draw_colored_polygon(inner, Color(fill, fill.a * alpha))
	canvas.draw_line(rect.position + Vector2(c, 1.0), Vector2(rect.end.x - c, rect.position.y + 1.0),
		Color(border, 0.5 * alpha), 1.0)


static func badge_circle(canvas: CanvasItem, center: Vector2, radius: float, fill: Color, border: Color, alpha := 1.0) -> void:
	canvas.draw_circle(center, radius + 2.0, Color(OUTLINE, OUTLINE.a * alpha))
	canvas.draw_circle(center, radius, Color(fill, fill.a * alpha))
	canvas.draw_arc(center, radius - 0.8, 0.0, TAU, 24, Color(border, border.a * alpha), 2.0, false)


static func chamfer_poly(rect: Rect2, c: float) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position + Vector2(c, 0.0), Vector2(rect.end.x - c, rect.position.y),
		Vector2(rect.end.x, rect.position.y + c), rect.end - Vector2(0.0, c),
		rect.end - Vector2(c, 0.0), Vector2(rect.position.x + c, rect.end.y),
		Vector2(rect.position.x, rect.end.y - c), rect.position + Vector2(0.0, c),
	])


static func panel(canvas: CanvasItem, rect: Rect2, which: int = UiTokens.Hand.FLEET, alpha := 1.0) -> void:
	if UiTokens.nine_patch_texture(which) != null:
		hand_plate(canvas, rect, which, alpha)
		return
	var outline := chamfer_poly(rect, CHAMFER)
	canvas.draw_colored_polygon(outline, Color(UiTokens.hand_fill(which), 0.92 * alpha))
	var closed := outline.duplicate()
	closed.append(outline[0])
	canvas.draw_polyline(closed, Color(UiTokens.hand_edge(which), alpha), 2.0, false)


# The one ground a mark may stand on: a small dark plate with a worn upper edge.
static func steel_plate(canvas: CanvasItem, rect: Rect2, alpha := 1.0) -> void:
	canvas.draw_style_box(_steel(alpha), rect)
	canvas.draw_line(rect.position + Vector2(5.0, 1.0), Vector2(rect.end.x - 5.0, rect.position.y + 1.0), Color(UiTokens.STEEL_EDGE.lightened(0.3), 0.7 * alpha), 1.0)


static var _steel_box: StyleBoxFlat


static func reset_for_tests() -> void:
	_steel_box = null


static func _steel(alpha: float) -> StyleBoxFlat:
	if _steel_box == null:
		_steel_box = instrument_plate(UiTokens.STEEL_FILL)
		_steel_box.shadow_size = 4
		_steel_box.shadow_offset = Vector2(0.0, 2.0)
	_steel_box.bg_color = Color(UiTokens.STEEL_FILL, 0.96 * alpha)
	_steel_box.border_color = Color(UiTokens.STEEL_EDGE, alpha)
	_steel_box.shadow_color = Color(0.0, 0.0, 0.0, 0.32 * alpha)
	return _steel_box
