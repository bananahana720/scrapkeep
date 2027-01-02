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
const WIDTH := 1152.0
const LIST_WIDTH := 480.0
const LICENSE_WIDTH := 640.0
# A longer list shows this many rows and opens the rest at a press. A chosen row is never left out.
const HANDFUL := 5
const LEFT_TAB := [[{"cap": "key_q", "say": "Q"}], [{"cap": "pad_lb", "say": "LB"}]]
const RIGHT_TAB := [[{"cap": "key_e", "say": "E"}], [{"cap": "pad_rb", "say": "RB"}]]
const MARK := 22.0

var active_tab := "orders"
var order_rows := {}
var license_cards := {}
var override_rows := {}
# The row that opens what the handful left out: "more".
var folds := {}
var title: Label
var detail: Label
var pay: Label
var tab_buttons := {}

var _profile
var _sitting := false
var _trouble: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _desk: Control
var _plate: PanelContainer
var _unfolded := false
# What is taken says its task in its own row while the plate reads another one.
var _taken := {}
# The orders that stood chosen when the tab opened come first; a press does not move the rows under the cursor.
var _ahead: Array = []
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

	var split := HBoxContainer.new()
	split.name = "SplitView"
	split.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", UiTokens.GAP_M)
	split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(split)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	split.add_child(_scroll)

	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", UiTokens.GAP_XS)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_body)

	_desk = Control.new()
	_desk.custom_minimum_size = Vector2(WIDTH - LIST_WIDTH - UiTokens.GAP_M, 0.0)
	_desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(_desk)
	_plate = PanelContainer.new()
	_plate.name = "BodyPlate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(_plate, UiTokens.Hand.KEEPER, UiTokens.GAP_XXL, UiTokens.GAP_XXL)
	_desk.add_child(_plate)
	var sheet := VBoxContainer.new()
	sheet.add_theme_constant_override("separation", UiTokens.GAP_L)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.add_child(sheet)
	title = _reading_label(sheet, UiTokens.HEADING, Palette.LEDGER_CREAM)
	detail = _reading_label(sheet, UiTokens.LABEL, Palette.SAND)
	detail.add_theme_constant_override("line_spacing", UiTokens.GAP_XS)
	pay = _reading_label(sheet, UiTokens.LABEL, Palette.LEDGER_CREAM)
	var _wide := _desk.resized.connect(_fit_plate)
	var _high := _plate.minimum_size_changed.connect(_fit_plate)

	back = ChoiceButton.new("back", "key_esc", "Back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func():
		_play_ui("menu_back")
		back_requested.emit())
	add_child(back)

	var bottom_pad := Control.new()
	bottom_pad.custom_minimum_size.y = UiTokens.GAP_S
	bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_pad)


static func _tab_key(caps: Array) -> CreditsHint:
	var key := CreditsHint.new()
	key.setup(caps[0], caps[1])
	return key


static func _reading_label(sheet: Control, font_size: int, ink: Color) -> Label:
	var label := UiDraw.label(font_size, ink, "", HORIZONTAL_ALIGNMENT_LEFT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.add_child(label)
	return label


# The plate is as high as its words.
func _fit_plate() -> void:
	_plate.size = Vector2(_desk.size.x, 0.0)


func _ready() -> void:
	PageShell.hush_radio_toasts(self)


func refresh(profile, sitting := false) -> void:
	_profile = profile
	_sitting = sitting
	if _profile != null:
		var _pins := WorkOrders.ensure_default_pin(_profile, _sitting)
	_open_tab()


func show_tab(tab_id: String) -> void:
	if not tab_id in TABS:
		return
	var changed := tab_id != active_tab
	active_tab = tab_id
	_open_tab()
	focus_first()
	if changed:
		_play_ui("menu_move")


func _open_tab() -> void:
	_unfolded = false
	_ahead = WorkOrders.active_ids(_profile)
	_rebuild()


func open_fold() -> void:
	if not folds.has("more"):
		return
	var place := _focus_ring.find(folds["more"])
	_unfolded = true
	_rebuild()
	# The first row that came out stands where the fold was.
	_hold(_focus_ring[place])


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
	_rebuild()
	if order_rows.has(order_id):
		_hold(order_rows[order_id])
	else:
		focus_first()
	_play_ui("menu_confirm" if changed else "menu_back")
	return changed


func press_override(code_id: String) -> bool:
	if _profile == null or not MetaOptions.OVERRIDE_CODES.has(code_id):
		return false
	var ok := MetaOptions.toggle_override(_profile, code_id, _sitting)
	if ok and _profile.can_save:
		_profile.save()
	_rebuild()
	if override_rows.has(code_id):
		_hold(override_rows[code_id])
	_play_ui("menu_confirm" if ok else "menu_back")
	return ok


func _rebuild() -> void:
	PageShell.sync_tabs(tab_buttons, active_tab)
	_trouble.visible = false
	PageShell.clear_children(_body)
	order_rows.clear()
	license_cards.clear()
	override_rows.clear()
	folds.clear()
	_taken.clear()
	_focus_ring.clear()
	_read("", "")

	var board := active_tab == "contracts" and Makers.pages != ""
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL if board else Control.SIZE_SHRINK_BEGIN
	_desk.visible = not board and active_tab != "licenses"
	_scroll.custom_minimum_size.x = LIST_WIDTH if _desk.visible else (WIDTH if board else LICENSE_WIDTH)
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
	# A rebuilt list has no layout until the next frame, so the scroll follows then.
	if is_inside_tree() and not get_tree().process_frame.is_connected(_scroll_to_focus):
		var _later := get_tree().process_frame.connect(_scroll_to_focus, CONNECT_ONE_SHOT)


func _scroll_to_focus() -> void:
	# A list that became shorter keeps its old bar otherwise.
	_scroll.queue_sort()
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if held != null and _body.is_ancestor_of(held):
		_scroll.ensure_control_visible(held)


func _hold(btn: Control) -> void:
	if not is_visible_in_tree():
		return
	_suppress_focus_audio = true
	btn.grab_focus()
	_suppress_focus_audio = false


func _read(heading: String, words: String, pays := "") -> void:
	title.text = heading
	detail.text = words
	pay.text = pays
	pay.visible = pays != ""


# A taken row carries its own task, except while the plate says it.
func _show_row(held: Button, heading := "", words := "", pays := "") -> void:
	_read(heading, words, pays)
	for row: Button in _taken:
		row.text = _taken[row][int(row != held)]


# The plate reads the row that holds the focus, so Enter always acts on what it says; the first one is read at once.
func _reads(btn: Button, heading: String, words: String, pays := "", taken := false) -> void:
	if taken:
		_taken[btn] = [heading, "%s\n%s" % [heading, words]]
		btn.text = _taken[btn][1]
		# It keeps the height of its task, or the rows below would jump away under the mouse.
		var box := btn.get_theme_stylebox("normal")
		var high := btn.get_theme_font("font").get_multiline_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT,
			LIST_WIDTH - box.get_minimum_size().x, btn.get_theme_font_size("font_size")).y
		btn.custom_minimum_size.y = maxf(btn.custom_minimum_size.y, high + box.get_minimum_size().y)
	var on_read := func() -> void:
		_show_row(btn, heading, words, pays)
	var _focus := btn.focus_entered.connect(on_read)
	if _focus_ring.size() == 1:
		on_read.call()


func _build_orders_body() -> void:
	var active := WorkOrders.active_ids(_profile)
	_body.add_child(_section_heading("Shift"))
	var shifts := WorkOrders.shift_offers(_profile, 0, _sitting)
	# A taken order stays on the page until it is done or dropped, also when the offers have moved on.
	for oid: String in active:
		if WorkOrders.SHIFT_ORDERS.has(oid) and not oid in shifts:
			shifts.push_front(oid)
	for sid: String in _ahead_first(shifts):
		_add_order(sid, sid in active)

	var crew := WorkOrders.listed_crew(_profile)
	var done := crew.filter(func(oid: String) -> bool: return WorkOrders.completed(oid, _profile)).size()
	_body.add_child(_section_heading("Crew   %d / %d" % [done, crew.size()]))
	var open := _ahead_first(crew.filter(func(oid: String) -> bool:
		return oid in active or (not WorkOrders.completed(oid, _profile) and WorkOrders.unlocked(oid, _profile, _sitting))))
	var left_out := 0
	for i in open.size():
		var oid: String = open[i]
		# A fold for a single row would take the room of that row.
		if _unfolded or i < HANDFUL or open.size() == HANDFUL + 1 or oid in active:
			_add_order(oid, oid in active)
		else:
			left_out += 1
	_add_fold(left_out)


func _ahead_first(listed: Array) -> Array:
	return listed.filter(func(oid: String) -> bool: return oid in _ahead) + listed.filter(func(oid: String) -> bool: return not oid in _ahead)


func _add_order(oid: String, pinned: bool) -> void:
	var row: Dictionary = WorkOrders.order(oid)
	var order_name: String = row.name
	var deed: String = row.text
	var pays := _pay_words(row.get("pays", {}))
	var btn := _job_button(oid, order_name, deed, "on" if pinned else "off")
	btn.accessibility_description = ("chosen, " if pinned else "") + pays
	var _press := btn.pressed.connect(press_order.bind(oid))
	order_rows[oid] = btn
	_reads(btn, order_name, deed, pays, pinned)


func _add_fold(count: int) -> void:
	if count == 0:
		return
	var btn := _list_button("more", "%d more" % count)
	btn.add_theme_color_override("font_color", UiTokens.quiet())
	var _press := btn.pressed.connect(func() -> void:
		_play_ui("menu_confirm")
		open_fold())
	var _focus := btn.focus_entered.connect(_show_row.bind(btn))
	folds["more"] = btn


# The mark on the right says how a row stands: an empty ring can be taken, a full one is taken, a lock waits.
func _job_button(id: String, heading: String, words: String, state: String, on_ink := Palette.AMBER) -> Button:
	var btn := _list_button(id, heading)
	btn.accessibility_name = "%s. %s" % [heading, words]
	btn.accessibility_description = {"on": "chosen", "off": "", "locked": "locked"}[state]
	btn.disabled = state == "locked"
	btn.mouse_default_cursor_shape = Control.CURSOR_ARROW if btn.disabled else Control.CURSOR_POINTING_HAND
	btn.add_theme_color_override("font_color", on_ink if state == "on" else Palette.SAND)
	_dress(btn, state == "on" and on_ink == Palette.AMBER)
	_mark(btn, state, on_ink)
	return btn


func _list_button(id: String, words: String) -> Button:
	var btn := Button.new()
	btn.name = id
	btn.text = words
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.custom_minimum_size = Vector2(0.0, UiTokens.TARGET)
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.add_theme_font_override("font", UiFonts.bold())
	btn.add_theme_font_size_override("font_size", UiTokens.BODY)
	btn.add_theme_color_override("font_color", Palette.SAND)
	btn.add_theme_color_override("font_hover_color", UiTokens.TEXT)
	btn.add_theme_color_override("font_focus_color", UiTokens.TEXT)
	btn.add_theme_color_override("font_disabled_color", UiTokens.quiet())
	_dress(btn, false)
	var _focus := btn.focus_entered.connect(func() -> void:
		if not _suppress_focus_audio:
			_play_ui("menu_move"))
	# Only a mouse that moves takes the focus: one that rests over the list may not steal it when the rows are rebuilt.
	var _mouse := btn.gui_input.connect(func(event: InputEvent) -> void:
		var motion := event as InputEventMouseMotion
		if motion != null and motion.relative != Vector2.ZERO and not btn.has_focus():
			btn.grab_focus())
	_body.add_child(btn)
	_focus_ring.append(btn)
	return btn


# The words of a row end before its mark.
static func _dress(btn: Button, chosen: bool) -> void:
	PageShell.dress_inset_row(btn, chosen, UiTokens.GAP_S)
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		btn.get_theme_stylebox(state).content_margin_right = UiTokens.GAP_L * 2.0 + MARK


func _mark(btn: Button, state: String, on_ink := Palette.AMBER) -> void:
	var mark: Control
	if state == "locked":
		mark = Padlock.new()
	else:
		mark = _ring(on_ink if state == "on" else Palette.SLATE, state == "on")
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


static func _ring(ink: Color, full: bool) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = Icons.shape("ring_dot" if full else "ring")
	icon.modulate = ink
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(MARK, MARK)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _show_contracts() -> void:
	var signed: Dictionary = ShiftBoard.next_contract(_profile)
	_trouble.visible = false
	for row: Dictionary in ShiftBoard.CONTRACT_OFFERS:
		var id: String = row.id
		var heading: String = row.title
		var open := ShiftBoard.contract_open(row, _profile)
		var chosen: bool = signed.get("id") == id
		var kit: Dictionary = Gear.ROWS[Gear.for_world(row.world)]
		var words: String = row.summary
		if not open:
			words = ShiftBoard.WORLD_RUNGS[ShiftBoard.VARIANT_GATES[row.variant]].text
		elif Gear.recovered(_profile, Gear.for_world(row.world)):
			words += "\n%s · %s" % [kit.name, kit.action]
		else:
			words += "\nRecover the %s to bring it on this job." % kit.name
		var state := "on" if chosen else ("off" if open else "locked")
		var btn := _body.get_node_or_null(id) as Button
		if btn == null:
			btn = _job_button(id, heading, words, state)
			var _press := btn.pressed.connect(_press_contract.bind(id))
			_reads(btn, heading, words)
		btn.accessibility_description = "Withdraw" if chosen else ("Sign" if open else "Locked")
		if Makers.pages != "":
			btn.custom_minimum_size.y = 126.0
			btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
			var board: Departures = Departures.on(btn)
			board.announce(heading, btn.accessibility_description, words, Icons.texture(kit.icon), open)
			continue
		_dress(btn, chosen)
		btn.add_theme_color_override("font_color", Palette.AMBER if chosen else Palette.SAND)
		_mark(btn, state)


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


# Nothing here can be pressed. A license that opens something, or has a stamp, is worth a line; the rest fold.
func _build_licenses_body() -> void:
	var told: Array[String] = []
	var bare: Array[String] = []
	for maker: String in WorkOrders.LICENSES:
		if _license_pays(maker) != "" or WorkOrders.license_stamps(maker, _profile) > 0:
			told.append(maker)
		else:
			bare.append(maker)
	for maker in told + (bare if _unfolded or bare.size() == 1 else []):
		_add_license(maker)
	if not _unfolded and bare.size() > 1:
		_add_fold(bare.size())


func _add_license(maker: String) -> void:
	var stamps := mini(WorkOrders.license_stamps(maker, _profile), WorkOrders.LICENSE_STAMPS_MAX)
	var maker_name: String = MakerSets.SETS[maker].name
	var line := UiDraw.label(UiTokens.BODY, Palette.ARC if stamps == WorkOrders.LICENSE_STAMPS_MAX else Palette.SAND,
		"%s   %s%s" % [maker_name, "●".repeat(stamps) + "○".repeat(WorkOrders.LICENSE_STAMPS_MAX - stamps), _license_pays(maker)], HORIZONTAL_ALIGNMENT_LEFT)
	line.name = "License_" + maker
	line.focus_mode = Control.FOCUS_ALL
	line.custom_minimum_size.y = UiTokens.TARGET
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.accessibility_description = "%d of %d stamps" % [stamps, WorkOrders.LICENSE_STAMPS_MAX]
	line.add_theme_stylebox_override("normal", UiTokens.plate(Color.TRANSPARENT))
	line.add_theme_stylebox_override("focus", UiTokens.plate(Palette.LEDGER_CREAM))
	_body.add_child(line)
	license_cards[maker] = line
	_focus_ring.append(line)


# One line for each rung that opens something, after as many stamps as it takes.
static func _license_pays(maker: String) -> String:
	var out := ""
	for stamps in range(1, WorkOrders.LICENSE_STAMPS_MAX + 1):
		var pays := _pay_words(WorkOrders.LICENSES[maker][stamps].get("pays", {}))
		if pays != "":
			out += "\n%s   %s" % ["●".repeat(stamps), pays]
	return out


func _build_overrides_body() -> void:
	var active := MetaOptions.active_overrides(_profile, false, _sitting)
	for cid: String in WorkOrders.listed_codes(_profile, _sitting):
		var row := MetaOptions.override_row(cid)
		var heading: String = row.name
		var open := MetaOptions.override_open(cid, _profile, _sitting)
		var on: bool = cid in active
		var words: String = row.text if open else _unlock_hint(row.get("unlock", {}))
		var btn := _job_button(cid, heading, words, "on" if on else ("off" if open else "locked"), Palette.ARC)
		var _press := btn.pressed.connect(press_override.bind(cid))
		override_rows[cid] = btn
		_reads(btn, heading, words, "", on)

	# These work by themselves once earned, so they are one row that is only read.
	var earned := 0
	var lines := PackedStringArray()
	for mid: String in MetaOptions.ids():
		var start := MetaOptions.row(mid)
		var open: bool = _profile != null and _profile.has_option(mid)
		earned += int(open)
		var words: String = start.text if open else Achievements.row(String(start.grant)).text
		var _more := lines.append("%s %s\n%s" % ["●" if open else "○", start.name, words])
	var starts := _list_button("HeadStarts", "Head starts   %d / %d" % [earned, lines.size()])
	starts.accessibility_description = "\n".join(lines)
	starts.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_reads(starts, "Head starts", "\n\n".join(lines))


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


static func _pay_words(pays: Dictionary) -> String:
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
	return UiDraw.label(UiTokens.BODY, Palette.SAND, text, HORIZONTAL_ALIGNMENT_LEFT)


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
