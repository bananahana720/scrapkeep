extends StyleBox

const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Palette := preload("res://src/core/palette.gd")


enum Kind { PLATE, TAG }

const Hand := UiTokens.Hand
const FRAME_THICKNESS := {
	Hand.KEEPER: 24.0,
	Hand.FLEET: 24.0,
	Hand.OLD_WORKS: 23.0,
	Hand.ROGUE: 19.0,
}
const INNER_CLEARANCE := 8.0
const TAPE := Vector2(40.0, 13.0)
const STAMP := 11.0
const STAMP_GAP := 6.0


static func inner_margin(which: int = Hand.KEEPER) -> float:
	return float(FRAME_THICKNESS.get(which, 24.0)) + INNER_CLEARANCE

var kind := Kind.PLATE
var hand: int = Hand.KEEPER
var border_color := Palette.SAND
var bg_color := Color(UiTokens.INK, UiTokens.PLATE_ALPHA)
var border_width := 2.0
var serial := 0
var rivets := true
var tape := -1.0
var hole := true
var fade := 1.0
var tilt := 0.0
var halftone := false
var dividers := PackedFloat32Array()
var stamped := false
var seam := Palette.ANCIENT
var textured := false


static func plate(edge: Color, serial_value: int, fill := Color(Palette.CHARCOAL, 0.94), width := 2.0, tape_at := -1.0) -> StyleBox:
	var box = new()
	box.border_color = edge
	box.bg_color = fill
	box.border_width = width
	box.serial = serial_value
	box.tape = tape_at
	return box


static func tag(edge: Color, serial_value: int, punched := true) -> StyleBox:
	var box = new()
	box.kind = Kind.TAG
	box.border_color = edge
	box.bg_color = Palette.CHARCOAL.lerp(Color(edge, 1.0), 0.14)
	box.border_width = 1.0
	box.serial = serial_value
	box.rivets = false
	box.hole = punched
	box.content_margin_left = 14.0 if punched else 5.0
	box.content_margin_right = 6.0 if punched else 5.0
	box.content_margin_top = 1.0
	box.content_margin_bottom = 2.0
	return box


static func hand_plate(which: int, serial_value: int, kindness := false) -> StyleBox:
	var row: Dictionary = UiTokens.HANDS[which]
	var box = new()
	box.hand = which
	box.border_color = row.edge
	box.bg_color = Color(row.fill, UiTokens.PLATE_ALPHA)
	box.serial = serial_value
	box.rivets = which == Hand.KEEPER
	box.halftone = which == Hand.KEEPER
	box.tilt = row.tilt * (2.0 * quirk(serial_value, 8) - 1.0)
	box.stamped = which == Hand.FLEET
	box.textured = true
	if which == Hand.OLD_WORKS:
		box.seam = row.kindness_seam if kindness else row.seam
	return box


static func hand_tag(which: int, serial_value: int) -> StyleBox:
	var row: Dictionary = UiTokens.HANDS[which]
	var box = tag(row.edge, serial_value, which == Hand.KEEPER)
	box.hand = which
	box.bg_color = Color(row.fill, 1.0) if which != Hand.KEEPER else box.bg_color
	return box


static func lawful(which: int, color: Color, kindness := false) -> bool:
	if _near(color, Palette.ARC):
		return false
	if _near(color, Palette.BRASS) and which != Hand.FLEET:
		return false
	if _near(color, Palette.KINDNESS) and not (which == Hand.OLD_WORKS and kindness):
		return false
	return true


static func _near(a: Color, b: Color) -> bool:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.08


static func stamp_reach(width := 2.0) -> float:
	return width + 3.0 + STAMP_GAP + 2.0 * STAMP


static func stamp(canvas: CanvasItem, text: String, font: Font, font_size: int, color: Color, edge: Color, serial_value: int,
		at: Vector2, align := HORIZONTAL_ALIGNMENT_CENTER, which: int = Hand.KEEPER) -> Rect2:
	var box := tag(edge, serial_value) if which == Hand.KEEPER else hand_tag(which, serial_value)
	var rect := stamp_rect(box, text, font, font_size, at, align)
	canvas.draw_style_box(box, rect)
	canvas.draw_string(font, rect.position + Vector2(box.content_margin_left, box.content_margin_top + font.get_ascent(font_size)), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return rect


static func stamp_rect(box: StyleBox, text: String, font: Font, font_size: int, at: Vector2, align := HORIZONTAL_ALIGNMENT_CENTER) -> Rect2:
	var inner := Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, font.get_height(font_size))
	var size := inner + Vector2(box.content_margin_left + box.content_margin_right, box.content_margin_top + box.content_margin_bottom)
	var anchor := 1.0 if align == HORIZONTAL_ALIGNMENT_RIGHT else (0.0 if align == HORIZONTAL_ALIGNMENT_LEFT else 0.5)
	return Rect2(Vector2(at.x - size.x * anchor, at.y - size.y * 0.5), size)


static func wear(color: Color, serial_value: int, amount := 0.1) -> Color:
	return Color.from_hsv(color.h, color.s, clampf(color.v * (1.0 + amount * (2.0 * quirk(serial_value, 7) - 1.0)), 0.0, 1.0), color.a)


static func quirk(serial_value: int, slot: int) -> float:
	return fposmod(sin(float(posmod(serial_value, 9973)) * 12.9898 + float(slot) * 78.233) * 43758.5453, 1.0)


static func draw_tape(item: RID, at: Vector2, angle: float, size := TAPE, alpha := 1.0) -> void:
	_emit(item, _tape_parts(at, angle, size, alpha))


static func _tape_parts(at: Vector2, angle: float, size: Vector2, alpha: float) -> Array:
	var along := Vector2.from_angle(angle)
	var across := Vector2(-along.y, along.x)
	var half := size * 0.5
	var points := PackedVector2Array()
	for i in 4:
		points.append(at + along * (half.x - (3.0 if i % 2 == 1 else 0.0)) + across * lerpf(-half.y, half.y, i / 3.0))
	for i in 4:
		points.append(at - along * (half.x - (3.0 if i % 2 == 0 else 0.0)) + across * lerpf(half.y, -half.y, i / 3.0))
	return [
		_poly("tape", points, Color(Palette.SAND, 0.42 * alpha)),
		_segment("tape", at - along * (half.x - 4.0) - across * (half.y - 2.5), at + along * (half.x - 4.0) - across * (half.y - 2.5),
			Color(Palette.SAND, 0.3 * alpha), 1.0),
	]


func _draw(item: RID, rect: Rect2) -> void:
	if textured and kind == Kind.PLATE and bg_color.a > 0.0 and minf(rect.size.x, rect.size.y) >= 32.0 and UiTokens.nine_patch_texture(hand) != null:
		var lean := 0.0 if UiTokens.reduced_motion or hand != Hand.KEEPER else tilt
		var alpha := clampf(fade, 0.0, 1.0)
		var s := UiDraw.draw_nine_patch_rid(item, rect, hand, alpha, lean, true)
		_emit_textured_overlays(item, rect, s, alpha, lean)
		return
	_emit(item, parts(rect))


func draw_transformed(item: RID, rect: Rect2, base_xform: Transform2D) -> void:
	if textured and kind == Kind.PLATE and bg_color.a > 0.0 and minf(rect.size.x, rect.size.y) >= 32.0 and UiTokens.nine_patch_texture(hand) != null:
		var lean := 0.0 if UiTokens.reduced_motion or hand != Hand.KEEPER else tilt
		var alpha := clampf(fade, 0.0, 1.0)
		var s := UiDraw.draw_nine_patch_rid(item, rect, hand, alpha, lean, true, base_xform)
		RenderingServer.canvas_item_add_set_transform(item, base_xform)
		_emit_textured_overlays(item, rect, s, alpha, lean)
		return
	RenderingServer.canvas_item_add_set_transform(item, base_xform)
	_emit(item, parts(rect))


func _emit_textured_overlays(item: RID, rect: Rect2, s: float, alpha: float, lean: float) -> void:
	var overlays := []
	var inset := 16.0 * s
	var p := rect.position
	var e := rect.end
	if not _near(border_color, UiTokens.hand_edge(hand)) and rect.size.x > inset * 2.0 + 8.0 and rect.size.y > inset * 2.0 + 8.0:
		var inner := rect.grow(-inset)
		var pts := PackedVector2Array([
			inner.position, Vector2(inner.end.x, inner.position.y), inner.end,
			Vector2(inner.position.x, inner.end.y), inner.position,
		])
		overlays.append(_line("accent", pts, Color(border_color, border_color.a * alpha), 2.0, true))
	if hand == Hand.KEEPER and tape >= 0.0:
		var x := lerpf(p.x + 28.0 * s + TAPE.x * 0.5, e.x - 28.0 * s - TAPE.x * 0.5, tape)
		overlays.append_array(_tape_parts(Vector2(x, p.y + 2.0), (quirk(serial, 6) - 0.5) * 0.24, TAPE, alpha))
	elif hand == Hand.FLEET:
		for at in dividers:
			var y := lerpf(p.y + inset, e.y - inset, clampf(at, 0.0, 1.0))
			overlays.append(_segment("divider", Vector2(p.x + inset + 4.0, y), Vector2(e.x - inset - 4.0, y), Color(border_color, 0.5 * alpha), 1.0))
		var stamp_side := 2.0 * (inset + STAMP + STAMP_GAP) + 24.0
		if stamped and rect.size.x >= stamp_side and rect.size.y >= stamp_side:
			var radius := STAMP * minf(s, 1.0)
			var at := e - Vector2(inset + radius + STAMP_GAP, inset + radius + STAMP_GAP)
			var ring := PackedVector2Array()
			for i in 25:
				ring.append(at + Vector2.from_angle(TAU * i / 24.0) * radius)
			var ink := Color(border_color, 0.42 * alpha)
			overlays.append(_line("stamp", ring, ink, 1.4, true))
			var dir := Vector2.from_angle(-0.35 + 0.2 * quirk(serial, 9))
			overlays.append(_segment("stamp", at - dir * (radius - 3.0), at + dir * (radius - 3.0), ink, 1.8))
	elif hand == Hand.OLD_WORKS and not _near(seam, Palette.ANCIENT):
		var y := e.y - inset - 2.0
		var mid := rect.get_center().x
		var half := clampf(rect.size.x * 0.04, 3.0, 8.0)
		overlays.append(_line("seam", PackedVector2Array([
			Vector2(p.x + inset + 4.0, y), Vector2(mid - half, y), Vector2(mid - half, y - half),
			Vector2(mid + half, y - half), Vector2(mid + half, y), Vector2(e.x - inset - 4.0, y),
		]), Color(seam, alpha), 2.2))
	if overlays.is_empty():
		return
	if lean != 0.0:
		var centre := rect.get_center()
		for part in overlays:
			var turned := PackedVector2Array()
			for point in part.points:
				turned.append(centre + (point - centre).rotated(lean))
			part.points = turned
	_emit(item, overlays)


func parts(rect: Rect2) -> Array:
	var out: Array
	match hand:
		Hand.FLEET:
			out = _fleet(rect)
		Hand.OLD_WORKS:
			out = _old_works(rect)
		Hand.ROGUE:
			out = _rogue(rect)
		_:
			out = _keeper(rect)
	if fade < 1.0 and hand != Hand.KEEPER:
		for part in out:
			part.color = Color(part.color, part.color.a * fade)
	var lean := 0.0 if UiTokens.reduced_motion or hand != Hand.KEEPER else tilt
	if lean != 0.0:
		var centre := rect.get_center()
		for part in out:
			var turned := PackedVector2Array()
			for point in part.points:
				turned.append(centre + (point - centre).rotated(lean))
			part.points = turned
	return out


func _keeper(rect: Rect2) -> Array:
	var out := []
	var small := minf(rect.size.x, rect.size.y)
	var base := clampf(small * 0.18, 2.0, 9.0) if kind == Kind.PLATE else clampf(small * 0.22, 2.0, 5.0)
	var cut := []
	for i in 4:
		cut.append(base * (0.45 + 1.1 * quirk(serial, i)))
	var p := rect.position
	var e := rect.end
	var outline := PackedVector2Array([
		Vector2(p.x + cut[0], p.y), Vector2(e.x - cut[1], p.y), Vector2(e.x, p.y + cut[1]), Vector2(e.x, e.y - cut[2]),
		Vector2(e.x - cut[2], e.y), Vector2(p.x + cut[3], e.y), Vector2(p.x, e.y - cut[3]), Vector2(p.x, p.y + cut[0]),
	])
	if bg_color.a > 0.0:
		out.append(_poly("fill", outline, Color(bg_color, bg_color.a * fade)))
	if kind == Kind.PLATE and bg_color.a > 0.0:
		var lip := 2.0 + 2.0 * quirk(serial, 4)
		out.append(_poly("lip", PackedVector2Array([
			Vector2(p.x + cut[3], e.y - lip), Vector2(e.x - cut[2], e.y - lip), outline[4], outline[5],
		]), Color(Palette.CHARCOAL.darkened(0.5), 0.55 * fade)))
		var shine := Color.from_hsv(border_color.h, border_color.s * 0.5, minf(border_color.v * 1.25, 1.0), 0.18 * fade)
		var inset := border_width + 1.0 + quirk(serial, 5)
		out.append(_line("shine", PackedVector2Array([
			Vector2(p.x + inset, e.y - cut[3] - inset), Vector2(p.x + inset, p.y + cut[0] + inset),
			Vector2(p.x + cut[0] + inset, p.y + inset), Vector2(e.x - cut[1] - inset, p.y + inset),
		]), shine, 1.5))
	if halftone and kind == Kind.PLATE and small >= 48.0:
		out.append_array(_halftone(rect, cut))
	var closed := outline.duplicate()
	closed.append(outline[0])
	out.append(_line("edge", closed, Color(border_color, border_color.a * fade), border_width, true))
	if kind == Kind.TAG:
		if hole:
			var at := Vector2(p.x + 6.5, rect.get_center().y)
			out.append(_circle("hole", at, 2.4, Color(border_color, 0.7 * fade)))
			out.append(_circle("hole", at, 1.5, Color(Palette.CHARCOAL.darkened(0.5), fade)))
		return out
	if rivets and small >= 48.0:
		var corners := [p, Vector2(e.x, p.y), e, Vector2(p.x, e.y)]
		for i in 4:
			var inward: Vector2 = (rect.get_center() - corners[i]).sign()
			var at: Vector2 = corners[i] + inward * (cut[i] * 0.5 + border_width + 5.0)
			out.append(_circle("rivet", at, 3.6, Color.from_hsv(border_color.h, border_color.s, border_color.v * 0.55, fade)))
			out.append(_circle("rivet", at - Vector2(1.0, 1.0), 1.4, Color(Palette.SAND, 0.55 * fade)))
	if tape >= 0.0:
		var x := lerpf(p.x + cut[0] + TAPE.x * 0.5, e.x - cut[1] - TAPE.x * 0.5, tape)
		out.append_array(_tape_parts(Vector2(x, p.y + 1.0), (quirk(serial, 6) - 0.5) * 0.24, TAPE, fade))
	return out


func _halftone(rect: Rect2, cut: Array) -> Array:
	var out := []
	var step := 5.0
	var dot := Color(border_color, 0.22 * fade)
	for corner in [0, 2]:
		var origin := rect.position if corner == 0 else rect.end
		var inward := Vector2.ONE if corner == 0 else -Vector2.ONE
		var start: float = cut[corner] + border_width + 16.0
		for row in 4:
			for col in 4 - row:
				var at := origin + inward * Vector2(start + col * step, border_width + 4.0 + row * step)
				out.append(_circle("halftone", at, 1.6 - 0.3 * (row + col), dot))
	return out


func _fleet(rect: Rect2) -> Array:
	var out := []
	var p := rect.position
	var e := rect.end
	var notch := clampf(minf(rect.size.x, rect.size.y) * 0.2, 3.0, 10.0)
	var outline := PackedVector2Array([
		p, Vector2(e.x - notch, p.y), Vector2(e.x - notch, p.y + notch), Vector2(e.x, p.y + notch), e, Vector2(p.x, e.y),
	])
	if bg_color.a > 0.0:
		out.append(_poly("fill", outline, bg_color))
	var closed := outline.duplicate()
	closed.append(outline[0])
	out.append(_line("edge", closed, border_color, border_width, true))
	if kind == Kind.TAG:
		return out
	var inset := border_width + 3.0
	var inner := PackedVector2Array([
		p + Vector2(inset, inset), Vector2(e.x - notch - inset, p.y + inset), Vector2(e.x - notch - inset, p.y + notch + inset),
		Vector2(e.x - inset, p.y + notch + inset), e - Vector2(inset, inset), Vector2(p.x + inset, e.y - inset), p + Vector2(inset, inset),
	])
	out.append(_line("bezel", inner, Color(border_color, 0.45), 1.0, true))
	for at in dividers:
		var y := lerpf(p.y + inset, e.y - inset, clampf(at, 0.0, 1.0))
		out.append(_segment("divider", Vector2(p.x + inset + 4.0, y), Vector2(e.x - inset - 4.0, y), Color(border_color, 0.5), 1.0))
	var stamp_side := 2.0 * (inset + STAMP + STAMP_GAP)
	if stamped and rect.size.x >= stamp_side and rect.size.y >= stamp_side:
		var radius := STAMP
		var at := e - Vector2(inset + radius + STAMP_GAP, inset + radius + STAMP_GAP)
		var ring := PackedVector2Array()
		for i in 25:
			ring.append(at + Vector2.from_angle(TAU * i / 24.0) * radius)
		var ink := Color(border_color, 0.5)
		out.append(_line("stamp", ring, ink, 1.5, true))
		var lean := Vector2.from_angle(-0.35 + 0.2 * quirk(serial, 9))
		out.append(_segment("stamp", at - lean * (radius - 3.0), at + lean * (radius - 3.0), ink, 2.0))
	return out


func _old_works(rect: Rect2) -> Array:
	var out := []
	var p := rect.position
	var e := rect.end
	var outline := PackedVector2Array([p, Vector2(e.x, p.y), e, Vector2(p.x, e.y)])
	if bg_color.a > 0.0:
		out.append(_poly("fill", outline, bg_color))
	var closed := outline.duplicate()
	closed.append(outline[0])
	out.append(_line("edge", closed, border_color, 1.0, true))
	if kind == Kind.TAG:
		return out
	var inset := 4.0
	out.append(_segment("glass", Vector2(p.x + inset, p.y + inset), Vector2(e.x - inset, p.y + inset), Color(UiTokens.HANDS[Hand.OLD_WORKS].ink, 0.12), 1.0))
	var y := e.y - inset - 1.0
	var mid := rect.get_center().x
	var half := clampf(rect.size.x * 0.04, 3.0, 8.0)
	out.append(_line("seam", PackedVector2Array([
		Vector2(p.x + inset, y), Vector2(mid - half, y), Vector2(mid - half, y - half), Vector2(mid + half, y - half),
		Vector2(mid + half, y), Vector2(e.x - inset, y),
	]), seam, 2.0))
	return out


func _rogue(rect: Rect2) -> Array:
	var out := []
	var p := rect.position
	var e := rect.end
	if bg_color.a > 0.0:
		out.append(_poly("fill", PackedVector2Array([p, Vector2(e.x, p.y), e, Vector2(p.x, e.y)]), bg_color))
	var arm := clampf(minf(rect.size.x, rect.size.y) * 0.2, 4.0, 14.0)
	var corners := [p, Vector2(e.x, p.y), e, Vector2(p.x, e.y)]
	for at: Vector2 in corners:
		var inward := (rect.get_center() - at).sign()
		out.append(_line("tick", PackedVector2Array([at + Vector2(inward.x * arm, 0.0), at, at + Vector2(0.0, inward.y * arm)]), border_color, 2.0))
	if kind == Kind.PLATE:
		var mid := rect.get_center().x
		out.append(_segment("tick", Vector2(mid, p.y), Vector2(mid, p.y + arm * 0.5), border_color, 2.0))
		out.append(_segment("tick", Vector2(mid, e.y), Vector2(mid, e.y - arm * 0.5), border_color, 2.0))
	return out


static func _poly(role: String, points: PackedVector2Array, color: Color) -> Dictionary:
	return {"role": role, "shape": "poly", "points": points, "color": color, "width": 0.0, "radius": 0.0, "aa": false}


static func _line(role: String, points: PackedVector2Array, color: Color, width: float, aa := false) -> Dictionary:
	return {"role": role, "shape": "line", "points": points, "color": color, "width": width, "radius": 0.0, "aa": aa}


static func _segment(role: String, from: Vector2, to: Vector2, color: Color, width: float) -> Dictionary:
	return {"role": role, "shape": "segment", "points": PackedVector2Array([from, to]), "color": color, "width": width, "radius": 0.0, "aa": false}


static func _circle(role: String, at: Vector2, radius: float, color: Color) -> Dictionary:
	return {"role": role, "shape": "circle", "points": PackedVector2Array([at]), "color": color, "width": 0.0, "radius": radius, "aa": false}


static func _emit(item: RID, list: Array) -> void:
	for part in list:
		match part.shape:
			"poly":
				RenderingServer.canvas_item_add_polygon(item, part.points, PackedColorArray([part.color]))
			"line":
				RenderingServer.canvas_item_add_polyline(item, part.points, PackedColorArray([part.color]), part.width, part.aa)
			"segment":
				RenderingServer.canvas_item_add_line(item, part.points[0], part.points[1], part.color, part.width)
			"circle":
				RenderingServer.canvas_item_add_circle(item, part.points[0], part.radius, part.color)
