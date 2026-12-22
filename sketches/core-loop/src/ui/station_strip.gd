extends Control

const ScrapFrame := preload("res://src/ui/scrap_frame.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Icons := preload("res://src/ui/icons.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const Parts := preload("res://src/build/parts.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Companion := preload("res://src/core/companion.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")

const HAND := UiTokens.Hand.KEEPER
const WIDTH := 410.0
const EDGE := 22.0
const BALL_RELEASE := 24.0
const ROW := 26.0
const TITLES := {"Salvage": "Scrap forge", "Draft": "Gate draft", "": "Beacon vent"}
const BADGES := {"Salvage": "clamp", "Draft": "double_chevron", "": "cross"}

var text := ""
var revision := -1
var _state := []
var _rows := []
var _plate := ScrapFrame.hand_plate(HAND, 47)
var _title := ""
var _badge := ""
var _preview := false
var _purse := ""
var _pad := false


# Where the ball is drawn (hud.gd). Read again after the camera has moved, so the panel is never
# left on the ball for the frame in which the view jumps.
var ball := Callable()


func _ready() -> void:
	add_to_group(ScreenCards.GROUP)
	process_priority = 100


func _process(_delta: float) -> void:
	if visible and ball.is_valid():
		clear_of(ball.call(), get_viewport_rect().size)


func card_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if is_visible_in_tree():
		out.append(get_global_rect())
	return out


# The panel sits at the right edge and crosses to the left while the ball is under it.
func clear_of(ball: Rect2, screen: Vector2) -> void:
	var right := screen.x - size.x - EDGE
	var reach := BALL_RELEASE if position.x < right else 0.0
	var under := Rect2(Vector2(right, position.y), size).grow(reach).intersects(ball)
	position.x = EDGE if under else right


func sync(terminal, actions: Dictionary, screen: Vector2) -> void:
	var game = terminal.game
	var kind: String = terminal.preview
	var shop = game.build.shop
	var cell: Dictionary = terminal.cell()
	var rig: String = game.build.field_rig.recipe_name()
	var carry: bool = kind == "Draft" and shop.stow_open() and game.run.can_stow_core()
	var reroll: int = terminal.reroll_price() if kind == "Draft" else 0
	var state := [terminal.revision, kind, terminal.station, terminal.can_repair(), cell, rig,
		carry, shop.stow_preview(), Glyphs.is_pad(), screen, reroll]
	if state == _state:
		return
	_state = state
	revision = terminal.revision
	_pad = Glyphs.is_pad()
	_preview = kind != "" and terminal.station == ""
	_title = TITLES[kind]
	_badge = BADGES[kind]
	_purse = "%d cogs" % game.run.cogs
	text = _title + "   " + _purse
	_rows.clear()
	var offers: Array = terminal.offers()
	var change := {}
	if not offers.is_empty():
		var hint := "Buy" if kind == "Draft" or terminal.cell_selected else "Forge"
		var key := String(actions.part[3 if _pad else 2])
		_add(actions.next, "Next  ·  " + ("Roll closer" if _preview else hint + " " + key))
		for offer in offers:
			var id: String = offer.part_id
			var cost: int = -offer.net_cogs
			var ready: bool = game.run.cogs >= cost and not Parts.stacked_out(id, game.run.parts)
			if kind == "Salvage" and offer.selected:
				ready = ready and terminal.fuel() != "" and terminal.fuel() != id
			_add(actions.part if offer.selected else [], Parts.display_name(id), ready, id, cost)
			if offer.selected:
				_rows.back()["selected"] = true
				change = offer.change
	if not cell.is_empty():
		var binding: Array = actions.part if _pad and terminal.cell_selected else actions.cell
		_add(binding, Parts.display_name(cell.part_id), game.run.cogs >= cell.price, cell.part_id, cell.price)
		_rows.back()["selected"] = terminal.cell_selected
	if kind == "Salvage" and not offers.is_empty() and not terminal.cell_selected:
		var fuel: String = terminal.fuel()
		_add(actions.fuel, "Give " + Parts.display_name(fuel) if fuel != "" else "Need a loose part", fuel != "", fuel)
	if not change.is_empty():
		_makers(change)
	if kind == "Salvage":
		if rig != "":
			_add(actions.rig, "Rig   " + rig, not _preview)
		if not game.run.companion.is_empty():
			_add(["", "", "M", "LB"], "Seat SPIL-9 pieces", not _preview)
	if kind == "Draft":
		_add(actions.reroll, "Reroll gates", game.run.cogs >= reroll, "", reroll)
		if carry:
			var piece: String = shop.stow_preview()
			var cost := "   /   Unseat " + String(Companion.row_of(piece).name) if piece != "" else ""
			_add(actions.carry, "Carry core" + cost)
	if terminal.can_repair():
		var repair_cost: int = terminal.repair_price()
		_add(actions.repair, "Repair hull", game.run.cogs >= repair_cost, "", repair_cost)
	size = Vector2(WIDTH, 72 + _rows.size() * ROW)
	position = Vector2(screen.x - size.x - EDGE, (screen.y - size.y) * 0.5).round()
	queue_redraw()


func _add(binding: Array, words: String, ready := true, id := "", cost := -1) -> void:
	var key: String = "" if binding.is_empty() else binding[3 if _pad else 2]
	var price := "" if cost < 0 else ("Free" if cost == 0 else "−%d" % cost)
	_rows.append({"key": key, "words": words, "ready": ready and not _preview, "id": id, "price": price})
	text += "\n%s %s %s" % [key, words, price]


func _makers(change: Dictionary) -> void:
	for maker in MakerSets.SETS:
		var before: int = change.before.get(maker, 0)
		var after: int = change.after.get(maker, 0)
		if before == after:
			continue
		var row: Dictionary = MakerSets.SETS[maker]
		var words: String = row.name
		if row.bonus in change.gained or row.bonus in change.lost:
			words = ("Gain " if after > before else "Lose ") + row.bonus_name
		if mini(before, after) >= int(row.pieces):
			words += "  %d to %d" % [before, after]
		_add([], words)
		_rows.back()["pips"] = [before, after, row.pieces]


func _draw() -> void:
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))
	var brass := UiTokens.ACCENT
	var accent := UiTokens.quiet(brass) if _preview else brass
	draw_circle(Vector2(35, 30), 17, accent)
	draw_texture_rect(Icons.shape(_badge), Rect2(23, 18, 24, 24), false, UiTokens.INK)
	_line(_title, Vector2(62, 37), 188, UiTokens.TEXT, 21)
	var wallet := Rect2(WIDTH - 153, 15, 134, 30)
	UiDraw.pill(self, wallet, UiTokens.INK, accent)
	_line(_purse, wallet.position + Vector2(0, 21), wallet.size.x, brass, 17, HORIZONTAL_ALIGNMENT_CENTER)
	draw_line(Vector2(18, 52), Vector2(WIDTH - 18, 52), accent, 1.5)
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var y := 70 + ROW * i
		var ink := UiTokens.TEXT if row.ready else UiTokens.quiet()
		if row.has("pips"):
			_draw_progress(row, y, accent)
			continue
		var x := 20.0
		if row.id != "":
			if row.get("selected", false):
				draw_rect(Rect2(14, y - 13, WIDTH - 28, 26), Color(accent, 0.22))
				draw_colored_polygon(PackedVector2Array([Vector2(15, y - 6), Vector2(22, y), Vector2(15, y + 6)]), accent)
			var mark := EquipmentMarks.for_id(row.id)
			if mark == null:
				mark = Icons.texture(Parts.icon_of(row.id))
			draw_texture_rect(mark, Rect2(89, y - 13, 26, 26), false, Color.WHITE if row.ready else ink)
			x = 121
		if row.key != "":
			_key(row.key, y, accent if row.ready else ink)
			x = maxf(x, 92)
		_line(row.words, Vector2(x, y + 6), WIDTH - x - (85 if row.price != "" else 20), ink)
		if row.price != "":
			_line(row.price if row.ready or _preview else "× " + row.price, Vector2(WIDTH - 89, y + 6), 66,
				accent if row.ready else ink, UiTokens.CAPTION, HORIZONTAL_ALIGNMENT_RIGHT)


func _key(key: String, y: float, ink: Color) -> void:
	if key.begins_with("L3 + "):
		Keycap.draw(self, Vector2(39, y), "key_l3", ink)
		var button := key.trim_prefix("L3 + ")
		var glyph := String({"Left": "pad_dl", "Right": "pad_dr", "Up": "pad_du", "Down": "pad_dd"}.get(button, "pad_" + button.to_lower()))
		Keycap.draw(self, Vector2(71, y), glyph, ink)
	else:
		Keycap.draw(self, Vector2(50, y), key, ink)


func _draw_progress(row: Dictionary, y: float, ink: Color) -> void:
	var p: Array = row.pips
	_line(row.words, Vector2(30, y + 6), 217, UiTokens.TEXT)
	for side in 2:
		for i in p[2]:
			draw_circle(Vector2(259 + side * 81 + i * 15, y), 5, ink, i < p[side], -1.0 if i < p[side] else 1.5, true)
	var sign_y := -1 if p[1] > p[0] else 1
	var mid := Vector2(315, y)
	draw_line(mid + Vector2(-7, -4 * sign_y), mid + Vector2(0, 4 * sign_y), ink, 3, true)
	draw_line(mid + Vector2(2 if sign_y > 0 else 0, 4 * sign_y), mid + Vector2(8, -4 * sign_y), ink, 3, true)


func _line(words: String, at: Vector2, width: float, color: Color, px := UiTokens.BODY - 2, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(UiFonts.bold(), at, words, align, width, px, color)
