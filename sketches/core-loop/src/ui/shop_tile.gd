extends Button

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Icons := preload("res://src/ui/icons.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")


const ICON := 44.0
const GLYPH := 18.0
const PRICE_FONT := UiTokens.BODY
const COG := 15.0
const RARITY := {
	"common": {"color": Palette.STEEL, "width": 2.0, "double": false, "notches": "", "dashed": false},
	"rare": {"color": Palette.COBALT, "width": 3.0, "double": true, "notches": "", "dashed": false},
	"relic": {"color": Palette.AMBER, "width": 3.0, "double": true, "notches": "bolt", "dashed": false},
	"evolved": {"color": Palette.ANCIENT, "width": 3.0, "double": true, "notches": "diamond", "dashed": true},
}
const NOTCH := 5.5
const DASH := 9.0
const FOCUS_SNAP_S := 0.105
const STAMP_SNAP_S := 0.11

var rec := {}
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
	accessibility_name = String(rec.get("name", rec.get("id", "")))
	var serial := String(rec.get("id", rec.get("kind", ""))).hash()
	_plate = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, serial)
	_ring = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, serial)
	_ring.bg_color = Color(_ring.bg_color, 0.0)
	_ring.rivets = false
	_ring.halftone = false
	queue_redraw()


func state() -> String:
	return String(rec.get("state", "ok"))


func price_shown() -> bool:
	return int(rec.get("price", -1)) >= 0 and not state() in ["sold", "welded", "spent", "capped"]


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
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
		return
	var rm := UiTokens.reduced_motion
	var focused := has_focus() or is_hovered()
	var rpop := rim_pop_strength()
	draw_style_box(_plate, rect)
	var rarity_key := String(rec.get("rarity", ""))
	if rarity_key != "" and RARITY.has(rarity_key):
		var rc: Color = RARITY[rarity_key]["color"]
		if focused or rarity_key != "common":
			draw_rect(Rect2(28.0, 17.0, size.x - 56.0, 3.0), Color(rc.lerp(Color.WHITE, 0.35 * rpop), 0.95 if focused else 0.78))
	if focused or _stamp_t > 0.0:
		var ring_tint := Palette.AMBER if _stamp_t > 0.0 else (UiTokens.TEXT if has_focus() else Palette.SAND)
		_ring.border_color = ring_tint.lerp(Color.WHITE, 0.28 * rpop)
		_ring.border_width = (3.5 if has_focus() else 2.5) + (1.0 * _stamp_t)
		draw_style_box(_ring, rect.grow(2.0))
	var dim := 0.45 if s in ["poor", "capped", "welded"] else 1.0
	var lift_px := 0.0 if rm else 3.0 * snap_curve(_lift, false)
	var has_key := rec.has("key") and String(rec["key"]) != ""
	var top_pad := 42.0 if has_key else 26.0
	var centre := Vector2(size.x * 0.5, top_pad + ICON * 0.5 - lift_px)
	var icon_rect := Rect2(centre - Vector2(ICON, ICON) * 0.5, Vector2(ICON, ICON))
	match String(rec.get("kind", "shelf")):
		"reroll":
			_cycle(centre, ICON * 0.36, Color(Palette.SAND, dim))
		"pick":
			var icons: Array = rec.get("icons", [])
			for i in icons.size():
				var r := Rect2(centre + Vector2((i - 0.5) * ICON * 0.62 - ICON * 0.28, -ICON * 0.28), Vector2(ICON * 0.56, ICON * 0.56))
				draw_texture_rect(Icons.texture(icons[i]), r, false, Icons.tint(icons[i], rec.get("color", Palette.SAND)))
			draw_texture_rect(Icons.shape("diamond"), Rect2(centre + Vector2(-7.0, ICON * 0.3), Vector2(14.0, 14.0)), false, Palette.SAND)
		"weigh":
			draw_texture_rect(Icons.texture("res_mass"), icon_rect.grow(-10.0), false, Icons.tint("res_mass", Color(rec.get("color", Palette.SAND), dim)))
			var mass := str(int(rec.get("mass", 0)))
			UiDraw.text(self, centre.x - UiDraw.width(mass, PRICE_FONT, true) * 0.5, icon_rect.end.y + 6.0, mass, PRICE_FONT, Color(Palette.SAND, dim), true)
		"stow":
			draw_arc(centre, ICON * 0.42, 0.0, TAU, 32, Color(Palette.SAND, dim), 3.0)
			draw_texture_rect(Icons.texture("res_core"), icon_rect.grow(-14.0), false, Icons.tint("res_core", Color(rec.get("color", Palette.SAND), dim)))
			var seat := String(rec.get("seat_icon", ""))
			if seat != "":
				var side := 24.0
				var at := Rect2(Vector2(centre.x - side * 0.5, icon_rect.end.y + 6.0), Vector2(side, side))
				draw_texture_rect(Icons.texture(seat), at, false, Icons.tint(seat, Color(Palette.SAND, dim)))
				draw_line(at.position + Vector2(0.0, side), at.position + Vector2(side, 0.0), Color(Palette.HAZARD, dim), 3.0, true)
		"cell", "brew", "belt":
			var icon_id := String(rec.get("icon", ""))
			draw_texture_rect(Icons.texture(icon_id), icon_rect.grow(-8.0), false, Icons.tint(icon_id, Color(rec.get("color", Palette.SAND), dim)))
			_pips(Vector2(centre.x, icon_rect.end.y + 2.0), int(rec.get("cells", 0)), int(rec.get("cap", 2)), dim)
		"consumable":
			var accent: Color = rec.get("color", Palette.SAND)
			draw_rect(Rect2(6.0, 6.0, size.x - 12.0, 5.0), Color(accent, dim))
			var icon_id := String(rec.get("icon", ""))
			draw_texture_rect(Icons.texture(icon_id), icon_rect.grow(-6.0), false, Icons.tint(icon_id, Color(accent, dim)))
		"tri":
			if bool(rec.get("revealed", true)):
				_framed(icon_rect, dim)
			else:
				var frame: Dictionary = RARITY.get(String(rec.get("rarity", "common")), RARITY["common"])
				draw_rect(icon_rect.grow(4.0), Color(frame["color"], dim), false, 2.0)
				UiDraw.text(self, centre.x - UiDraw.width("?", UiTokens.HEADING) * 0.5, centre.y, "?", UiTokens.HEADING, Color(Palette.SAND, dim))
		"ingot_readout":
			var frame: Dictionary = RARITY.get(String(rec.get("rarity", "common")), RARITY["common"])
			var box_r := Rect2(Vector2(10.0, 12.0), Vector2(30.0, 30.0))
			draw_rect(box_r, Color(frame["color"], dim), false, 2.5)
			draw_texture_rect(Icons.texture("res_scrap_ingot"), box_r.grow(-4.0), false, Icons.tint("res_scrap_ingot", Color(frame["color"], dim)))
			UiDraw.text(self, 48.0, 27.0, str(int(rec.get("count", 0))), PRICE_FONT, Color(Palette.SAND, dim), true)
		"scrap", "press":
			_framed(icon_rect, dim)
			var badge_icon := "obj_scrapper" if String(rec.get("kind", "")) == "scrap" else "obj_part_press"
			var badge_r := Rect2(Vector2(size.x - 24.0, 6.0), Vector2(18.0, 18.0))
			draw_texture_rect(Icons.texture(badge_icon), badge_r, false, Icons.tint(badge_icon, Color(Palette.AMBER, dim)))
		_:
			_framed(icon_rect, dim)
			if int(rec.get("set_pieces", 0)) > 0:
				_set_pips(Vector2(centre.x, icon_rect.end.y + 20.0), int(rec.get("set_held", 0)), int(rec["set_pieces"]), dim)
	if has_key:
		Keycap.draw(self, Vector2(size.x * 0.5, 25.0), String(rec["key"]), UiTokens.TEXT if focused else Palette.SAND, 20.0)
	if s == "locked":
		_lock_dial(Vector2(icon_rect.end.x - 2.0, icon_rect.end.y - 6.0))
	if price_shown():
		_price(Vector2(size.x * 0.5, size.y - 28.0), int(rec["price"]), s == "poor")
	elif s == "welded":
		draw_texture_rect(Icons.shape("cross"), Rect2(Vector2(size.x * 0.5 - 9.0, size.y - 34.0), Vector2(18.0, 18.0)), false, Color(Palette.SAND, 0.6))


func _framed(icon_rect: Rect2, dim: float) -> void:
	var frame: Dictionary = RARITY.get(String(rec.get("rarity", "common")), RARITY["common"])
	var rpop := rim_pop_strength()
	var base_color: Color = frame["color"]
	var popped := base_color.lerp(Color.WHITE, 0.32 * rpop + 0.14 * _lift)
	var tint := Color(popped, dim)
	var width := float(frame["width"]) + 0.8 * _lift
	var outer := icon_rect.grow(4.0)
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
	var icon_id := String(rec.get("icon", ""))
	UiDraw.icon(self, Icons.texture(icon_id), icon_rect.grow(-10.0), Icons.tint(icon_id, Color(Palette.SAND, dim)))
	var corners := [[String(rec.get("element_icon", "")), Vector2(outer.position.x, outer.end.y)],
		[String(rec.get("trigger_icon", "")), outer.end]]
	for c in corners:
		if c[0] == "":
			continue
		var r := Rect2(c[1] - Vector2(GLYPH, GLYPH) * 0.5, Vector2(GLYPH, GLYPH))
		UiDraw.badge_circle(self, r.get_center(), GLYPH * 0.62, Palette.CHARCOAL, Color(Palette.COPPER, dim))
		UiDraw.icon(self, Icons.texture(c[0]), r.grow(-2.0), Icons.tint(c[0], Color(Palette.SAND, dim)))


func _price(at: Vector2, amount: int, poor: bool) -> void:
	var digits := str(amount)
	var w := COG + 5.0 + UiDraw.width(digits, PRICE_FONT, true)
	var x := at.x - w * 0.5
	var chit := Rect2(Vector2(x - 6.0, at.y - 10.0), Vector2(w + 12.0, 20.0))
	UiDraw.pill(self, chit, Palette.CHARCOAL.darkened(0.24), Color(Palette.SAND, 0.55) if poor else Palette.COPPER)
	var tint := Color(Palette.SAND, 0.58) if poor else Palette.LEDGER_CREAM
	UiDraw.icon(self, Icons.texture("res_scrap"), Rect2(Vector2(x, at.y - COG * 0.5), Vector2(COG, COG)), Icons.tint("res_scrap", Color(Palette.STEEL, 0.55 if poor else 1.0)))
	UiDraw.text(self, x + COG + 5.0, at.y, digits, PRICE_FONT, tint, true)
	if poor:
		draw_line(Vector2(x - 3.0, at.y + 1.0), Vector2(x + w + 3.0, at.y - 1.0), Palette.SAND, 2.0)


func _lock_dial(hub: Vector2) -> void:
	var radius := 15.0
	var classes := maxi(2, int(rec.get("classes", 5)))
	var needs := int(rec.get("needs_class", 2))
	var now := int(rec.get("heft_class", 1))
	draw_circle(hub + Vector2(0.0, -radius * 0.4), radius + 5.0, Palette.CHARCOAL)
	draw_arc(hub, radius, PI, TAU, 20, Color(Palette.AMBER, 0.6), 2.5)
	for i in classes:
		var a := PI + PI * i / float(classes - 1)
		var dir := Vector2(cos(a), sin(a))
		var mark := i + 1 == needs
		draw_line(hub + dir * (radius - (7.0 if mark else 4.0)), hub + dir * (radius + (4.0 if mark else 1.0)), Palette.AMBER if mark else Palette.SAND, 3.0 if mark else 1.5)
	var angle := PI + PI * clampf((now - 1) / float(classes - 1), 0.0, 1.0)
	draw_line(hub, hub + Vector2(cos(angle), sin(angle)) * (radius - 2.0), Palette.SAND, 2.0)
	draw_circle(hub, 2.5, Palette.SAND)


func _set_pips(at: Vector2, held: int, pieces: int, dim: float) -> void:
	_pips(at, held, pieces, dim)
	if held < pieces:
		var x := at.x + (float(held) - (pieces - 1) * 0.5) * 14.0
		draw_arc(Vector2(x, at.y), 8.0, 0.0, TAU, 16, Color(Palette.AMBER, dim), 2.0)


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
