extends "res://src/ui/menu_page.gd"

const Palette := preload("res://src/core/palette.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const MusicCreditLine := preload("res://src/ui/music_credit_line.gd")


const SHELF_COLORS := [Palette.AMBER, Palette.COPPER, Palette.SANDSTONE, Palette.LEDGER]
const DETENTS := ["Idle", "Cruise", "Full tilt"]
const SLEEVE_SIZE := Vector2(232.0, 44.0)
const DECK := 248.0
const CRATE_H := 480.0

signal sleeve_chosen(id: String)

var deck: Turntable
var credit_line: MusicCreditLine

var _note: Label
var _shelves: HBoxContainer
var _detents: Array[Button] = []
var _sleeves := {}
var _found := {}
var _playing := ""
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
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", UiTokens.GAP_XL)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(body)
	var player := VBoxContainer.new()
	player.alignment = BoxContainer.ALIGNMENT_CENTER
	player.add_theme_constant_override("separation", UiTokens.GAP_S)
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(player)
	deck = Turntable.new()
	deck.custom_minimum_size = Vector2(DECK, DECK)
	player.add_child(deck)
	for i in DETENTS.size():
		var detent := ChoiceButton.new("detent_%d" % i, "key_%d" % (i + 1), DETENTS[i])
		detent.toggle_mode = true
		detent.focus_mode = Control.FOCUS_NONE
		detent.pressed.connect(func(): _play_ui("menu_move"))
		player.add_child(detent)
		_detents.append(detent)
	var crate := ScrollContainer.new()
	crate.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	crate.follow_focus = true
	crate.custom_minimum_size = Vector2(0.0, CRATE_H)
	body.add_child(crate)
	_shelves = HBoxContainer.new()
	_shelves.add_theme_constant_override("separation", 12)
	_shelves.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crate.add_child(_shelves)
	for shelf in TuneRows.SHELVES.size():
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 4)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shelves.add_child(column)
		for row in TuneRows.on_shelf(shelf):
			var sleeve := Sleeve.new(row, SHELF_COLORS[shelf])
			sleeve.pressed.connect(_on_sleeve.bind(String(row["id"])))
			sleeve.focus_entered.connect(_on_sleeve_focus.bind(String(row["id"])))
			column.add_child(sleeve)
			_sleeves[row["id"]] = sleeve
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiTokens.GAP_L)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(foot)
	back = ChoiceButton.new("back", "key_esc", "Back")
	back.pressed.connect(func(): _play_ui("menu_back"))
	foot.add_child(back)
	_note = UiDraw.label(UiTokens.BODY, UiTokens.quiet())
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_note)
	credit_line = MusicCreditLine.new()
	foot.add_child(credit_line)


func _ready() -> void:
	PageShell.hush_radio_toasts(self)
	# The two stand at the ends of one row, too far apart for a stick to find the way.
	back.focus_neighbor_right = back.get_path_to(credit_line.link)
	credit_line.link.focus_neighbor_left = credit_line.link.get_path_to(back)


static func reading(profile, playing := "", detent := 2, sitting := false) -> Dictionary:
	var found: Array = []
	var shown: Array = []
	for id in TuneRows.ids():
		var has: bool = profile != null and profile.has_tune(id)
		if has:
			found.append(id)
		if has or not TuneRows.shut(id, profile, sitting):
			shown.append(id)
	return {"found": found, "shown": shown, "playing": playing, "detent": detent}


func refresh(profile, playing := "", detent := 2, sitting := false) -> void:
	var read := reading(profile, playing, detent, sitting)
	_found.clear()
	for id in read["found"]:
		_found[id] = true
	_playing = playing
	for id in _sleeves:
		_sleeves[id].visible = id in read["shown"]
		_sleeves[id].set_state(_found.has(id), id == playing)
	for i in _detents.size():
		_detents[i].set_pressed_no_signal(i == detent)
	deck.set_record(TuneRows.row(playing), SHELF_COLORS[int(TuneRows.row(playing).get("shelf", 0))] if playing != "" else Palette.SLATE)
	var focused := focused_id()
	_show_note(focused if focused != "" else playing)


func focus_first() -> void:
	var first := ""
	for id in TuneRows.ids():
		if _found.has(id):
			first = id
			break
	_suppress_focus_audio = true
	_sleeves[first if first != "" else TuneRows.ids()[0]].grab_focus()
	_suppress_focus_audio = false


func focused_id() -> String:
	var owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for id in _sleeves:
		if _sleeves[id] == owner:
			return id
	return ""


func sleeve(id: String) -> Button:
	return _sleeves.get(id)


func detent_button(i: int) -> Button:
	return _detents[i]


func note_text() -> String:
	return _note.text


func credit_text() -> String:
	return credit_line.shown()


func is_found(id: String) -> bool:
	return _found.has(id)


func _on_sleeve(id: String) -> void:
	_play_ui("menu_confirm" if _found.has(id) else "menu_back")
	sleeve_chosen.emit(id)


func _on_sleeve_focus(id: String) -> void:
	_show_note(id)
	if not _suppress_focus_audio:
		_play_ui("menu_move")


# A blank record says where to hear it. A found one has its name on its sleeve.
func _show_note(id: String) -> void:
	_show_credit(id)
	_note.text = "" if id == "" or _found.has(id) else String(TuneRows.row(id)["where"])


# A found record from a credited pack shows its credit while focused; a credited record on the
# deck keeps it up whatever the focus. A credit the player has focused stays put.
func _show_credit(id: String) -> void:
	if credit_line.focused():
		return
	var credit := MusicCredit.of_track(id) if _found.has(id) else {}
	if credit.is_empty():
		credit = MusicCredit.of_track(_playing)
	credit_line.show_credit(credit)


class Sleeve extends Button:
	var row: Dictionary
	var tint: Color
	var found := false
	var playing := false

	func _init(r: Dictionary, color: Color) -> void:
		row = r
		tint = color
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = SLEEVE_SIZE
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		clip_text = true
		add_theme_font_override("font", UiFonts.bold())
		add_theme_font_size_override("font_size", UiTokens.BODY)
		set_state(false, false)

	func set_state(is_found: bool, is_playing: bool) -> void:
		found = is_found
		playing = is_playing
		text = String(row["name"]) if found else ""
		accessibility_name = text if found else "Not heard yet"
		accessibility_description = "" if found else String(row["where"])
		PageShell.dress_inset_row(self, playing, UiTokens.GAP_XS, 48)
		var words: Color = Palette.AMBER if playing else (Palette.SAND if found else UiTokens.quiet())
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			add_theme_color_override(key, UiTokens.TEXT if key != "font_color" and found else words)
		queue_redraw()

	func _draw() -> void:
		var c := Vector2(28.0, size.y * 0.5)
		var r := size.y * 0.32
		draw_circle(c, r, Color(0.06, 0.07, 0.07) if found else Color(Palette.SLATE, 0.25))
		for g in [0.82, 0.66]:
			draw_arc(c, r * g, 0.0, TAU, 24, Color(1, 1, 1, 0.08), 1.0)
		draw_circle(c, r * 0.4, tint if found else Color(Palette.SLATE, 0.6))
		draw_circle(c, 2.0, Palette.CHARCOAL)


class Turntable extends Control:
	const RPM := 33.333
	var record := {}
	var label_color := Palette.SLATE
	var turn := 0.0
	var arm := 0.0
	var _plinth_box: StyleBoxTexture

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_record(row: Dictionary, color: Color) -> void:
		record = row
		label_color = color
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
		draw_circle(c, r * 0.34, label_color if playing() else Color(Palette.SLATE, 0.5))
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
		draw_rect(Rect2(tip - Vector2(7, 5), Vector2(14, 10)), Palette.AMBER)
		var knob := Vector2(s.x * 0.88, s.y * 0.86)
		draw_circle(knob, 14.0, Palette.CABLE)
		draw_circle(knob, 10.0, Palette.ARC)
