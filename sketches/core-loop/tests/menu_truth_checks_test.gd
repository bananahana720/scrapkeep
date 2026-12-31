extends SceneTree

const Game := preload("res://src/game.gd")
const Bindings := preload("res://src/core/bindings.gd")
const ControlsDiagram := preload("res://src/ui/controls_diagram.gd")
const SettingsPages := preload("res://src/ui/settings_pages.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const Makers := preload("res://src/ui/makers.gd")
const VolumeRow := preload("res://src/ui/volume_row.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const DeathCause := preload("res://src/core/death_cause.gd")
const SummaryRows := preload("res://src/ui/summary_rows.gd")
const WorkOrdersPage := preload("res://src/ui/work_orders_page.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("menu_truth_checks_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(n := 2) -> void:
	for _i in n:
		await process_frame


static func check_frame_box(label: String, box: StyleBox, hand: int) -> Array[String]:
	var bad: Array[String] = []
	var need := float(ScrapFrame.FRAME_THICKNESS.get(hand, 24.0))
	if box == null:
		bad.append("%s: missing stylebox" % label)
		return bad
	for side in ["left", "right", "top", "bottom"]:
		var got := float(box.call("get_margin", {"left": SIDE_LEFT, "right": SIDE_RIGHT, "top": SIDE_TOP, "bottom": SIDE_BOTTOM}[side]))
		if got + 0.01 < need:
			bad.append("%s: %s margin %.1f < frame thickness %.1f" % [label, side, got, need])
	return bad


static func check_key_table(diagram_entries: Dictionary, ctrl_rows: Array, settings_names: Dictionary) -> Array[String]:
	var bad: Array[String] = []
	var row_names := {}
	for row in ctrl_rows:
		if not (row is Dictionary) or not row.has("caps") or not row.has("short"):
			continue
		var s := String(row["short"])
		var caps: Array = row["caps"]
		for cap in caps:
			var c := String(cap)
			if not diagram_entries.has(c):
				bad.append("missing key on keyboard diagram: %s (%s)" % [c, s])
		if row.has("verb"):
			row_names[String(row["verb"])] = s
	for verb in settings_names:
		var s_name := String(settings_names[verb])
		var base := String(verb)
		var expected := Bindings.display_name(base)
		if s_name.to_lower() != expected.to_lower():
			bad.append("action %s name drift: settings='%s' vs bindings='%s'" % [base, s_name, expected])
	for verb in row_names:
		if settings_names.has(verb) and String(row_names[verb]).to_lower() != String(settings_names[verb]).to_lower():
			bad.append("action %s name drift: diagram='%s' vs settings='%s'" % [verb, row_names[verb], settings_names[verb]])
	if not diagram_entries.has("key_f"):
		bad.append("F key missing from keyboard diagram")
	return bad


static func check_title_space_focus(screens) -> Array[String]:
	var bad: Array[String] = []
	var play: Button = screens.button_for("continue")
	if play == null:
		play = screens.button_for("start")
	if play == null or not play.has_focus():
		bad.append("title focus is not on Play after closing submenu")
	return bad


func _check_riveted_margins(game) -> void:
	for hand in [UiTokens.Hand.KEEPER, UiTokens.Hand.FLEET, UiTokens.Hand.OLD_WORKS, UiTokens.Hand.ROGUE]:
		var np := PageShell.hand_nine_patch(hand, 4.0, 4.0)
		var bad := check_frame_box("hand_nine_patch(%d)" % hand, np, hand)
		_t.check("hand_nine_patch(%d) enforces riveted frame thickness" % hand, bad.is_empty(), ", ".join(bad))
		var base_np := UiTokens.nine_patch(hand)
		var base_bad := check_frame_box("UiTokens.nine_patch(%d)" % hand, base_np, hand)
		_t.check("UiTokens.nine_patch(%d) clears frame thickness" % hand, base_bad.is_empty(), ", ".join(base_bad))
	_t.check("VolumeRow icon PAD clears Hand.ROGUE brackets", VolumeRow.PAD >= float(ScrapFrame.FRAME_THICKNESS[UiTokens.Hand.ROGUE]),
		"PAD=%.1f < %.1f" % [VolumeRow.PAD, ScrapFrame.FRAME_THICKNESS[UiTokens.Hand.ROGUE]])
	var screens = game.screens
	for res in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(2560, 1440)]:
		root.size = res
		root.content_scale_size = res
		await _frames(2)
		screens.toggle_achievements()
		await _frames(2)
		var ach = screens.find_child("AchievementsPage", true, false)
		var board_frame: PanelContainer = ach.find_child("ShiftBoardFrame", true, false) if ach != null else null
		var board_box: StyleBox = board_frame.get_theme_stylebox("panel") if board_frame != null else null
		var bad_board := check_frame_box("ShiftBoardFrame@%s" % res, board_box, UiTokens.Hand.KEEPER)
		_t.check("ShiftBoardFrame clears rivets at %s" % res, bad_board.is_empty(), ", ".join(bad_board))
		ach.orders_button.pressed.emit()
		await _frames(2)
		var wo = screens.find_child("WorkOrdersPage", true, false)
		wo.show_tab("licenses")
		await _frames(2)
		for maker in wo.license_cards:
			var card: PanelContainer = wo.license_cards[maker]
			var bad_card := check_frame_box("LicenseCard(%s)@%s" % [maker, res], card.get_theme_stylebox("panel"), UiTokens.Hand.KEEPER)
			_t.check("LicenseCard(%s) clears rivets at %s" % [maker, res], bad_card.is_empty(), ", ".join(bad_card))
			break
		Push.key(root, KEY_ESCAPE)
		await _frames(1)
		Push.key(root, KEY_ESCAPE)
		await _frames(1)
	var planted_bad := StyleBoxFlat.new()
	planted_bad.set_content_margin_all(4.0)
	var caught := check_frame_box("planted", planted_bad, UiTokens.Hand.KEEPER)
	_t.check("frame margin check catches planted 4px margin fault", not caught.is_empty(), str(caught))
	var font := UiFonts.bold()
	_t.check("largest caption stays inside riveted box floor", font.get_height(UiTokens.BODY) <= ScrapFrame.inner_margin(UiTokens.Hand.KEEPER))


# In the made look a row that is locked or pinned still shows where the focus is.
func _check_made_focus_ring() -> void:
	Makers.pages = "made"
	for kind: String in ["plain", "locked", "pinned"]:
		var row := Button.new()
		row.size = Vector2(300.0, 60.0)
		row.disabled = kind == "locked"
		root.add_child(row)
		PageShell.dress_inset_row(row, kind == "pinned")
		var plate := PageShell.attach_plate_backing(row)
		await _frames()
		var drawn: Array[bool] = []
		var _joined := plate.draw.connect(func() -> void: drawn.append(plate.rings()))
		row.grab_focus()
		await _frames()
		var _comes := _t.eq("a %s row draws its ring when the focus comes" % kind, drawn, [true] as Array[bool])
		drawn.clear()
		row.release_focus()
		await _frames()
		var _goes := _t.eq("a %s row drops its ring when the focus goes" % kind, drawn, [false] as Array[bool])
		row.free()
	Makers.reset_for_tests()


func _check_one_key_table(game) -> void:
	var ctrl_rows := []
	for spec in ControlsDiagram.VERB_ROWS:
		var verb: String = spec[0]
		ctrl_rows.append({"verb": verb, "caps": ControlsDiagram.verb_caps(verb), "short": Bindings.display_name(verb)})
	var entries := ControlsDiagram.entries(null)
	var settings_names := {}
	var page: Node = game.screens.find_child("SettingsPage", true, false)
	if page == null:
		game.screens.toggle_settings()
		page = game.screens.find_child("SettingsPage", true, false)
		game.screens.toggle_settings()
	for v in SettingsPages.VERBS:
		var row_ctrl: Control = page.row(v) if page != null else null
		settings_names[v] = String(row_ctrl.accessibility_name).get_slice(",", 0) if row_ctrl != null else Bindings.display_name(v)
	var bad := check_key_table(entries, ctrl_rows, settings_names)
	_t.check("one key table across Controls, Help, Field notes (incl. F)", bad.is_empty(), ", ".join(bad))
	# Verify live rebind propagates to ControlsDiagram.
	var old_events := InputMap.action_get_events("cl_active").duplicate()
	var rebound := InputEventKey.new()
	rebound.physical_keycode = KEY_J
	InputMap.action_erase_events("cl_active")
	InputMap.action_add_event("cl_active", rebound)
	var rebound_entries := ControlsDiagram.entries(null)
	_t.check("rebound key propagates to ControlsDiagram", rebound_entries.has("key_j"), str(rebound_entries.keys()))
	InputMap.action_erase_events("cl_active")
	for ev in old_events:
		InputMap.action_add_event("cl_active", ev)
	# Planted fault: drifted action name and missing F key.
	var drifted := settings_names.duplicate()
	drifted["haul"] = "Haul"
	var entries_no_f := entries.duplicate()
	entries_no_f.erase("key_f")
	var caught := check_key_table(entries_no_f, ctrl_rows, drifted)
	_t.check("key table check catches drifted Haul name and missing F", caught.size() >= 2, str(caught))


func _check_nav_and_title_space(game) -> void:
	var screens = game.screens
	screens.toggle_help()
	await _frames(2)
	var help = screens.find_child("HelpPage", true, false)
	help.show_page(1)
	await _frames(1)
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("ESC from Help Pictures returns to Help Controls", screens.help_open() and help.page == 0,
		"open=%s page=%d" % [screens.help_open(), help.page])
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("ESC from Help Controls returns to Title with Play focused", not screens.help_open() and check_title_space_focus(screens).is_empty(),
		str(root.gui_get_focus_owner()))
	screens.toggle_settings()
	await _frames(2)
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("ESC from Settings returns to Title with Play focused", not screens.settings_open() and check_title_space_focus(screens).is_empty(),
		str(root.gui_get_focus_owner()))
	screens.toggle_achievements()
	await _frames(2)
	var ach = screens.find_child("AchievementsPage", true, false)
	var wo: Control = screens.find_child("WorkOrdersPage", true, false)
	var lb: Control = screens.find_child("LogbookPage", true, false)
	ach.orders_button.pressed.emit()
	await _frames(2)
	wo = screens.find_child("WorkOrdersPage", true, false)
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("ESC from Work orders returns to Shift Board", ach.visible and (wo == null or not wo.visible))
	ach.logbook_button.pressed.emit()
	await _frames(2)
	lb = screens.find_child("LogbookPage", true, false)
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("ESC from Logbook returns to Shift Board", ach.visible and (lb == null or not lb.visible))
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("ESC from Shift Board returns to Title with Play focused", not ach.visible and check_title_space_focus(screens).is_empty())
	# Title Space starts the run after Help/Settings close.
	Push.key(root, KEY_SPACE)
	await _frames(2)
	_t.eq("Space on Title after closing submenus plays", game.flow.state_name(), "stage")
	# Planted fault: focus moved to Help button fails title focus check.
	game.flow.show_title()
	await _frames(2)
	screens.button_for("help").grab_focus()
	_t.check("title Space check catches focus left on Help", not check_title_space_focus(screens).is_empty())


func _check_runover_and_copy(game) -> void:
	for line in DeathCause.LOSS_MEMOS:
		_t.check("Foreman memo does not claim scrap recovered at full value", not String(line).to_lower().contains("full value"), String(line))
	_t.eq("DeathCause E06 does not say hooker", DeathCause.line("hooker", "E06").to_lower().contains("hooker"), false)
	var rows := SummaryRows.rows({"time": 60, "stages": 1, "scrap": 85, "parts": [], "panels": ["winch_drum", "splash_skirt"], "kills": 4, "events_won": 0, "save_used": 0}, 6)
	var parts_row = rows.filter(func(r): return r[2] == "parts bolted on")[0]
	_t.eq("SummaryRows counts auto-fitted panels as parts", parts_row[1], "2")
	var wo: WorkOrdersPage = game.screens.find_child("WorkOrdersPage", true, false)
	wo.refresh(game.ctx.profile, false)
	wo.show_tab("licenses")
	var labels := wo.find_children("*", "Label", true, false)
	var plaque_hits := labels.filter(func(l): return String(l.text).to_lower().contains("camp plaque"))
	_t.check("WorkOrdersPage Licenses tab omits fake Camp plaque reward", plaque_hits.is_empty(), str(plaque_hits.size()))


func _run() -> void:
	await _check_made_focus_ring()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await _frames(3)
	await _check_riveted_margins(game)
	_check_one_key_table(game)
	await _check_nav_and_title_space(game)
	_check_runover_and_copy(game)
	game.free()
	quit(_t.verdict())
