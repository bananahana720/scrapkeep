extends "res://src/ui/menu_page.gd"

const Palette := preload("res://src/core/palette.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const Profile := preload("res://src/core/profile.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const MusicCreditLine := preload("res://src/ui/music_credit_line.gd")


const DETENTS := ["Idle", "Cruise", "Full tilt"]
# A longer shelf shows this many heard songs and opens the rest at a press.
const HANDFUL := 5
const ROW := Vector2(520.0, 44.0)
const ROW_GAP := 4
const DECK := 248.0
# Four shelves, a handful and its two folds.
const CRATE_H := 11 * (ROW.y + ROW_GAP)

signal sleeve_chosen(id: String)

var deck: Turntable
var credit_line: MusicCreditLine
# One row for each shelf with a heard song on it: a press opens that shelf and closes the last.
var heads: Array[Button] = []
# The rows that open what the open shelf leaves out: "more" and "unheard".
var folds: Dictionary[String, Button] = {}

var _crate: ScrollContainer
var _list: VBoxContainer
var _detents: Array[Button] = []
var _sleeves: Dictionary[String, Sleeve] = {}
var _found: Dictionary[String, bool] = {}
var _shown: Array[String] = []
var _playing := ""
var _shelf := -1
var _open_folds: Array[String] = []
# The heard songs of the open shelf. One heard while it is open goes last, so that no row above it moves.
var _heard: Array[String] = []
# Songs that played since a shelf was last opened. They stay, whatever is folded.
var _out: Array[String] = []
var _suppress_focus_audio := false


func _init() -> void:
	name = "JukeboxPage"
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := VBoxContainer.new()
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.add_theme_constant_override("separation", UiTokens.GAP_L)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", UiTokens.GAP_XL)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(body)
	var player := VBoxContainer.new()
	player.add_theme_constant_override("separation", UiTokens.GAP_S)
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(player)
	deck = Turntable.new()
	deck.custom_minimum_size = Vector2(DECK, DECK)
	player.add_child(deck)
	for i in DETENTS.size():
		var detent := ChoiceButton.new("detent_%d" % i, "key_%d" % (i + 1), DETENTS[i])
		detent.toggle_mode = true
		var _turn := detent.pressed.connect(func() -> void: _play_ui("menu_move"))
		player.add_child(detent)
		_detents.append(detent)
	_crate = ScrollContainer.new()
	_crate.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_crate.follow_focus = true
	_crate.custom_minimum_size = Vector2(ROW.x + UiTokens.GAP_L, CRATE_H)
	body.add_child(_crate)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", ROW_GAP)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crate.add_child(_list)
	for shelf in TuneRows.SHELVES.size():
		var head := _list_button(String(TuneRows.SHELVES[shelf]), UiTokens.LABEL, UiTokens.GAP_L)
		var _open := head.pressed.connect(_on_head.bind(shelf))
		heads.append(head)
	for id: String in TuneRows.ids():
		var sleeve := Sleeve.new(TuneRows.row(id))
		var _press := sleeve.pressed.connect(_on_sleeve.bind(id))
		var _read := sleeve.focus_entered.connect(_on_sleeve_focus.bind(id))
		_list.add_child(sleeve)
		_sleeves[id] = sleeve
	for fold: String in ["more", "unheard"]:
		var btn := _list_button("", UiTokens.BODY, UiTokens.GAP_XXL)
		btn.add_theme_color_override("font_color", UiTokens.quiet())
		var _open := btn.pressed.connect(_on_fold.bind(fold))
		folds[fold] = btn
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiTokens.GAP_L)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(foot)
	back = ChoiceButton.new("back", "key_esc", "Back")
	var _leave := back.pressed.connect(func() -> void: _play_ui("menu_back"))
	foot.add_child(back)
	credit_line = MusicCreditLine.new()
	credit_line.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	foot.add_child(credit_line)


func _list_button(words: String, font_size: int, left: int) -> Button:
	var btn := Button.new()
	btn.text = words
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = ROW
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", UiFonts.bold())
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Palette.SAND)
	PageShell.dress_inset_row(btn, false, UiTokens.GAP_XS, left)
	var _focus := btn.focus_entered.connect(_sound_focus)
	_list.add_child(btn)
	return btn


func _ready() -> void:
	PageShell.hush_radio_toasts(self)
	# The two stand at the ends of one row, too far apart for a stick to find the way.
	back.focus_neighbor_right = back.get_path_to(credit_line.link)
	credit_line.link.focus_neighbor_left = credit_line.link.get_path_to(back)


static func reading(profile: Profile, playing := "", detent := 2, sitting := false) -> Dictionary:
	var found: Array[String] = []
	var shown: Array[String] = []
	for id: String in TuneRows.ids():
		var has := profile != null and profile.has_tune(id)
		if has:
			found.append(id)
		if has or not TuneRows.shut(id, profile, sitting):
			shown.append(id)
	return {"found": found, "shown": shown, "playing": playing, "detent": detent}


func refresh(profile: Profile, playing := "", detent := 2, sitting := false) -> void:
	var read := reading(profile, playing, detent, sitting)
	_found.clear()
	for id: String in read["found"]:
		_found[id] = true
	var shown: Array = read["shown"]
	_shown.assign(shown)
	_playing = playing
	for id: String in _sleeves:
		_sleeves[id].set_state(_found.has(id), id == playing)
	for i in _detents.size():
		_detents[i].set_pressed_no_signal(i == detent)
		# The dial turns what plays, and nothing else.
		_detents[i].visible = playing != ""
	deck.set_record(TuneRows.row(playing))
	var with_songs := _shelves()
	if _shelf < 0 or (not with_songs.is_empty() and not _shelf in with_songs):
		_choose_shelf()
	_lay_out()
	_show_credit(focused_id())


func focus_first() -> void:
	_choose_shelf()
	_lay_out()
	_hold(_sleeves[_playing] if _playing != "" else _first_row())


# Opens a shelf with its folds shut, and closes the one that was open.
func open_shelf(shelf: int) -> void:
	_shelf = shelf
	_open_folds.clear()
	_heard.clear()
	_out.clear()
	_lay_out()


func open_fold(fold: String) -> void:
	if not fold in _open_folds:
		_open_folds.append(fold)
	_lay_out()


func focused_id() -> String:
	var owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return (owner as Sleeve).id() if owner is Sleeve else ""


func sleeve(id: String) -> Button:
	return _sleeves.get(id)


func detent_button(i: int) -> Button:
	return _detents[i]


func credit_text() -> String:
	return credit_line.shown()


func is_found(id: String) -> bool:
	return _found.has(id)


# The shelves with a heard song on them. The others have nothing to open, and their names tell of places ahead.
func _shelves() -> Array[int]:
	var out: Array[int] = []
	for id: String in _sleeves:
		var shelf := int(TuneRows.row(id)["shelf"])
		if _found.has(id) and not shelf in out:
			out.append(shelf)
	return out


func _choose_shelf() -> void:
	var with_songs := _shelves()
	var first := with_songs[0] if not with_songs.is_empty() else 0
	open_shelf(int(TuneRows.row(_playing)["shelf"]) if _playing != "" else first)


func _lay_out() -> void:
	var with_songs := _shelves()
	if _playing != "" and not _playing in _out:
		_out.append(_playing)
	var rows: Array[Control] = []
	for shelf in heads.size():
		# One shelf alone is no choice.
		if with_songs.size() > 1 and shelf in with_songs:
			rows.append(heads[shelf])
		if shelf == _shelf:
			rows.append_array(_open_rows())
		else:
			rows.append_array(_out.filter(func(id: String) -> bool: return int(TuneRows.row(id)["shelf"]) == shelf).map(sleeve))
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var lost := focus != null and focus.visible and _list.is_ancestor_of(focus) and not focus in rows
	for child: Control in _list.get_children():
		child.visible = child in rows
	for i in rows.size():
		_list.move_child(rows[i], i)
	if lost:
		_hold(_first_row())
	# The list has its new layout in the next frame, so the scroll follows then.
	if is_inside_tree() and not get_tree().process_frame.is_connected(_scroll_to_focus):
		var _later := get_tree().process_frame.connect(_scroll_to_focus, CONNECT_ONE_SHOT)


# The open shelf: a handful of heard songs, the rest of them, then those still to hear.
func _open_rows() -> Array[Control]:
	var unheard: Array[String] = []
	for song: Dictionary in TuneRows.on_shelf(_shelf):
		var id := String(song["id"])
		if not id in _shown:
			continue
		if not _found.has(id):
			unheard.append(id)
		elif not id in _heard:
			_heard.append(id)
	var rows: Array[Control] = []
	# A fold for a single row would take the room of that row.
	var all := "more" in _open_folds or _heard.size() <= HANDFUL + 1
	for i in _heard.size():
		if all or i < HANDFUL or _heard[i] in _out:
			rows.append(_sleeves[_heard[i]])
	if rows.size() < _heard.size():
		folds["more"].text = "%d more" % (_heard.size() - rows.size())
		rows.append(folds["more"])
	if "unheard" in _open_folds or unheard.size() == 1:
		rows.append_array(unheard.map(sleeve))
	elif not unheard.is_empty():
		folds["unheard"].text = "%d to hear" % unheard.size()
		rows.append(folds["unheard"])
	return rows


func _first_row() -> Control:
	var fallback: Control = null
	for child: Control in _list.get_children():
		if child.visible and child is Sleeve:
			return child
		if child.visible and fallback == null:
			fallback = child
	return fallback if fallback != null else back


func _hold(row: Control) -> void:
	_suppress_focus_audio = true
	row.grab_focus()
	_suppress_focus_audio = false


func _scroll_to_focus() -> void:
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if held == null or not _list.is_ancestor_of(held):
		return
	_crate.ensure_control_visible(held)
	if held in heads:
		# What came out below it is what was asked for.
		_crate.set_deferred("scroll_vertical", int(held.position.y))


func _on_head(shelf: int) -> void:
	_play_ui("menu_confirm")
	_hold(heads[shelf])
	open_shelf(shelf)


func _on_fold(fold: String) -> void:
	_play_ui("menu_confirm")
	var before := _list.get_children().filter(func(row: Control) -> bool: return row.visible)
	open_fold(fold)
	# The first row that came out takes over from the fold.
	for row: Control in _list.get_children():
		if row.visible and not row in before:
			_hold(row)
			return


func _on_sleeve(id: String) -> void:
	_play_ui("menu_confirm" if _found.has(id) else "menu_back")
	sleeve_chosen.emit(id)


func _on_sleeve_focus(id: String) -> void:
	_show_credit(id)
	_sound_focus()


func _sound_focus() -> void:
	if not _suppress_focus_audio:
		_play_ui("menu_move")


# A found record from a credited pack shows its credit while focused; a credited record on the
# deck keeps it up whatever the focus. A credit the player has focused stays put.
func _show_credit(id: String) -> void:
	if credit_line.focused():
		return
	var credit := MusicCredit.of_track(id) if _found.has(id) else {}
	if credit.is_empty():
		credit = MusicCredit.of_track(_playing)
	credit_line.show_credit(credit)


# A heard song says its name; one still to hear says where to hear it.
class Sleeve extends Button:
	var row: Dictionary
	var playing := false

	func _init(r: Dictionary) -> void:
		row = r
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = ROW
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		clip_text = true
		add_theme_font_override("font", UiFonts.bold())
		add_theme_font_size_override("font_size", UiTokens.BODY)
		set_state(false, false)

	func id() -> String:
		return String(row["id"])

	func set_state(found: bool, is_playing: bool) -> void:
		playing = is_playing
		text = String(row["name"] if found else row["where"])
		accessibility_name = text if found else "Not heard yet"
		accessibility_description = "" if found else text
		PageShell.dress_inset_row(self, playing, UiTokens.GAP_XS, UiTokens.GAP_XXL)
		var words: Color = Palette.AMBER if playing else (Palette.SAND if found else UiTokens.quiet())
		for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			add_theme_color_override(key, UiTokens.TEXT if key != "font_color" and found else words)
		queue_redraw()

	# The record that is on the deck lies on its sleeve.
	func _draw() -> void:
		if not playing:
			return
		var c := Vector2(size.x - 28.0, size.y * 0.5)
		draw_circle(c, 14.0, Color(0.06, 0.07, 0.07))
		draw_arc(c, 10.0, 0.0, TAU, 24, Color(1, 1, 1, 0.2), 1.0)
		draw_circle(c, 5.5, Palette.AMBER)
		draw_circle(c, 2.0, Palette.CHARCOAL)


class Turntable extends Control:
	const RPM := 33.333
	var record := {}
	var turn := 0.0
	var arm := 0.0
	var _plinth_box: StyleBoxTexture

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_record(row: Dictionary) -> void:
		record = row
		queue_redraw()

	func playing() -> bool:
		return not record.is_empty()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if UiTokens.reduced_motion:
			var target_arm := 1.0 if playing() else 0.0
			var changed := not is_equal_approx(arm, target_arm)
			arm = target_arm
			if changed:
				queue_redraw()
			return
		var prev_arm := arm
		var prev_turn := turn
		arm = move_toward(arm, 1.0 if playing() else 0.0, delta * 3.0)
		if playing() and arm >= 1.0:
			turn = fmod(turn + delta * TAU * RPM / 60.0, TAU)
		if not is_equal_approx(arm, prev_arm) or not is_equal_approx(turn, prev_turn):
			queue_redraw()

	func _draw() -> void:
		var s := size
		var plinth := Rect2(Vector2.ZERO, s)
		if _plinth_box == null:
			_plinth_box = PageShell.hand_nine_patch(UiTokens.Hand.KEEPER, UiTokens.GAP_M, UiTokens.GAP_M)
		draw_style_box(_plinth_box, plinth)
		var c := Vector2(s.x * 0.44, s.y * 0.54)
		var r := minf(s.x, s.y) * 0.38
		draw_circle(c, r + 8.0, Palette.CABLE)
		draw_circle(c, r, Color(0.05, 0.055, 0.055))
		for i in 7:
			draw_arc(c, r * (0.92 - i * 0.07), 0.0, TAU, 48, Color(1, 1, 1, 0.06), 1.0)
		if playing():
			draw_arc(c, r * 0.78, turn, turn + 0.7, 12, Color(1, 1, 1, 0.22), 3.0)
			draw_arc(c, r * 0.6, turn + PI, turn + PI + 0.5, 12, Color(1, 1, 1, 0.16), 3.0)
		draw_circle(c, r * 0.34, Palette.AMBER if playing() else Color(Palette.SLATE, 0.5))
		if playing():
			var tick := c + Vector2(cos(turn), sin(turn)) * r * 0.24
			draw_circle(tick, 3.5, Palette.CHARCOAL)
		draw_circle(c, 4.0, Palette.SAND)
		var pivot := Vector2(s.x * 0.88, s.y * 0.16)
		var length := r * 1.3
		var rest := deg_to_rad(95.0)
		var on := rest
		while on < deg_to_rad(170.0) and (pivot + Vector2(cos(on), sin(on)) * length).distance_to(c) > r * 0.8:
			on += deg_to_rad(1.0)
		var angle := lerpf(rest, on, arm)
		var tip := pivot + Vector2(cos(angle), sin(angle)) * length
		draw_circle(pivot, 11.0, Palette.COPPER)
		draw_line(pivot, tip, Palette.SAND, 4.0)
		draw_rect(Rect2(tip - Vector2(7, 5), Vector2(14, 10)), Palette.SAND)
