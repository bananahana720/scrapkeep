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


const SIZE := Vector2(448.0, 524.0)
const PICTURE := Rect2(14.0, 14.0, 420.0, 274.0)
const GLOW := preload("res://assets/ui/kit_glow.svg")
const GLINT_PERIOD := 2.1
# Between a quantity and its words.
const NUMBER_GAP := 9.0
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
		return Art.face(KitChoices.card_of(id)[0])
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
