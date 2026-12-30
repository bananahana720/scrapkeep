extends VBoxContainer

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const Radio := preload("res://src/core/radio.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const MenuSounds := preload("res://src/presentation/menu_sounds.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const MusicCreditLine := preload("res://src/ui/music_credit_line.gd")


const CRATE := Vector2(470.0, 304.0)
const ROW := Vector2(440.0, 36.0)
const OPEN_FADE := 0.12

signal track_chosen(id: String, on_tape: bool)
signal tape_chosen(index: int)

var back: Button
var tune_button: Button
var shuffle_button: Button
var new_button: Button
var on_air: OnAirMeter
var credit_line: MusicCreditLine
var audio = null
var last_audio_cue := ""

var _count: Label
var _note: Label
var _tapes: HBoxContainer
var _crate: VBoxContainer
var _tape: VBoxContainer
var _tape_name: Label
var _rows := {}
var _tape_rows := {}
var _tape_buttons: Array[Button] = []
var _on_air := ""
var _station: Label
var _menu_sounds := MenuSounds.new()
var _open_tween: Tween
var _suppress_focus_audio := false


func _init() -> void:
	name = "RadioPage"
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 12)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tapes = HBoxContainer.new()
	_tapes.alignment = BoxContainer.ALIGNMENT_CENTER
	_tapes.add_theme_constant_override("separation", 8)
	_tapes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tapes)
	var dial := HBoxContainer.new()
	dial.alignment = BoxContainer.ALIGNMENT_CENTER
	dial.add_theme_constant_override("separation", UiTokens.GAP_L)
	add_child(dial)
	dial.add_child(SignalTrace.new())
	_station = UiDraw.label(UiTokens.LABEL, Palette.AMBER)
	dial.add_child(_station)
	dial.add_child(SignalTrace.new())
	var body := HBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 24)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	var crate_col := _column(body)
	_crate = crate_col["list"]
	_count = crate_col["head"]
	var tape_col_info := _column(body)
	_tape = tape_col_info["list"]
	var tape_col: VBoxContainer = tape_col_info["column"]
	_tape_name = tape_col_info["head"]
	var tape_head := HBoxContainer.new()
	tape_head.add_theme_constant_override("separation", UiTokens.GAP_S)
	tape_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tape_col.remove_child(_tape_name)
	tape_head.add_child(_tape_name)
	on_air = OnAirMeter.new()
	tape_head.add_child(on_air)
	tape_col.add_child(tape_head)
	tape_col.move_child(tape_head, 0)
	_note = UiDraw.label(UiTokens.BODY, Palette.SAND)
	_note.custom_minimum_size = Vector2(940.0, 44.0)
	_note.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_note)
	credit_line = MusicCreditLine.new()
	add_child(credit_line)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(buttons)
	new_button = ChoiceButton.new("new", "key_n", "New tape")
	shuffle_button = ChoiceButton.new("shuffle", "key_x", "Shuffle")
	tune_button = ChoiceButton.new("tune", "key_t", "Play on the radio")
	back = ChoiceButton.new("back", "key_esc", "Back")
	new_button.pressed.connect(func(): _play_ui("menu_confirm"))
	shuffle_button.pressed.connect(func(): _play_ui("menu_confirm"))
	tune_button.pressed.connect(func(): _play_ui("menu_confirm"))
	back.pressed.connect(func(): _play_ui("menu_back"))
	for b in [new_button, shuffle_button, tune_button, back]:
		b.focus_mode = Control.FOCUS_NONE if b != back else Control.FOCUS_ALL
		buttons.add_child(b)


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


func _play_ui(cue: String) -> void:
	last_audio_cue = cue
	var target = _resolve_audio()
	if target == null:
		return
	var pitch := _menu_sounds.tactile_pitch(cue)
	target.play(cue, 0.0, pitch, "UI", cue, 0 if cue == "menu_move" else 1)


func _column(parent: Control) -> Dictionary:
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(frame, UiTokens.Hand.KEEPER, UiTokens.GAP_XL, UiTokens.GAP_L)
	parent.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(column)
	var head := UiDraw.label(UiTokens.BODY, UiTokens.TEXT)
	column.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size = CRATE
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(list)
	return {"column": column, "head": head, "list": list}


static func reading(profile, radio) -> Dictionary:
	var found: Array = []
	for station in Radio.dial():
		for id in RadioTakes.on_station(station):
			if profile != null and profile.has_tune(id) and not id in found:
				found.append(id)
	for id in RadioTakes.all_ids():
		if profile != null and profile.has_tune(id) and not id in found:
			found.append(id)
	var takes := RadioTakes.take_ids().filter(func(id): return profile != null and profile.has_tune(id)).size()
	var every: Array = []
	for station in Radio.dial():
		for id in RadioTakes.on_station(station):
			if not id in every:
				every.append(id)
	for id in RadioTakes.all_ids():
		if not id in every:
			every.append(id)
	return {"found": found, "takes": takes, "tape": radio.mixtape, "ids": radio.current_mixtape()["ids"].duplicate(),
		"count": "%d / %d" % [found.size(), every.size()]}


func refresh(profile, radio) -> void:
	var read := reading(profile, radio)
	_count.text = read["count"]
	_station.text = "MOSS  •  91.7 FM    /    Tape %02d" % (radio.mixtape + 1)
	for b in _tape_buttons:
		b.queue_free()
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
	_tape_name.text = String(radio.current_mixtape()["name"]).to_upper() + "  %d / %d" % [read["ids"].size(), Radio.MAX_TRACKS]
	var tape_live: bool = radio.station == Radio.MIXTAPE
	var active_track: String = String(radio.track) if tape_live else ""
	on_air.set_live(tape_live, active_track)
	_on_air = active_track
	var focused := focused_id()
	var tracks: Array = read["found"]
	_show_note(focused.substr(2) if focused != "" else (tracks[0] if not tracks.is_empty() else active_track))
	_suppress_focus_audio = true
	_fill(_crate, _rows, read["found"], false, read["ids"], active_track)
	_fill(_tape, _tape_rows, read["ids"], true, read["ids"], active_track)
	tune_button.text = "On the radio" if tape_live else "Play on the radio"
	if focused != "":
		focus(focused[0] == "t", focused.substr(2), true)
	_suppress_focus_audio = false


func _fill(list: VBoxContainer, rows: Dictionary, ids: Array, on_tape: bool, taped: Array, active_track := "") -> void:
	PageShell.clear_children(list)
	rows.clear()
	if ids.is_empty():
		var message := "Pick a track from the crate to start this tape." if on_tape else "Listen for new songs out on the line."
		var hint := UiDraw.label(UiTokens.BODY, Palette.SAND, message)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size = Vector2(ROW.x, 100.0)
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		list.add_child(hint)
		list.add_child(SignalTrace.new())
	for id in ids:
		var row := TrackRow.new(id, id in taped and not on_tape, active_track != "" and id == active_track)
		row.pressed.connect(func():
			_play_ui("menu_confirm")
			track_chosen.emit(id, on_tape))
		row.focus_entered.connect(func():
			_show_note(id)
			if not _suppress_focus_audio:
				_play_ui("menu_move"))
		list.add_child(row)
		rows[id] = row


func _show_note(id: String) -> void:
	var t := RadioTakes.track(id)
	_note.text = "Moss here. The old aerial still picks up songs from the Works." if t.is_empty() else "%s. %s" % [t["name"], t.get("sleeve", "")]
	_show_credit(id)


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


func note_text() -> String:
	return _note.text


func credit_text() -> String:
	return credit_line.shown()


class SignalTrace extends Control:
	var phase := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(244, 48)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	func _process(delta: float) -> void:
		if is_visible_in_tree() and not UiTokens.reduced_motion:
			phase = fmod(phase + delta * 3.0, TAU)
			queue_redraw()

	func _draw() -> void:
		var center := Vector2(21, size.y * 0.5)
		draw_circle(center, 19, Palette.VERDIGRIS)
		draw_circle(center, 14, Palette.CHARCOAL)
		draw_arc(center, 11, 0, TAU, 24, Palette.AMBER, 2.0, true)
		draw_circle(center, 5, Palette.LEDGER_CREAM)
		for i in 39:
			var amplitude := absf(sin(i * 0.43 + phase) * cos(i * 0.16 - phase)) * 16.0 + 2.0
			var mid := Vector2(50 + i * 5, center.y)
			draw_line(mid - Vector2.DOWN * amplitude, mid + Vector2.DOWN * amplitude, Palette.TURQUOISE, 3.0)


class OnAirMeter extends Control:
	const BAR_COUNT := 3
	const BAR_W := 4.0
	const BAR_GAP := 3.0
	const BAR_H := 16.0
	var live := false
	var track_id := ""
	var phase := 0.0

	func _init() -> void:
		name = "OnAirMeter"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(36.0, 22.0)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func set_live(is_live: bool, active_track := "") -> void:
		live = is_live
		track_id = active_track
		set_process(live and not UiTokens.reduced_motion)
		queue_redraw()

	func _process(delta: float) -> void:
		if not live or not is_visible_in_tree():
			return
		if UiTokens.reduced_motion:
			set_process(false)
			queue_redraw()
			return
		phase = fmod(phase + delta * 5.0, TAU)
		queue_redraw()

	func _draw() -> void:
		var cy := size.y * 0.5
		var dot_color := Palette.ARC if live else Color(Palette.SLATE, 0.5)
		draw_circle(Vector2(6.0, cy), 4.0, dot_color)
		var base_x := 14.0
		var bottom_y := cy + BAR_H * 0.5
		for i in BAR_COUNT:
			var frac := 0.25
			if live:
				if UiTokens.reduced_motion:
					frac = 0.55 + 0.15 * float(i % 2)
				else:
					frac = 0.35 + 0.65 * (0.5 + 0.5 * sin(phase + float(i) * 1.4))
			var h := maxf(3.0, BAR_H * frac)
			var rect := Rect2(Vector2(base_x + float(i) * (BAR_W + BAR_GAP), bottom_y - h), Vector2(BAR_W, h))
			draw_rect(rect, Palette.ARC if live else Color(Palette.SLATE, 0.4))


class TrackRow extends Button:
	var id := ""
	var taped := false
	var playing := false

	func _init(track_id: String, on_tape: bool, is_playing := false) -> void:
		id = track_id
		taped = on_tape
		playing = is_playing
		var t := RadioTakes.track(id)
		var station := String(t.get("station", ""))
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = ROW
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		clip_text = true
		text = "%s   %s" % [Radio.call_sign(station) if station != "" else "----", t.get("name", id)]
		add_theme_font_override("font", UiFonts.bold())
		add_theme_font_size_override("font_size", UiTokens.BODY)
		var hand := UiTokens.Hand.FLEET if t.get("tier", "") == "legend" else UiTokens.Hand.KEEPER
		PageShell.dress_hand_button(self, hand, id.hash(), Palette.AMBER if playing else UiTokens.LINE, UiTokens.GAP_XS, 1.5, UiTokens.GAP_XL, UiTokens.GAP_XL)
		var words: Color = Palette.AMBER if playing else (UiTokens.quiet() if taped else Palette.SAND)
		add_theme_color_override("font_color", words)
		for key in ["font_hover_color", "font_pressed_color", "font_focus_color"]:
			add_theme_color_override(key, UiTokens.TEXT)
