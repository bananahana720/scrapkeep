extends Label

const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Makers := preload("res://src/ui/makers.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Icons := preload("res://src/ui/icons.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const InstrumentKit := preload("res://src/ui/instruments/instrument_kit.gd")


const DETAIL_RANGE := 12.0
const HELD_DETAIL_M := 26.0
const TITLE_WORDS := 3
const TITLE_SIZE := UiTokens.BODY
const DETAIL_SIZE := UiTokens.CAPTION
const SIGN_NAME_SIZE := 26
const SIGN_DETAIL_SIZE := UiTokens.BODY
const SIGN_PAD := 4.0
const SIGN_MARK := 28.0
const TRADE_ICONS := {"hp": "res_health", "heal": "res_health", "cogs": "res_scrap", "cores": "res_core",
	"part": "obj_gate", "scrap": "res_heft"}
const ICON := 24.0
const ICON_GAP := 6.0
const LINE_GAP := 2.0
const TITLE_ICONS := {"vault": "obj_vault", "fabricating...": "obj_fabricator",
	"scrapper": "obj_scrapper", "press": "obj_part_press", "overtime": "res_timer", "auction": "res_scrap"}
const PRICE_WORD := " cogs"
const DEFAULT_ICON := "obj_gate"
var anchor: Node3D
var offset := Vector3.ZERO
var reach := 60.0
var detail_range := DETAIL_RANGE
var near := false
var owner_placed := false
var route_preview := false
var crossbar_x := INF
var name_rows := PackedStringArray()
var detail_shown := false
var _price_only := false
var _structured := false
var _parts := {"title": "", "detail": "", "icon": DEFAULT_ICON}
var _parsed_from := ""
var keycap := ""
var gauge := -1.0
# How far the key has been held, 0 to 1. Below 0 a press is enough. The word stands before the key, and the track under both
# fills; after a tap it runs empty again, so that a tap is seen to be too short.
const HOLD_WORD := "HOLD"
const HOLD_TRACK_H := 4.0
const HOLD_ROOM := 9.0
const HOLD_EMPTIES := 2.0
var hold := -1.0
var _hold_drawn := 0.0
var _glyph := false
var _last_sig := ""
var _equipment: Texture2D
var _trade := {}


func _init() -> void:
	add_to_group(ScreenRegions.PROMPT_GROUP)
	visible = false
	visible_characters = 0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", TITLE_SIZE)
	set_process(false)
	ready.connect(func(): set_process(is_visible_in_tree()))
	visibility_changed.connect(func(): set_process(is_visible_in_tree() if is_inside_tree() else visible))
	add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	add_theme_constant_override("outline_size", 6)


func attach(anchor_node: Node3D, anchor_offset: Vector3, show_within: float) -> void:
	anchor = anchor_node
	offset = anchor_offset
	reach = show_within


func anchor_point() -> Vector3:
	return anchor.global_position + offset if is_instance_valid(anchor) and anchor.is_visible_in_tree() else Vector3.INF


func set_parts(title_text: String, detail_text := "", icon_id := DEFAULT_ICON) -> void:
	_structured = true
	_parts = {"title": title_text, "detail": detail_text, "icon": icon_id}
	queue_redraw()


func set_equipment(id: String) -> void:
	_equipment = EquipmentMarks.for_id(id)
	queue_redraw()


# For a thing that is no part and has only an icon.
func set_mark(mark: Texture2D) -> void:
	_equipment = mark
	queue_redraw()


func sign_margin() -> float:
	return SIGN_MARK + ICON_GAP if _equipment != null else 0.0


func set_stakes(pay: Dictionary) -> void:
	route_preview = true
	var prize: String = {
		"starter": "Starter part", "maker": "Maker part", "offense": "High-impact weapon",
		"movement": "Speed or heat", "curse": "Rare · +1 curse",
	}[pay.reward_kind]
	var detail := "+%d for a fast finish" % pay.speed_bonus if pay.has("speed_bonus") else ""
	detail_range = reach
	if pay.has("held_by"):
		# A prize alone reads as a shop. First who holds it, and only close by what to do for what.
		detail_range = HELD_DETAIL_M
		set_parts(pay.held_by, "%s, +%d cogs" % [pay.held_do, pay.cogs], "trg_on_smash")
		return
	set_parts("%s · +%d cogs" % [prize, pay.cogs], detail, "res_scrap")


func set_trade(offer: Dictionary, counter: String) -> void:
	# A paid crate exposes its grade only. Never bind the prize until it has been won.
	var mystery: bool = offer.win_kind == "part"
	# The mark lowers the most the hull can hold, and no healing in between gives it back.
	var price := "−%d max" % offer.cost if offer.get("marks", false) else "−%d" % offer.cost
	_trade = {"verb": offer.verb, "price": price, "cost_icon": TRADE_ICONS[offer.cost_kind],
		"win_icon": TRADE_ICONS[offer.win_kind], "gain": "Part" if mystery else "+%d" % offer.win,
		"grade": int(offer.part_tier) if mystery else 0}
	set_equipment(counter)


func _trading() -> bool:
	return keycap != "" and not _trade.is_empty()


# It names a price, or what a stake pays.
func sells() -> bool:
	var p := parts()
	return not _trade.is_empty() or route_preview or p["icon"] == "obj_fabricator" or (String(p["title"]) + String(p["detail"])).contains(PRICE_WORD)


func trade_grade() -> int:
	return int(_trade.grade) if _trading() else 0


func set_interact(icon_id: String, words: String, key: String, fill: float, detail := "") -> void:
	assert(key == "" or words != "", "a key prompt needs a word beside its icon (PF-03)")
	_structured = true
	_glyph = icon_id != ""
	keycap = key
	gauge = fill
	_parts = {"title": words, "detail": detail, "icon": icon_id if icon_id != "" else DEFAULT_ICON}


static func parse(source: String) -> Dictionary:
	var lines := Array(source.strip_edges().split("\n", false))
	if lines.is_empty():
		return {"title": "", "detail": "", "icon": DEFAULT_ICON}
	var title := String(lines.pop_front()).strip_edges()
	var colon := title.find(":")
	if colon > 0:
		var after := title.substr(colon + 1).strip_edges()
		title = title.left(colon).strip_edges()
		if after != "":
			lines.push_front(after)
	var words := title.split(" ", false)
	if words.size() > TITLE_WORDS:
		title = " ".join(words.slice(0, TITLE_WORDS))
		lines.push_front(" ".join(words.slice(TITLE_WORDS)))
	var first := title.split(" ", false)[0].to_lower() if title != "" else ""
	var detail := "\n".join(PackedStringArray(lines))
	var icon: String = TITLE_ICONS.get(first, "obj_fabricator" if detail.contains(PRICE_WORD) else DEFAULT_ICON)
	return {"title": title, "detail": detail, "icon": icon}


func parts() -> Dictionary:
	if not _structured and text != _parsed_from:
		_parsed_from = text
		_parts = parse(text)
	return _parts


func is_empty() -> bool:
	return String(parts()["title"]) == "" and not _glyph


# Awake, but with no name, key, price or filling ring to show from here: no plate is drawn for it.
func says_nothing() -> bool:
	var p := parts()
	return String(p["title"]) == "" and keycap == "" and gauge < 0.0 and not _trading() \
		and not (near and String(p["detail"]) != "")


# While the player learns to steer or fits a kit, only an immediate purchase
# merits a sign. Crossing the device can spend cogs, so keep the price.
func limit_offer(on: bool) -> bool:
	# Plain world signs can also mention cogs and get the same fallback icon.
	var brief: bool = on and _structured and not _glyph and _parts["icon"] == "obj_fabricator"
	if brief != _price_only:
		_price_only = brief
		queue_redraw()
	return not brief or near


func shown_lines() -> PackedStringArray:
	var p := parts()
	if _trading():
		return PackedStringArray(["%s %s %s" % [_trade.verb, _trade.price, _trade.gain]])
	if owner_placed:
		var rows := name_rows.duplicate() if not name_rows.is_empty() else PackedStringArray([p["title"]])
		if detail_shown and p["detail"] != "":
			rows.append_array(String(p["detail"]).split("\n", false))
		return rows
	var lines := PackedStringArray([p["title"]])
	if near and p["detail"] != "":
		var detail := String(p["detail"]).split("\n", false)
		if _price_only:
			for line in detail:
				if line.contains(PRICE_WORD):
					lines.append(line)
					return lines
		lines.append_array(detail)
	return lines


func drawn_words() -> PackedStringArray:
	if not visible or is_empty():
		return PackedStringArray()
	var out := PackedStringArray([_hold_word()]) if _hold_word() != "" else PackedStringArray()
	if keycap != "":
		out.append_array(Keycap.words(keycap))
	out.append_array(shown_lines())
	return out


func title_size() -> int:
	return SIGN_NAME_SIZE if owner_placed else TITLE_SIZE


func detail_size() -> int:
	return SIGN_DETAIL_SIZE if owner_placed else DETAIL_SIZE


static func split_name(title: String) -> PackedStringArray:
	var at := -1
	var middle := title.length() * 0.5
	for i in title.length():
		if title[i] == " " and (at < 0 or absf(i - middle) < absf(at - middle)):
			at = i
	if at < 0:
		return PackedStringArray([title])
	return PackedStringArray([title.left(at), title.substr(at + 1)])


static func row_width(line: String, size: int) -> float:
	return UiFonts.bold().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func cap_width() -> float:
	return Keycap.size_of(keycap, ICON).x + ICON_GAP + _hold_word_width() if keycap != "" else 0.0


func set_hold(share: float) -> void:
	if (share < 0.0) != (hold < 0.0):
		_hold_drawn = 0.0
		queue_redraw()
	hold = share


func held() -> bool:
	return keycap != "" and hold >= 0.0


# A title that starts with the word needs no second one.
func _hold_word() -> String:
	return HOLD_WORD if held() and not String(parts()["title"]).to_upper().begins_with(HOLD_WORD) else ""


func _hold_word_width() -> float:
	return row_width(_hold_word(), TITLE_SIZE) + ICON_GAP if _hold_word() != "" else 0.0


func _step_hold(delta: float) -> void:
	var share := maxf(hold, 0.0)
	var next := share if share >= _hold_drawn else maxf(share, _hold_drawn - HOLD_EMPTIES * delta)
	if next != _hold_drawn:
		_hold_drawn = next
		queue_redraw()


func _title_row_width(size: int) -> float:
	return cap_width() + ICON + ICON_GAP + UiFonts.bold().get_string_size(String(parts()["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


# On a sign the key stands before the last line, the one with the price.
func _line_cap(i: int, count: int) -> float:
	return cap_width() if owner_placed and i == count - 1 and i > 0 else 0.0


# The key that does this, or none for "".
func set_key(verb: String) -> void:
	var key := Glyphs.of(verb) if verb != "" else ""
	if key != keycap:
		keycap = key
		queue_redraw()


# "1750 cogs, you have 2100". Where a buy makes the next one dearer: "1750 cogs, next +60%, you have 2100".
static func price_line(price: int, purse: int, rise := 0) -> String:
	var next := ", next +%d%%" % rise if rise > 0 else ""
	return "%d%s%s, you have %d" % [price, PRICE_WORD, next, purse]


func _line_width(line: String, size: int) -> float:
	return UiFonts.bold().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func drawn_rows() -> Array:
	var lines := shown_lines()
	if _trading():
		var wide := cap_width() + sign_margin() + _trade_width()
		return [{"line": lines[0], "size": title_size(), "width": wide}]
	if owner_placed:
		var out: Array = []
		var names := maxi(1, name_rows.size())
		for i in lines.size():
			var size := title_size() if i < names else detail_size()
			var reserve := sign_margin() if i == 0 and detail_shown else 0.0
			out.append({"line": lines[i], "size": size, "width": _line_width(lines[i], size) + reserve + _line_cap(i, lines.size())})
		return out
	var rows: Array = [{"line": lines[0], "size": title_size(), "width": _title_row_width(title_size())}]
	for i in range(1, lines.size()):
		rows.append({"line": lines[i], "size": detail_size(), "width": _line_width(lines[i], detail_size())})
	return rows


func _extent_of(title_size_px: int, lines: PackedStringArray, width: float) -> Vector2:
	var font := UiFonts.bold()
	var height := maxf(ICON, font.get_height(title_size_px)) + (HOLD_ROOM if held() else 0.0)
	for i in range(1, lines.size()):
		height += LINE_GAP + font.get_height(detail_size())
	return Vector2(width, height)


func shown_extent() -> Vector2:
	if owner_placed:
		var height := 0.0
		for row in drawn_rows():
			height += UiFonts.bold().get_height(row["size"]) + LINE_GAP
		return Vector2(text_width() + 2.0 * SIGN_PAD, height - LINE_GAP)
	return _extent_of(title_size(), shown_lines(), minf(text_width() + 8.0, ScreenRegions.PROMPT_WIDTH))


# The words lie on a steel plate of the shop's, dark enough to read them in the sun.
# How far that plate reaches past the words: to the left and above, and in all.
const LEDGER_CORNER := Vector2(15.0, 7.0)
const LEDGER_ROOM := Vector2(30.0, 14.0)
const LEDGER_TONE := Color(0.25, 0.27, 0.31)
var ledger := false


func text_width() -> float:
	var width := 0.0
	for row in drawn_rows():
		width = maxf(width, row["width"])
	return width


var _poll_accum := 0.0
var _last_font_color := Color(-1, -1, -1, -1)


func _process(delta: float) -> void:
	if not visible:
		_poll_accum = 0.0
		return
	_step_hold(delta)
	if _last_sig != "":
		_poll_accum += delta
		if _poll_accum < 0.096:
			return
		_poll_accum = 0.0
	var p := parts()
	var font_col := get_theme_color("font_color")
	var sig := "%s|%s|%s|%s|%s|%.3f|%s|%s|%.1f" % [
		String(p["title"]), String(p["detail"]), String(p["icon"]),
		keycap, str(near), gauge, str(owner_placed), str(detail_shown),
		crossbar_x if is_finite(crossbar_x) else -1.0,
	]
	if sig != _last_sig or not font_col.is_equal_approx(_last_font_color):
		_last_sig = sig
		_last_font_color = font_col
		queue_redraw()


func _draw_owned(font: Font, color: Color, outline: Color, extent: Vector2) -> void:
	if _equipment != null:
		var plate := Rect2(Vector2(-3, -3), extent + Vector2(6, 6))
		if ledger:
			Makers.draw(self, "plate", Rect2(-LEDGER_CORNER, extent + LEDGER_ROOM), LEDGER_TONE)
		else:
			draw_colored_polygon(UiDraw.chamfer_poly(plate, 6.0), Color("07111de3"))
			draw_line(Vector2(4, extent.y + 2), extent + Vector2(-4, 2), color, 2.0)
	var y := 0.0
	var names := maxi(1, name_rows.size())
	var lines := shown_lines()
	for i in lines.size():
		var size: int = title_size() if i < names else detail_size()
		var reserve := sign_margin() if i == 0 and detail_shown else 0.0
		var cap := _line_cap(i, lines.size())
		var w := _line_width(lines[i], size) + reserve + cap
		var left := (extent.x - w) * 0.5
		if is_finite(crossbar_x):
			left = clampf(crossbar_x - w * 0.5, SIGN_PAD, maxf(SIGN_PAD, extent.x - SIGN_PAD - w))
		if reserve > 0.0:
			var pos := Vector2(left, y + (font.get_height(size) - SIGN_MARK) * 0.5)
			draw_texture_rect(_equipment, Rect2(pos, Vector2.ONE * SIGN_MARK), false)
		if cap > 0.0:
			Keycap.draw(self, Vector2(left + (cap - ICON_GAP) * 0.5, y + font.get_height(size) * 0.5), keycap, color, ICON)
		var at := Vector2(left + reserve + cap, y + font.get_ascent(size))
		var ink := color if i < names else Color(color, 0.9)
		draw_string_outline(font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, outline)
		draw_string(font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
		y += font.get_height(size) + LINE_GAP


func _trade_width() -> float:
	return UiDraw.width(_trade.verb, TITLE_SIZE) + UiDraw.width(_trade.price, TITLE_SIZE) \
		+ UiDraw.width(_trade.gain, TITLE_SIZE) + ICON * 2.0 + 53.0


func _draw_trade(x: float, y: float) -> void:
	if _equipment != null:
		draw_texture_rect(_equipment, Rect2(x, y - SIGN_MARK * 0.5, SIGN_MARK, SIGN_MARK), false)
		x += sign_margin()
	x += UiDraw.text(self, x, y, _trade.verb, TITLE_SIZE, Palette.LEDGER_CREAM) + 12.0
	# A price in cogs is cream, as on the racks: amber is the goal's.
	var pay := Palette.LEDGER_CREAM if _trade.cost_icon == TRADE_ICONS["cogs"] else Color("ffae92")
	var gain := Color("9cf8d6")
	UiDraw.icon(self, Icons.texture(_trade.cost_icon), Rect2(x, y - ICON * 0.5, ICON, ICON), pay)
	x += ICON + 4.0
	x += UiDraw.text(self, x, y, _trade.price, TITLE_SIZE, pay) + 9.0
	draw_line(Vector2(x, y), Vector2(x + 15, y), Palette.LEDGER_CREAM, 2.0)
	var tip := Vector2(x + 16, y)
	draw_polyline(PackedVector2Array([tip + Vector2(-6, -6), tip, tip + Vector2(-6, 6)]), Palette.LEDGER_CREAM, 2.5, true)
	x += 24.0
	var grade := trade_grade()
	if grade > 0:
		for i in grade:
			var at := Vector2(x + ICON * 0.5, y + (grade - 1) * 3.2 - i * 6.4)
			draw_polyline(PackedVector2Array([at + Vector2(-8, 2), at + Vector2(0, -2), at + Vector2(8, 2)]), gain, 3.0, true)
	else:
		UiDraw.icon(self, Icons.texture(_trade.win_icon), Rect2(x, y - ICON * 0.5, ICON, ICON), gain)
	UiDraw.text(self, x + ICON + 4.0, y, _trade.gain, TITLE_SIZE, gain)


func _draw() -> void:
	if is_empty():
		return
	var font := UiFonts.bold()
	var color := get_theme_color("font_color")
	var outline := get_theme_color("font_outline_color")
	var lines := shown_lines()
	var extent := shown_extent()
	if owner_placed:
		_draw_owned(font, color, outline, extent)
		return
	var rows := drawn_rows()
	var row_h := maxf(ICON, font.get_height(title_size()))
	var keeper_fill := UiTokens.hand_fill(UiTokens.Hand.KEEPER)
	var ink := UiTokens.lift_contrast(color, keeper_fill, 4.5)
	var panel := Rect2(Vector2(-10.0, -6.0), extent + Vector2(20.0, 12.0))
	UiDraw.pill(self, panel, keeper_fill, UiTokens.hand_edge(UiTokens.Hand.KEEPER))
	var x := (extent.x - float(rows[0]["width"])) * 0.5
	if keycap != "":
		var cap := Keycap.size_of(keycap, ICON)
		if held():
			InstrumentKit.track(self, Rect2(x, row_h + (HOLD_ROOM - HOLD_TRACK_H) * 0.5, _hold_word_width() + cap.x, HOLD_TRACK_H), _hold_drawn)
		if _hold_word() != "":
			UiDraw.text(self, x, row_h * 0.5, _hold_word(), TITLE_SIZE, ink)
			x += _hold_word_width()
		Keycap.draw(self, Vector2(x + cap.x * 0.5, row_h * 0.5), keycap, ink, ICON)
		x += cap.x + ICON_GAP
	if _trading():
		_draw_trade(x, row_h * 0.5)
		return
	var icon: String = parts()["icon"]
	var picture := Rect2(Vector2(x, (row_h - ICON) * 0.5), Vector2(ICON, ICON))
	if _equipment != null and _trade.is_empty():
		draw_texture_rect(_equipment, picture.grow(2.0), false)
	else:
		UiDraw.icon(self, Icons.texture(icon), picture, Icons.tint(icon, ink))
	if gauge >= 0.0:
		var centre := Vector2(x + ICON * 0.5, row_h * 0.5)
		draw_arc(centre, ICON * 0.72, 0.0, TAU, 32, UiDraw.OUTLINE, 5.2, true)
		draw_arc(centre, ICON * 0.72, 0.0, TAU, 32, Color(ink, 0.25), 2.8, true)
		draw_arc(centre, ICON * 0.72, -PI * 0.5, -PI * 0.5 + TAU * clampf(gauge, 0.0, 1.0), 32, ink, 3.0, true)
	var baseline := (row_h + font.get_ascent(title_size()) - font.get_descent(title_size())) * 0.5
	var at := Vector2(x + ICON + ICON_GAP, baseline)
	draw_string_outline(font, at, lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, title_size(), 6, outline)
	draw_string(font, at, lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, title_size(), ink)
	var y := row_h + (HOLD_ROOM if held() else 0.0)
	for i in range(1, lines.size()):
		y += LINE_GAP + font.get_ascent(detail_size())
		var w: float = rows[i]["width"]
		var line_at := Vector2((extent.x - w) * 0.5, y)
		draw_string_outline(font, line_at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size(), 5, outline)
		draw_string(font, line_at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size(), Color(ink, 0.92))
		y += font.get_descent(detail_size())
