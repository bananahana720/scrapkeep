extends CanvasLayer

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Screens := preload("res://src/ui/screens.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SettingsPages := preload("res://src/ui/settings_pages.gd")
const BuildRead := preload("res://src/ui/build_read.gd")
const SettingRow := preload("res://src/ui/setting_row.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const HelpPage := preload("res://src/ui/help_page.gd")


const LAYER := 6
const FADE_IN := 0.16
const FADE_OUT := 0.12
const WIDTH := 500.0
const ROWS := [
	{"id": "resume", "key": "key_p", "words": "Resume"},
	{"id": "head_home", "key": "key_h", "words": "Head home"},
	{"id": "restart", "key": "key_n", "words": "New run"},
	{"id": "notes", "key": "key_tab", "words": "Field notes"},
	{"id": "help", "key": "key_h", "words": "Help"},
	{"id": "radio", "key": "key_v", "words": "Radio"},
	{"id": "breath", "key": "key_b", "words": "Music dynamics"},
	{"id": "settings", "key": "key_g", "words": "Settings"},
	{"id": "quit", "key": "key_x", "words": "Quit"},
]
const VALUE_ROWS := ["radio", "breath"]
const ARM_WORDS := {"restart": "Scrap this run? Press again", "quit": "Quit to desktop? Press again"}
const ARM_SECONDS := 3.0
const ARM_GUARD := 0.35

signal quit_chosen

var game
var store

var _root: Control
var _content: VBoxContainer
var _menu_frame: PanelContainer
var _note: Label
var _page
var _in_settings := false
var _help: HelpPage
# What closing the game keeps, under the row that closes it.
var _kept: Label
var _rows := {}
var _order: Array = []
var _open := false
var _hidden_layers: Array[CanvasLayer] = []
var _tween: Tween
var _armed := ""
var _armed_for := 0.0
var build_read
var _glyph_sig := ""


func _init() -> void:
	name = "PauseMenu"
	set_process(false)


func _ready() -> void:
	if game == null:
		setup(get_parent())


func setup(game_ref) -> void:
	game = game_ref
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	store = game.settings_store()
	apply_saved()

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var veil := ColorRect.new()
	veil.color = Color(Palette.CHARCOAL, 0.98)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(veil)

	_content = VBoxContainer.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override("separation", 12)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content)
	_note = Label.new()
	_note.visible = false
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_font_override("font", UiFonts.bold())
	_note.add_theme_font_size_override("font_size", UiTokens.LABEL)
	_note.add_theme_color_override("font_color", Palette.SAND)
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_note)
	_menu_frame = PanelContainer.new()
	_menu_frame.name = "PauseDeckPlate"
	_menu_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_menu_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(_menu_frame, UiTokens.Hand.ROGUE, UiTokens.GAP_XXL, UiTokens.GAP_XL)
	_content.add_child(_menu_frame)
	var rows_box := VBoxContainer.new()
	rows_box.alignment = BoxContainer.ALIGNMENT_CENTER
	rows_box.add_theme_constant_override("separation", UiTokens.GAP_M)
	rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_frame.add_child(rows_box)
	for spec in ROWS:
		var row_key := _key_for_row(spec)
		var row: ChoiceButton = SettingRow.new(spec["id"], row_key, spec["words"]) if spec["id"] in VALUE_ROWS \
			else ChoiceButton.new(spec["id"], row_key, spec["words"])
		row.set_hand(UiTokens.Hand.ROGUE)
		row.custom_minimum_size.x = WIDTH
		row.pressed.connect(press.bind(spec["id"]))
		row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		rows_box.add_child(row)
		_rows[spec["id"]] = row
		_order.append(spec["id"])
	_kept = Label.new()
	_kept.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kept.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_kept.custom_minimum_size.x = WIDTH
	_kept.add_theme_font_override("font", UiFonts.bold())
	_kept.add_theme_font_size_override("font_size", UiTokens.BODY)
	_kept.add_theme_color_override("font_color", Palette.SAND)
	_kept.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows_box.add_child(_kept)
	build_read = BuildRead.new()
	_root.add_child(build_read)
	_root.resized.connect(_lay_build)
	_page = SettingsPages.new()
	_page.visible = false
	_page.setup(game, "key_esc")
	_page.back_requested.connect(_leave_settings.bind(true))
	_content.add_child(_page)
	_help = HelpPage.new()
	_help.name = "PauseHelp"
	_help.tuning = game.tuning
	_help.visible = false
	_help.back.pressed.connect(_back_from_help)
	_help.resume.pressed.connect(close)
	_help.resume.visible = true
	_content.add_child(_help)
	_show_breath()
	_set_live(false)
	game.events.flow_changed.connect(func(_state: String):
		if _open and not _pausable():
			close())


func apply_saved() -> void:
	SettingsPages.apply_saved(game)


func is_open() -> bool:
	return _open


func notes_pinned() -> bool:
	return _open and game.notes_held()


func note(text: String) -> void:
	_note.text = text
	_note.visible = text != ""


func note_text() -> String:
	return _note.text


func kept_text() -> String:
	return _kept.text if _kept.is_visible_in_tree() else ""


func row(id: String) -> Control:
	return _rows.get(id)


func settings_page():
	return _page


func settings_open() -> bool:
	return _in_settings


func help_page() -> HelpPage:
	return _help


func help_open() -> bool:
	return _help.visible


func focused_id() -> String:
	for id in _order:
		if _rows[id].has_focus():
			return id
	return ""


func can_open() -> bool:
	return _pausable() and not _screen_holds() and not game.notes_held()


# In play, and while a won fight's gates wait for the ball.
func _pausable() -> bool:
	return game.flow.in_play() or game.flow.has_method("choice_open") and game.flow.choice_open()


func _screen_holds() -> bool:
	if not game.menu_held():
		return false
	var workshop = game.get_node_or_null("Workshop")
	return workshop == null or not workshop.has_method("card_holds_only") or not workshop.card_holds_only()


static func _key_for_row(spec: Dictionary) -> String:
	var id: String = spec["id"]
	if Glyphs.is_pad():
		match id:
			"resume":
				return "pad_b"
			"notes":
				return Glyphs.notes()
			_:
				return ""
	match id:
		"resume":
			return Glyphs.of_action("cl_pause", "key_p")
		"notes":
			return Glyphs.notes()
		_:
			return String(spec["key"])


func sync_glyphs(force := false) -> void:
	var sig := "%s|%s|%s" % [Glyphs.device, Glyphs.of_action("cl_pause", "key_p"), Glyphs.notes()]
	if not force and sig == _glyph_sig:
		return
	_glyph_sig = sig
	for spec in ROWS:
		var row_ctrl = _rows.get(spec["id"])
		if row_ctrl != null and row_ctrl.has_method("set_key"):
			row_ctrl.set_key(_key_for_row(spec))


func open() -> void:
	if _open or not _pausable() or game.notes_held():
		return
	var workshop = game.workshop()
	if _screen_holds() and not workshop.pick.is_open():
		return
	_restore_layers()
	_open = true
	# Keep offers live so resume can return to the same cards, even mid-deal.
	for layer in [game.flow.start_card.get_parent(), workshop]:
		if layer.visible:
			_hidden_layers.append(layer)
			layer.hide()
	set_process(true)
	if not game.pause_toggled():
		game.toggle_pause()
	game.flow.keep_soon()
	game.capture_mouse(false)
	sync_glyphs(true)
	_kept.text = game.flow.quit_words()
	_show_run_rows()
	_show_build()
	_show_radio()
	_show_breath()
	_set_live(true)
	_fade(true)
	_rows["resume"].grab_focus()
	_cue(1.0)


func close() -> void:
	if not _open:
		return
	_open = false
	_disarm()
	note("")
	_leave_settings(false)
	_leave_help(false)
	if game.notes_held():
		game.hold_notes(false)
	if game.pause_toggled():
		game.toggle_pause()
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and _root.is_ancestor_of(focused):
		focused.release_focus()
	_set_live(false)
	_fade(false)
	game.recapture_mouse()
	_cue(Harmony.ratio(7.0))


func press(id: String) -> void:
	if not _open:
		return
	if ARM_WORDS.has(id):
		if not _confirms(id):
			return
	else:
		_disarm()
	confirm(id)


func confirm(id: String) -> void:
	if not _open:
		return
	_disarm()
	match id:
		"resume":
			close()
		"head_home":
			# The ride after the win is the player's to end; nothing in it runs a clock.
			if game.flow.state == game.flow.LAP:
				close()
				game.flow.lap.leave()
		"restart":
			if _restart_shut():
				return
			close()
			game.flow.new_run()
		"notes":
			game.hold_notes(true)
			game.notes.show_page(0)
		"help":
			_enter_help()
		"settings":
			_enter_settings()
		"quit":
			quit_chosen.emit()
			if not game.test_mode:
				get_tree().quit()
		"radio":
			if game.get("radio_deck") != null:
				game.radio_deck.toggle_off()
			_show_radio()
			_rows["radio"].grab_focus()
		"breath":
			if _rows["breath"].visible:
				game.cycle_breath()
				_show_breath()
				_rows["breath"].grab_focus()
		_:
			_rows[id].grab_focus()


func _restart_shut() -> bool:
	return game.flow.store != null and game.flow.state == game.flow.LAP


func _confirms(id: String) -> bool:
	if _armed == id:
		return _armed_for >= ARM_GUARD
	if id == "restart" and _restart_shut():
		return false
	_disarm()
	_armed = id
	_armed_for = 0.0
	var row: ChoiceButton = _rows[id]
	row.text = ARM_WORDS[id]
	row.set_asking(true)
	row.grab_focus()
	_cue(Harmony.ratio(-5.0))
	return false


func _disarm() -> void:
	if _armed == "":
		return
	var row: ChoiceButton = _rows[_armed]
	row.text = _row_words(_armed)
	row.set_asking(false)
	_armed = ""
	_armed_for = 0.0


func _row_words(id: String) -> String:
	return String(ROWS[_order.find(id)]["words"])


func armed() -> String:
	return _armed


func step_arm(delta: float) -> void:
	if _armed == "":
		return
	_armed_for += delta
	if _armed_for >= ARM_SECONDS or not _rows[_armed].has_focus():
		_disarm()


# Only the ride after the win has a way home to offer. A saved run is over there, so nothing is left to scrap.
func _show_run_rows() -> void:
	var riding: bool = game.flow.state == game.flow.LAP
	_rows["head_home"].visible = riding
	# On the ride H goes home, and there is nothing left to be explained.
	_rows["help"].visible = not riding
	_rows["restart"].visible = not _restart_shut()


func _enter_settings() -> void:
	_in_settings = true
	_hide_rows()
	_page.refresh()
	_page.visible = true
	_page.focus_first()


func _leave_settings(focus_settings: bool) -> void:
	if not _in_settings:
		return
	_in_settings = false
	_page.visible = false
	_bring_rows("settings" if focus_settings else "")


func _enter_help() -> void:
	_hide_rows()
	_help.set_run(game)
	_help.visible = true
	_help.page_button.grab_focus()


func _leave_help(focus_help: bool) -> void:
	if not _help.visible:
		return
	_help.visible = false
	_bring_rows("help" if focus_help else "")


# One step back: from the pictures and the rules to the keys, from the keys to the rows.
func _back_from_help() -> void:
	if _help.page > 0:
		_help.show_page(0)
		_help.page_button.grab_focus()
	else:
		_leave_help(true)


func _hide_rows() -> void:
	if _menu_frame != null:
		_menu_frame.visible = false
	for id in _order:
		_rows[id].visible = false
	build_read.visible = false


func _bring_rows(focus_id: String) -> void:
	if _menu_frame != null:
		_menu_frame.visible = true
	for id in _order:
		_rows[id].visible = true
	build_read.visible = true
	_show_run_rows()
	_show_breath()
	if focus_id != "":
		_rows[focus_id].grab_focus()


func _show_build() -> void:
	var build = game.get("build")
	build_read.refresh(game.run, int(build.panel_overflow) if build != null else 0, game.run.class_id() if game.run != null else "",
		build.panel_effective if build != null else {})
	var presentation = game.get("presentation")
	build_read.wear(presentation.hero_assets if presentation != null else null, game.get("player"))
	_lay_build()


func _lay_build() -> void:
	lay_build(_root.size if _root.size != Vector2.ZERO else _root.get_viewport_rect().size)


func lay_build(screen: Vector2) -> void:
	build_read.layout(screen, (screen.x - column_width()) * 0.5)


func column_width() -> float:
	var width := WIDTH
	for id in _order:
		width = maxf(width, _rows[id].get_combined_minimum_size().x)
	return width + _menu_frame.get_theme_stylebox("panel").get_minimum_size().x


func read(id: String) -> Dictionary:
	var node = _rows.get(id)
	if node is SettingRow:
		return node.data()
	return {"label": String(node.text) if node != null else "", "value": "", "pip": SettingRow.NONE}


func _show_breath() -> void:
	var row: SettingRow = _rows["breath"]
	row.visible = game.dev and game.tuning.option(Tuning.MUSIC_KEY) == "ace"
	row.show_row("Music dynamics", String(game.tuning.option(Tuning.BREATH_KEY)))


func _show_radio() -> void:
	var deck = game.get("radio_deck")
	var off: bool = deck != null and deck.radio.station == "off"
	_rows["radio"].show_row("Radio", "Off" if off else "On", SettingRow.OFF if off else SettingRow.ON)


func _input(event: InputEvent) -> void:
	if game == null:
		return
	if notes_pinned():
		if _toggles(event) or event.is_action_pressed("ui_cancel") or game.notes.dismisses(event):
			game.hold_notes(false)
			get_viewport().set_input_as_handled()
		return
	if _open and _in_settings:
		if not _page.capturing() and _toggles(event):
			_leave_settings(true)
			get_viewport().set_input_as_handled()
		elif _page.handle(event):
			get_viewport().set_input_as_handled()
		return
	if _open and _help.visible:
		# The key that says Resume means it on every page. Only the one that says Back goes one page back.
		if _toggles(event) and not event.is_action_pressed("ui_cancel"):
			close()
			get_viewport().set_input_as_handled()
		elif _toggles(event) or event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H):
			_back_from_help()
			get_viewport().set_input_as_handled()
		return
	if _toggles(event):
		if _open:
			close()
		elif can_open():
			open()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if _open and _menu_key(event):
		get_viewport().set_input_as_handled()


func _toggles(event: InputEvent) -> bool:
	if InputMap.has_action("cl_pause"):
		return event.is_action_pressed("cl_pause", false)
	if event is InputEventKey:
		return event.pressed and not event.echo and (event.physical_keycode == KEY_P or event.physical_keycode == KEY_ESCAPE)
	if event is InputEventJoypadButton:
		return event.pressed and event.button_index == JOY_BUTTON_START
	return false


func _menu_key(event: InputEvent) -> bool:
	if build_read.page(event):
		return true
	if event.is_pressed() and game.notes.shortcut(event):
		press("notes")
		return true
	if event is InputEventKey and event.pressed:
		var repeatable := {KEY_W: -1, KEY_UP: -1, KEY_S: 1, KEY_DOWN: 1}
		var code: int = event.physical_keycode
		if repeatable.has(code):
			_move(repeatable[code])
			return true
		if event.echo:
			return false
		match code:
			KEY_N:
				press("restart")
				return true
			KEY_X:
				press("quit")
				return true
			KEY_H:
				press("head_home" if _rows["head_home"].visible else "help")
				return true
			KEY_G:
				press("settings")
				return true
			KEY_V:
				press("radio")
				return true
			KEY_B:
				press("breath")
				return true
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_accept()
				return true
		return false
	for pair in [["ui_up", -1], ["ui_down", 1]]:
		if event.is_action_pressed(pair[0], true):
			_move(pair[1])
			return true
	if event.is_action_pressed("ui_accept"):
		_accept()
		return true
	if event.is_action_pressed("ui_cancel"):
		close()
		return true
	return false


func _move(direction: int) -> void:
	var index := _order.find(focused_id())
	index = 0 if index < 0 else posmod(index + direction, _order.size())
	while not _rows[_order[index]].visible:
		index = posmod(index + direction, _order.size())
	_rows[_order[index]].grab_focus()


func _accept() -> void:
	var id := focused_id()
	if id != "":
		press(id)


func _audio():
	return game.audio() if game != null else null


func _cue(pitch: float) -> void:
	var audio = _audio()
	if audio != null and audio.has_method("play"):
		audio.play("flow_changed", 0.0, pitch, "UI")


func _set_live(live: bool) -> void:
	_root.mouse_filter = Control.MOUSE_FILTER_STOP if live else Control.MOUSE_FILTER_IGNORE
	for id in _order:
		var node: Control = _rows[id]
		node.mouse_filter = Control.MOUSE_FILTER_STOP if live else Control.MOUSE_FILTER_IGNORE
		node.focus_mode = Control.FOCUS_ALL if live else Control.FOCUS_NONE
		if node is BaseButton:
			(node as BaseButton).disabled = not live


func _restore_layers() -> void:
	for layer in _hidden_layers:
		if is_instance_valid(layer):
			layer.show()
	_hidden_layers.clear()


func _exit_tree() -> void:
	if _tween != null:
		_tween.kill()
	_restore_layers()


func _finish_close() -> void:
	visible = false
	_restore_layers()


func _fade(show: bool) -> void:
	if _tween != null:
		_tween.kill()
	if UiTokens.reduced_motion:
		if show:
			visible = true
			_root.modulate.a = 1.0
		else:
			_finish_close()
		return
	_tween = create_tween().set_parallel(true)
	if show:
		visible = true
		_root.modulate.a = 0.94
		_tween.tween_property(_root, "modulate:a", 1.0, FADE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return
	_tween.tween_property(_root, "modulate:a", 0.0, FADE_OUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(_finish_close)


func _process(delta: float) -> void:
	if not _open:
		if not visible:
			set_process(false)
		return
	sync_glyphs()
	step_arm(delta)
	_root.visible = not game.notes_held()
