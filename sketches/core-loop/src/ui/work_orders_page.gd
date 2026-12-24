extends VBoxContainer

const ShiftBoard := preload("res://src/core/shift_board.gd")
const Gear := preload("res://src/core/field_tools.gd")
const WorkOrders := preload("res://src/core/work_orders.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const Achievements := preload("res://src/core/achievements.gd")
const Parts := preload("res://src/build/parts.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Icons := preload("res://src/ui/icons.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const Departures := preload("res://src/ui/departures.gd")
const Makers := preload("res://src/ui/makers.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const MenuSounds := preload("res://src/presentation/menu_sounds.gd")


signal back_requested

const TABS := {"contracts": "Next run", "orders": "Orders", "licenses": "Licenses", "overrides": "Run rules"}
const WIDTH := 980.0
const SLIP_CLIP := Vector2(38.0, 40.0)
const OPEN_FADE := 0.12
const HINT_PARTS_TOGGLE := [
	{"cap": "key_q", "say": "Q"},
	{"cap": "key_e", "say": "E"},
	{"say": "tabs"},
	{"cap": "key_enter", "say": "Enter"},
	{"say": "toggle"},
]
const HINT_PARTS_TABS := [
	{"cap": "key_q", "say": "Q"},
	{"cap": "key_e", "say": "E"},
	{"say": "tabs"},
]
const HINT_PARTS_TOGGLE_PAD := [
	{"cap": "pad_lb", "say": "LB"},
	{"cap": "pad_rb", "say": "RB"},
	{"say": "tabs"},
	{"cap": "pad_a", "say": "A"},
	{"say": "toggle"},
]
const HINT_PARTS_TABS_PAD := [
	{"cap": "pad_lb", "say": "LB"},
	{"cap": "pad_rb", "say": "RB"},
	{"say": "tabs"},
]

var back: Button
var active_tab := "orders"
var order_rows := {}
var license_cards := {}
var override_rows := {}
var head_start_rows := {}
var tab_buttons := {}
var audio = null
var last_audio_cue := ""

var _profile
var _sitting := false
var _header_title: Label
var _header_sub: Label
var _pinned_row: HBoxContainer
var _scroll: ScrollContainer
var _body: VBoxContainer
var _hints: CreditsHint
var _focus_ring: Array[Control] = []
var _menu_sounds := MenuSounds.new()
var _open_tween: Tween
var _suppress_focus_audio := false


func _init() -> void:
	name = "WorkOrdersPage"
	alignment = BoxContainer.ALIGNMENT_CENTER
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UiTokens.GAP_M)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var header := PanelContainer.new()
	header.name = "DispatchHeader"
	header.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	header.custom_minimum_size = Vector2(WIDTH, 0.0)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(header, UiTokens.Hand.KEEPER, UiTokens.GAP_XL, UiTokens.GAP_L)
	add_child(header)

	var hbox := VBoxContainer.new()
	hbox.add_theme_constant_override("separation", UiTokens.GAP_XS)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(hbox)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", UiTokens.GAP_M)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(top_bar)

	_header_title = UiDraw.label(UiTokens.LABEL, UiTokens.HANDS[UiTokens.Hand.KEEPER].ink, "Work orders", HORIZONTAL_ALIGNMENT_LEFT, UiFonts.face(UiTokens.Hand.KEEPER, true))
	_header_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(_header_title)

	var strip := HBoxContainer.new()
	strip.name = "TabStrip"
	strip.add_theme_constant_override("separation", UiTokens.GAP_S)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(strip)
	for tab_id in TABS:
		var btn := PageShell.tab_button("Tab_" + tab_id, TABS[tab_id], 128.0, UiTokens.BODY, UiTokens.Hand.KEEPER, 90 + tab_id.hash())
		btn.pressed.connect(func(): show_tab(tab_id))
		strip.add_child(btn)
		tab_buttons[tab_id] = btn

	_header_sub = UiDraw.label(UiTokens.BODY, UiTokens.HANDS[UiTokens.Hand.KEEPER].ink, "", HORIZONTAL_ALIGNMENT_LEFT, UiFonts.face(UiTokens.Hand.KEEPER))
	hbox.add_child(_header_sub)

	_pinned_row = HBoxContainer.new()
	_pinned_row.name = "PinnedClips"
	_pinned_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_pinned_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pinned_row.custom_minimum_size = Vector2(WIDTH, 0.0)
	_pinned_row.add_theme_constant_override("separation", UiTokens.GAP_M)
	_pinned_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pinned_row)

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

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", UiTokens.GAP_XL)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(foot)

	_hints = CreditsHint.new()
	_hints.name = "Keys"
	_hints.setup(HINT_PARTS_TOGGLE, HINT_PARTS_TOGGLE_PAD)
	foot.add_child(_hints)

	back = ChoiceButton.new("back", "key_esc", "Back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func():
		_play_ui("menu_back")
		back_requested.emit())
	foot.add_child(back)

	var bottom_pad := Control.new()
	bottom_pad.custom_minimum_size.y = UiTokens.GAP_L
	bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_pad)


func _ready() -> void:
	PageShell.hush_radio_toasts(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and is_inside_tree():
		_play_open_transition()


func _play_open_transition() -> void:
	if _open_tween != null:
		_open_tween.kill()
		_open_tween = null
	if UiTokens.reduced_motion:
		modulate.a = 1.0
		return
	modulate.a = 0.78
	_open_tween = create_tween()
	_open_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(self, "modulate:a", 1.0, OPEN_FADE)


func _resolve_audio() -> Variant:
	if audio != null and audio.has_method("play"):
		return audio
	var node := get_parent()
	while node != null:
		var g = node.get("game")
		if g != null and g.has_method("audio"):
			var a = g.audio()
			if a != null and a.has_method("play"):
				audio = a
				return audio
		var direct = node.get("audio")
		if direct != null and direct.has_method("play"):
			audio = direct
			return audio
		node = node.get_parent()
	return null


func _play_ui(cue: String, sound := "") -> void:
	last_audio_cue = cue
	var target = _resolve_audio()
	if target == null:
		return
	var pitch := _menu_sounds.tactile_pitch(cue)
	target.play(cue, 0.0, pitch, "UI", sound if sound != "" else cue, 0 if cue == "menu_move" else 1)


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
	PageShell.clear_children(_pinned_row)
	PageShell.clear_children(_body)
	order_rows.clear()
	license_cards.clear()
	override_rows.clear()
	head_start_rows.clear()
	_focus_ring.clear()

	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL if active_tab == "contracts" else Control.SIZE_SHRINK_BEGIN
	var state: Dictionary = WorkOrders.camp_state(_profile, _sitting)
	var done: int = int(state.get("completed_count", 0))
	var total: int = WorkOrders.listed_crew(_profile).size()
	var active_ov: int = MetaOptions.active_overrides(_profile, false, _sitting).size()
	match active_tab:
		"contracts":
			_pinned_row.visible = false
			_hints.setup(HINT_PARTS_TOGGLE, HINT_PARTS_TOGGLE_PAD)
			_show_contracts()
			_show_crew_shifts()
		"orders":
			_header_sub.text = "%d of %d crew orders stamped" % [done, total]
			_pinned_row.visible = true
			_hints.setup(HINT_PARTS_TOGGLE, HINT_PARTS_TOGGLE_PAD)
			_build_pinned_strip()
			_build_orders_body()
		"licenses":
			var stamps_total := 0
			for maker in WorkOrders.LICENSES:
				stamps_total += mini(WorkOrders.license_stamps(String(maker), _profile), WorkOrders.LICENSE_STAMPS_MAX)
			_header_sub.text = "%d of %d stamps earned" % [stamps_total, WorkOrders.LICENSES.size() * WorkOrders.LICENSE_STAMPS_MAX]
			_pinned_row.visible = false
			_hints.setup(HINT_PARTS_TABS, HINT_PARTS_TABS_PAD)
			_build_licenses_body()
		"overrides":
			_header_sub.text = "%d of %d override codes armed   %d of %d head starts open" % [active_ov, WorkOrders.listed_codes(_profile, _sitting).size(), MetaOptions.level(_profile), MetaOptions.ids().size()]
			_pinned_row.visible = false
			_hints.setup(HINT_PARTS_TOGGLE, HINT_PARTS_TOGGLE_PAD)
			_build_overrides_body()
	_scroll.scroll_vertical = 0


func _build_pinned_strip() -> void:
	var active := WorkOrders.active_ids(_profile)
	var crew_pin := ""
	var shift_pin := ""
	for oid in active:
		var sid := String(oid)
		if WorkOrders.SHIFT_ORDERS.has(sid):
			shift_pin = sid
		else:
			crew_pin = sid
	_pinned_row.add_child(_clip_card("Crew clip", crew_pin, 11))
	_pinned_row.add_child(_clip_card("Shift clip", shift_pin, 12))


func _clip_card(slot_name: String, order_id: String, _serial: int) -> PanelContainer:
	if Makers.pages != "" and order_id != "":
		return _order_slip(slot_name, order_id)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card_w := (WIDTH - UiTokens.GAP_M) * 0.5
	card.custom_minimum_size = Vector2(card_w, 0.0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(card, UiTokens.Hand.KEEPER, UiTokens.GAP_XL, UiTokens.GAP_L,
		Color(1.18, 1.10, 0.94, 1.0) if order_id != "" else Color.WHITE)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", UiTokens.GAP_XS)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(col)
	if order_id == "":
		col.add_child(UiDraw.label(UiTokens.CAPTION, UiTokens.quiet(), slot_name, HORIZONTAL_ALIGNMENT_LEFT))
		col.add_child(UiDraw.label(UiTokens.BODY, Palette.SAND, "Empty clip. Pick one below.", HORIZONTAL_ALIGNMENT_LEFT))
		return card
	var row: Dictionary = WorkOrders.order(order_id)
	var who := WorkOrders.issuer_label(order_id, _profile)
	col.add_child(UiDraw.label(UiTokens.CAPTION, Palette.AMBER, "%s   %s" % [slot_name, who], HORIZONTAL_ALIGNMENT_LEFT))
	col.add_child(UiDraw.label(UiTokens.BODY, Palette.LEDGER_CREAM, String(row.get("name", order_id)), HORIZONTAL_ALIGNMENT_LEFT))
	var line := UiDraw.label(UiTokens.CAPTION, Palette.SAND, String(row.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(card_w - UiTokens.GAP_S * 4.0, 0.0)
	col.add_child(line)
	return card


# An order that is clipped on: the crew's own paper under the clip, with who asked at its head.
func _order_slip(slot_name: String, order_id: String) -> PanelContainer:
	var slip := PanelContainer.new()
	slip.custom_minimum_size = Vector2((WIDTH - UiTokens.GAP_M) * 0.5, 0.0)
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var room := StyleBoxEmpty.new()
	room.content_margin_left = UiTokens.GAP_L + SLIP_CLIP.x
	room.content_margin_right = UiTokens.GAP_L
	room.content_margin_top = UiTokens.GAP_M
	room.content_margin_bottom = UiTokens.GAP_M
	slip.add_theme_stylebox_override("panel", room)
	slip.draw.connect(func():
		Makers.draw(slip, "note", Rect2(Vector2.ZERO, slip.size))
		Makers.draw(slip, "clip", Rect2(Vector2(UiTokens.GAP_M, -SLIP_CLIP.y * 0.3), SLIP_CLIP)))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", UiTokens.GAP_XS)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slip.add_child(col)
	var row: Dictionary = WorkOrders.order(order_id)
	col.add_child(UiDraw.label(Makers.CAPTION, Makers.PRINT_SOFT, "%s   %s" % [slot_name, WorkOrders.issuer_label(order_id, _profile)], HORIZONTAL_ALIGNMENT_LEFT))
	col.add_child(UiDraw.label(UiTokens.BODY, Makers.PRINT, String(row.get("name", order_id)), HORIZONTAL_ALIGNMENT_LEFT))
	var line := UiDraw.label(Makers.CAPTION, Makers.PRINT_SOFT, String(row.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(line)
	return slip


func _build_orders_body() -> void:
	var active := WorkOrders.active_ids(_profile)
	var offers := WorkOrders.shift_offers(_profile, 0, _sitting)
	_body.add_child(_section_heading("Rotating shift orders   Repeatable each run"))
	for oid in offers:
		var sid := String(oid)
		var btn := _order_button(sid, sid in active, false, false)
		_body.add_child(btn)
		order_rows[sid] = btn
		_focus_ring.append(btn)

	_body.add_child(_section_heading("Crew orders"))
	var patch_open: bool = WorkOrders.completed("wo_patch_2", _profile) or (_profile != null and _profile.has_pilot("line_splicer"))
	for raw_oid in WorkOrders.listed_crew(_profile):
		var oid := String(raw_oid)
		var done: bool = WorkOrders.completed(oid, _profile)
		var open: bool = WorkOrders.unlocked(oid, _profile, _sitting)
		if not done and not open and String(WorkOrders.order(oid).get("issuer", "")) == "patch" and not patch_open:
			continue
		var btn := _order_button(oid, oid in active, done, not open and not done)
		_body.add_child(btn)
		order_rows[oid] = btn
		_focus_ring.append(btn)


func _order_button(oid: String, pinned: bool, completed: bool, locked: bool) -> Button:
	var row: Dictionary = WorkOrders.order(oid)
	var who := WorkOrders.issuer_label(oid, _profile)
	var pay := _pay_words(row.get("pays", {}))
	var btn := _job_button(oid, locked, pinned, completed)
	var state_word := "Stamped" if completed else ("Pinned" if pinned else ("Locked" if locked else "Pin"))
	var title := String(row.get("name", oid))
	var text := String(row.get("text", ""))
	btn.text = "%s   %s   %s\n%s   %s" % [title, who, state_word, text, pay]
	btn.pressed.connect(func(): press_order(oid))
	return btn


func _job_button(oid: String, locked: bool, pinned: bool, completed := false) -> Button:
	var btn := Button.new()
	btn.name = oid
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_ALL
	btn.disabled = completed or locked
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not btn.disabled else Control.CURSOR_ARROW
	btn.custom_minimum_size = Vector2(WIDTH - 56.0, 56.0)
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.add_theme_font_override("font", UiFonts.bold())
	btn.add_theme_font_size_override("font_size", UiTokens.CAPTION)
	var ink := Palette.AMBER if pinned else (Palette.SAND if not locked and not completed else UiTokens.quiet())
	btn.add_theme_color_override("font_color", ink)
	btn.add_theme_color_override("font_hover_color", UiTokens.TEXT)
	btn.add_theme_color_override("font_focus_color", UiTokens.TEXT)
	btn.add_theme_color_override("font_disabled_color", Palette.AMBER if completed else UiTokens.quiet())
	PageShell.dress_inset_row(btn, pinned or completed, UiTokens.GAP_M)
	btn.focus_entered.connect(func():
		if not _suppress_focus_audio:
			_play_ui("menu_move"))
	return btn


func _show_contracts() -> void:
	var signed: Dictionary = ShiftBoard.next_contract(_profile)
	_header_sub.text = "Choose one job for your next run." if signed.is_empty() else "Signed for one run • " + signed.title
	for row in ShiftBoard.CONTRACT_OFFERS:
		var id: String = row.id
		var open := ShiftBoard.contract_open(row, _profile)
		var chosen: bool = signed.get("id") == id
		var kit := Gear.for_world(row.world)
		var btn := _body.get_node_or_null(id) as Button
		if btn == null:
			btn = _job_button(id, not open, false)
			btn.custom_minimum_size.y = 126.0
			btn.size_flags_vertical = Control.SIZE_EXPAND_FILL if Makers.pages == "" else Control.SIZE_SHRINK_BEGIN
			btn.add_theme_font_size_override("font_size", UiTokens.BODY)
			btn.icon = Icons.texture(Gear.ROWS[kit].icon)
			btn.add_theme_constant_override("icon_max_width", 76)
			btn.add_theme_constant_override("h_separation", UiTokens.GAP_XL)
			var state := UiDraw.label(UiTokens.LABEL, Palette.AMBER if open else UiTokens.quiet(), "", HORIZONTAL_ALIGNMENT_RIGHT)
			state.name = "Action"
			state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			btn.add_child(state)
			state.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
			state.offset_left = -176.0
			state.offset_right = -UiTokens.GAP_XL
			btn.pressed.connect(_press_contract.bind(id))
			_body.add_child(btn)
			if open:
				_focus_ring.append(btn)
		var action := "Withdraw" if chosen else "Sign"
		var detail: String = row.summary
		if not open:
			action = "Locked"
			detail = ShiftBoard.WORLD_RUNGS[ShiftBoard.VARIANT_GATES[row.variant]].text
		elif Gear.recovered(_profile, kit):
			detail += "\n%s · %s" % [Gear.ROWS[kit].name, Gear.ROWS[kit].action]
		else:
			detail += "\nRecover the %s to bring it on this job." % Gear.ROWS[kit].name
		btn.text = "%s\n%s" % [row.title, detail]
		btn.get_node("Action").text = action
		btn.accessibility_description = action
		if Makers.pages != "":
			btn.get_node("Action").hide()
			Departures.on(btn).announce(row.title, action, detail.replace(row.summary, row.risk), row.pays, btn.icon, open)
			continue
		btn.add_theme_color_override("font_color", Palette.AMBER if chosen else Palette.SAND)


# Under the departures: what the crew asked for that is still clipped on, and who asked.
func _show_crew_shifts() -> void:
	if Makers.pages == "":
		return
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", UiTokens.GAP_M)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in WorkOrders.active_ids(_profile):
		strip.add_child(_clip_card("Shift clip" if WorkOrders.SHIFT_ORDERS.has(String(id)) else "Crew clip", String(id), 11))
	_body.add_child(strip)


func _press_contract(id: String) -> void:
	var withdraw: bool = ShiftBoard.next_contract(_profile).get("id") == id
	var ok: bool = ShiftBoard.withdraw_contract(_profile) if withdraw else ShiftBoard.sign_contract(id, _profile).ok
	if not ok:
		_header_sub.text = "Couldn't save. Your last choice still stands."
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
	var tier_name := WorkOrders.license_tier_name(tier)
	var card := PanelContainer.new()
	card.name = "License_" + maker
	card.focus_mode = Control.FOCUS_ALL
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
	head.add_child(UiDraw.label(UiTokens.BODY, Palette.LEDGER_CREAM if tier > 0 else UiTokens.quiet(), tier_name, HORIZONTAL_ALIGNMENT_LEFT))
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", UiTokens.GAP_S)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pips)
	for t in range(1, WorkOrders.LICENSE_STAMPS_MAX + 1):
		var hit: bool = stamps >= t
		var icon := TextureRect.new()
		icon.texture = Icons.shape("star" if hit else "ring")
		icon.modulate = Palette.AMBER if hit else Palette.SLATE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(20.0, 20.0)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pips.add_child(icon)
	var rungs: Dictionary = WorkOrders.LICENSES[maker]
	for t in range(1, WorkOrders.LICENSE_STAMPS_MAX + 1):
		var r: Dictionary = rungs[t]
		var done: bool = tier >= t
		var pay := _pay_words(r.get("pays", {}))
		var rung_text := "%s   %s" % [String(r.get("name", "")), pay] if pay != "" else String(r.get("name", ""))
		var line := UiDraw.label(UiTokens.CAPTION, Palette.SAND if done else UiTokens.quiet(), rung_text, HORIZONTAL_ALIGNMENT_LEFT)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(line)
	return card


func _build_overrides_body() -> void:
	_body.add_child(_section_heading("Foreman override codes   Give and take run rules"))
	var active := MetaOptions.active_overrides(_profile, false, _sitting)
	for raw_cid in WorkOrders.listed_codes(_profile, _sitting):
		var cid := String(raw_cid)
		var row := MetaOptions.override_row(cid)
		var open := MetaOptions.override_open(cid, _profile, _sitting)
		var on: bool = cid in active
		var btn := Button.new()
		btn.name = cid
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_ALL
		btn.disabled = not open
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if open else Control.CURSOR_ARROW
		btn.custom_minimum_size = Vector2(WIDTH - 56.0, 62.0)
		var state := "Armed" if on else ("Ready" if open else "Locked")
		var body_line := "%s  Downside %s" % [String(row.get("text", "")), String(row.get("downside_text", ""))]
		if not open:
			body_line = _unlock_hint(row.get("unlock", {}))
		btn.text = "%s   %s\n%s" % [String(row.get("name", cid)), state, body_line]
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_override("font", UiFonts.face(UiTokens.Hand.KEEPER))
		btn.add_theme_font_size_override("font_size", UiTokens.CAPTION)
		var works: Dictionary = UiTokens.HANDS[UiTokens.Hand.KEEPER]
		btn.add_theme_color_override("font_color", Palette.AMBER if on else (works.ink if open else works.quiet))
		btn.add_theme_color_override("font_hover_color", UiTokens.TEXT)
		btn.add_theme_color_override("font_focus_color", UiTokens.TEXT)
		btn.add_theme_color_override("font_disabled_color", works.quiet)
		PageShell.dress_inset_row(btn, on, UiTokens.GAP_M)
		btn.pressed.connect(func(): press_override(cid))
		btn.focus_entered.connect(func():
			if not _suppress_focus_audio:
				_play_ui("menu_move"))
		_body.add_child(btn)
		override_rows[cid] = btn
		_focus_ring.append(btn)

	_body.add_child(_section_heading("Head starts   Earned permanently"))
	for mid in MetaOptions.ids():
		var mrow := MetaOptions.row(mid)
		var open: bool = _profile != null and _profile.has_option(mid)
		var box := HBoxContainer.new()
		box.name = "HeadStart_" + mid
		box.focus_mode = Control.FOCUS_ALL
		box.add_theme_constant_override("separation", UiTokens.GAP_S)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		PageShell.focus_ring_overlay(box)
		var star := TextureRect.new()
		star.texture = Icons.shape("star" if open else "ring")
		star.modulate = Palette.AMBER if open else Palette.SLATE
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.custom_minimum_size = Vector2(22.0, 22.0)
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(star)
		var desc := String(mrow.get("text", ""))
		if not open:
			desc = String(Achievements.row(String(mrow.get("grant", ""))).get("text", desc))
		var lbl := UiDraw.label(UiTokens.CAPTION, Palette.SAND if open else UiTokens.quiet(), "%s   %s" % [String(mrow.get("name", mid)), desc], HORIZONTAL_ALIGNMENT_LEFT)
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
				parts.append("complete %s order" % String(orow.get("name", target)))
		else:
			var arow: Dictionary = Achievements.row(target)
			if not arow.is_empty():
				# The deed itself, in its first sentence. The name alone tells nobody what to do.
				var deed := String(arow.get("text", "")).get_slice(". ", 0).trim_suffix(".")
				parts.append("earn %s (%s)" % [String(arow.get("name", target)), deed.left(1).to_lower() + deed.substr(1)])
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
