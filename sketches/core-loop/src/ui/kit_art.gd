extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Icons := preload("res://src/ui/icons.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Art := preload("res://src/ui/choice_pictures.gd")
const KitChoices := preload("res://src/ui/kit_choices.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")


const SIZE := Vector2(448.0, 524.0)
const PICTURE := Rect2(14.0, 14.0, 420.0, 274.0)
const SOCKET := Rect2(30.0, 265.0, 76.0, 76.0)
const GLOW := preload("res://assets/ui/kit_glow.svg")
const GLINT_PERIOD := 2.1
const PRESS_AT := Vector2(128.0, 256.0)
const PRESS_H := 32.0
# Between a quantity and its words.
const NUMBER_GAP := 9.0
const PRESS_GAP := 6.0
const FLUTTER := {
	"picture": preload("res://assets/ui/kit_flutter.svg"),
	"mark": preload("res://assets/ui/kit_flutter_mark.svg"),
	"ink": Color("80ffdf"),
	"shadow": Color("122a30"),
	"lights": [Vector2(64, 115), Vector2(215, 53), Vector2(355, 107)],
	"tap": "sparks", "hold": "Hold", "charged": "pulses",
}
const LANCE := {
	"picture": preload("res://assets/ui/kit_lance.svg"),
	"mark": preload("res://assets/ui/kit_lance_mark.svg"),
	"ink": Color("ffbd67"),
	"shadow": Color("321e27"),
	"lights": [Vector2(94, 216), Vector2(229, 131), Vector2(370, 49)],
	"tap": "bolt", "hold": "Hold longer", "charged": "piercing lance",
}
const CARDS := {
	"s_static_flutter": FLUTTER, "p_static_flutter": FLUTTER,
	"s_rail_lance": LANCE, "p_rail_lance": LANCE,
}


static func for_node(id: String) -> Dictionary:
	if KitChoices.CARDS.has(id):
		return Art.face(KitChoices.CARDS[id][0])
	return CARDS.get(id, {})


static func pick_key(key: String, focused: bool) -> String:
	if not Glyphs.is_pad():
		return key
	if focused:
		return "pad_a"
	return "pad_dl" if key == "key_1" else "pad_dr"


static func comparisons(node: Dictionary, art: Dictionary, world_one := false, shell := false, piece := "") -> Array:
	if not art.has("tap"):
		return KitChoices.rows(node.id, world_one, shell, piece)
	var pattern: Dictionary = node.get("pattern", {})
	if pattern.has("forked_lead"):
		var lead: Dictionary = pattern.forked_lead
		var piercing: bool = lead.set.get("pierce", 0) > 0
		return [
			["Hold", str(lead.set.count), "piercing bolt" if piercing else "sparks"],
			["%d%%" % roundi(100.0 * lead.mul.damage), "damage per bolt" if piercing else "damage per spark"],
		]
	var stats: Dictionary = pattern.get("arc_caster", {}).get("set", {})
	return [
		["Tap", str(stats.get("spark_count", 1)), art.tap],
		[art.hold, str(stats.get("charge_pulses", 1)), art.charged],
	]


static func glint(canvas: CanvasItem, art: Dictionary, clock: float, picture := PICTURE) -> int:
	var drawn := 0
	for i: int in art.lights.size():
		var phase := (clock - i * 0.46) / 0.72
		if phase <= 0.0 or phase >= 1.0:
			continue
		var at: Vector2 = picture.position + art.lights[i] * picture.size / PICTURE.size
		var shine := sin(phase * PI)
		var r := 46.0 * shine
		if r < 0.5:
			continue
		canvas.draw_texture_rect(GLOW, Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(art.ink, shine * 0.75))
		var points := PackedVector2Array()
		for j in 8:
			var length := r * (1.0 if j % 4 == 0 else 0.77 if j % 2 == 0 else 0.13)
			points.append(at + Vector2.from_angle(PI * j / 4.0 + phase * 0.65 - 0.32) * length)
		canvas.draw_colored_polygon(points, Color(Color.WHITE, shine))
		drawn += 1
	return drawn


static func focus_transform(lit: bool, lift: float) -> Transform2D:
	var rm := UiTokens.reduced_motion
	var s := 1.0 + 0.04 * lift if lit else lerpf(0.955, 1.0, lift)
	var dy := (0.0 if rm else -3.0 * lift) if lit else (0.0 if rm else 2.0 * (1.0 - lift))
	var pivot := SIZE * 0.5
	return Transform2D(0.0, Vector2.ONE * s, 0.0, pivot + Vector2(0.0, dy) - pivot * s)


static func draw_face(canvas: Control, art: Dictionary, node: Dictionary, rows: Array, key: String, lit: bool, lift: float, breath := 0.5) -> void:
	var frame := Rect2(Vector2.ZERO, SIZE)
	var edge := Palette.SODIUM if lit else Palette.COPPER.darkened(0.28)
	var xform := focus_transform(lit, lift)
	canvas.draw_set_transform_matrix(xform)
	if lit:
		# Soft warm drop shadow and gently breathing luminous halo separate the focused card forward.
		var pulse := 0.5 + 0.5 * breath
		canvas.draw_rect(Rect2(frame.position + Vector2(-4.0, 10.0), frame.size + Vector2(8.0, 4.0)), Color(0.02, 0.02, 0.03, 0.5))
		canvas.draw_texture_rect(GLOW, frame.grow(58.0 + 20.0 * lift + 10.0 * pulse), false, Color(Palette.SODIUM, 0.36 + 0.14 * lift + 0.10 * pulse))
		canvas.draw_texture_rect(GLOW, frame.grow(28.0 + 8.0 * pulse), false, Color(art.ink, 0.26 + 0.12 * lift + 0.08 * pulse))
		draw_corners(canvas, frame.grow(6.0 + 3.0 * lift + 2.0 * pulse))
	canvas.draw_rect(frame.grow(-13.0), art.shadow)
	canvas.draw_texture_rect(art.picture, PICTURE, false)
	canvas.draw_rect(PICTURE, Color(0.05, 0.06, 0.10, 0.76), false, 3.0)
	if lit:
		# Crisp lit top banner and warm outer/inner bevel on the focused card.
		canvas.draw_rect(Rect2(14.0, 8.0, SIZE.x - 28.0, 6.0), Palette.SODIUM)
		canvas.draw_rect(frame.grow(-6.0), Color(Palette.SODIUM, 0.92), false, 4.0)
		canvas.draw_rect(frame.grow(-10.0), Color(Palette.LEDGER_CREAM, 0.65), false, 1.5)
	else:
		canvas.draw_rect(Rect2(frame.position + Vector2(-2.0, 6.0), frame.size + Vector2(4.0, 2.0)), Color(0.02, 0.02, 0.03, 0.35))
		canvas.draw_rect(frame.grow(-11.0), Color(Palette.COPPER, 0.65), false, 2.0)
		canvas.draw_rect(frame.grow(-14.0), Color(Palette.SODIUM, 0.22), false, 1.0)
	canvas.draw_line(Vector2(14, 288), Vector2(434, 288), edge, 3.5 if lit else 2.2)
	# Engraved diamond finial on the right edge of the artwork divider gives both cards collector-artifact polish.
	for fx in [426.0]:
		var dm := Vector2(fx, 288.0)
		canvas.draw_colored_polygon(PackedVector2Array([dm + Vector2(0, -5), dm + Vector2(5, 0), dm + Vector2(0, 5), dm + Vector2(-5, 0)]), edge)
	# Engraved corner ticks inside the art window.
	for sx in [18.0, 430.0]:
		for sy in [18.0, 282.0]:
			var dx := 10.0 if sx < 200.0 else -10.0
			var dy := 10.0 if sy < 150.0 else -10.0
			canvas.draw_line(Vector2(sx, sy), Vector2(sx + dx, sy), Color(Palette.SODIUM, 0.7 if lit else 0.38), 1.5)
			canvas.draw_line(Vector2(sx, sy), Vector2(sx, sy + dy), Color(Palette.SODIUM, 0.7 if lit else 0.38), 1.5)
	# The small tab identifies the original ability. The socket holds what it becomes.
	var tab := Rect2(24, 24, 52, 52)
	UiDraw.pill(canvas, tab, Palette.CHARCOAL, Palette.COPPER)
	var id := String(node.get("icon", ""))
	canvas.draw_texture_rect(Icons.texture(id), tab.grow(-2.0), false, Icons.tint(id, Palette.SAND))
	canvas.draw_texture_rect(GLOW, SOCKET.grow(20.0 if lit else 12.0), false, Color(art.ink, 0.55 if lit else 0.28))
	UiDraw.pill(canvas, SOCKET, Palette.CHARCOAL, Palette.LEDGER_CREAM if lit else edge)
	canvas.draw_texture_rect(art.mark, SOCKET.grow(-2.0), false)
	draw_press(canvas, press_keys(String(node.get("id", ""))))
	var font := UiFonts.face(UiTokens.Hand.KEEPER)
	var title_size := fit(font, node.name, 300.0, UiTokens.HEADING)
	canvas.draw_string(font, Vector2(121, 329), node.name, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, Palette.LEDGER_CREAM)
	for i in rows.size():
		_draw_comparison(canvas, rows[i], art.ink, 374.0 + i * 54.0, i, node)
	draw_pick_key(canvas, Vector2(SIZE.x * 0.5, SIZE.y - 41.0), 184.0, pick_key(key, lit), lit, lift)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


# The keys that make a craft turn's move happen, beside its mark. None for any other upgrade.
static func press_keys(id: String) -> Array[String]:
	return Glyphs.of_press(CraftTurns.press(id))


static func draw_press(canvas: Control, keys: Array[String]) -> void:
	if keys.is_empty():
		return
	var width := -PRESS_GAP
	for key in keys:
		width += Keycap.size_of(key, PRESS_H).x + PRESS_GAP
	var at := PRESS_AT
	UiDraw.steel_plate(canvas, Rect2(at.x - 10.0, at.y - PRESS_H * 0.5 - 6.0, width + 20.0, PRESS_H + 12.0))
	for key in keys:
		var room := Keycap.size_of(key, PRESS_H).x
		var drawn := Keycap.is_mouse(key)
		Keycap.draw(canvas, at + Vector2(room * 0.5, 0.0), key, Palette.LEDGER_CREAM if drawn else UiTokens.INK, PRESS_H,
			Palette.LEDGER_CREAM, Palette.LEDGER_CREAM.darkened(0.35))
		at.x += room + PRESS_GAP


static func fit(font: Font, text: String, width: float, preferred: int) -> int:
	var px := preferred
	while px > UiTokens.CAPTION and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	return px


static func draw_pick_key(canvas: Control, at: Vector2, reach: float, key: String, lit: bool, lift: float) -> void:
	var edge := Palette.SODIUM if lit else Palette.COPPER
	for side: float in [-1.0, 1.0]:
		var start := at + Vector2.RIGHT * side * 51.0
		canvas.draw_line(start, at + Vector2.RIGHT * side * reach, Color(edge, 0.58), 1.5)
		if lit:
			var tip := at + Vector2.RIGHT * side * (31.0 + 4.0 * (1.0 - lift))
			canvas.draw_colored_polygon(PackedVector2Array([tip, start + Vector2(0, -10), start + Vector2(0, 10)]), edge)
	Keycap.draw(canvas, at, key, Palette.CHARCOAL if lit else Palette.LEDGER_CREAM, 42.0,
		Palette.LEDGER_CREAM if lit else Palette.CHARCOAL, edge)
	if key == "pad_dl" or key == "pad_dr":
		var direction := -1.0 if key == "pad_dl" else 1.0
		var point := at + Vector2(direction * 37.0, 0.0)
		var tail := point - Vector2(direction * 9.0, 0.0)
		canvas.draw_polyline(PackedVector2Array([tail + Vector2.UP * 9.0, point, tail + Vector2.DOWN * 9.0]),
			Palette.LEDGER_CREAM, 4.0, true)


static func _draw_comparison(canvas: Control, row: Array, ink: Color, y: float, idx := 0, node := {}) -> void:
	var strip := Rect2(26.0, y - 24.0, SIZE.x - 52.0, 48.0)
	canvas.draw_colored_polygon(UiDraw.chamfer_poly(strip, 6.0), Color("0a1016b8"))
	var poly := UiDraw.chamfer_poly(strip, 6.0)
	poly.append(poly[0])
	canvas.draw_polyline(poly, Color(ink, 0.28), 1.2, true)
	if row.size() <= 2:
		draw_effect(canvas, strip, row, ink)
		return
	# Subtle shape-coded input mark: diamond for Tap burst, solid chevron bar for Hold charge.
	var mark_at := Vector2(40.0, y)
	if row[0] == "Tap":
		canvas.draw_colored_polygon(PackedVector2Array([
			mark_at + Vector2(0, -5), mark_at + Vector2(5, 0), mark_at + Vector2(0, 5), mark_at + Vector2(-5, 0)
		]), Color(ink, 0.9))
	else:
		canvas.draw_rect(Rect2(mark_at + Vector2(-5, -3), Vector2(10, 6)), Color(ink, 0.9))
	var label_px := fit(UiFonts.bold(), String(row[0]), 108.0, UiTokens.CAPTION)
	UiDraw.text(canvas, 50.0, y, row[0], label_px, Palette.SAND)
	# Crisp numeric payoff badge with clean air after "Hold longer".
	var badge := Rect2(166.0, y - 16.0, 42.0, 32.0)
	UiDraw.pill(canvas, badge, Color("141d24"), Color(ink, 0.78))
	var font := UiFonts.face(UiTokens.Hand.KEEPER)
	var num_px := fit(font, String(row[1]), 34.0, UiTokens.LABEL)
	var base := y + (font.get_ascent(num_px) - font.get_descent(num_px)) * 0.5
	canvas.draw_string(font, Vector2(badge.position.x, base), row[1], HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, num_px, ink)
	var payload_x := 220.0
	var payload_px := fit(UiFonts.bold(), String(row[2]), strip.end.x - payload_x - 14.0, UiTokens.LABEL)
	UiDraw.text(canvas, payload_x, y, row[2], payload_px, Palette.LEDGER_CREAM)
	# Draw bold visual quantity pips on the right edge reflecting actual node data (no extra text).
	var pattern: Dictionary = node.get("pattern", {})
	var stats: Dictionary = pattern.get("arc_caster", pattern.get("forked_lead", {})).get("set", {})
	if idx == 0 and (stats.has("spark_count") or stats.has("count")):
		var count := clampi(int(row[1]), 1, 6)
		for p in count:
			var px := strip.end.x - 16.0 - p * 10.0
			canvas.draw_circle(Vector2(px, y), 3.6, Color(ink, 0.94))
	elif idx == 1 and int(stats.get("charge_pierce", 0)) > 0:
		var arrow_tip := Vector2(strip.end.x - 15.0, y)
		canvas.draw_line(arrow_tip + Vector2(-28.0, 0.0), arrow_tip, Color(ink, 0.95), 2.8, true)
		canvas.draw_colored_polygon(PackedVector2Array([arrow_tip, arrow_tip + Vector2(-9, -5.5), arrow_tip + Vector2(-9, 5.5)]), Color(ink, 0.98))
	elif idx == 1 and int(stats.get("charge_pulses", 0)) > 1:
		var pulses := clampi(int(stats.get("charge_pulses", 1)), 1, 6)
		for p in pulses:
			var rx := strip.end.x - 15.0 - p * 8.0
			canvas.draw_rect(Rect2(rx - 2.4, y - 7.0, 4.8, 14.0), Color(ink, 0.92))


# One line in the middle of the strip. A leading quantity stands right before its words.
static func draw_effect(canvas: Control, strip: Rect2, row: Array, ink: Color) -> void:
	var y := strip.get_center().y
	var words: String = row.back()
	var room := strip.size.x - 24.0
	var font := UiFonts.face(UiTokens.Hand.KEEPER)
	var number: String = row[0] if row.size() == 2 else ""
	var size := fit(font, number, 91.0, 32)
	var lead := 0.0 if number == "" else font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + NUMBER_GAP
	var px := fit(UiFonts.bold(), words, room - lead, UiTokens.LABEL)
	var x := strip.get_center().x - (lead + UiFonts.width(words, px)) * 0.5
	if number != "":
		canvas.draw_string(font, Vector2(x, y + (font.get_ascent(size) - font.get_descent(size)) * 0.5), number, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
	UiDraw.text(canvas, x + lead, y, words, px, Palette.LEDGER_CREAM)


static func draw_corners(canvas: Control, rect: Rect2) -> void:
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var p := rect.get_center() + rect.size * Vector2(sx, sy) * 0.5
			var line := PackedVector2Array([p - Vector2(sx * 44, 0), p - Vector2(sx * 8, 0), p - Vector2(0, sy * 8), p - Vector2(0, sy * 44)])
			canvas.draw_polyline(line, UiDraw.OUTLINE, 9.0, true)
			canvas.draw_polyline(line, Palette.SODIUM, 5.0, true)
			canvas.draw_polyline(line, Palette.LEDGER_CREAM, 2.0, true)
