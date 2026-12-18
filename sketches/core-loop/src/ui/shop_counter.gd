extends Control

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const RunState := preload("res://src/core/run_state.gd")
const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const Icons := preload("res://src/ui/icons.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const HeftDial := preload("res://src/ui/heft_dial.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const ShopTile := preload("res://src/ui/shop_tile.gd")
const OfferEffect := preload("res://src/ui/offer_effect.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const CompanionPanel := preload("res://src/ui/companion_panel.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const IconShapes := preload("res://src/core/icon_shapes.gd")


signal acted(fact: String, record: Dictionary)
signal pick_wanted
signal companion_wanted
signal leave_wanted

const SHORT_SET_EFFECT := {
	"spillway_works": "steam ring shoves back",
	"fleet_surplus": "hits round up to 5",
	"redjaw": "line leaves teeth",
	"highdraft_roosts": "air actives fire twice",
	"waking": "landings send ripple",
	"mind_glass": "crits drop splinters",
	"moss": "next item doubles",
}

const WIDTH := 756.0
const PAD := 26.0
const GAP := 12
const SHELF_TILE := Vector2(164.0, 182.0)
const ACTION_TILE := Vector2(78.0, SHELF_TILE.y)
const HOOK_TILE := Vector2(158.0, 134.0)
const CELL_TILE := Vector2(106.0, 134.0)
const SELL_TILE := Vector2(104.0, 122.0)
const SELL_COLUMNS := 6
const DETAIL_FONT := UiTokens.BODY
const TOP_CLEAR_Y := 166.0
const FADE_IN := 0.22
const FADE_OUT := 0.18
const SLIDE := 40.0

var game
var shop
var face := "buy"
var _box: VBoxContainer
var _wallet: HBoxContainer
var _scrap: Control
var _heft
var _faces := {}
var _rows: VBoxContainer
var _detail: Label
var _action_row: HBoxContainer
var _buy_chip: Control
var _leave: Button
var _open := false
var _tween: Tween
var _generation := 0
var _rest_x := 0.0
var _frame = _counter_frame()


class BuyHintChip extends Control:
	var label := "Buy"
	var mode := "ok"
	var key := "key_enter"

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(126.0, 38.0)

	func set_action(next_label: String, next_mode := "ok") -> void:
		label = next_label
		mode = next_mode
		var lead_w := (Keycap.size_of(key, 20.0).x + 8.0) if mode == "ok" else (24.0 if mode in ["locked", "poor"] else 0.0)
		var want_w := maxf(88.0, lead_w + UiDraw.width(label, UiTokens.BODY) + 24.0)
		custom_minimum_size = Vector2(want_w, 38.0)
		queue_redraw()

	func drawn_words() -> PackedStringArray:
		return PackedStringArray()

	func _draw() -> void:
		var border := Color(Palette.BRASS, 0.9)
		var fill := UiTokens.hand_fill(UiTokens.Hand.KEEPER).darkened(0.18)
		var ink := Palette.LEDGER_CREAM
		if mode == "locked":
			border = Color(Palette.AMBER, 0.78)
			fill = Color("161310")
			ink = Palette.AMBER
		elif mode == "poor":
			border = Color(Palette.SAND, 0.55)
			fill = Color("14171c")
			ink = Color(Palette.SAND, 0.9)
		elif mode == "dim":
			border = Color(Palette.STEEL, 0.45)
			fill = Color("14171c")
			ink = Color(Palette.SAND, 0.62)
		UiDraw.pill(self, Rect2(Vector2.ZERO, size), fill, border)
		var mid := size.y * 0.5
		var text_x := 12.0
		if mode == "ok":
			var cap_sz := Keycap.size_of(key, 20.0)
			Keycap.draw(self, Vector2(12.0 + cap_sz.x * 0.5, mid), key, Palette.SODIUM, 20.0)
			text_x = 20.0 + cap_sz.x
		elif mode == "locked":
			var lc := Vector2(19.0, mid + 2.0)
			draw_arc(lc + Vector2(0.0, -5.0), 4.5, PI, TAU, 10, Palette.AMBER, 2.0, true)
			draw_rect(Rect2(lc - Vector2(6.0, 5.0), Vector2(12.0, 10.0)), Palette.AMBER, true)
			draw_circle(lc + Vector2(0.0, 0.0), 1.6, fill)
			text_x = 34.0
		elif mode == "poor":
			UiDraw.icon(self, Icons.texture("res_scrap"), Rect2(Vector2(11.0, mid - 8.0), Vector2(16.0, 16.0)), Icons.tint("res_scrap", Color(Palette.SAND, 0.85)))
			text_x = 34.0
		UiDraw.text(self, text_x, mid, label, UiTokens.BODY, ink)


class ScrapChip extends Control:
	var amount := 0
	var _gear := IconShapes.raster(Icons.glyph_of("res_scrap"))

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(132.0, 42.0)

	func drawn_words() -> PackedStringArray:
		return PackedStringArray([str(amount)])

	func _draw() -> void:
		UiDraw.hand_plate(self, Rect2(Vector2.ZERO, size), UiTokens.Hand.KEEPER)
		var mid := size.y * 0.5
		UiDraw.icon(self, _gear, Rect2(Vector2(10.0, mid - 13.0), Vector2(26.0, 26.0)), Palette.STEEL)
		UiDraw.text(self, 40.0, mid, str(amount), UiTokens.LABEL, Palette.LEDGER_CREAM, true)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_box = VBoxContainer.new()
	_box.position = Vector2(PAD, PAD)
	_box.add_theme_constant_override("separation", GAP)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.sort_children.connect(queue_redraw)
	add_child(_box)
	_wallet = HBoxContainer.new()
	_wallet.add_theme_constant_override("separation", 16)
	_wallet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_wallet)
	_scrap = ScrapChip.new()
	_wallet.add_child(_scrap)
	_heft = HeftDial.new()
	_heft.set_prefix("Heft")
	_wallet.add_child(_heft)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wallet.add_child(spacer)
	for f in [["buy", "shop_bought", "Buy"], ["stock", "shop_charge", "Belt and terminal"],
			["fab", "shop_rerolled", "Scrapper and press"], ["sell", "shop_sold", "Sell"]]:
		var b := Button.new()
		b.icon = Icons.shape(String(EventKinds.LOOT_ROWS[f[1]]["shape"]))
		b.expand_icon = true
		b.custom_minimum_size = Vector2(UiTokens.TARGET, UiTokens.TARGET)
		b.focus_mode = Control.FOCUS_ALL
		b.toggle_mode = true
		b.accessibility_name = String(f[2])
		b.tooltip_text = String(f[2])
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_color_override("icon_normal_color", Color(EventKinds.LOOT_ROWS[f[1]]["color"], 0.6))
		b.add_theme_color_override("icon_pressed_color", EventKinds.LOOT_ROWS[f[1]]["color"])
		b.add_theme_color_override("icon_hover_color", UiTokens.TEXT)
		b.add_theme_color_override("icon_focus_color", UiTokens.TEXT)
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(state, _face_plate(state, f[0].hash()))
		b.pressed.connect(set_face.bind(f[0]))
		b.mouse_entered.connect(func(): b.grab_focus())
		_wallet.add_child(b)
		_faces[f[0]] = b
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", GAP)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_rows)
	_detail = Label.new()
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size = Vector2(WIDTH - PAD * 2.0 - 20.0, 32.0)
	_detail.add_theme_font_override("font", UiFonts.bold())
	_detail.add_theme_font_size_override("font_size", DETAIL_FONT)
	_detail.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.resized.connect(queue_redraw)
	_box.add_child(_detail)
	_action_row = HBoxContainer.new()
	_action_row.alignment = BoxContainer.ALIGNMENT_END
	_action_row.add_theme_constant_override("separation", 12)
	_action_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_action_row)
	_buy_chip = BuyHintChip.new()
	_buy_chip.visible = false
	_action_row.add_child(_buy_chip)
	_leave = ChoiceButton.new("leave", "key_esc", "Leave")
	var leave_left := ChoiceButton.PAD + Keycap.size_of("key_esc", ChoiceButton.KEY_H).x + ChoiceButton.PAD
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		_leave.add_theme_stylebox_override(state, _leave_plate(state, leave_left))
	_leave.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	_leave.add_theme_color_override("font_hover_color", UiTokens.TEXT)
	_leave.add_theme_color_override("font_focus_color", UiTokens.TEXT)
	_leave.pressed.connect(func(): leave_wanted.emit())
	_leave.mouse_entered.connect(func(): _leave.grab_focus())
	_action_row.add_child(_leave)


func setup(game_ref) -> void:
	game = game_ref


func is_open() -> bool:
	return _open


func open(shop_ref, rest_x: float) -> void:
	shop = shop_ref
	_rest_x = rest_x
	_generation += 1
	_open = true
	visible = true
	face = "buy"
	refresh()
	_set_live(true)
	focus_first()
	if _tween != null:
		_tween.kill()
	if UiTokens.reduced_motion:
		modulate.a = 1.0
		position.x = _rest_x
		return
	modulate.a = 0.0
	position.x = _rest_x + SLIDE
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, FADE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position:x", _rest_x, FADE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not _open:
		return
	_generation += 1
	_open = false
	_set_live(false)
	var generation := _generation
	if _tween != null:
		_tween.kill()
	if UiTokens.reduced_motion:
		visible = false
		return
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 0.0, FADE_OUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "position:x", _rest_x + SLIDE, FADE_OUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(func():
		if generation == _generation and not _open:
			visible = false)


func focus_first() -> void:
	var first := tiles()
	if _open and not first.is_empty():
		first[0].grab_focus()


func set_face(which: String) -> void:
	face = which
	refresh()
	if _faces.has(which):
		_faces[which].grab_focus()


func tiles() -> Array:
	var out := []
	for row in _rows.get_children():
		for child in row.get_children():
			if child is ShopTile and not child.is_queued_for_deletion():
				out.append(child)
	return out


func tile_for(kind: String, index := 0) -> Control:
	var matching := tiles().filter(func(t): return t.rec.get("kind", "") == kind)
	return matching[index] if index < matching.size() else null


func detail_text() -> String:
	return _detail.text


func leave_button() -> Button:
	return _leave


func face_button(which: String) -> Button:
	return _faces.get(which)


func buy_chip_text() -> String:
	return _buy_chip.label if _buy_chip != null and _buy_chip.visible else ""


func buy_chip_mode() -> String:
	return _buy_chip.mode if _buy_chip != null and _buy_chip.visible else ""


func refresh() -> void:
	if shop == null or game == null:
		return
	var had := _focus_place()
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_scrap.amount = game.run.cogs
	_scrap.queue_redraw()
	var cls: int = game.run.heft_class()
	_heft.set_reading(cls, RunState.HEFT_CLASS_AT.size(), game.run.heft_progress(), RunState.roman(cls), EventKinds.color("heft_class_changed"))
	_heft.tooltip_text = "Heft tier %s" % RunState.roman(cls)
	for f in _faces:
		_faces[f].set_pressed_no_signal(f == face)
	if face == "sell":
		_build_sell()
	elif face == "stock":
		_build_stock()
	elif face == "fab":
		_build_fab()
	else:
		_build_buy()
	_set_live(_open)
	_restore_focus(had)
	_update_detail()
	size = Vector2(WIDTH, _box.get_combined_minimum_size().y + PAD * 2.0)
	if is_inside_tree():
		var screen := get_viewport_rect().size
		var bottom_limit := ScreenRegions.rect("bottom", screen).position.y - float(UiTokens.GAP_XXL)
		if position.y + size.y > bottom_limit:
			position.y = maxf(float(UiTokens.GAP_XL), bottom_limit - size.y)
		if position.y < TOP_CLEAR_Y and TOP_CLEAR_Y + size.y <= bottom_limit:
			position.y = TOP_CLEAR_Y
	queue_redraw()


func _build_buy() -> void:
	var shelf := _row()
	for offer in shop.shelf_offers():
		var state := "sold" if offer["sold"] else ("ok" if offer["affordable"] else "poor")
		var rec := {"kind": "shelf", "name": offer["name"], "index": offer["index"], "part_id": offer["part_id"], "icon": offer["icon"],
			"rarity": offer["rarity"], "element_icon": offer["element_icon"], "trigger_icon": offer["trigger_icon"],
			"price": offer["price"], "state": state, "text": offer.get("text", ""),
			"set_held": offer.get("set_held", 0), "set_pieces": offer.get("set_pieces", 0)}
		_attach_set_info(rec, String(offer["part_id"]))
		_tile(shelf, rec, SHELF_TILE)
	var cost: int = shop.reroll_price()
	_tile(shelf, {"kind": "reroll", "name": "New offers", "price": cost,
		"state": "spent" if shop.rerolls_left <= 0 else ("ok" if game.run.cogs >= cost else "poor")}, ACTION_TILE)
	var tree = game.player.get("tree") if game.player != null else null
	if tree != null and tree.pending():
		var pair: Array = tree.offered(tree.class_id, tree.path().size() + 1)
		_tile(shelf, {"kind": "pick", "name": "Upgrade", "icons": pair.map(func(n): return n["icon"]),
			"marks": pair.map(func(n): return KitArt.for_node(n.id).get("mark")), "color": _class_color()}, ACTION_TILE)
	var lower := _row()
	lower.alignment = BoxContainer.ALIGNMENT_CENTER
	var top: Dictionary = shop.top_shelf()
	if not top.is_empty():
		var state := "sold" if top["sold"] else ("locked" if top["locked"] else ("ok" if game.run.cogs >= top["price"] else "poor"))
		var rec := _part_rec("top", top["part_id"], top["price"], state)
		rec["rarity"] = "relic"
		rec["needs_class"] = top["needs_class"]
		rec["heft_class"] = top["heft_class"]
		rec["classes"] = RunState.HEFT_CLASS_AT.size()
		_attach_set_info(rec, String(top["part_id"]))
		_tile(lower, rec, HOOK_TILE)
	var slots := {}
	for s in (game.player.abilities.slots() if game.player != null else []):
		slots[s["slot"]] = AbilitySlots.normalized(s, game.run.class_def)
	if shop.stow_open():
		var riding: bool = game.run.carried_core > 0
		var unseats: String = game.run.stow_cost()
		var seat := "" if unseats == "" else String(CompanionPanel.PIECE_ICONS.get(unseats, "disc"))
		_tile(lower, {"kind": "stow", "name": "Stow a core in SPIL-9", "price": -1, "seat_icon": seat,
			"color": EventKinds.color("core_gained"), "state": "spent" if riding else ("ok" if game.run.can_stow_core() else "poor")}, CELL_TILE)
	if not game.run.companion.is_empty():
		var sockets: Array = game.run.companion.get("sockets", [])
		var cap: int = maxi(1, int(game.run.companion_seats()))
		_tile(lower, {"kind": "companion", "name": "SPIL-9 modules", "key": "key_m",
			"icon": "cmp_ram_prow", "cells": sockets.size(), "cap": cap,
			"color": Palette.ARC, "price": -1, "state": "ok"}, CELL_TILE)
	var brew: Dictionary = shop.brew_offer()
	if not brew.is_empty():
		var ult := "ab_%s_ult" % AbilitySlots.pilot_of(game.run.class_def)
		var price := int(brew["price"])
		_tile(lower, {"kind": "brew", "icon": ult, "color": _class_color(), "cells": brew["pours"], "cap": brew["cap"],
			"price": price, "state": "capped" if price < 0 else ("ok" if game.run.cogs >= price else "poor")}, CELL_TILE)
	for offer in shop.charge_offers():
		var slot: Dictionary = slots.get(offer["slot"], {})
		var state := "capped" if not offer["can"] else ("ok" if game.run.cogs >= offer["price"] else "poor")
		_tile(lower, {"kind": "cell", "slot": offer["slot"], "part_id": offer["part_id"], "icon": slot.get("icon", offer["icon"]),
			"key": slot.get("key", ""), "color": _class_color(), "cells": offer["cells"], "cap": offer["cap"],
			"effect": ["+1 charge"],
			"price": offer["price"], "state": state}, CELL_TILE)


func _build_stock() -> void:
	var tri_row := _row()
	for offer in shop.tri_terminal_offers():
		var state := "sold" if bool(offer["sold"]) or bool(offer["closed"]) else ("ok" if bool(offer["affordable"]) else "poor")
		var revealed := bool(offer.get("revealed", true))
		_tile(tri_row, {
			"kind": "tri", "index": offer["index"], "part_id": offer["part_id"], "icon": offer["icon"],
			"rarity": offer["rarity"], "element_icon": offer["element_icon"], "trigger_icon": offer["trigger_icon"],
			"price": offer["price"], "state": state, "revealed": revealed, "text": offer.get("text", "") if revealed else "",
			"name": String(offer.get("name", "")) if revealed else "Sealed crate",
		}, SHELF_TILE)
	var belt_row := _row()
	for offer in shop.consumable_offers():
		var state := "sold" if bool(offer["sold"]) else ("capped" if not bool(offer["can_hold"]) else ("ok" if bool(offer["affordable"]) else "poor"))
		var cid := String(offer["consumable_id"])
		var crow := Consumables.row_of(cid)
		_tile(belt_row, {
			"kind": "consumable", "index": offer["index"], "consumable_id": cid,
			"name": String(offer["name"]), "headline": String(crow.get("headline", "")),
			"icon": String(offer["icon"]), "color": offer["color"], "price": int(offer["price"]), "state": state,
		}, CELL_TILE)
	var belt: Dictionary = shop.belt_offer()
	if not belt.is_empty():
		var b_state := "capped" if not bool(belt["can"]) else ("ok" if bool(belt["affordable"]) else "poor")
		_tile(belt_row, {
			"kind": "belt", "name": "Pocket Belt", "icon": "cons_pocket_belt",
			"cells": int(belt["slots"]), "cap": int(belt["max_slots"]),
			"color": Palette.AMBER, "price": int(belt["price"]), "state": b_state,
		}, CELL_TILE)


func _build_fab() -> void:
	var ingots: Dictionary = shop.ingot_counts()
	var ingot_row := _row()
	for spec in [[1, "common", Palette.STEEL], [2, "rare", Palette.COBALT], [3, "relic", Palette.AMBER]]:
		var tier: int = spec[0]
		var count: int = int(ingots.get(tier, 0))
		_tile(ingot_row, {
			"kind": "ingot_readout", "tier": tier, "rarity": spec[1], "count": count,
			"name": "%s ingots" % String(spec[1]).capitalize(), "color": spec[2], "price": -1, "state": "ok" if count > 0 else "poor",
		}, Vector2(96.0, 56.0))
	var scrap_row := _row()
	var seen_scrap := {}
	for part_id in game.run.parts:
		if seen_scrap.has(part_id) or scrap_row.get_child_count() >= SELL_COLUMNS:
			continue
		seen_scrap[part_id] = true
		var can := Fabricators.can_scrap(part_id, game.run)
		var rec := _part_rec("scrap", part_id, -1, "ok" if can else "welded")
		rec["tier"] = Fabricators.tier_of(part_id)
		_tile(scrap_row, rec, SELL_TILE)
	var press_row := _row()
	var seen_press := {}
	for part_id in game.run.parts:
		if seen_press.has(part_id) or press_row.get_child_count() >= SELL_COLUMNS:
			continue
		seen_press[part_id] = true
		var d: Resource = Parts.def(part_id)
		if d == null or Relics.is_relic(part_id) or String(d.rarity) == "relic":
			continue
		var tier := Fabricators.tier_of(part_id)
		var has_ingot: bool = int(ingots.get(tier, 0)) > 0
		var has_spare := false
		for held_id in game.run.parts:
			var sid := String(held_id)
			if sid != part_id and Fabricators.tier_of(sid) == tier and Fabricators.can_scrap(sid, game.run):
				has_spare = true
				break
		var capped := Parts.maxed(part_id, game.run.parts) or Parts.stacked_out(part_id, game.run.parts)
		var st := "capped" if capped else ("ok" if (has_ingot or has_spare) else "poor")
		var rec := _part_rec("press", part_id, -1, st)
		rec["tier"] = tier
		rec["uses_ingot"] = has_ingot
		_tile(press_row, rec, SELL_TILE)


func _build_sell() -> void:
	var row := _row()
	for offer in shop.sell_offers():
		if row.get_child_count() >= SELL_COLUMNS:
			row = _row()
		var quote: int = offer["quote"]
		_tile(row, _part_rec("sell", offer["part_id"], quote, "ok" if quote >= 0 else "welded"), SELL_TILE)
	if shop.scale_open():
		var weigh: Dictionary = shop.weigh_quote()
		if row.get_child_count() >= SELL_COLUMNS:
			row = _row()
		_tile(row, {"kind": "weigh", "name": ("Weigh %d mass for %d cogs" % [weigh["mass"], weigh["cogs"]]) if int(weigh["cogs"]) > 0 else "Weigh", "mass": weigh["mass"],
			"price": weigh["cogs"], "color": EventKinds.color("heft_class_changed"), "state": "ok" if int(weigh["cogs"]) > 0 else "poor"}, SELL_TILE)


func _part_rec(kind: String, part_id: String, price: int, state: String) -> Dictionary:
	var d: Resource = Parts.def(part_id)
	return {"kind": kind, "name": Parts.display_name(part_id), "part_id": part_id, "price": price, "state": state,
		"icon": "cat_" + (d.icon_category if d != null and d.icon_category != "" else "utility"),
		"rarity": d.rarity if d != null else "common",
		"element_icon": "el_" + d.element if d != null and d.element != "" else "",
		"trigger_icon": "trg_" + d.trigger if d != null and d.trigger != "" else ""}


func _class_color() -> Color:
	return ClassDef.screen_color(game.run.class_def.color) if game.run.class_def != null else Palette.SAND


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_child(row)
	return row


func _attach_set_info(rec: Dictionary, part_id: String) -> void:
	if part_id == "" or game == null or game.run == null:
		return
	var syn_name := Parts.completed_by(part_id, game.run.parts)
	var maker := MakerSets.maker_of(part_id)
	var completes := syn_name != ""
	if syn_name != "":
		rec["synergy_name"] = syn_name
	if maker != "" and MakerSets.SETS.has(maker):
		var counts: Dictionary = game.build.maker_counts() if game.build != null and game.build.has_method("maker_counts") else MakerSets.counts(game.run.parts)
		var held := int(counts.get(maker, 0))
		var pieces := int(MakerSets.SETS[maker]["pieces"])
		if int(rec.get("set_pieces", 0)) <= 0:
			rec["set_held"] = held
			rec["set_pieces"] = pieces
		rec["maker_name"] = String(MakerSets.SETS[maker]["name"])
		rec["maker_bonus"] = String(SHORT_SET_EFFECT.get(maker, MakerSets.SETS[maker].get("bonus_name", "")))
		if held + 1 == pieces and not (part_id in game.run.parts):
			completes = true
	rec["completes_synergy"] = completes


func _tile(row: HBoxContainer, rec: Dictionary, tile_size: Vector2) -> void:
	if rec.kind in ["shelf", "tri", "top"] and rec.get("revealed", true) and rec.state != "sold":
		rec["effect"] = OfferEffect.compare(rec.part_id, game.run.parts)
	var tile := ShopTile.new(rec, tile_size)
	tile.pressed.connect(press.bind(tile))
	tile.focus_entered.connect(_update_detail)
	row.add_child(tile)


func press(tile) -> void:
	if not _open or shop == null or not is_instance_valid(tile):
		return
	var rec: Dictionary = tile.rec
	var result := {}
	var fact := ""
	match String(rec.get("kind", "")):
		"shelf":
			result = shop.buy(int(rec["index"]))
			fact = "shop_bought"
		"top":
			result = shop.buy_top()
			fact = "shop_bought"
		"reroll":
			result = shop.reroll()
			fact = "shop_rerolled"
		"cell":
			result = shop.buy_charge(String(rec["slot"]))
			fact = "shop_charge"
		"sell":
			result = shop.sell(String(rec["part_id"]))
			fact = "shop_sold"
		"weigh":
			result = shop.weigh()
			fact = "shop_sold"
		"stow":
			result = shop.stow_core()
			fact = "shop_charge"
		"brew":
			result = shop.buy_brew()
			fact = "shop_charge"
		"tri":
			result = shop.buy_tri_terminal(int(rec["index"]))
			fact = "shop_bought"
		"consumable":
			result = shop.buy_consumable(int(rec["index"]))
			fact = "shop_bought"
		"belt":
			result = shop.buy_belt_slot()
			fact = "shop_bought"
		"scrap":
			result = shop.scrap_to_ingot(String(rec["part_id"]))
			fact = "shop_sold"
		"press":
			result = shop.press_duplicate(String(rec["part_id"]))
			fact = "shop_bought"
		"ingot_readout":
			return
		"pick":
			pick_wanted.emit()
			return
		"companion":
			companion_wanted.emit()
			return
	if result.is_empty():
		return
	if not result.get("ok", false):
		fact = "shop_refused"
	refresh()
	acted.emit(fact, result)


func step_focus(dx: int, dy: int) -> void:
	var grid := _grid()
	if grid.is_empty():
		return
	var at := _focus_place()
	if at.x < 0:
		grid[mini(1, grid.size() - 1)][0].grab_focus()
		return
	if dy != 0:
		var r := clampi(at.x + dy, 0, grid.size() - 1)
		var from: Control = grid[at.x][at.y]
		var best: Control = grid[r][0]
		for c in grid[r]:
			if absf(c.get_global_rect().get_center().x - from.get_global_rect().get_center().x) < absf(best.get_global_rect().get_center().x - from.get_global_rect().get_center().x):
				best = c
		best.grab_focus()
		return
	var row: Array = grid[at.x]
	row[clampi(at.y + dx, 0, row.size() - 1)].grab_focus()


func confirm() -> void:
	var at := _focus_place()
	if at.x < 0:
		return
	var control: Control = _grid()[at.x][at.y]
	if control is ShopTile:
		press(control)
	elif control is BaseButton:
		(control as BaseButton).pressed.emit()


func _grid() -> Array:
	var grid := [_faces.values()]
	for row in _rows.get_children():
		var live := row.get_children().filter(func(c): return c is ShopTile and not c.is_queued_for_deletion())
		if not live.is_empty():
			grid.append(live)
	grid.append([_leave])
	return grid


func _focus_place() -> Vector2i:
	var grid := _grid()
	for r in grid.size():
		for c in grid[r].size():
			if is_instance_valid(grid[r][c]) and grid[r][c].has_focus():
				return Vector2i(r, c)
	return Vector2i(-1, -1)


func _restore_focus(place: Vector2i) -> void:
	if place.x < 0 or not _open:
		return
	var grid := _grid()
	var r := clampi(place.x, 0, grid.size() - 1)
	grid[r][clampi(place.y, 0, grid[r].size() - 1)].grab_focus()


func _update_detail() -> void:
	var at := _focus_place()
	var text := ""
	var action := {}
	if at.x >= 0:
		var control = _grid()[at.x][at.y]
		if control is ShopTile:
			text = _tile_detail(control.rec)
			action = _action_state(control.rec)
	_detail.text = text
	if _buy_chip != null:
		var label := String(action.get("text", ""))
		_buy_chip.visible = label != ""
		if label != "":
			_buy_chip.set_action(label, String(action.get("mode", "ok")))
	queue_redraw()


func _action_state(rec: Dictionary) -> Dictionary:
	var st := String(rec.get("state", ""))
	match st:
		"locked":
			var needs := int(rec.get("needs_class", 0))
			return {"text": ("Need Heft %s" % RunState.roman(needs)) if needs > 0 else "Locked", "mode": "locked"}
		"poor":
			var price := int(rec.get("price", -1))
			if price > 0 and game != null and game.run != null:
				var short := maxi(1, price - int(game.run.cogs))
				return {"text": "Need %d scrap" % short, "mode": "poor"}
			return {"text": "Need more", "mode": "poor"}
		"capped":
			return {"text": "Maxed", "mode": "dim"}
		"sold":
			return {"text": "Sold", "mode": "dim"}
		"spent":
			return {"text": "Used", "mode": "dim"}
		"welded":
			return {"text": "Welded", "mode": "dim"}
		"ok":
			var verb := _action_verb(rec)
			return {"text": verb, "mode": "ok"} if verb != "" else {}
		_:
			return {}


static func _action_verb(rec: Dictionary) -> String:
	if String(rec.get("state", "")) != "ok":
		return ""
	match String(rec.get("kind", "")):
		"shelf", "top", "tri", "consumable", "belt", "cell", "brew":
			return "Buy"
		"reroll":
			return "Reroll"
		"sell":
			return "Sell"
		"scrap":
			return "Scrap"
		"press":
			return "Press"
		"companion", "pick", "stow":
			return "Open"
		_:
			return ""


func _tile_detail(rec: Dictionary) -> String:
	var kind := String(rec.get("kind", ""))
	match kind:
		"consumable":
			var hl := String(rec.get("headline", "")).replace(": ", ". ")
			return "%s. %s" % [String(rec.get("name", "")), hl]
		"belt":
			return "Pocket Belt. Hold two cartridges at once."
		"companion":
			var seated := int(rec.get("cells", 0))
			var cap := int(rec.get("cap", 2))
			return "SPIL-9. %d of %d modules seated. Press to swap." % [seated, cap]
		"tri":
			if not bool(rec.get("revealed", true)):
				return "Sealed crate. Pick one of three and the other two shut."
			return _detail_line(rec)
		"scrap":
			var pname := Parts.display_name(String(rec.get("part_id", "")))
			if String(rec.get("state", "")) == "welded":
				return "%s is welded and cannot be scrapped." % pname
			return "Scrap %s for one matching ingot." % pname
		"press":
			var pname := Parts.display_name(String(rec.get("part_id", "")))
			return "Press a second %s with a matching ingot or spare part." % pname
		"ingot_readout":
			return "%s held %d." % [String(rec.get("name", "Ingots")), int(rec.get("count", 0))]
	if rec.has("part_id"):
		return _detail_line(rec)
	return ""


func _detail_line(rec: Dictionary) -> String:
	var part_id := String(rec["part_id"])
	if Parts.def(part_id) == null:
		return ("%s. %s" % [rec.get("name", ""), rec.get("text", "")]).strip_edges().trim_suffix(".")
	if String(rec.get("kind", "")) in ["shelf", "tri", "top"]:
		return Parts.offer_shop_line(part_id, game.run.parts)
	return Parts.shop_line(part_id)


func _set_live(live: bool) -> void:
	var controls: Array = tiles()
	controls.append_array(_faces.values())
	controls.append(_leave)
	for c in controls:
		(c as BaseButton).disabled = not live
		(c as Control).mouse_filter = Control.MOUSE_FILTER_STOP if live else Control.MOUSE_FILTER_IGNORE
		if not live and (c as Control).has_focus():
			(c as Control).release_focus()


func _draw() -> void:
	draw_style_box(_frame, Rect2(Vector2.ZERO, size))
	var wallet_h := maxf(_wallet.size.y, UiTokens.TARGET)
	var rule_y := _box.position.y + _wallet.position.y + wallet_h + float(GAP) * 0.5
	draw_line(Vector2(PAD, rule_y), Vector2(size.x - PAD, rule_y), Color(Palette.COPPER, 0.55), 1.5)
	if _detail != null and _detail.text != "":
		var dh := maxf(_detail.size.y, _detail.get_combined_minimum_size().y)
		var dw := maxf(_detail.size.x, WIDTH - PAD * 2.0 - 12.0)
		var dp := _box.position + _detail.position
		if _detail.position.y > 0.0 and dh > 4.0:
			var accent := Palette.COPPER
			var completes := false
			var at := _focus_place()
			if at.x >= 0:
				var ctrl = _grid()[at.x][at.y]
				if ctrl is ShopTile:
					var rk := String(ctrl.rec.get("rarity", ""))
					if ShopTile.RARITY.has(rk):
						accent = ShopTile.RARITY[rk]["color"]
					completes = bool(ctrl.rec.get("completes_synergy", false))
			var dr := Rect2(dp - Vector2(6.0, 5.0), Vector2(dw + 12.0, dh + 10.0))
			UiDraw.pill(self, dr, UiTokens.hand_fill(UiTokens.Hand.KEEPER).darkened(0.32), Color(Palette.AMBER if completes else accent, 0.92))
			draw_rect(Rect2(dr.position + Vector2(3.0, 3.0), Vector2(4.0, dr.size.y - 6.0)), Palette.AMBER if completes else accent)
			if at.x >= 0 and _action_row != null:
				var ctrl = _grid()[at.x][at.y]
				if ctrl is ShopTile:
					_draw_set_badge(ctrl.rec)
	for f in _faces:
		var btn: Button = _faces[f]
		if btn != null and btn.is_visible_in_tree() and btn.button_pressed:
			var br := Rect2(_box.position + _wallet.position + btn.position, btn.size)
			draw_rect(Rect2(br.position.x + 6.0, br.end.y - 3.0, br.size.x - 12.0, 3.0), Palette.AMBER)


func _draw_set_badge(rec: Dictionary) -> void:
	var syn_name := String(rec.get("synergy_name", ""))
	var maker := String(rec.get("maker_name", ""))
	var bonus := String(rec.get("maker_bonus", ""))
	var held := int(rec.get("set_held", 0))
	var pieces := int(rec.get("set_pieces", 0))
	var completes := bool(rec.get("completes_synergy", false))
	var tag := ""
	var border := Palette.COPPER
	var ink := Palette.LEDGER_CREAM
	if completes and syn_name != "":
		tag = "Completes %s" % syn_name
		border = Palette.SODIUM
		ink = Palette.SODIUM
	elif completes and maker != "" and pieces > 0:
		tag = ("%s %d/%d: %s" % [maker, held + 1, pieces, bonus]) if bonus != "" else ("%s %d/%d (Set)" % [maker, held + 1, pieces])
		border = Palette.AMBER
		ink = Palette.AMBER
	elif maker != "" and pieces > 0:
		tag = ("%s %d/%d: %s" % [maker, held, pieces, bonus]) if bonus != "" else ("%s %d/%d" % [maker, held, pieces])
		border = Color(Palette.BRASS, 0.72)
	if tag == "":
		return
	var row_y := _box.position.y + _action_row.position.y
	var badge_h := 34.0
	var max_right := (_box.position.x + _action_row.position.x + (_buy_chip.position.x if _buy_chip != null and _buy_chip.visible else _leave.position.x)) - 14.0
	var w := UiDraw.width(tag, UiTokens.BODY) + 34.0
	var bx := PAD - 6.0
	if bx + w > max_right and maker != "" and pieces > 0 and bonus != "":
		tag = "%s %d/%d" % [maker, (held + 1) if completes else held, pieces]
		w = UiDraw.width(tag, UiTokens.BODY) + 34.0
	if bx + w > max_right:
		return
	var rect := Rect2(Vector2(bx, row_y + (38.0 - badge_h) * 0.5), Vector2(w, badge_h))
	UiDraw.pill(self, rect, Color("0c1421"), border)
	var mid := rect.get_center().y
	var d := PackedVector2Array([Vector2(bx + 15.0, mid - 5.0), Vector2(bx + 20.0, mid), Vector2(bx + 15.0, mid + 5.0), Vector2(bx + 10.0, mid)])
	draw_colored_polygon(d, border)
	UiDraw.text(self, bx + 26.0, mid, tag, UiTokens.BODY, ink)


static func _face_plate(state: String, serial: int) -> StyleBox:
	var box = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, serial)
	box.content_margin_left = 14.0
	box.content_margin_right = 14.0
	box.content_margin_top = 14.0
	box.content_margin_bottom = 14.0
	if state in ["hover", "focus"]:
		box.border_color = Palette.SAND
	if state == "focus":
		box.border_width = 3.0
		box.bg_color = Color(box.bg_color, 0.0)
		box.rivets = false
		box.halftone = false
	return box


static func _leave_plate(state: String, left: float) -> StyleBox:
	var box = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, 67)
	box.content_margin_left = left
	box.content_margin_right = ChoiceButton.PAD * 1.5
	box.content_margin_top = float(UiTokens.GAP_S)
	box.content_margin_bottom = float(UiTokens.GAP_S)
	if state in ["hover", "focus"]:
		box.border_color = Palette.SAND
	elif state == "pressed":
		box.border_color = Palette.AMBER
		box.border_width = 3.0
	elif state == "disabled":
		box.border_color = UiTokens.disabled(Palette.COPPER)
	if state == "focus":
		box.border_width = 3.0
		box.bg_color = Color(box.bg_color, 0.0)
		box.rivets = false
		box.halftone = false
	return box


static func _counter_frame() -> StyleBox:
	var box = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, 61)
	box.tape = 0.5
	return box
