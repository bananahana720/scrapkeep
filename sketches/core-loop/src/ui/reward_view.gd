extends Control

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Icons := preload("res://src/ui/icons.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const CrestCeremony := preload("res://src/ui/crest_ceremony.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Parts := preload("res://src/build/parts.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const PickQuiet := preload("res://src/ui/pick_quiet.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const PartCard := preload("res://src/ui/part_card.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Synergies := preload("res://src/build/synergies.gd")


const CARD := Vector2(360.0, 112.0)
const MARGIN := 18.0
const TOAST_COLUMN := 800.0
const FOCUS_SNAP_S := 0.105
const STAMP_SNAP_S := 0.11
const RIM_POP_S := 0.12

static var reduced_motion := false


static func is_reduced_motion() -> bool:
	return reduced_motion or UiTokens.reduced_motion


static func spring_snap(x: float, reduced := false) -> float:
	if reduced:
		return 1.0
	var u := clampf(x, 0.0, 1.0)
	var inv := 1.0 - u
	return 1.0 - inv * inv * inv + 0.08 * sin(u * PI) * inv


static func stamp_scale(t: float, land_s: float, reduced := false) -> float:
	if reduced:
		return 1.0
	var start := land_s * 0.45
	if t <= start:
		return 1.22
	var u := clampf((t - start) / STAMP_SNAP_S, 0.0, 1.0)
	return lerpf(1.22, 1.0, spring_snap(u, false))


static func rim_pop(t: float, land_s: float, reduced := false) -> float:
	if reduced:
		return 0.0
	var d := absf(t - land_s) / RIM_POP_S
	return maxf(0.0, 1.0 - d)

var now := 0
var _starter := {}
var _find_mark: Texture2D
var _partner_mark: Texture2D
var card := {}:
	set(value):
		card = value
		_starter = {}
		_find_mark = null
		_partner_mark = null
		if not card.get("ceremony", false) and card.get("milestone", "") == "" and card.has("part"):
			if card.get("find", {}).get("source", "") == StartPicks.SOURCE:
				_starter = PartCard.for_id(card.part)
			_find_mark = starter_mark() if not _starter.is_empty() else EquipmentMarks.for_id(card.part)
			_partner_mark = EquipmentMarks.for_id(card.get("find", {}).get("partner", ""))
var ceremony := {}
var flashes: Array = []

var _card_plate: StyleBoxTexture


func _init() -> void:
	name = "RewardView"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func set_ceremony(state: Dictionary) -> void:
	ceremony = state


func drawn_words() -> PackedStringArray:
	var words := PackedStringArray()
	if _card_alpha() > 0.0:
		for key in ["stamp", "name", "verb"]:
			if String(card.get(key, "")) != "":
				words.append(String(card[key]))
	return words


func busy() -> bool:
	return not card.is_empty() or not ceremony.is_empty() or not flashes.is_empty()


func starter_mark() -> Texture2D:
	return _starter.get("mark")


func discovery_marks() -> Array:
	if _find_mark == null:
		return []
	return [_find_mark, _partner_mark] if _partner_mark != null else [_find_mark]


var _rv_accum := 0.0


func _process(_delta: float) -> void:
	if not visible and not busy():
		_rv_accum += _delta
		if _rv_accum < 0.048:
			return
		_rv_accum = 0.0
	else:
		_rv_accum = 0.0
	visible = busy()
	if visible:
		queue_redraw()


func _screen() -> Vector2:
	return get_viewport_rect().size if is_inside_tree() else Vector2(1600.0, 900.0)


# Where a crowned win's emblem stands, over the ball; INF when no win is crowned.
func emblem_at(screen: Vector2) -> Vector2:
	return CrestCeremony.crown_layout(screen, ceremony).centre if ceremony.has("victor") else Vector2.INF


func card_rest(screen: Vector2) -> Vector2:
	var band := ScreenRegions.rect("toasts", screen)
	var beside := MARGIN + CARD.x + MARGIN <= (screen.x - TOAST_COLUMN) * 0.5 and CARD.y <= band.size.y
	return Vector2(MARGIN, band.position.y if beside else band.end.y + MARGIN)


func card_box() -> Rect2:
	return Rect2(card_rest(_screen()), CARD)


func _draw() -> void:
	var screen := _screen()
	if not ceremony.is_empty():
		_draw_ceremony(screen)
	elif not card.is_empty():
		var a := _card_alpha()
		if a > 0.0:
			var rest := card_rest(screen)
			var t := _seconds(card["start_ms"])
			var rm := is_reduced_motion()
			var slide := spring_snap(t / FOCUS_SNAP_S, rm)
			var gone := _closing()
			var x := rest.x if rm else lerpf(-CARD.x - MARGIN, rest.x, slide) - (CARD.x + MARGIN) * _ease_in(gone)
			_draw_card(Transform2D(0.0, Vector2(x, rest.y)), t, a)
	for flash in flashes:
		_draw_flash(flash)


func _seconds(from_ms) -> float:
	return (now - int(from_ms)) / 1000.0


func _closing() -> float:
	var t := _seconds(card.get("start_ms", now))
	var out_from: float = float(card.get("in_s", 0.2)) + float(card.get("hold_s", 2.0))
	return clampf((t - out_from) / maxf(float(card.get("out_s", 0.25)), 0.01), 0.0, 1.0)


# How solid the card is this frame: 0 when there is none to read.
func card_alpha() -> float:
	return _card_alpha()


func _card_alpha() -> float:
	if card.is_empty():
		return 0.0
	if card.get("ceremony", false):
		var bt := _burst_seconds()
		return 0.0 if bt < 0.0 else clampf(bt / 0.2, 0.0, 1.0) * (1.0 - _ceremony_out())
	return 0.0 if PickQuiet.active() else 1.0 - _closing()


static func _ease(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


static func _ease_in(x: float) -> float:
	return x * x * x


func _draw_card(base: Transform2D, t: float, alpha: float) -> void:
	draw_set_transform_matrix(base)
	var rm := is_reduced_motion()
	var tint: Color = card.get("tint", Palette.AMBER)
	var yours: Color = card.get("class_color", Palette.SAND)
	var rarity := String(card.get("rarity", "common"))
	var land_s := 0.0 if bool(card.get("ceremony", false)) else FOCUS_SNAP_S
	var rpop := rim_pop(t, land_s, rm)
	_plate(Rect2(Vector2.ZERO, CARD), tint, int(card.get("seed", 1)), alpha, rpop, rarity != "common")
	var own := Vector2(48.0, 52.0)
	var pop := 1.0 if rm else 1.0 + 0.22 * maxf(0.0, 1.0 - absf(t - land_s) / FOCUS_SNAP_S)
	if card.get("milestone", "") != "":
		var lock := 1.0 if rm else smoothstep(land_s, land_s + 0.26, t)
		_milestone(own, 37.0 * pop, alpha, lock, tint)
	elif _find_mark != null:
		var side := Vector2.ONE * 62.0 * pop
		var socket := Rect2(own - side * 0.5, side)
		UiDraw.pill(self, socket, Palette.CHARCOAL, _starter.get("ink", tint), alpha)
		draw_texture_rect(_find_mark, socket.grow(-3.0), false, Color(Color.WHITE, alpha))
	else:
		_socket(own, 30.0 * pop, String(card["icon"]), tint.lerp(Color.WHITE, 0.3 * rpop), alpha)
	if String(card.get("element_icon", "")) != "":
		var e := String(card["element_icon"])
		draw_texture_rect(Icons.texture(e), Rect2(own + Vector2(12.0, 10.0), Vector2(22.0, 22.0)), false, _faded(Icons.tint(e, Palette.SAND), alpha))
	var wire := partner_wire(card)
	var link := String(wire.get("link", ""))
	var text_w := CARD.x - 92.0 - (52.0 if link != "" else 16.0)
	var name_size := UiTokens.LABEL if UiFonts.width(String(card["name"]), UiTokens.LABEL) <= text_w else UiTokens.BODY
	_text(Vector2(92.0, 38.0), String(card["name"]), name_size, _faded(UiTokens.TEXT, alpha), text_w)
	draw_line(Vector2(92.0, 47.0), Vector2(92.0 + text_w, 47.0), _faded(Color(tint, 0.55), alpha), 1.5)
	var verb := verb_fit(String(card["verb"]), text_w)
	var lines: Array = verb["lines"]
	for i in lines.size():
		_text(Vector2(92.0, (70.0 if lines.size() == 1 else 65.0) + 21.0 * i), lines[i], verb["size"], _faded(Palette.LEDGER_CREAM, alpha), text_w)
	if link != "":
		_draw_link(own, t, alpha, yours, tint, link == "lit", wire)
	var stamp_y := -19.0 if card.get("milestone", "") == "set" else -8.0
	_stamp(base, Vector2(CARD.x - 8.0, stamp_y), String(card.get("stamp", "")), tint, alpha, stamp_scale(t, land_s, rm))
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _milestone(centre: Vector2, radius: float, alpha: float, lock: float, tint: Color) -> void:
	var half := Vector2.ONE * radius
	draw_texture_rect(CrestCeremony.PLATE, Rect2(centre - half, half * 2.0), false, Color(Color.WHITE, alpha))
	var gold := Color(CrestCeremony.GOLD, alpha)
	var ivory := Color(CrestCeremony.IVORY, alpha)
	if card.milestone == "set":
		for index in 3:
			var axis := Vector2.UP.rotated(index * TAU / 3.0)
			var point := centre + axis * radius * (0.45 - lock * 0.4)
			var outer := point + axis * radius * 0.57
			var flank := axis.orthogonal() * radius * 0.32
			var shoulder := point + axis * radius * 0.21
			draw_colored_polygon(PackedVector2Array([point, shoulder - flank, outer, shoulder + flank]), gold)
			draw_line(shoulder - flank, outer, ivory, 2.0, true)
			draw_circle(shoulder, radius * 0.09, Color(CrestCeremony.INK, alpha))
		return
	var jewel := Color(card.get("heart", tint), alpha)
	var tip := Vector2.UP * radius * 0.62
	var side := Vector2.RIGHT * radius * (0.17 + 0.31 * lock)
	var facets := PackedVector2Array([centre + tip, centre + side, centre - tip, centre - side, centre + tip])
	for index in 4:
		var cut := PackedVector2Array([centre - side * 0.28 + tip * 0.27, facets[index], facets[index + 1]])
		draw_colored_polygon(cut, [jewel, jewel.darkened(0.54), jewel.darkened(0.28), ivory][index])
	draw_polyline(facets, gold, 2.0, true)


static func partner_wire(card_data: Dictionary) -> Dictionary:
	var existing_link := String(card_data.get("link", ""))
	if existing_link != "":
		return {
			"link": existing_link,
			"partner_icon": String(card_data.get("partner_icon", "")),
			"shape": String(card_data.get("partner_shape", "diamond")),
			"label": String(card_data.get("partner_label", "")),
		}
	var part_id := String(card_data.get("part", ""))
	if part_id == "" or not card_data.has("held"):
		return {"link": ""}
	var held_raw = card_data.get("held", [])
	var before: Array = []
	for p in held_raw:
		before.append(String(p))
	var idx := before.rfind(part_id)
	if idx >= 0:
		before.remove_at(idx)
	var trick := Parts.completed_by(part_id, before)
	if trick != "":
		var row := Synergies.row(trick)
		var maker := String(row.get("maker", ""))
		var partner := Synergies.other_half(trick, part_id) if Synergies.pair_only(trick) else _first_maker_partner(part_id, maker, before)
		return {
			"link": "lit",
			"partner_icon": Parts.icon_of(partner) if partner != "" else "",
			"shape": "diamond",
			"label": String(row.get("name", "")),
		}
	for evo in Synergies.all_evolutions_w52():
		var pair: Array = Synergies.evolution_pair(evo)
		if part_id in pair:
			for other in pair:
				if String(other) != part_id and String(other) in before:
					return {"link": "lit", "partner_icon": Parts.icon_of(String(other)), "shape": "hex", "label": Parts.display_name(String(evo))}
				elif String(other) != part_id:
					return {"link": "hint", "partner_icon": Parts.icon_of(String(other)), "shape": "hex", "label": Parts.display_name(String(evo))}
	var after := before + [part_id]
	var all_cross: Dictionary = Synergies.all_cross_system() if Synergies.evolution_live(part_id, after) else {}
	var part_def = Parts.def(part_id)
	var part_tags: Array = part_def.tags if part_def != null else []
	var part_bits: int = int(part_def.bits) if part_def != null else 0
	for cid in all_cross:
		var cross: Dictionary = all_cross[cid]
		var systems: Array = cross.get("systems", [])
		if systems.size() != 2:
			continue
		var sys_a := String(systems[0])
		var sys_b := String(systems[1])
		var match_a := Synergies.part_matches_system(sys_a, part_id, part_tags, part_bits)
		var match_b := Synergies.part_matches_system(sys_b, part_id, part_tags, part_bits)
		if not match_a and not match_b:
			continue
		var want_sys := sys_b if match_a else sys_a
		for other_raw in before:
			var other := String(other_raw)
			if other == part_id or not Synergies.evolution_live(other, after):
				continue
			var od = Parts.def(other)
			var otags: Array = od.tags if od != null else []
			var obits: int = int(od.bits) if od != null else 0
			if Synergies.part_matches_system(want_sys, other, otags, obits):
				return {"link": "lit", "partner_icon": Parts.icon_of(other), "shape": "ring", "label": String(cross.get("name", ""))}
	for bond_key in Parts.REDUNDANT_PAIR_BONDS:
		var bond: Dictionary = Parts.REDUNDANT_PAIR_BONDS[bond_key]
		var pair: Array = bond.get("pair", [])
		if part_id in pair:
			for other in pair:
				if String(other) != part_id and String(other) in before:
					return {"link": "lit", "partner_icon": Parts.icon_of(String(other)), "shape": "square", "label": String(bond.get("name", ""))}
				elif String(other) != part_id:
					return {"link": "hint", "partner_icon": Parts.icon_of(String(other)), "shape": "square", "label": String(bond.get("name", ""))}
	var started := Parts.started_by(part_id, before)
	if started != "":
		return {"link": "hint", "partner_icon": "", "shape": "diamond", "label": String(Synergies.row(started).get("name", ""))}
	return {"link": ""}


static func _first_maker_partner(part_id: String, maker: String, before: Array) -> String:
	if maker == "":
		return ""
	for other in before:
		var oid := String(other)
		if oid != part_id and Parts.maker_of(oid) == maker:
			return oid
	return ""


func _draw_link(own: Vector2, t: float, alpha: float, yours: Color, tint: Color, lit: bool, wire := {}) -> void:
	var rm := is_reduced_motion()
	var partner := Vector2(CARD.x - 30.0, 74.0)
	var path := PackedVector2Array([own + Vector2(0.0, 32.0), Vector2(own.x, CARD.y - 13.0), Vector2(partner.x, CARD.y - 13.0), partner + Vector2(0.0, 19.0)])
	var snap := 1.0 if rm or not lit else clampf((t - FOCUS_SNAP_S) / maxf(float(card.get("snap_s", 0.18)), 0.01), 0.0, 1.0)
	var shown := _partial(path, snap)
	if lit:
		draw_polyline(shown, _faded(Color(yours, 0.35), alpha), 7.0, true)
		draw_polyline(shown, _faded(yours.lerp(Color.WHITE, 0.3), alpha), 2.5, true)
		for i in range(1, shown.size() - 1):
			draw_line(shown[i] + Vector2(-4.0, -4.0), shown[i] + Vector2(4.0, 4.0), _faded(Palette.SAND, alpha), 2.0)
		if snap >= 1.0 and not rm:
			var spark := clampf((t - FOCUS_SNAP_S - float(card.get("snap_s", 0.18))) / 0.3, 0.0, 1.0)
			draw_arc(partner, 20.0 + 16.0 * spark, 0.0, TAU, 24, _faded(Color(yours, 1.0 - spark), alpha), 2.0)
	else:
		for i in path.size() - 1:
			draw_dashed_line(path[i], path[i + 1], _faded(Color(Palette.SAND, 0.4), alpha), 2.0, 5.0)
	var icon := String(wire.get("partner_icon", card.get("partner_icon", "")))
	var lit_partner := lit and snap >= 1.0
	if _partner_mark != null:
		var socket := Rect2(partner - Vector2.ONE * 19, Vector2.ONE * 38)
		UiDraw.pill(self, socket, Palette.CHARCOAL, yours if lit_partner else Palette.SAND, alpha)
		draw_texture_rect(_partner_mark, socket.grow(-2.0), false, Color(Color.WHITE, alpha * (1.0 if lit_partner else 0.55)))
	elif icon != "":
		_socket(partner, 18.0, icon, yours if lit_partner else Palette.SAND, alpha * (1.0 if lit_partner else 0.45))
	else:
		draw_circle(partner, 18.0, _faded(Color(Palette.CHARCOAL.darkened(0.3), 0.95), alpha))
		draw_arc(partner, 18.0, 0.0, TAU, 24, _faded(Color(Palette.SAND, 0.45), alpha), 2.0)
		draw_string(UiFonts.bold(), partner + Vector2(-5.5, 7.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.BODY, _faded(UiTokens.quiet(), alpha))
	var shape_name := String(wire.get("shape", ""))
	if shape_name != "":
		var pip := partner + Vector2(11.0, -13.0)
		var shape_tint := _faded(yours if lit_partner else Palette.SAND, alpha * (0.95 if lit_partner else 0.55))
		draw_texture_rect(Icons.shape(shape_name), Rect2(pip - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), false, shape_tint)


static func _partial(path: PackedVector2Array, fraction: float) -> PackedVector2Array:
	var total := 0.0
	for i in path.size() - 1:
		total += path[i].distance_to(path[i + 1])
	var left := total * fraction
	var out := PackedVector2Array([path[0]])
	for i in path.size() - 1:
		var step := path[i].distance_to(path[i + 1])
		if left >= step:
			out.append(path[i + 1])
			left -= step
			continue
		out.append(path[i].lerp(path[i + 1], left / maxf(step, 0.001)))
		break
	return out


func _plate(rect: Rect2, edge: Color, plate_seed: int, alpha: float, pop := 0.0, double_rim := false) -> void:
	if _card_plate == null:
		_card_plate = UiTokens.nine_patch(UiTokens.Hand.KEEPER)
	var lift := 1.0 + 0.18 * pop
	_card_plate.modulate_color = Color(lift, lift * 0.98, lift * 0.94, alpha)
	draw_style_box(_card_plate, rect)
	var rim_color := Palette.COPPER.lerp(edge, 0.55 + 0.3 * pop).lerp(Color.WHITE, 0.25 * pop)
	var box = ScrapFrame.plate(rim_color, plate_seed, Color(Palette.CHARCOAL, 0.0), 2.0 + 1.2 * pop,
		0.2 + 0.6 * ScrapFrame.quirk(plate_seed, 8))
	box.fade = alpha
	draw_style_box(box, rect)
	if double_rim:
		draw_rect(rect.grow(-5.0), _faded(Color(edge.lerp(Color.WHITE, 0.3 * pop), 0.78), alpha), false, 1.8)
	draw_rect(Rect2(rect.position + Vector2(6.0, 14.0), Vector2(6.0, rect.size.y - 28.0)), _faded(edge.lerp(Color.WHITE, 0.35 * pop), alpha))


func _socket(centre: Vector2, radius: float, icon: String, tint: Color, alpha: float) -> void:
	draw_circle(centre, radius, _faded(Color(Palette.CHARCOAL.darkened(0.38), 0.98), alpha))
	draw_arc(centre, radius, 0.0, TAU, 32, _faded(tint, alpha), 2.5, true)
	draw_arc(centre, maxf(radius - 3.5, 4.0), 0.0, TAU, 32, _faded(Color(tint, 0.35), alpha), 1.0, true)
	var side := radius * 1.3
	if icon != "":
		draw_texture_rect(Icons.texture(icon), Rect2(centre - Vector2(side, side) * 0.5, Vector2(side, side)), false, _faded(Icons.tint(icon, tint), alpha))


func _stamp(base: Transform2D, at: Vector2, text: String, tint: Color, alpha: float, scale_by := 1.0) -> void:
	if text == "":
		return
	var font := UiFonts.mono()
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.CAPTION).x + 14.0
	var tilt := 0.0 if is_reduced_motion() else -0.08
	draw_set_transform_matrix(base * Transform2D(tilt, Vector2.ONE * scale_by, 0.0, at))
	var r := Rect2(Vector2(-w, 0.0), Vector2(w, 20.0))
	draw_rect(r, _faded(tint, alpha))
	draw_rect(r, _faded(Palette.CHARCOAL, alpha), false, 1.5)
	draw_circle(Vector2(-w + 4.0, 10.0), 1.8, _faded(Palette.CHARCOAL, alpha))
	draw_string(font, Vector2(-w + 8.0, 15.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.CAPTION, _faded(Palette.CHARCOAL, alpha))
	draw_set_transform_matrix(base)


static func verb_fit(verb: String, width: float) -> Dictionary:
	if UiFonts.width(verb, UiTokens.BODY) <= width:
		return {"size": UiTokens.BODY, "lines": [verb]}
	for font_size in [UiTokens.BODY, UiTokens.CAPTION]:
		var lines := _two_lines(verb, width, font_size)
		if lines.all(func(line): return UiFonts.width(line, font_size) <= width):
			return {"size": font_size, "lines": lines}
	return {"size": UiTokens.CAPTION, "lines": _two_lines(verb, width, UiTokens.CAPTION)}


static func _two_lines(verb: String, width: float, font_size: int) -> Array:
	var words := verb.split(" ", false)
	var first := ""
	var i := 0
	while i < words.size():
		var next := words[i] if first == "" else first + " " + words[i]
		if first != "" and UiFonts.width(next, font_size) > width:
			break
		first = next
		i += 1
	var rest := " ".join(words.slice(i))
	return [first] if rest == "" else [first, rest]


func _text(at: Vector2, value: String, font_size: int, color: Color, width: float) -> void:
	var font := UiFonts.bold()
	draw_string_outline(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, 5, Color(Palette.CHARCOAL, color.a))
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, color)


static func _faded(color: Color, alpha: float) -> Color:
	return Color(color, color.a * alpha)


func _burst_seconds() -> float:
	var at := int(ceremony.get("burst_ms", -1))
	return -1.0 if at < 0 or now < at else (now - at) / 1000.0


func _ceremony_out() -> float:
	var at := int(ceremony.get("close_ms", -1))
	if at < 0 or now < at:
		return 0.0
	return clampf((now - at) / 1000.0 / maxf(float(ceremony.get("out_s", 0.25)), 0.01), 0.0, 1.0)


func _draw_ceremony(screen: Vector2) -> void:
	var rm := is_reduced_motion()
	var t := _seconds(ceremony["start_ms"])
	var in_s := float(ceremony["in_s"])
	var fade := 1.0 - _ceremony_out()
	var build := clampf(t / (in_s + float(ceremony["build_s"])), 0.0, 1.0)
	CrestCeremony.draw(self, screen, card, build, _burst_seconds(), fade, rm, ceremony)


func _draw_flash(flash: Dictionary) -> void:
	var x := clampf(_seconds(flash["start_ms"]) / float(flash["life_s"]), 0.0, 1.0)
	var at: Vector2 = flash["at"]
	var yours: Color = flash["class_color"]
	draw_arc(at, 30.0 + 80.0 * _ease(x), 0.0, TAU, 32, Color(yours, FlashGuard.info(1.0 - x)), 5.0 * (1.0 - x) + 1.0, true)
	var pop := 1.0 + 0.35 * sin(minf(x / 0.35, 1.0) * PI)
	_socket(at, 24.0 * pop, String(flash["icon"]), flash["tint"], 1.0 - x * x)
