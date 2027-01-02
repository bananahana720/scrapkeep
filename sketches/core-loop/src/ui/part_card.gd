extends RefCounted

const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const OfferEffect := preload("res://src/ui/offer_effect.gd")
const Art := preload("res://src/ui/choice_pictures.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const Parts := preload("res://src/build/parts.gd")
const Palette := preload("res://src/core/palette.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")


const SIZE := Vector2(350, 364)
const FRAMES := Art.STARTERS


static func for_id(id: String) -> Dictionary:
	if FRAMES.has(id):
		return Art.face(FRAMES[id])
	if Art.STARTS.has(id):
		return Art.start_face(id)
	var mark := EquipmentMarks.for_id(id)
	if mark == null:
		return {}
	return {"mark": mark, "ink": Palette.SODIUM, "shadow": Color("102333"), "stamps": EquipmentMarks.forged_stamps(id)}


static func face(item: Dictionary) -> Dictionary:
	var art := for_id(item.id)
	if art.is_empty():
		return {}
	if not art.has("picture"):
		art["effect"] = OfferEffect.compare(item.id, [])
		art["extra"] = ""
		return art
	var part := Parts.row(item.get("part", item.id))
	art["effect"] = _effect(item, part)
	art["extra"] = ""
	if part.has("punch"):
		art.extra = "+%d punch" % roundi(part.punch)
	elif item.id == "cross_split":
		art.extra = "%d%% damage" % roundi(100.0 * (part.mods.weapon_damage - 1.0))
	return art


static func _effect(item: Dictionary, part: Dictionary) -> Array:
	match item.id:
		"chain_arc":
			return ["+%d" % part.patterns.chain_arc, "nearby target"]
		"cross_split":
			return ["4", "shots on impact"]
		"spiral_wave":
			return ["Shots spiral outward"]
		"magnet_spool":
			return [_gain(part.magnet), "scrap reach"]
		"rivet_plating":
			return ["+%d" % roundi(part.max_hp_bonus), "max health"]
		"cogs", "core", "faultline_cap", "spare_cell", "second_bell":
			return [item.effect]
	if part.mods.has("weapon_range"):
		return [_gain(part.mods.weapon_range), "shot range"]
	if part.mods.has("weapon_rate"):
		return [_gain(part.mods.weapon_rate), "fire rate"]
	return [_gain(part.mods.weapon_damage), "damage"]


static func _gain(factor: float) -> String:
	return "+%d%%" % roundi((factor - 1.0) * 100.0)


# The radial teeth leave room for an item's silhouette and for the two corner stamps.
static func draw_socket(canvas: Control, plate: Rect2, mark: Texture2D, tint: Color) -> void:
	var hub := plate.get_center()
	var diameter := minf(plate.size.x, plate.size.y)
	var radius := diameter * 0.47
	canvas.draw_circle(hub, radius, Color(tint, 0.14 * tint.a))
	for i in 8:
		var ray := Vector2.RIGHT.rotated(TAU * i / 8.0 + 0.19)
		canvas.draw_line(hub + ray * radius * 0.65, hub + ray * radius, Color(tint, 0.33 * tint.a), radius * 0.055, true)
	var side := diameter * 0.85
	canvas.draw_texture_rect(mark, Rect2(hub - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Color(Color.WHITE, tint.a))


static func draw_reroll(canvas: Control, at: Vector2, available: bool) -> void:
	var ink := Palette.SODIUM if available else UiTokens.disabled(Palette.LEDGER_CREAM)
	UiDraw.badge_circle(canvas, at, 15.0, Palette.CHARCOAL, ink)
	if available:
		canvas.draw_arc(at, 8.0, -PI * 0.45, PI * 1.18, 24, ink, 3.0, true)
		canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-11, -2), at + Vector2(-3, -2), at + Vector2(-7, -11)]), ink)
	else:
		canvas.draw_line(at + Vector2(-6, 6), at + Vector2(6, -6), ink, 3.0, true)


static func draw_face(canvas: Control, rect: Rect2, art: Dictionary, title: String, key: String, lit: bool, clock: float) -> void:
	var edge := Palette.SODIUM if lit else Palette.COPPER
	if lit:
		KitArt.draw_corners(canvas, rect.grow(5.0))
	var origin := rect.position
	var picture := Rect2(origin + Vector2(12, 12), Vector2(326, 213))
	canvas.draw_rect(rect.grow(-11.0), art.shadow)
	if art.has("picture"):
		canvas.draw_texture_rect(art.picture, picture, false)
		if lit and clock > 0.0:
			KitArt.glint(canvas, art, clock, picture)
	else:
		draw_socket(canvas, picture, art.mark, art.ink)
		EquipmentMarks.draw_stamps(canvas, picture.grow(-24.0), art.stamps, 28.0)
	canvas.draw_rect(picture, UiDraw.OUTLINE, false, 2.0)
	canvas.draw_line(Vector2(picture.position.x, picture.end.y), picture.end, edge, 3.0)
	if not art.extra.is_empty():
		var w := UiFonts.width(art.extra, UiTokens.BODY) + 20.0
		var chip := Rect2(origin + Vector2(rect.size.x - w - 21, 20), Vector2(w, 32))
		UiDraw.pill(canvas, chip, Palette.CHARCOAL, Palette.COPPER)
		UiDraw.text(canvas, chip.position.x + 10, chip.get_center().y, art.extra, UiTokens.BODY, Palette.LEDGER_CREAM)
	var socket := Rect2(origin + Vector2(24, 199), Vector2(62, 62))
	UiDraw.pill(canvas, socket, Palette.CHARCOAL, edge)
	canvas.draw_texture_rect(art.mark, socket.grow(-3.0), false)
	var font := UiFonts.face(UiTokens.Hand.KEEPER)
	var px := KitArt.fit(font, title, 232.0, 26)
	canvas.draw_string(font, origin + Vector2(98, 255), title, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Palette.LEDGER_CREAM)
	var strip := Rect2(origin + Vector2(22, 267), Vector2(306, 40))
	canvas.draw_colored_polygon(UiDraw.chamfer_poly(strip, 5.0), Color("0b111880"))
	if not art.effect.is_empty():
		KitArt.draw_effect(canvas, strip, art.effect, art.ink)
	KitArt.draw_pick_key(canvas, origin + Vector2(rect.size.x * 0.5, 331), 146.0, key, lit, 1.0)
