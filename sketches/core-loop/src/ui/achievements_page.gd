extends VBoxContainer

const Cosmetics := preload("res://src/core/cosmetics.gd")
const Secrets := preload("res://src/core/secrets.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const ShiftBoard := preload("res://src/core/shift_board.gd")
const Palette := preload("res://src/core/palette.gd")
const Achievements := preload("res://src/core/achievements.gd")
const Icons := preload("res://src/ui/icons.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")


# The trophy wall: one mark per achievement and, under it, the words of the one that is chosen.
const COLUMNS := 17
const TILE := 56.0
const MARK := 30.0
const WORDS_WIDTH := 900.0
const WORDS_HEIGHT := 132.0
const HIDDEN_NAME := "???"
const HIDDEN_TEXT := "Keep playing."

var back: Button
var rows := {}

var _grid: GridContainer
var _tally: Label
var _name: Label
var _text: Label
var _note: Label
var _readings := {}
var _first := ""


class Mark extends Control:
	var shape := "ring"
	var ink := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(TILE, TILE)
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(grab_focus)
		PageShell.focus_ring_overlay(self)

	func _draw() -> void:
		draw_texture_rect(Icons.shape(shape), Rect2((size - Vector2(MARK, MARK)) * 0.5, Vector2(MARK, MARK)), false, ink)


func _init() -> void:
	name = "AchievementsPage"
	alignment = BoxContainer.ALIGNMENT_CENTER
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UiTokens.GAP_XL)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tally = UiDraw.label(UiTokens.HEADING, Palette.AMBER, "")
	_tally.name = "Tally"
	add_child(_tally)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 0)
	_grid.add_theme_constant_override("v_separation", 0)
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_grid)
	# As high with one line as with three, so the wall never moves under the mouse.
	var words := VBoxContainer.new()
	words.name = "Words"
	words.custom_minimum_size = Vector2(WORDS_WIDTH, WORDS_HEIGHT)
	words.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", UiTokens.GAP_XS)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(words)
	_name = UiDraw.label(UiTokens.HEADING, UiTokens.TEXT, "")
	_text = UiDraw.label(UiTokens.BODY, Palette.SAND, "")
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note = UiDraw.label(UiTokens.BODY, Palette.AMBER, "")
	for label: Label in [_name, _text, _note]:
		words.add_child(label)
	back = ChoiceButton.new("back", "key_esc", "Back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(back)


func _ready() -> void:
	PageShell.hush_radio_toasts(self)


func refresh(profile, progress, sitting := false) -> void:
	PageShell.clear_children(_grid)
	rows.clear()
	_readings.clear()
	_first = ""
	var earned := 0
	for id: String in Achievements.ids() + Achievements.hard_ids():
		if Secrets.shut_row(id, profile):
			continue
		var read := reading(id, profile, progress)
		_readings[id] = read
		earned += int(read["earned"])
		if _first == "" and not read["earned"]:
			_first = id
		rows[id] = _tile(id, read)
		_grid.add_child(rows[id])
	_lead_to_last()
	# It opens on what to go for next.
	var goal := String((ShiftBoard.rung(ShiftBoard.next_rung(profile, sitting)).get("when", {}) as Dictionary).get("earned", ""))
	if rows.has(goal):
		_first = goal
	elif _first == "" and not rows.is_empty():
		_first = String(rows.keys()[0])
	_tally.text = "%d / %d" % [earned, rows.size()]
	_tell(_first)
	_focus_first.call_deferred()


# Where the last line is shorter than the one over it, down goes to its last mark and not past it to the button.
func _lead_to_last() -> void:
	var marks := _grid.get_children()
	var last: int = marks.size() - 1
	@warning_ignore("integer_division")
	for i in range(maxi(last - COLUMNS + 1, 0), last / COLUMNS * COLUMNS):
		(marks[i] as Control).focus_neighbor_bottom = (marks[i] as Control).get_path_to(marks[last])


func _tile(id: String, read: Dictionary) -> Control:
	var hard: bool = Achievements.row(id).get("need") == "run_tier"
	var earned: bool = read["earned"]
	var mark := Mark.new()
	mark.name = id
	mark.shape = "double_chevron" if hard else ("star" if earned else "ring")
	mark.ink = Palette.AMBER if earned else (Palette.COPPER if hard else Palette.SLATE.lightened(0.32))
	mark.accessibility_name = "%s. %s %s" % [read["name"], read["text"], read["note"]]
	mark.focus_entered.connect(_tell.bind(id))
	return mark


func _tell(id: String) -> void:
	var read: Dictionary = _readings.get(id, {"name": "", "text": "", "note": ""})
	_name.text = read["name"]
	_text.text = read["text"]
	_note.text = read["note"]


# What the page says about the chosen mark.
func said() -> PackedStringArray:
	return PackedStringArray([_name.text, _text.text, _note.text])


# The movement keys walk the wall as the arrow keys do. A also opens and closes the page, and the accept keys start a
# run on the title: none of them may leave the wall while it is being walked.
func _input(event: InputEvent) -> void:
	var held := get_viewport().gui_get_focus_owner()
	if held == null or not is_visible_in_tree() or not is_ancestor_of(held):
		return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		if held == back:
			back.pressed.emit()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	var side: int = {KEY_A: SIDE_LEFT, KEY_D: SIDE_RIGHT, KEY_W: SIDE_TOP, KEY_S: SIDE_BOTTOM}.get(key.physical_keycode, -1)
	if side < 0:
		return
	get_viewport().set_input_as_handled()
	var next := held.find_valid_focus_neighbor(side as Side)
	if next != null:
		next.grab_focus()


func _focus_first() -> void:
	if is_visible_in_tree() and rows.has(_first):
		var mark: Control = rows[_first]
		mark.grab_focus()


static func reading(id: String, profile, progress) -> Dictionary:
	var data := Achievements.row(id)
	var earned: bool = profile != null and profile.earned(id)
	var hidden := bool(data.get("hidden", false)) and not earned
	var out := {"earned": earned, "name": HIDDEN_NAME if hidden else String(data["name"]),
		"text": HIDDEN_TEXT if hidden else String(data["text"]), "note": ""}
	var opens := Achievements.opens_text(id)
	if data.get("need") == "run_tier":
		out["text"] = "Win at rung %d or higher.  •  %s" % [data.min, Cosmetics.row(data.reward.cosmetic).name]
	elif not hidden and opens != "":
		out["text"] += " %s." % opens
	if earned:
		var at: int = progress.earned_at(id) if progress != null else 0
		out["note"] = Time.get_date_string_from_unix_time(at) if at > 0 else "Earned"
	elif not hidden and int(data.get("count", 1)) > 1 and progress != null:
		out["note"] = "%d / %d" % [mini(int(progress.count_of(id)), int(data["count"])), int(data["count"])]
	return out


func list_rect() -> Rect2:
	return _grid.get_global_rect()
