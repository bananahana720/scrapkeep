extends Button

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Icons := preload("res://src/ui/icons.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const PartCard := preload("res://src/ui/part_card.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")


const ICON := 44.0
const OFFER_ICON := 64.0
const GLYPH := 18.0
const PRICE_FONT := UiTokens.BODY
const COG := 15.0
const RARITY := {
	"common": {"color": Palette.STEEL, "width": 2.0, "double": false, "notches": "", "dashed": false},
	"rare": {"color": Palette.COBALT, "width": 3.0, "double": true, "notches": "", "dashed": false},
	"relic": {"color": Palette.RELIC, "width": 3.0, "double": true, "notches": "bolt", "dashed": false},
	"evolved": {"color": Palette.ANCIENT, "width": 3.0, "double": true, "notches": "diamond", "dashed": true},
}
const NOTCH := 5.5
const DASH := 9.0
const FOCUS_SNAP_S := 0.105
const STAMP_SNAP_S := 0.11

var rec := {}
var _mark: Texture2D
var index := -1
var _lift := 0.0
var _focus_t := 0.0
var _was_focused := false
var _stamp_t := 0.0
var _plate: StyleBox
var _ring: StyleBox


static func snap_curve(x: float, reduced := false) -> float:
	if reduced:
		return 1.0
	var u := clampf(x, 0.0, 1.0)
	var inv := 1.0 - u
	return 1.0 - inv * inv * inv + 0.08 * sin(u * PI) * inv


func stamp_confirm() -> void:
	_stamp_t = 0.0 if UiTokens.reduced_motion else 1.0
	queue_redraw()


func focus_lift() -> float:
	return _lift


func rim_pop_strength() -> float:
	if UiTokens.reduced_motion:
		return 0.0
	return maxf(1.0 - _focus_t if _was_focused else 0.0, _stamp_t)


func _init(record := {}, tile_size := Vector2(112.0, 124.0)) -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = tile_size
	var plain := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, plain)
	mouse_entered.connect(func():
		if not disabled:
			grab_focus())
	set_record(record)


func set_record(record: Dictionary) -> void:
	rec = record
	accessibility_name = String(rec.get("name", "")) if rec.get("revealed", true) else "Sealed crate"
	var id := String(rec.get("part_id", ""))
	if rec.has("consumable_id"):
		id = "consumable:" + String(rec.consumable_id)
	elif rec.get("kind") == "belt":
		id = "belt:pocket_belt"
	_mark = EquipmentMarks.for_id(id) if rec.get("revealed", true) and state() != "sold" else null
	accessibility_description = " ".join(drawn_words())
	var serial := String(rec.get("id", rec.get("kind", ""))).hash()
	_plate = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, serial)
	_ring = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, serial)
	_ring.bg_color = Color(_ring.bg_color, 0.0)
	_ring.rivets = false
	_ring.halftone = false
	queue_redraw()


func state() -> String:
	return String(rec.get("state", "ok"))


func emblem() -> Texture2D:
	return _mark


func price_shown() -> bool:
	return int(rec.get("price", -1)) >= 0 and not state() in ["sold", "welded", "spent", "capped"]


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	if state() in ["sold", "spent"]:
		return out
	if rec.get("revealed", true):
		out.append_array(PackedStringArray(rec.get("effect", [])))
	if String(rec.get("kind", "")) == "weigh":
		out.append(str(int(rec.get("mass", 0))))
	if price_shown():
		out.append(str(int(rec["price"])))
	if rec.has("key"):
		out.append_array(Keycap.words(String(rec["key"])))
	return out


func _process(delta: float) -> void:
	var focused := (has_focus() or is_hovered()) and not disabled
	var prev_lift := _lift
	var prev_focus_t := _focus_t
	var prev_stamp_t := _stamp_t
	var prev_was := _was_focused
	if UiTokens.reduced_motion:
		_lift = 1.0 if focused else 0.0
		_focus_t = 1.0 if focused else 0.0
		_stamp_t = 0.0
	else:
		_lift = move_toward(_lift, 1.0 if focused else 0.0, delta / FOCUS_SNAP_S)
		if focused and not _was_focused:
			_focus_t = 0.0
		_focus_t = minf(_focus_t + delta / FOCUS_SNAP_S, 1.0) if focused else 0.0
		if _stamp_t > 0.0:
			_stamp_t = maxf(_stamp_t - delta / STAMP_SNAP_S, 0.0)
	_was_focused = focused
	if focused != prev_was or not is_equal_approx(_lift, prev_lift) or not is_equal_approx(_focus_t, prev_focus_t) or not is_equal_approx(_stamp_t, prev_stamp_t):
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var s := state()
	if s == "sold" or s == "spent":
		_dashed(rect.grow(-3.0), Color(Palette.SAND, 0.35))
		if s == "sold":
			var hub := rect.get_center()
			var ink := Color(Palette.LEDGER_CREAM, 0.56)
			draw_arc(hub, 19.0, 0.0, TAU, 20, ink, 2.0, true)
			draw_polyline(PackedVector2Array([hub + Vector2(-10, 0), hub + Vector2(-2, 7), hub + Vector2(12, -9)]), ink, 4.0, true)
		return
	var rm := UiTokens.reduced_motion
	var focused := has_focus() or is_hovered()
	var rpop := rim_pop_strength()
	draw_style_box(_plate, rect)
	var rarity_key := String(rec.get("rarity", ""))
	if rarity_key != "" and RARITY.has(rarity_key):
		var rc: Color = RARITY[rarity_key]["color"]
		if focused or rarity_key != "common":
			var bar_y := 5.0 if int(rec.get("set_pieces", 0)) > 0 else 12.0
			var bar_a := (0.48 if (s == "locked" and not focused) else (0.98 if focused else 0.85))
			draw_rect(Rect2(20.0, bar_y, size.x - 40.0, 3.5), Color(rc.lerp(Color.WHITE, 0.35 * rpop), bar_a))
	if bool(rec.get("completes_synergy", false)) and s != "sold" and s != "spent":
		var syn_col := Palette.AMBER
		draw_rect(Rect2(6.0, 6.0, size.x - 12.0, size.y - 12.0), Color(syn_col, 0.65 if focused else 0.38), false, 2.0)
		for corner in [Vector2(8.0, 8.0), Vector2(size.x - 8.0, 8.0), Vector2(8.0, size.y - 8.0), Vector2(size.x - 8.0, size.y - 8.0)]:
			draw_circle(corner, 3.2, syn_col)
	if focused or _stamp_t > 0.0:
		var ring_tint := Palette.AMBER if _stamp_t > 0.0 else (UiTokens.TEXT if has_focus() else Palette.SAND)
		_ring.border_color = ring_tint.lerp(Color.WHITE, 0.28 * rpop)
		_ring.border_width = (3.5 if has_focus() else 2.5) + (1.0 * _stamp_t)
		draw_style_box(_ring, rect.grow(2.0))
	var dim := 0.45 if s in ["poor", "capped", "welded"] else (0.58 if (s == "locked" and not focused) else (0.72 if s == "locked" else 1.0))
	var lift_px := 0.0 if rm else 3.0 * snap_curve(_lift, false)
	var has_key := rec.has("key") and String(rec["key"]) != ""
	var offer: bool = rec.get("kind") in ["shelf", "tri"] and size.y >= 172.0
	var top_offer: bool = rec.get("kind") == "top"
	var is_cell: bool = String(rec.get("kind", "")) == "cell"
	var has_set := int(rec.get("set_pieces", 0)) > 0
	var side := OFFER_ICON if offer else ((30.0 if has_set else 36.0) if top_offer else (32.0 if is_cell else ICON))
	var top_pad := (32.0 if is_cell else 42.0) if has_key else ((24.0 if has_set else 19.0) if top_offer else (28.0 if offer and has_set else 24.0))
	if rec.get("kind") in ["reroll", "pick"]:
		top_pad = size.y * 0.44 - side * 0.5
	var centre := Vector2(size.x * 0.5, top_pad + side * 0.5 - lift_px)
	if top_offer and s == "locked":
		centre.x -= 12.0
	var icon_rect := Rect2(centre - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	match String(rec.get("kind", "shelf")):
		"reroll":
			_cycle(centre, ICON * 0.36, Color(Palette.SAND, dim))
		"pick":
			var icons: Array = rec.get("icons", [])
			for i in icons.size():
				var mark: Texture2D = rec.marks[i] if rec.has("marks") else null
				var r := Rect2(icon_rect.position + Vector2(0, (i - 0.5) * 56.0), icon_rect.size)
				UiDraw.pill(self, r.grow(1.0), Palette.CHARCOAL, Palette.COPPER)
				if mark != null:
					draw_texture_rect(mark, r.grow(-2.0), false)
				else:
					draw_texture_rect(Icons.texture(icons[i]), r.grow(-4.0), false, Icons.tint(icons[i], rec.get("color", Palette.SAND)))
			draw_texture_rect(Icons.shape("diamond"), Rect2(centre - Vector2.ONE * 6.0, Vector2.ONE * 12.0), false, Palette.SAND)
		"weigh":
			draw_texture_rect(Icons.texture("res_mass"), icon_rect.grow(-10.0), false, Icons.tint("res_mass", Color(rec.get("color", Palette.SAND), dim)))
			var mass := str(int(rec.get("mass", 0)))
			UiDraw.text(self, centre.x - UiDraw.width(mass, PRICE_FONT, true) * 0.5, icon_rect.end.y + 6.0, mass, PRICE_FONT, Color(Palette.SAND, dim), true)
		"stow":
			draw_arc(centre, ICON * 0.42, 0.0, TAU, 32, Color(Palette.SAND, dim), 3.0)
			draw_texture_rect(Icons.texture("res_core"), icon_rect.grow(-14.0), false, Icons.tint("res_core", Color(rec.get("color", Palette.SAND), dim)))
			var seat := String(rec.get("seat_icon", ""))
			if seat != "":
				var seat_side := 24.0
				var at := Rect2(Vector2(centre.x - seat_side * 0.5, icon_rect.end.y + 6.0), Vector2(seat_side, seat_side))
				draw_texture_rect(Icons.texture(seat), at, false, Icons.tint(seat, Color(Palette.SAND, dim)))
				draw_line(at.position + Vector2(0.0, seat_side), at.position + Vector2(seat_side, 0.0), Color(Palette.HAZARD, dim), 3.0, true)
		"cell", "brew", "belt", "companion":
			_draw_mark(icon_rect.grow(-4.0), Color(rec.get("color", Palette.SAND), dim))
			_pips(Vector2(centre.x, icon_rect.end.y + (4.0 if is_cell else 2.0)), int(rec.get("cells", 0)), int(rec.get("cap", 2)), dim)
			if is_cell and rec.has("effect") and not rec.effect.is_empty():
				_cell_tag(String(rec.effect.back()), focused)
		"consumable":
			var accent: Color = rec.get("color", Palette.SAND)
			draw_rect(Rect2(6.0, 6.0, size.x - 12.0, 5.0), Color(accent, dim))
			_draw_mark(icon_rect.grow(4.0), Color(accent, dim))
		"ingot_readout":
			var frame: Dictionary = RARITY.get(String(rec.get("rarity", "common")), RARITY["common"])
			var box_r := Rect2(Vector2(10.0, 12.0), Vector2(30.0, 30.0))
			draw_rect(box_r, Color(frame["color"], dim), false, 2.5)
			draw_texture_rect(Icons.texture("res_scrap_ingot"), box_r.grow(-4.0), false, Icons.tint("res_scrap_ingot", Color(frame["color"], dim)))
			var grade := int(rec.get("tier", 1))
			for i in grade:
				var x := box_r.get_center().x + 9.0 * (i - (grade - 1) * 0.5)
				draw_line(Vector2(x - 3, box_r.end.y), Vector2(x + 3, box_r.end.y), Palette.LEDGER_CREAM, 4.0)
			UiDraw.text(self, 48.0, 27.0, str(int(rec.get("count", 0))), PRICE_FONT, Color(Palette.SAND, dim), true)
		"scrap", "press":
			_framed(icon_rect, dim)
			var badge_icon := "obj_scrapper" if String(rec.get("kind", "")) == "scrap" else "obj_part_press"
			var badge_r := Rect2(Vector2(size.x - 24.0, 6.0), Vector2(18.0, 18.0))
			draw_texture_rect(Icons.texture(badge_icon), badge_r, false, Icons.tint(badge_icon, Color(Palette.AMBER, dim)))
		_:
			_framed(icon_rect, dim)
			if int(rec.get("set_pieces", 0)) > 0:
				_set_pips(Vector2(centre.x, 12.0 if top_offer else 16.0), int(rec.get("set_held", 0)), int(rec["set_pieces"]), dim)
	if (offer or top_offer) and rec.get("revealed", true) and rec.has("effect") and not rec.effect.is_empty():
		_comparison(rec.effect, focused)
	if has_key:
		Keycap.draw(self, Vector2(size.x * 0.5, 18.0 if is_cell else 25.0), String(rec["key"]), UiTokens.TEXT if focused else Palette.SAND, 20.0)
	if s == "locked":
		_lock_dial(Vector2(size.x - 33.0, centre.y + 6.0))
		_lock_badge(Vector2(18.0, 26.0))
	if price_shown():
		_price(Vector2(size.x * 0.5, size.y - (21.0 if is_cell else 28.0)), int(rec["price"]), s == "poor")
	elif s == "welded":
		draw_texture_rect(Icons.shape("cross"), Rect2(Vector2(size.x * 0.5 - 9.0, size.y - 34.0), Vector2(18.0, 18.0)), false, Color(Palette.SAND, 0.6))


func _draw_mark(rect: Rect2, tint: Color) -> void:
	if _mark != null:
		draw_texture_rect(_mark, rect, false, Color(Color.WHITE, tint.a))
	else:
		var icon_id := String(rec.get("icon", ""))
		UiDraw.icon(self, Icons.texture(icon_id), rect.grow(-5.0), Icons.tint(icon_id, tint))


func _cell_tag(words: String, focused: bool) -> void:
	var rect := Rect2(7.0, size.y - 55.0, size.x - 14.0, 21.0)
	draw_colored_polygon(UiDraw.chamfer_poly(rect, 4.0), Color("0c1421"))
	var size_px := KitArt.fit(UiFonts.bold(), words, rect.size.x - 10.0, UiTokens.CAPTION)
	var accent := Palette.SODIUM if focused else Color("97f4ee")
	var w := UiDraw.width(words, size_px)
	UiDraw.text(self, rect.get_center().x - w * 0.5, rect.get_center().y, words, size_px, accent)


func _lock_badge(at: Vector2) -> void:
	draw_circle(at, 11.0, Color("0c1421"))
	draw_arc(at, 11.0, 0.0, TAU, 16, Color(Palette.AMBER, 0.85), 1.6, true)
	draw_arc(at + Vector2(0.0, -2.5), 3.6, PI, TAU, 10, Palette.AMBER, 1.8, true)
	draw_rect(Rect2(at - Vector2(5.0, 2.5), Vector2(10.0, 8.0)), Palette.AMBER, true)
	draw_circle(at + Vector2(0.0, 1.5), 1.2, Color("0c1421"))


func _comparison(effect: Array, focused: bool) -> void:
	var rect := Rect2(9.0, size.y - 72.0, size.x - 18.0, 28.0)
	draw_colored_polygon(UiDraw.chamfer_poly(rect, 5.0), Color("0c1421"))
	var accent := Palette.SODIUM if focused else Color("97f4ee")
	var value := String(effect[0]) if effect.size() == 2 else ""
	var words := String(effect.back())
	var size_px := KitArt.fit(UiFonts.bold(), value + " " + words, rect.size.x - 15.0, UiTokens.BODY)
	var value_px := size_px + 3
	var w := UiDraw.width(words, size_px)
	var number_w := UiDraw.width(value, value_px) + 6.0 if value != "" else 0.0
	var origin := rect.get_center() - Vector2.RIGHT * (w + number_w) * 0.5
	if number_w > 0.0:
		UiDraw.text(self, origin.x, origin.y, value, value_px, accent)
	UiDraw.text(self, origin.x + number_w, origin.y, words, size_px, Palette.LEDGER_CREAM if number_w > 0.0 else accent)


func _framed(icon_rect: Rect2, dim: float) -> void:
	var frame: Dictionary = RARITY.get(String(rec.get("rarity", "common")), RARITY["common"])
	var rpop := rim_pop_strength()
	var base_color: Color = frame["color"]
	var popped := base_color.lerp(Color.WHITE, 0.32 * rpop + 0.14 * _lift)
	var tint := Color(popped, dim)
	var width := float(frame["width"]) + 0.8 * _lift
	var outer := icon_rect.grow(4.0)
	draw_rect(outer, Color("0d1620"))
	if _mark != null:
		PartCard.draw_socket(self, outer, _mark, tint)
	var rim := [outer.position, Vector2(outer.end.x, outer.position.y), outer.end, Vector2(outer.position.x, outer.end.y)]
	if frame["dashed"]:
		for k in 4:
			draw_dashed_line(rim[k], rim[(k + 1) % 4], tint, width, DASH)
	else:
		draw_rect(outer, tint, false, width)
	if frame["double"]:
		draw_rect(outer.grow(-6.0), tint, false, width)
	match frame["notches"]:
		"bolt":
			for k in 4:
				draw_circle(rim[k], NOTCH, tint)
				draw_circle((rim[k] + rim[(k + 1) % 4]) * 0.5, NOTCH, tint)
		"diamond":
			var r := NOTCH * 1.6
			for corner in rim:
				draw_colored_polygon(PackedVector2Array([corner + Vector2(0.0, -r), corner + Vector2(r, 0.0), corner + Vector2(0.0, r), corner + Vector2(-r, 0.0)]), tint)
	if not rec.get("revealed", true):
		_draw_crate(icon_rect, dim)
		return
	if _mark == null:
		_draw_mark(icon_rect.grow(-2.0), Color(Palette.SAND, dim))
	var stamps := PackedStringArray([rec.get("element_icon", ""), rec.get("trigger_icon", "")])
	EquipmentMarks.draw_stamps(self, outer, stamps, GLYPH, dim)


func _draw_crate(rect: Rect2, dim: float) -> void:
	var box := rect.grow_individual(-6.0, -10.0, -6.0, -7.0)
	var hub := box.get_center()
	var brass := Color(Palette.SODIUM, dim)
	var edge := Color(Palette.LEDGER_CREAM, dim)
	draw_colored_polygon(UiDraw.chamfer_poly(box, 5.0), Color(Palette.COPPER.darkened(0.42), dim))
	for s in [-1, 1]:
		var strap := box.size.x * 0.33 * float(s)
		draw_line(Vector2(hub.x + strap, box.position.y), Vector2(hub.x + strap, box.end.y), brass, 4.0)
	var lid := Rect2(box.position - Vector2(2, 2), Vector2(box.size.x + 4.0, 14))
	draw_colored_polygon(UiDraw.chamfer_poly(lid, 4.0), brass)
	draw_line(lid.position + Vector2.RIGHT * 4.0, lid.position + Vector2.RIGHT * (lid.size.x - 4.0), edge, 2.0)
	UiDraw.badge_circle(self, hub, 15.0, UiDraw.OUTLINE, brass)
	UiDraw.text(self, hub.x - UiDraw.width("?", UiTokens.LABEL) * 0.5, hub.y, "?", UiTokens.LABEL, edge)


func _price(at: Vector2, amount: int, poor: bool) -> void:
	var digits := str(amount)
	var w := COG + 5.0 + UiDraw.width(digits, PRICE_FONT, true)
	var x := at.x - w * 0.5
	var chit := Rect2(Vector2(x - 7.0, at.y - 12.0), Vector2(w + 14.0, 24.0))
	UiDraw.pill(self, chit, Palette.CHARCOAL.darkened(0.24), Color(Palette.SAND, 0.55) if poor else Palette.COPPER)
	var tint := Color(Palette.SAND, 0.58) if poor else Palette.LEDGER_CREAM
	UiDraw.icon(self, Icons.texture("res_scrap"), Rect2(Vector2(x, at.y - COG * 0.5), Vector2(COG, COG)), Icons.tint("res_scrap", Color(Palette.STEEL, 0.55 if poor else 1.0)))
	UiDraw.text(self, x + COG + 5.0, at.y, digits, PRICE_FONT, tint, true)
	if poor:
		draw_line(Vector2(x - 3.0, at.y + 1.0), Vector2(x + w + 3.0, at.y - 1.0), Palette.SAND, 2.0)


func _lock_dial(hub: Vector2) -> void:
	var radius := 17.0
	var classes := maxi(2, int(rec.get("classes", 5)))
	var needs := int(rec.get("needs_class", 2))
	var now := int(rec.get("heft_class", 1))
	draw_circle(hub + Vector2(0.0, -radius * 0.35), radius + 6.0, Color("0c1421"))
	draw_arc(hub + Vector2(0.0, -radius * 0.35), radius + 6.0, 0.0, TAU, 24, Color(Palette.AMBER, 0.55), 1.6, true)
	draw_arc(hub, radius, PI, TAU, 24, Color(Palette.AMBER, 0.78), 2.8, true)
	for i in classes:
		var a := PI + PI * i / float(classes - 1)
		var dir := Vector2(cos(a), sin(a))
		var mark := i + 1 == needs
		draw_line(hub + dir * (radius - (8.0 if mark else 4.0)), hub + dir * (radius + (5.0 if mark else 1.0)), Palette.SODIUM if mark else Palette.SAND, 3.6 if mark else 1.6, true)
	var angle := PI + PI * clampf((now - 1) / float(classes - 1), 0.0, 1.0)
	draw_line(hub, hub + Vector2(cos(angle), sin(angle)) * (radius - 2.0), Palette.LEDGER_CREAM, 2.4, true)
	draw_circle(hub, 3.0, Palette.AMBER)
	draw_circle(hub, 1.4, Palette.LEDGER_CREAM)


func _set_pips(at: Vector2, held: int, pieces: int, dim: float) -> void:
	var span := float(maxi(pieces, 1)) * 14.0 + 12.0
	UiDraw.pill(self, Rect2(Vector2(at.x - span * 0.5, at.y - 7.0), Vector2(span, 14.0)), Color("0c1421"), Color(Palette.SODIUM, 0.55 * dim))
	_pips(at, held, pieces, dim)
	if held < pieces:
		var x := at.x + (float(held) - (pieces - 1) * 0.5) * 14.0
		var col := Palette.SODIUM if bool(rec.get("completes_synergy", false)) else Palette.AMBER
		draw_arc(Vector2(x, at.y), 6.5, 0.0, TAU, 16, Color(col, dim), 2.0 if bool(rec.get("completes_synergy", false)) else 1.6, true)


func _pips(at: Vector2, filled: int, cap: int, dim: float) -> void:
	for i in cap:
		var x := at.x + (float(i) - (cap - 1) * 0.5) * 14.0
		var diamond := PackedVector2Array([Vector2(x, at.y - 5.0), Vector2(x + 5.0, at.y), Vector2(x, at.y + 5.0), Vector2(x - 5.0, at.y)])
		if i < filled:
			draw_colored_polygon(diamond, Color(UiTokens.hand(UiTokens.Hand.KEEPER).ink, dim))
		else:
			diamond.append(diamond[0])
			draw_polyline(diamond, Color(Palette.SAND, 0.5 * dim), 1.5)


func _cycle(centre: Vector2, r: float, tint: Color) -> void:
	for half in 2:
		var start := PI * half + 0.35
		var end := start + PI - 0.7
		draw_arc(centre, r, start, end, 14, tint, 5.0)
		var tip := centre + Vector2(cos(end), sin(end)) * r
		var along := Vector2(-sin(end), cos(end))
		var out := Vector2(cos(end), sin(end))
		draw_colored_polygon(PackedVector2Array([tip + along * 9.0, tip + out * 7.0, tip - out * 7.0]), tint)


func _dashed(rect: Rect2, tint: Color) -> void:
	var points := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y), rect.position]
	for i in 4:
		draw_dashed_line(points[i], points[i + 1], tint, 2.0, 8.0)
