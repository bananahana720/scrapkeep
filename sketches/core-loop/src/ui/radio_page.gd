extends "res://src/ui/menu_page.gd"

const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const Profile := preload("res://src/core/profile.gd")
const Radio := preload("res://src/core/radio.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const MusicCreditLine := preload("res://src/ui/music_credit_line.gd")


const ROW := Vector2(440.0, 40.0)
const ROWS_SHOWN := 10
const ROW_GAP := 4
# Up to two screens of songs are one list. A longer crate is its stations, and opens one at a time.
const ONE_LIST := ROWS_SHOWN * 2

signal track_chosen(id: String, on_tape: bool)
signal tape_chosen(index: int)

var tune_button: Button
var shuffle_button: Button
var new_button: Button
var credit_line: MusicCreditLine
# One row for each station with a found song: a press opens it and closes the last, or shuts it again. Empty while the crate is one list.
var heads: Dictionary[String, Button] = {}

var _tapes: HBoxContainer
var _crate: VBoxContainer
var _tape: VBoxContainer
var _rows: Dictionary[String, TrackRow] = {}
var _tape_rows: Dictionary[String, TrackRow] = {}
var _on_air := ""
var _station := ""
var _songs: Array[String] = []
var _taped: Array[String] = []
# Where on the tape the focus last stood, for when that song is taken off.
var _place := 0
var _suppress_focus_audio := false


func _init() -> void:
	name = "RadioPage"
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := VBoxContainer.new()
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.add_theme_constant_override("separation", UiTokens.GAP_M)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_tapes = HBoxContainer.new()
	_tapes.alignment = BoxContainer.ALIGNMENT_END
	_tapes.add_theme_constant_override("separation", UiTokens.GAP_S)
	_tapes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_tapes)
	var body := HBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", UiTokens.GAP_XXL)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(body)
	_crate = _list(body)
	_tape = _list(body)
	credit_line = MusicCreditLine.new()
	frame.add_child(credit_line)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", UiTokens.GAP_M)
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(buttons)
	back = ChoiceButton.new("back", "key_esc", "Back")
	back.pressed.connect(func(): _play_ui("menu_back"))
	buttons.add_child(back)
	var apart := Control.new()
	apart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons.add_child(apart)
	new_button = ChoiceButton.new("new", "key_n", "New tape")
	shuffle_button = ChoiceButton.new("shuffle", "key_x", "Shuffle")
	tune_button = ChoiceButton.new("tune", "key_t", "Play on the radio")
	tune_button.toggle_mode = true
	for button: Button in [new_button, shuffle_button, tune_button]:
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func(): _play_ui("menu_confirm"))
		buttons.add_child(button)


func _list(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(ROW.x + UiTokens.GAP_L, ROWS_SHOWN * (ROW.y + ROW_GAP))
	parent.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", ROW_GAP)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(list)
	return list


static func reading(profile: Profile, radio: Radio) -> Dictionary:
	var found: Array[String] = []
	for station: String in Radio.dial():
		for id: String in RadioTakes.on_station(station):
			if profile != null and profile.has_tune(id) and not id in found:
				found.append(id)
	for id: String in RadioTakes.all_ids():
		if profile != null and profile.has_tune(id) and not id in found:
			found.append(id)
	return {"found": found, "tape": radio.mixtape, "ids": radio.current_mixtape()["ids"].duplicate()}


func refresh(profile: Profile, radio: Radio) -> void:
	var read := reading(profile, radio)
	var taped: Array = read["ids"]
	var found: Array = read["found"]
	_taped.assign(taped)
	_songs.assign(found)
	# Out of the row at once: for a frame with both sets the page would be too wide for the player's text size.
	PageShell.clear_children(_tapes)
	for i in radio.mixtapes.size():
		var b := ChoiceButton.new("tape_%d" % i, "key_%d" % (i + 1), String(radio.mixtapes[i]["name"]))
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.set_pressed_no_signal(i == radio.mixtape)
		var _pick := b.pressed.connect(func() -> void:
			_play_ui("menu_confirm")
			tape_chosen.emit(i))
		_tapes.add_child(b)
	# One tape alone is no choice.
	_tapes.visible = radio.mixtapes.size() > 1
	var tape_live := radio.station == Radio.MIXTAPE
	_on_air = radio.track if tape_live else ""
	# A button shows while it has something to do.
	new_button.visible = radio.mixtapes.size() < Radio.MAX_MIXTAPES and not _taped.is_empty()
	shuffle_button.visible = _taped.size() > 1
	tune_button.visible = tape_live or not _taped.is_empty()
	tune_button.set_pressed_no_signal(tape_live)
	var focused := focused_id()
	_show_credit(focused.substr(2) if focused != "" else (_songs[0] if not _songs.is_empty() else _on_air))
	if focused.begins_with("t:"):
		_place = _tape_rows[focused.substr(2)].get_index()
	_suppress_focus_audio = true
	_fill_crate()
	_fill(_tape, _tape_rows, _taped, true)
	# A full tape has no free place.
	if _taped.size() < Radio.MAX_TRACKS:
		_tape.add_child(EmptyPlace.new())
	if focused != "":
		focus(focused[0] == "t", focused.substr(2), true)
	_suppress_focus_audio = false


# Opens one station of a long crate, or none for "". A short crate is one list, with nothing to open.
func open_station(station: String) -> void:
	_station = station
	_fill_crate()


func _fill_crate() -> void:
	var held := ""
	for station: String in heads:
		if heads[station].has_focus():
			held = station
	PageShell.clear_children(_crate)
	heads.clear()
	_rows.clear()
	if _songs.size() <= ONE_LIST:
		_fill(_crate, _rows, _songs, false)
		return
	var by_station: Dictionary[String, Array] = {}
	for id in _songs:
		var station := RadioTakes.station_of(id)
		if not by_station.has(station):
			by_station[station] = []
		by_station[station].append(id)
	for station: String in by_station:
		heads[station] = _head(station)
		if station == _station:
			_fill(_crate, _rows, by_station[station], false)
	if heads.has(held):
		_focus_row.call_deferred(heads[held], true)


func _head(station: String) -> Button:
	var btn := Button.new()
	btn.text = Radio.station_name(station)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = ROW
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", UiFonts.bold())
	btn.add_theme_font_size_override("font_size", UiTokens.LABEL)
	btn.add_theme_color_override("font_color", Palette.SAND)
	PageShell.dress_inset_row(btn, false, UiTokens.GAP_XS, UiTokens.GAP_L)
	var _press := btn.pressed.connect(func() -> void:
		_play_ui("menu_confirm")
		open_station("" if station == _station else station)
		_focus_row.call_deferred(heads[station], true)
		# What came out below it is what was asked for.
		_scroll_to.call_deferred(station))
	var _focus := btn.focus_entered.connect(_sound_focus)
	_crate.add_child(btn)
	return btn


func _scroll_to(station: String) -> void:
	await get_tree().process_frame
	if heads.has(station):
		(_crate.get_parent() as ScrollContainer).scroll_vertical = int(heads[station].position.y)


func _fill(list: VBoxContainer, rows: Dictionary, ids: Array, on_tape: bool) -> void:
	if on_tape:
		PageShell.clear_children(list)
		rows.clear()
	for id: String in ids:
		var row := TrackRow.new(id, id in _taped and not on_tape, _on_air != "" and id == _on_air)
		var _press := row.pressed.connect(func() -> void:
			_play_ui("menu_confirm")
			track_chosen.emit(id, on_tape))
		var _read := row.focus_entered.connect(func() -> void:
			_show_credit(id)
			_sound_focus())
		list.add_child(row)
		rows[id] = row


func _sound_focus() -> void:
	if not _suppress_focus_audio:
		_play_ui("menu_move")


# A credited track shows its credit while focused; a credited track on the air keeps it up.
# A credit the player has focused stays put.
func _show_credit(id: String) -> void:
	if credit_line.focused():
		return
	var credit := MusicCredit.of_track(id)
	if credit.is_empty():
		credit = MusicCredit.of_track(_on_air)
	credit_line.show_credit(credit)


func focused_id() -> String:
	var owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for id in _rows:
		if _rows[id] == owner:
			return "c:" + id
	for id in _tape_rows:
		if _tape_rows[id] == owner:
			return "t:" + id
	return ""


func focus(on_tape: bool, id: String, quiet := false) -> void:
	var rows := _tape_rows if on_tape else _rows
	if rows.has(id):
		_focus_row.call_deferred(rows[id], quiet)
	elif on_tape and not rows.is_empty():
		# The song is off the tape: the next one has its place.
		_focus_row.call_deferred(rows.values()[mini(_place, rows.size() - 1)], quiet)
	else:
		_focus_row.call_deferred(_first_row(), quiet)


func _focus_row(row, quiet := false) -> void:
	if is_instance_valid(row) and row is Control and (row as Control).is_visible_in_tree():
		var was := _suppress_focus_audio
		if quiet:
			_suppress_focus_audio = true
		(row as Control).grab_focus()
		_suppress_focus_audio = was


func focus_first() -> void:
	_first_row().grab_focus()


func _first_row() -> Control:
	return _crate.get_child(0) if _crate.get_child_count() > 0 else back


func crate_row(id: String) -> Button:
	return _rows.get(id)


func tape_row(id: String) -> Button:
	return _tape_rows.get(id)


func credit_text() -> String:
	return credit_line.shown()


class EmptyPlace extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = ROW

	func _draw() -> void:
		draw_style_box(UiTokens.plate(Color(Palette.COPPER, 0.4), 2, false), Rect2(Vector2.ZERO, size))


class TrackRow extends Button:
	var id := ""
	var taped := false
	var playing := false

	func _init(track_id: String, on_tape: bool, is_playing := false) -> void:
		id = track_id
		taped = on_tape
		playing = is_playing
		var t := RadioTakes.track(id)
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = ROW
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		clip_text = true
		text = String(t.get("name", id))
		add_theme_font_override("font", UiFonts.bold())
		add_theme_font_size_override("font_size", UiTokens.BODY)
		var hand := UiTokens.Hand.FLEET if t.get("tier", "") == "legend" else UiTokens.Hand.KEEPER
		PageShell.dress_hand_button(self, hand, id.hash(), Palette.AMBER if playing else UiTokens.LINE, UiTokens.GAP_XS, 1.5, UiTokens.GAP_XL, UiTokens.GAP_XL)
		var words: Color = Palette.AMBER if playing else (UiTokens.quiet() if taped else Palette.SAND)
		add_theme_color_override("font_color", words)
		for key in ["font_hover_color", "font_pressed_color", "font_focus_color"]:
			add_theme_color_override(key, UiTokens.TEXT)
