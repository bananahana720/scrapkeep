extends "res://src/ui/menu_page.gd"

const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const Radio := preload("res://src/core/radio.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const MusicCreditLine := preload("res://src/ui/music_credit_line.gd")


const ROW := Vector2(440.0, 40.0)
const ROWS_SHOWN := 10
const ROW_GAP := 4

signal track_chosen(id: String, on_tape: bool)
signal tape_chosen(index: int)

var tune_button: Button
var shuffle_button: Button
var new_button: Button
var credit_line: MusicCreditLine

var _tapes: HBoxContainer
var _crate: VBoxContainer
var _tape: VBoxContainer
var _rows := {}
var _tape_rows := {}
var _tape_buttons: Array[Button] = []
var _on_air := ""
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


static func reading(profile, radio) -> Dictionary:
	var found: Array = []
	for station in Radio.dial():
		for id in RadioTakes.on_station(station):
			if profile != null and profile.has_tune(id) and not id in found:
				found.append(id)
	for id in RadioTakes.all_ids():
		if profile != null and profile.has_tune(id) and not id in found:
			found.append(id)
	return {"found": found, "tape": radio.mixtape, "ids": radio.current_mixtape()["ids"].duplicate()}


func refresh(profile, radio) -> void:
	var read := reading(profile, radio)
	# Out of the row at once: for a frame with both sets the page would be too wide for the player's text size.
	PageShell.clear_children(_tapes)
	_tape_buttons.clear()
	for i in radio.mixtapes.size():
		var b := ChoiceButton.new("tape_%d" % i, "key_%d" % (i + 1), String(radio.mixtapes[i]["name"]))
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.set_pressed_no_signal(i == radio.mixtape)
		b.pressed.connect(func():
			_play_ui("menu_confirm")
			tape_chosen.emit(i))
		_tapes.add_child(b)
		_tape_buttons.append(b)
	new_button.disabled = radio.mixtapes.size() >= Radio.MAX_MIXTAPES
	var tape_live: bool = radio.station == Radio.MIXTAPE
	var active_track: String = String(radio.track) if tape_live else ""
	_on_air = active_track
	var focused := focused_id()
	var tracks: Array = read["found"]
	_show_credit(focused.substr(2) if focused != "" else (tracks[0] if not tracks.is_empty() else active_track))
	_suppress_focus_audio = true
	_fill(_crate, _rows, read["found"], false, read["ids"], active_track)
	_fill(_tape, _tape_rows, read["ids"], true, read["ids"], active_track)
	tune_button.set_pressed_no_signal(tape_live)
	if focused != "":
		focus(focused[0] == "t", focused.substr(2), true)
	_suppress_focus_audio = false


func _fill(list: VBoxContainer, rows: Dictionary, ids: Array, on_tape: bool, taped: Array, active_track := "") -> void:
	PageShell.clear_children(list)
	rows.clear()
	for id in ids:
		var row := TrackRow.new(id, id in taped and not on_tape, active_track != "" and id == active_track)
		row.pressed.connect(func():
			_play_ui("menu_confirm")
			track_chosen.emit(id, on_tape))
		row.focus_entered.connect(func():
			_show_credit(id)
			if not _suppress_focus_audio:
				_play_ui("menu_move"))
		list.add_child(row)
		rows[id] = row
	# A tape shows all the places it has; a crate with little in it shows that there is room.
	for i in (Radio.MAX_TRACKS if on_tape else ROWS_SHOWN) - ids.size():
		list.add_child(EmptyPlace.new())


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
	elif not _rows.is_empty():
		_focus_row.call_deferred(_rows.values()[0], quiet)


func _focus_row(row, quiet := false) -> void:
	if is_instance_valid(row) and row is Control and (row as Control).is_visible_in_tree():
		var was := _suppress_focus_audio
		if quiet:
			_suppress_focus_audio = true
		(row as Control).grab_focus()
		_suppress_focus_audio = was


func focus_first() -> void:
	if not _rows.is_empty():
		_rows.values()[0].grab_focus()
	else:
		back.grab_focus()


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
