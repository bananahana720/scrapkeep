extends "res://src/ui/menu_page.gd"

const ShiftBoard := preload("res://src/core/shift_board.gd")
const Gear := preload("res://src/core/field_tools.gd")
const WorkOrders := preload("res://src/core/work_orders.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const Achievements := preload("res://src/core/achievements.gd")
const Parts := preload("res://src/build/parts.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Icons := preload("res://src/ui/icons.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const Departures := preload("res://src/ui/departures.gd")
const Makers := preload("res://src/ui/makers.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")


signal back_requested

const TABS := {"contracts": "Next run", "orders": "Orders", "licenses": "Licenses", "overrides": "Run rules"}
const WIDTH := 980.0
const LEFT_TAB := [[{"cap": "key_q", "say": "Q"}], [{"cap": "pad_lb", "say": "LB"}]]
const RIGHT_TAB := [[{"cap": "key_e", "say": "E"}], [{"cap": "pad_rb", "say": "RB"}]]
const MARK := 22.0

var active_tab := "orders"
var order_rows := {}
var license_cards := {}
var override_rows := {}
var head_start_rows := {}
var tab_buttons := {}

var _profile
var _sitting := false
var _trouble: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _focus_ring: Array[Control] = []
var _suppress_focus_audio := false


func _init() -> void:
	name = "WorkOrdersPage"
	alignment = BoxContainer.ALIGNMENT_CENTER
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UiTokens.GAP_M)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top_pad := Control.new()
	top_pad.custom_minimum_size.y = UiTokens.GAP_S
	top_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_pad)

	var strip := HBoxContainer.new()
	strip.name = "TabStrip"
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", UiTokens.GAP_S)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	strip.add_child(_tab_key(LEFT_TAB))
	for tab_id in TABS:
		var btn := PageShell.tab_button("Tab_" + tab_id, TABS[tab_id], 160.0, UiTokens.BODY, UiTokens.Hand.KEEPER, 90 + tab_id.hash())
		btn.pressed.connect(func(): show_tab(tab_id))
		strip.add_child(btn)
		tab_buttons[tab_id] = btn
	strip.add_child(_tab_key(RIGHT_TAB))

	_trouble = UiDraw.label(UiTokens.BODY, UiTokens.TEXT, "")
	_trouble.name = "Trouble"
	_trouble.visible = false
	add_child(_trouble)

	var plate := PanelContainer.new()
	plate.name = "BodyPlate"
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plate.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plate.custom_minimum_size = Vector2(WIDTH, 0.0)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(plate, UiTokens.Hand.KEEPER, UiTokens.GAP_XL, UiTokens.GAP_L)
	add_child(plate)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	plate.add_child(_scroll)

	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", UiTokens.GAP_S)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_body)

	back = ChoiceButton.new("back", "key_esc", "Back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func():
		_play_ui("menu_back")
		back_requested.emit())
	add_child(back)

	var bottom_pad := Control.new()
	bottom_pad.custom_minimum_size.y = UiTokens.GAP_L
	bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_pad)


static func _tab_key(caps: Array) -> CreditsHint:
	var key := CreditsHint.new()
	key.setup(caps[0], caps[1])
	return key


func _ready() -> void:
	PageShell.hush_radio_toasts(self)


func refresh(profile, sitting := false) -> void:
	_profile = profile
	_sitting = sitting
	if _profile != null:
		WorkOrders.ensure_default_pin(_profile, _sitting)
	_rebuild()


func show_tab(tab_id: String) -> void:
	if not tab_id in TABS:
		return
	var changed := tab_id != active_tab
	active_tab = tab_id
	_rebuild()
	focus_first()
	if changed:
		_play_ui("menu_move")


func step_tab(delta: int) -> void:
	show_tab(PageShell.step_tab(TABS.keys(), active_tab, delta))


func focus_first() -> void:
	_suppress_focus_audio = true
	PageShell.focus_first(self, _focus_ring, back)
	_suppress_focus_audio = false


func pinned_summary() -> Array[String]:
	var out: Array[String] = []
	for oid in WorkOrders.active_ids(_profile):
		var row: Dictionary = WorkOrders.order(String(oid))
		if not row.is_empty():
			out.append(String(row.get("name", oid)))
	return out


func press_order(order_id: String) -> bool:
	if _profile == null or WorkOrders.order(order_id).is_empty():
		return false
	var active := WorkOrders.active_ids(_profile)
	var changed := false
	if order_id in active:
		changed = WorkOrders.unpin(_profile, order_id)
	else:
		changed = WorkOrders.pin(_profile, order_id, _sitting)
	if changed and _profile.can_save:
		_profile.save()
	var focus_id := order_id
	_rebuild()
	if order_rows.has(focus_id) and is_instance_valid(order_rows[focus_id]):
		_suppress_focus_audio = true
		order_rows[focus_id].grab_focus()
		_suppress_focus_audio = false
	_play_ui("menu_confirm" if changed else "menu_back")
	return changed


func press_override(code_id: String) -> bool:
	if _profile == null or not MetaOptions.OVERRIDE_CODES.has(code_id):
		return false
	var ok := MetaOptions.toggle_override(_profile, code_id, _sitting)
	if ok and _profile.can_save:
		_profile.save()
	_rebuild()
	if override_rows.has(code_id) and is_instance_valid(override_rows[code_id]):
		_suppress_focus_audio = true
		override_rows[code_id].grab_focus()
		_suppress_focus_audio = false
	_play_ui("menu_confirm" if ok else "menu_back")
	return ok


func _rebuild() -> void:
	PageShell.sync_tabs(tab_buttons, active_tab)
	_trouble.visible = false
	PageShell.clear_children(_body)
	order_rows.clear()
	license_cards.clear()
	override_rows.clear()
	head_start_rows.clear()
	_focus_ring.clear()

	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL if active_tab == "contracts" else Control.SIZE_SHRINK_BEGIN
	match active_tab:
		"contracts":
			_show_contracts()
		"orders":
			_build_orders_body()
		"licenses":
			_build_licenses_body()
		"overrides":
			_build_overrides_body()
	_scroll.scroll_vertical = 0


func _build_orders_body() -> void:
	var active := WorkOrders.active_ids(_profile)
	_body.add_child(_section_heading("Shift orders"))
	var shifts := WorkOrders.shift_offers(_profile, 0, _sitting)
	# A taken order stays on the page until it is done or dropped, also when the offers have moved on.
	for oid: String in active:
		if WorkOrders.SHIFT_ORDERS.has(oid) and not oid in shifts:
			shifts.push_front(oid)
	for sid: String in shifts:
		_add_order(sid, sid in active)

	var crew := WorkOrders.listed_crew(_profile)
	var done := crew.filter(func(oid: String) -> bool: return WorkOrders.completed(oid, _profile)).size()
	_body.add_child(_section_heading("Crew orders   %d / %d" % [done, crew.size()]))
	for raw_oid in crew:
		var oid := String(raw_oid)
		if oid in active or (not WorkOrders.completed(oid, _profile) and WorkOrders.unlocked(oid, _profile, _sitting)):
			_add_order(oid, oid in active)


func _add_order(oid: String, pinned: bool) -> void:
	var row: Dictionary = WorkOrders.order(oid)
	var state := "on" if pinned else "off"
	var btn := _job_button(oid, "%s\n%s" % [String(row.get("name", oid)), String(row.get("text", ""))], state)
	var pay := UiDraw.label(UiTokens.BODY, Palette.LEDGER_CREAM, _pay_words(row.get("pays", {})), HORIZONTAL_ALIGNMENT_RIGHT)
	pay.name = "Pays"
	btn.accessibility_description = ("chosen, " if pinned else "") + pay.text
	btn.add_child(pay)
	pay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pay.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pay.offset_right = -UiTokens.GAP_L - MARK - UiTokens.GAP_L
	_mark(btn, state)
	btn.pressed.connect(press_order.bind(oid))
	_body.add_child(btn)
	order_rows[oid] = btn
	_focus_ring.append(btn)


# The mark on the right says how a row stands: an empty ring can be taken, a full one is taken, a lock waits.
func _job_button(id: String, words: String, state: String) -> Button:
	var btn := Button.new()
	btn.name = id
	btn.text = words
	btn.accessibility_description = {"on": "chosen", "off": "", "locked": "locked"}[state]
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_ALL
	btn.disabled = state == "locked"
	btn.mouse_default_cursor_shape = Control.CURSOR_ARROW if btn.disabled else Control.CURSOR_POINTING_HAND
	btn.custom_minimum_size = Vector2(WIDTH - 56.0, UiTokens.TARGET)
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.add_theme_font_override("font", UiFonts.bold())
	btn.add_theme_font_size_override("font_size", UiTokens.BODY)
	btn.add_theme_color_override("font_color", Palette.AMBER if state == "on" else Palette.SAND)
	btn.add_theme_color_override("font_hover_color", UiTokens.TEXT)
	btn.add_theme_color_override("font_focus_color", UiTokens.TEXT)
	btn.add_theme_color_override("font_disabled_color", UiTokens.quiet())
	PageShell.dress_inset_row(btn, state == "on", UiTokens.GAP_M)
	btn.focus_entered.connect(func():
		if not _suppress_focus_audio:
			_play_ui("menu_move"))
	return btn


func _mark(btn: Button, state: String) -> void:
	var mark: Control
	if state == "locked":
		mark = Padlock.new()
	else:
		mark = _star("ring_dot" if state == "on" else "ring", state == "on")
	var old := btn.get_node_or_null("Mark")
	if old != null:
		old.free()
	mark.name = "Mark"
	btn.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	mark.offset_left = -UiTokens.GAP_L - MARK
	mark.offset_right = -UiTokens.GAP_L
	mark.offset_top = -MARK * 0.5
	mark.offset_bottom = MARK * 0.5


static func _star(shape: String, lit: bool) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = Icons.shape(shape)
	icon.modulate = Palette.AMBER if lit else Palette.SLATE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(MARK, MARK)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _show_contracts() -> void:
	var signed: Dictionary = ShiftBoard.next_contract(_profile)
	_trouble.visible = false
	for row in ShiftBoard.CONTRACT_OFFERS:
		var id: String = row.id
		var open := ShiftBoard.contract_open(row, _profile)
		var chosen: bool = signed.get("id") == id
		var kit := Gear.for_world(row.world)
		var btn := _body.get_node_or_null(id) as Button
		if btn == null:
			btn = _job_button(id, "", "off" if open else "locked")
			btn.custom_minimum_size.y = 126.0
			btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
			btn.icon = Icons.texture(Gear.ROWS[kit].icon)
			btn.add_theme_constant_override("icon_max_width", 76)
			btn.add_theme_constant_override("h_separation", UiTokens.GAP_XL)
			btn.pressed.connect(_press_contract.bind(id))
			_body.add_child(btn)
			if open:
				_focus_ring.append(btn)
		var action := "Withdraw" if chosen else ("Sign" if open else "Locked")
		var detail: String = row.summary
		if not open:
			detail = ShiftBoard.WORLD_RUNGS[ShiftBoard.VARIANT_GATES[row.variant]].text
		elif Gear.recovered(_profile, kit):
			detail += "\n%s · %s" % [Gear.ROWS[kit].name, Gear.ROWS[kit].action]
		else:
			detail += "\nRecover the %s to bring it on this job." % Gear.ROWS[kit].name
		btn.text = "%s\n%s" % [row.title, detail]
		btn.accessibility_description = action
		if Makers.pages != "":
			var board: Departures = Departures.on(btn)
			board.announce(row.title, action, detail, btn.icon, open)
			continue
		btn.add_theme_color_override("font_color", Palette.AMBER if chosen else Palette.SAND)
		_mark(btn, "on" if chosen else ("off" if open else "locked"))


func _press_contract(id: String) -> void:
	var withdraw: bool = ShiftBoard.next_contract(_profile).get("id") == id
	var ok: bool = ShiftBoard.withdraw_contract(_profile) if withdraw else ShiftBoard.sign_contract(id, _profile).ok
	if not ok:
		_trouble.text = "Couldn't save. Your last choice still stands."
		_trouble.visible = true
		_play_ui("menu_back")
		return
	_show_contracts()
	_play_ui("menu_back" if withdraw else "menu_confirm", "field_withdraw" if withdraw else "field_sign")


func _build_licenses_body() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", UiTokens.GAP_M)
	grid.add_theme_constant_override("v_separation", UiTokens.GAP_M)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(grid)
	for maker in WorkOrders.LICENSES:
		var card := _license_card(String(maker))
		grid.add_child(card)
		license_cards[String(maker)] = card
		_focus_ring.append(card)


func _license_card(maker: String) -> PanelContainer:
	var stamps := WorkOrders.license_stamps(maker, _profile)
	var tier := WorkOrders.license_tier(maker, _profile)
	var card := PanelContainer.new()
	card.name = "License_" + maker
	card.focus_mode = Control.FOCUS_ALL
	card.accessibility_name = String(MakerSets.SETS.get(maker, {}).get("name", maker.capitalize()))
	card.accessibility_description = "%d of %d stamps" % [mini(stamps, WorkOrders.LICENSE_STAMPS_MAX), WorkOrders.LICENSE_STAMPS_MAX]
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(440.0, 0.0)
	PageShell.dress_hand_panel(card, UiTokens.Hand.KEEPER, UiTokens.GAP_M, UiTokens.GAP_M,
		Color(1.22, 1.12, 0.90, 1.0) if tier >= 3 else Color.WHITE)
	PageShell.focus_ring_overlay(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", UiTokens.GAP_XS)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UiTokens.GAP_S)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	var name_lbl := UiDraw.label(UiTokens.LABEL, Palette.AMBER if tier > 0 else Palette.SAND, String(MakerSets.SETS.get(maker, {}).get("name", maker.capitalize())), HORIZONTAL_ALIGNMENT_LEFT)
	var plaque := TextureRect.new()
	var plaque_id := "lic_" + maker
	plaque.texture = Icons.texture(plaque_id)
	plaque.modulate = Icons.tint(plaque_id, Palette.AMBER if tier > 0 else Palette.SLATE)
	plaque.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plaque.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plaque.custom_minimum_size = Vector2(24.0, 24.0)
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(plaque)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_lbl)
	for t in range(1, WorkOrders.LICENSE_STAMPS_MAX + 1):
		head.add_child(_star("star" if stamps >= t else "ring", stamps >= t))
	var rungs: Dictionary = WorkOrders.LICENSES[maker]
	for t in range(1, WorkOrders.LICENSE_STAMPS_MAX + 1):
		var rung: Dictionary = rungs[t]
		var pay := _pay_words(rung.get("pays", {}))
		if pay == "":
			continue
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", UiTokens.GAP_S)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(line)
		var words := UiDraw.label(UiTokens.BODY, Palette.SAND if tier >= t else UiTokens.quiet(), pay, HORIZONTAL_ALIGNMENT_LEFT)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(words)
		for _n in t:
			line.add_child(_star("star", tier >= t))
	return card


func _build_overrides_body() -> void:
	var active := MetaOptions.active_overrides(_profile, false, _sitting)
	for raw_cid in WorkOrders.listed_codes(_profile, _sitting):
		var cid := String(raw_cid)
		var row := MetaOptions.override_row(cid)
		var open := MetaOptions.override_open(cid, _profile, _sitting)
		var on: bool = cid in active
		var words := String(row.get("text", "")) if open else _unlock_hint(row.get("unlock", {}))
		var btn := _job_button(cid, "%s\n%s" % [String(row.get("name", cid)), words], "on" if on else ("off" if open else "locked"))
		_mark(btn, "on" if on else ("off" if open else "locked"))
		btn.pressed.connect(press_override.bind(cid))
		_body.add_child(btn)
		override_rows[cid] = btn
		_focus_ring.append(btn)

	_body.add_child(_section_heading("Head starts"))
	for mid in MetaOptions.ids():
		var mrow := MetaOptions.row(mid)
		var open: bool = _profile != null and _profile.has_option(mid)
		var box := HBoxContainer.new()
		box.name = "HeadStart_" + mid
		box.focus_mode = Control.FOCUS_ALL
		box.add_theme_constant_override("separation", UiTokens.GAP_S)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		PageShell.focus_ring_overlay(box)
		box.add_child(_star("star", true) if open else Padlock.new())
		var desc := String(mrow.get("text", ""))
		if not open:
			desc = String(Achievements.row(String(mrow.get("grant", ""))).get("text", desc))
		var lbl := UiDraw.label(UiTokens.BODY, Palette.SAND if open else UiTokens.quiet(), "%s   %s" % [String(mrow.get("name", mid)), desc], HORIZONTAL_ALIGNMENT_LEFT)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(lbl)
		_body.add_child(box)
		head_start_rows[mid] = box
		_focus_ring.append(box)


func _unlock_hint(unlock: Variant) -> String:
	if not (unlock is Dictionary) or unlock.is_empty():
		return "Locked."
	var parts: Array[String] = []
	for key in ["order", "or_order", "earned", "or_earned"]:
		if not unlock.has(key):
			continue
		var target := String(unlock[key])
		if key == "order" or key == "or_order":
			var orow: Dictionary = WorkOrders.order(target)
			if not orow.is_empty() and not WorkOrders.waits_for_body(target):
				var who := WorkOrders.issuer_label(target, _profile)
				parts.append("complete %s%s order" % ["" if who == "Unsigned" else who + "'s ", String(orow.get("name", target))])
		else:
			var arow: Dictionary = Achievements.row(target)
			if not arow.is_empty():
				var deed := String(arow.get("text", "")).get_slice(". ", 0).trim_suffix(".")
				parts.append(deed.left(1).to_lower() + deed.substr(1))
	if parts.is_empty():
		return "Locked."
	var joined := " or ".join(parts)
	return joined.left(1).to_upper() + joined.substr(1) + "."


func _pay_words(pays: Dictionary) -> String:
	var out: Array[String] = []
	if pays.has("item"):
		out.append("Opens %s" % Parts.display_name(String(pays["item"])))
	if pays.has("override_code"):
		var ov := MetaOptions.override_row(String(pays["override_code"]))
		out.append("Opens %s" % String(ov.get("name", pays["override_code"])))
	if pays.has("alt_loadout"):
		var alt := MetaOptions.alt_loadout(String(pays["alt_loadout"]))
		out.append("Opens %s" % String(alt.get("name", pays["alt_loadout"])))
	if pays.has("license_stamp"):
		var mk := String(pays["license_stamp"])
		out.append("Stamps %s license" % String(MakerSets.SETS.get(mk, {}).get("name", mk.capitalize())))
	if pays.has("option"):
		var opt := MetaOptions.row(String(pays["option"]))
		out.append("Opens %s" % String(opt.get("name", pays["option"])))
	if pays.has("tune"):
		out.append("Presses a record")
	return "   ".join(out)


func _section_heading(text: String) -> Label:
	return UiDraw.label(UiTokens.BODY, Palette.AMBER, text, HORIZONTAL_ALIGNMENT_LEFT)


func _move(direction: int) -> void:
	PageShell.move_focus(_focus_ring + [back], get_viewport(), direction)


func _input(event: InputEvent) -> void:
	PageShell.handle_tabbed_input(self, event, step_tab, _move)


class Padlock extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(MARK, MARK)

	func _draw() -> void:
		var ink := UiTokens.quiet()
		draw_arc(size * Vector2(0.5, 0.42), size.x * 0.24, PI, TAU, 16, ink, 2.5, true)
		draw_rect(Rect2(size * Vector2(0.16, 0.42), size * Vector2(0.68, 0.48)), ink)
