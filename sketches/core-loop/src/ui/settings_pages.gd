extends VBoxContainer

const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Bindings := preload("res://src/core/bindings.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const BuildStamp := preload("res://src/core/build_stamp.gd")
const VolumeRow := preload("res://src/ui/volume_row.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const SettingRow := preload("res://src/ui/setting_row.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const PageShell := preload("res://src/ui/page_shell.gd")


signal back_requested

const VERBS := ["jump", "fire", "harpoon", "winch", "haul", "boost", "select_1", "select_2", "select_3", "ultimate", "active", "interact"]
const SELECT_ROW := "select_"
const FIXED := ["roll", "look"]
# The pad moves with its left stick, so these have a key and no button.
const MOVES := {"move_forward": "cl_forward", "move_left": "cl_left", "move_back": "cl_back", "move_right": "cl_right"}
const FIXED_WORDS := {"roll": "left stick", "look": "mouse, right stick"}
const RESET := "reset_"
const RESET_WORDS := {"display": "Reset display", "look": "Reset look", "sound": "Reset sound", "feel": "Reset feel", "comfort": "Reset comfort"}
const RESET_DONE := "Back to how it came"
# A held direction steps again after the first, then goes on at the second.
const REPEAT_FROM := 0.38
const REPEAT_S := 0.07
const STICK_ON := 0.5
const PAGES := ["display", "controls", "look", "sound", "feel", "comfort"]
const PAGE_WORDS := {"display": "Display", "controls": "Controls", "look": "Look", "sound": "Sound", "feel": "Feel", "comfort": "Comfort"}
const SOUND := [
	{"id": "overall", "bus": "Overall", "words": "Overall volume", "glyph": "overall"},
	{"id": "music", "bus": "Music", "words": "Music", "glyph": "music"},
	{"id": "effects", "bus": "SFX", "words": "Effects", "glyph": "effects"},
]
const MUTE_ROW := "muted"
const SOUND_PLAIN := {"Overall": 1.0, "Music": 0.8, "SFX": 1.0}
const FEEL := [
	{"id": "shake", "comfort": "shake", "words": "Screen shake", "glyph": "shake"},
	{"id": SettingsStore.RUMBLE, "comfort": SettingsStore.RUMBLE, "words": "Controller rumble", "glyph": "rumble"},
	{"id": "hitstop", "comfort": "hitstop", "words": "Pause on hit", "glyph": "hitstop"},
]
const PUNCH_ROW := SettingsStore.PUNCH
const PUNCH_LABELS := {"comic": "Classic", "snap": "Crisp", "overdrive": "Heavy"}
const CARDS_ROW := "ceremony"
const TOGGLE_WORDS := {"fullscreen": "Fullscreen", "quality": "Quality", "reduced_motion": "Less motion",
	"reduce_flashes": "Flashes", "frame_smoothing": "Frame smoothing", "wide_picture": "Wide picture", "vsync": "Vertical sync",
	SettingsStore.COLOUR_HELP: "Colour help"}
# Width is told in degrees from side to side on a 16 to 9 screen, as other games count it.
const PLAIN_VIEW := 65.0
const STEPPED := {
	SettingsStore.VIEW_ADD: {"words": "Field of view", "steps": [-10.0, -5.0, 0.0, 5.0, 10.0, 15.0]},
	SettingsStore.FRAME_LIMIT: {"words": "Frame limit", "steps": [30.0, 60.0, 90.0, 120.0, 144.0, 165.0, 240.0, 0.0]},
	SettingsStore.TEXT_SIZE: {"words": "Text size", "steps": [1.0, 1.1, 1.2, 1.3]},
}
const TRIGGER_VERBS := ["fire", "harpoon"]
const TRIGGER_PULL := 0.6
const LOOK := [
	{"id": SettingsStore.STICK_SENSITIVITY, "words": "Stick speed", "per": 2.6},
	{"id": SettingsStore.INVERT_Y, "words": "Invert stick up and down", "steps": [0.0, 1.0], "per": 0.0},
	{"id": SettingsStore.STICK_DEADZONE, "words": "Dead zone", "steps": [0.1, 0.15, 0.2, 0.25, 0.3], "per": 1.0},
	{"id": SettingsStore.MOUSE_SENSITIVITY, "words": "Mouse speed", "per": 0.0022},
	{"id": SettingsStore.MOUSE_INVERT_Y, "words": "Invert mouse up and down", "steps": [0.0, 1.0], "per": 0.0},
	{"id": SettingsStore.AIM_ASSIST, "words": "Aim assist", "steps": [0.0, 0.25, 0.5, 0.75, 1.0], "per": 1.0},
]
const WIDTH := 620.0
const PAGE_H := 640.0
# What the tabs, Back and the gaps take beside the rows.
const PAGE_ROOM := 150.0
const CAP_W := 150.0
const MOUSE_OK := [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]

static var last_page := 0

var back: Button
var stamp: Label
var rows := {}

var _helper: Label
var _notice: Label
var _scrolls := {}

var _game
var _back_key := "key_esc"
var _order: Array = []
var _page_ids := {}
var _boxes: Dictionary[String, VBoxContainer] = {}
var _tabs := {}
var _page_index := 0
var _capturing := ""
var _taken := ""
var _held := ""
var _held_s := 0.0
var _stick := {}


func _init() -> void:
	name = "SettingsPage"
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(game_ref, back_key := "key_esc") -> void:
	_game = game_ref
	_back_key = back_key
	var strip := HBoxContainer.new()
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", UiTokens.GAP_S)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	for i in PAGES.size():
		var tab := _tab_button(PAGES[i])
		tab.pressed.connect(_tab_pressed.bind(i))
		strip.add_child(tab)
		_tabs[PAGES[i]] = tab
		var box := VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_BEGIN
		box.add_theme_constant_override("separation", UiTokens.GAP_S)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.custom_minimum_size.x = WIDTH
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.follow_focus = true
		scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		scroll.custom_minimum_size.x = WIDTH + UiTokens.GAP_L
		scroll.mouse_filter = Control.MOUSE_FILTER_PASS
		var inset := MarginContainer.new()
		for side in ["left", "right", "top", "bottom"]:
			inset.add_theme_constant_override("margin_" + side, UiTokens.GAP_S)
		inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inset.add_child(box)
		scroll.add_child(inset)
		add_child(scroll)
		_scrolls[PAGES[i]] = scroll
		_boxes[PAGES[i]] = box
		_page_ids[PAGES[i]] = []
	_build_display()
	_build_controls()
	_build_look()
	_build_sound()
	_build_feel()
	_build_comfort()
	_notice = Label.new()
	_notice.add_theme_font_override("font", UiFonts.bold())
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size = Vector2(WIDTH, 0.0)
	_notice.add_theme_font_size_override("font_size", UiTokens.BODY)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.visible = false
	_notice.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_boxes["controls"].add_child(_notice)
	back = ChoiceButton.new("back", _back_key, "Back")
	back.set_hand(UiTokens.Hand.ROGUE)
	back.custom_minimum_size = Vector2(WIDTH, UiTokens.TARGET)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rows["back"] = back
	add_child(back)
	back.pressed.connect(press.bind("back"))
	stamp = Label.new()
	stamp.visible = false
	stamp.text = BuildStamp.label()
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stamp.add_theme_font_size_override("font_size", UiTokens.CAPTION)
	stamp.add_theme_color_override("font_color", UiTokens.quiet())
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stamp)
	refresh()


func _ready() -> void:
	PageShell.hush_radio_toasts(self)


func _build_display() -> void:
	for id in ["fullscreen", "quality", SettingsStore.VIEW_ADD, SettingsStore.VSYNC, SettingsStore.FRAME_LIMIT, "frame_smoothing", "wide_picture"]:
		_add_helped(id, "display")
	_helper = Label.new()
	_helper.add_theme_font_override("font", UiFonts.bold())
	_helper.custom_minimum_size = Vector2(WIDTH, 0.0)
	_helper.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_helper.add_theme_font_size_override("font_size", UiTokens.BODY)
	_helper.add_theme_color_override("font_color", UiTokens.TEXT)
	_helper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_helper.visible = false
	_boxes["display"].add_child(_helper)
	_add_plain(RESET + "display", "display")


func _build_comfort() -> void:
	for id: String in [SettingsStore.TEXT_SIZE, SettingsStore.COLOUR_HELP, "reduced_motion", "reduce_flashes"]:
		_add_helped(id, "comfort")
	_add_plain(RESET + "comfort", "comfort")


func _add_helped(id: String, page: String) -> void:
	_add_plain(id, page)
	if SettingsStore.HELPERS.has(id):
		rows[id].focus_entered.connect(_show_helper.bind(String(SettingsStore.HELPERS[id])))
		rows[id].focus_exited.connect(_show_helper.bind(""))


func _show_helper(words: String) -> void:
	_helper.text = words
	_helper.visible = words != ""
	if words != "":
		_place_under(_helper, focused_id())


func helper_text() -> String:
	return _helper.text


func notice_text() -> String:
	return _notice.text if _notice.visible else ""


func _build_moves() -> void:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 0)
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boxes["controls"].add_child(group)
	var words := HBoxContainer.new()
	words.add_theme_constant_override("separation", UiTokens.GAP_S)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.add_child(words)
	var caps := HBoxContainer.new()
	caps.add_theme_constant_override("separation", UiTokens.GAP_S)
	caps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.add_child(caps)
	for id: String in MOVES:
		var name_label := _name_label(_caption(id), 0.0)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_child(name_label)
		_seat_bind(id, caps, 0.0)


func _seat_bind(id: String, pair: HBoxContainer, width: float) -> void:
	var button := _bind_button(id)
	button.custom_minimum_size = Vector2(width, UiTokens.TARGET)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows[id] = button
	_page_ids["controls"].append(id)
	pair.add_child(button)


func _name_label(words: String, width: float) -> Label:
	var name_label := Label.new()
	name_label.text = words
	name_label.custom_minimum_size = Vector2(width, SettingRow.LABEL_H)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	name_label.add_theme_font_override("font", UiFonts.bold())
	name_label.add_theme_font_size_override("font_size", UiTokens.BODY)
	name_label.add_theme_color_override("font_color", UiTokens.TEXT)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return name_label


func _build_controls() -> void:
	_build_moves()
	for verb in VERBS:
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation", 0)
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boxes["controls"].add_child(group)
		group.add_child(_name_label(_caption(verb), WIDTH))
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", UiTokens.GAP_S)
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		group.add_child(pair)
		for id in [verb, "pad_" + verb]:
			_seat_bind(id, pair, CAP_W)
	_add_plain("reset", "controls")
	for verb in FIXED:
		_add_fixed(verb)


func _build_look() -> void:
	for spec: Dictionary in LOOK:
		_add_plain(String(spec["id"]), "look")
	_add_plain(RESET + "look", "look")


func _build_sound() -> void:
	for spec: Dictionary in SOUND:
		var row := VolumeRow.new(spec["bus"], spec["words"], spec["glyph"], WIDTH)
		row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		row.stack(SettingRow.LABEL_H)
		row.changed.connect(_on_feel.bind(spec))
		rows[spec["id"]] = row
		_page_ids["sound"].append(spec["id"])
		_boxes["sound"].add_child(row)
	_add_plain(MUTE_ROW, "sound")
	_add_plain(RESET + "sound", "sound")


func _build_feel() -> void:
	for spec: Dictionary in FEEL:
		var row := VolumeRow.new(spec["comfort"], spec["words"], spec["glyph"], WIDTH)
		row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		row.stack(SettingRow.LABEL_H)
		row.changed.connect(_on_feel.bind(spec))
		rows[spec["id"]] = row
		_page_ids["feel"].append(spec["id"])
		_boxes["feel"].add_child(row)
	_add_plain(PUNCH_ROW, "feel")
	_add_plain(CARDS_ROW, "feel")
	_add_plain(RESET + "feel", "feel")


static func apply_saved(game) -> void:
	var store: SettingsStore = game.settings_store()
	store.load_saved()
	for bus in store.volumes:
		_set_bus(game, bus, store.volumes[bus])
	for id in store.comfort:
		if id == MUTE_ROW:
			_set_muted(game, float(store.comfort[id]) >= 0.5)
		else:
			_set_comfort(game, id, store.comfort[id])
	_set_comfort(game, SettingsStore.RUMBLE, store.rumble_level())


static func _set_muted(game: Variant, on: bool) -> void:
	var audio: Variant = game.audio()
	if audio != null and audio.has_method("set_muted"):
		audio.set_muted(on)


static func _set_bus(game, bus: String, level: float) -> void:
	var audio = game.audio()
	if audio != null and audio.has_method("set_volume"):
		audio.set_volume(bus, level)


static func _juice(game) -> Variant:
	var presentation = game.presentation
	return presentation.get("juice") if presentation != null else null


static func _set_comfort(game, id: String, level: float) -> void:
	var juice = _juice(game)
	if juice != null and juice.has_method("set_comfort"):
		juice.set_comfort(id, level)


func _on_feel(level: float, spec: Dictionary) -> void:
	if spec.has("bus"):
		_set_bus(_game, spec["bus"], level)
		_store().set_volume(spec["bus"], level)
	else:
		if spec["comfort"] == SettingsStore.SHAKE and not _store().comfort.has(SettingsStore.RUMBLE):
			# From here on the two go their own ways, also after a restart.
			_store().set_comfort(SettingsStore.RUMBLE, _store().rumble_level())
		_set_comfort(_game, spec["comfort"], level)
		_store().set_comfort(spec["comfort"], level)
		var juice: Object = _juice(_game)
		if spec["comfort"] == SettingsStore.RUMBLE and juice != null:
			juice.call("try_rumble")
			return
	var audio = _game.audio()
	if audio != null and audio.has_method("play"):
		audio.play("flow_changed", 0.0, Harmony.ratio(Harmony.pentatonic_step(int(level * 8.0))), "UI")


func _show_sound() -> void:
	var audio = _game.audio()
	for spec: Dictionary in SOUND:
		var level := float(_store().volumes.get(spec["bus"], 1.0))
		if audio != null:
			if spec["bus"] == "Overall" and "master_volume" in audio:
				level = float(audio.master_volume)
			elif "volumes" in audio:
				level = float(audio.volumes.get(spec["bus"], level))
		rows[spec["id"]].show_level(level)
	var is_muted := float(_store().comfort.get(MUTE_ROW, 0.0)) >= 0.5
	if audio != null and "muted" in audio:
		is_muted = bool(audio.muted)
	_row(MUTE_ROW).show_row("Mute", "On" if is_muted else "Off", SettingRow.ON if is_muted else SettingRow.OFF)


func _show_feel() -> void:
	_show_sound()
	var juice = _juice(_game)
	for spec: Dictionary in FEEL:
		var level: float = _store().rumble_level() if spec["comfort"] == SettingsStore.RUMBLE else _store().comfort.get(spec["comfort"], 1.0)
		if juice != null and juice.has_method("comfort"):
			level = juice.comfort(spec["comfort"])
		rows[spec["id"]].show_level(level)
	var punch_level: float = _store().punch_level()
	if juice != null and juice.has_method("comfort"):
		punch_level = juice.comfort(PUNCH_ROW)
	var mode := SettingsStore.punch_mode_of(punch_level)
	_row(PUNCH_ROW).show_row("Hit punch", String(PUNCH_LABELS.get(mode, PUNCH_LABELS["snap"])))
	var ceremony = _game.presentation.get("ceremony") if _game.presentation != null else null
	_row(CARDS_ROW).show_row("Reward cards", "short" if ceremony != null and ceremony.short else "full")


func _step_punch(direction: int, around: bool) -> void:
	var steps := SettingsStore.PUNCH_LEVELS
	var level: float = _store().punch_level()
	var at := 0
	for i in steps.size():
		if absf(float(steps[i]) - level) < absf(float(steps[at]) - level):
			at = i
	at = posmod(at + direction, steps.size()) if around else clampi(at + direction, 0, steps.size() - 1)
	var next_level := float(steps[at])
	_set_comfort(_game, PUNCH_ROW, next_level)
	_store().set_comfort(PUNCH_ROW, next_level)
	var audio = _game.audio()
	if audio != null and audio.has_method("play"):
		audio.play("flow_changed", 0.0, Harmony.ratio(Harmony.pentatonic_step(int(next_level * 8.0))), "UI")
	_show_feel()


func _toggle_cards() -> void:
	var ceremony = _game.presentation.get("ceremony") if _game.presentation != null else null
	if ceremony != null:
		ceremony.short = not ceremony.short
		_store().set_comfort(ceremony.SETTING, 0.0 if ceremony.short else 1.0)
	_show_feel()


func _tab_button(page: String) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.text = PAGE_WORDS[page]
	button.add_theme_font_override("font", UiFonts.bold())
	button.add_theme_font_size_override("font_size", UiTokens.BODY)
	PageShell.dress_hand_button(button, UiTokens.Hand.ROGUE, 40 + page.hash(), UiTokens.HANDS[UiTokens.Hand.ROGUE].edge, UiTokens.GAP_XS, 2.0, UiTokens.GAP_L, UiTokens.GAP_L)
	button.custom_minimum_size = Vector2((WIDTH - float(UiTokens.GAP_S) * float(PAGES.size() - 1)) / float(PAGES.size()), UiTokens.TARGET)
	return button


func _store() -> SettingsStore:
	return _game.settings_store()


func _row(id: String) -> SettingRow:
	return rows[id]


func row(id: String) -> Control:
	return rows.get(id)


func capturing() -> bool:
	return _capturing != ""


func current_page() -> String:
	return PAGES[_page_index]


func page_ids() -> Array:
	return _order.duplicate()


func show_page(index: int) -> void:
	_clear_notice()
	_capture_end()
	_helper.text = ""
	_helper.visible = false
	_page_index = posmod(index, PAGES.size())
	last_page = _page_index
	for i in PAGES.size():
		var id: String = PAGES[i]
		_boxes[id].visible = i == _page_index
		_scrolls[id].visible = i == _page_index
	PageShell.sync_tabs(_tabs, PAGES[_page_index])
	_order = _page_ids[PAGES[_page_index]].duplicate()
	_order.append("back")
	_hold_height()


func _hold_height() -> void:
	var tallest := 0.0
	for id in PAGES:
		var box: VBoxContainer = _boxes[id]
		var shown := box.visible
		box.visible = true
		tallest = maxf(tallest, box.get_combined_minimum_size().y + UiTokens.GAP_S * 2)
		box.visible = shown
	for id in PAGES:
		_scrolls[id].custom_minimum_size.y = minf(tallest, minf(PAGE_H, _screen_h() - PAGE_ROOM))


func _screen_h() -> float:
	return get_viewport_rect().size.y if is_inside_tree() else 900.0


func focused_id() -> String:
	for id in _order:
		if rows[id].has_focus():
			return id
	return ""


func focus(id: String) -> void:
	if not is_visible_in_tree():
		return
	if not id in _order:
		id = _order[0]
	rows[id].grab_focus()


func focus_first() -> void:
	focus(_order[0])


func _tab_pressed(index: int) -> void:
	show_page(index)
	focus_first()


static func action_of(row: String) -> String:
	var bare := row_of(row)
	if MOVES.has(bare):
		return MOVES[bare]
	var n := _select_number(bare)
	if n > 0:
		return String(Bindings.SELECT_ACTIONS[n - 1])
	return String(Bindings.VERBS[bare]["actions"].keys()[0])


static func row_of(id: String) -> String:
	return id.trim_prefix("pad_")


static func verb_of(id: String) -> String:
	var bare := row_of(id)
	if MOVES.has(bare):
		return "roll"
	return "select" if _select_number(bare) > 0 else bare


static func _select_number(row: String) -> int:
	if not row.begins_with(SELECT_ROW):
		return 0
	var n := row.substr(SELECT_ROW.length()).to_int()
	return n if n >= 1 and n <= Bindings.SELECT_ACTIONS.size() else 0


static func pad_cap(button: int) -> String:
	return String(Glyphs.PAD_BUTTONS.get(button, ""))


func glyph_of(verb: String) -> String:
	for event in InputMap.action_get_events(action_of(verb)):
		if event is InputEventKey:
			return "key_" + OS.get_keycode_string(event.physical_keycode).to_lower().replace(" ", "")
		if event is InputEventMouseButton:
			match event.button_index:
				MOUSE_BUTTON_LEFT:
					return "key_lmb"
				MOUSE_BUTTON_RIGHT:
					return "key_rmb"
			return "key_m%d" % event.button_index
	var n := _select_number(row_of(verb))
	return "key_%d" % n if n > 0 else Bindings.glyph(verb_of(verb))


func pad_glyph_of(verb: String) -> String:
	var saved := []
	for event in _store().binding_events(action_of(verb)):
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			saved.append(event)
	if not saved.is_empty():
		var last: InputEvent = saved[-1]
		if last is InputEventJoypadButton:
			return pad_cap(last.button_index) if pad_cap(last.button_index) != "" else "pad_a"
		return String(Glyphs.PAD_TRIGGERS.get(last.axis, "pad_rt"))
	for event in InputMap.action_get_events(action_of(verb)):
		if event is InputEventJoypadButton:
			return pad_cap(event.button_index)
	var record: Dictionary = Bindings.VERBS[verb_of(verb)]["actions"][action_of(verb)]
	if record.has("pad"):
		return String(Glyphs.PAD_BUTTONS.get(record["pad"], "pad_a"))
	if record.has("axis"):
		return String(Glyphs.PAD_TRIGGERS.get(record["axis"][0], "pad_rt"))
	return "pad_a"


func refresh() -> void:
	_capturing = ""
	_taken = ""
	stamp.visible = _game.dev
	stamp.text = BuildStamp.label() + (" · sitting" if _game.tuning != null and _game.tuning.sitting() else "")
	var store = _store()
	_show_toggle("fullscreen", store.fullscreen())
	_show_quality(store.quality() == 1)
	_show_toggle("reduced_motion", store.reduced_motion())
	_show_flashes()
	_show_toggle(SettingsStore.VSYNC, store.shown(SettingsStore.VSYNC) >= 0.5)
	_show_toggle(SettingsStore.COLOUR_HELP, store.shown(SettingsStore.COLOUR_HELP) >= 0.5)
	for id: String in STEPPED:
		_show_stepped(id)
	_show_toggle("frame_smoothing", store.frame_smoothing())
	_show_toggle("wide_picture", store.wide_picture())
	for id: String in MOVES:
		_rebuild(id)
	for verb in VERBS:
		_rebuild(verb)
		_rebuild("pad_" + verb)
	for spec: Dictionary in LOOK:
		_show_look(spec)
	_show_feel()
	show_page(last_page)


func _add_plain(id: String, page: String) -> void:
	var button := SettingRow.new(id, "", "Reset keys" if id == "reset" else String(RESET_WORDS.get(id.trim_prefix(RESET), id.capitalize())))
	button.set_hand(UiTokens.Hand.ROGUE)
	button.custom_minimum_size = Vector2(WIDTH, UiTokens.TARGET)
	if not id.begins_with("reset"):
		button.stack()
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(press.bind(id))
	rows[id] = button
	_page_ids[page].append(id)
	_boxes[page].add_child(button)


func _bind_button(id: String) -> Button:
	var row := row_of(id)
	var glyph := pad_glyph_of(row) if id.begins_with("pad_") else glyph_of(row)
	var button := ChoiceButton.new(id, glyph, "")
	button.about_key = true
	button.set_hand(UiTokens.Hand.ROGUE)
	button.accessibility_name = "%s, %s %s" % [_caption(id), "pad" if id.begins_with("pad_") else "key", Keycap.label(glyph)]
	button.pressed.connect(press.bind(id))
	return button


func _add_fixed(verb: String) -> void:
	var button := SettingRow.new(verb, "", "")
	button.set_hand(UiTokens.Hand.ROGUE)
	button.show_row(Bindings.display_name(verb), FIXED_WORDS[verb])
	button.disabled = true
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows[verb] = button
	button.custom_minimum_size = Vector2(WIDTH, UiTokens.TARGET)
	button.stack()
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boxes["controls"].add_child(button)


func _rebuild(id: String) -> void:
	var old: Button = rows[id]
	var had_focus := old.has_focus()
	var parent := old.get_parent()
	var fresh := _bind_button(id)
	fresh.custom_minimum_size = old.custom_minimum_size
	fresh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(fresh)
	parent.move_child(fresh, old.get_index())
	parent.remove_child(old)
	old.queue_free()
	rows[id] = fresh
	if had_focus:
		focus(id)


# A speed goes from a tenth to three times the usual, finely below twice it.
static func look_steps(spec: Dictionary) -> Array:
	if spec.has("steps"):
		return spec["steps"]
	var percent := range(10, 200, 5) + range(200, 301, 10)
	return percent.map(func(share: int) -> float: return float(spec["per"]) * share / 100.0)


func _look_spec(id: String) -> Dictionary:
	for spec: Dictionary in LOOK:
		if spec["id"] == id:
			return spec
	return {}


func _show_toggle(id: String, on: bool) -> void:
	_row(id).show_row(TOGGLE_WORDS[id], "", SettingRow.ON if on else SettingRow.OFF)


func _show_quality(low: bool) -> void:
	_row("quality").show_row(TOGGLE_WORDS["quality"], "low" if low else "high")


func _show_flashes() -> void:
	_row("reduce_flashes").show_row(TOGGLE_WORDS["reduce_flashes"], SettingsStore.FLASHES[_store().flash_step()])


func _step_flashes(direction: int, around: bool) -> void:
	var step := _stepped(_store().flash_step(), direction, SettingsStore.FLASHES.size(), around)
	_store().set_comfort(SettingsStore.REDUCE_FLASHES, SettingsStore.FLASH_LEVELS[step])
	_game.set_reduce_flashes(step > 0, step == 1)
	_show_flashes()


static func _stepped(at: int, direction: int, count: int, around: bool) -> int:
	return posmod(at + direction, count) if around else clampi(at + direction, 0, count - 1)


static func _nearest(steps: Array, value: float) -> int:
	var at := 0
	for i in steps.size():
		if absf(float(steps[i]) - value) < absf(float(steps[at]) - value):
			at = i
	return at


static func wide_degrees(add: float) -> int:
	return roundi(rad_to_deg(2.0 * atan(tan(deg_to_rad(PLAIN_VIEW + add) * 0.5) * 16.0 / 9.0)))


func _show_stepped(id: String) -> void:
	var value: float = _store().shown(id)
	var words := "%d°" % wide_degrees(value)
	if id == SettingsStore.FRAME_LIMIT:
		words = "none" if value <= 0.0 else "%d a second" % int(value)
	elif id == SettingsStore.TEXT_SIZE:
		words = "%d%%" % roundi(value * 100.0)
	_row(id).show_row(STEPPED[id].words, words)


func _step_display(id: String, direction: int, around: bool) -> void:
	var steps: Array = STEPPED[id].steps
	var value: float = _store().shown(id)
	_store().set_display(id, steps[_stepped(_nearest(steps, value), direction, steps.size(), around)])
	if id == SettingsStore.TEXT_SIZE:
		_hold_height()
	_show_stepped(id)


# One page back to how the game came. The game hears it from the store and shows it at once. The keys have their own.
func reset_page(page: String) -> void:
	var store := _store()
	match page:
		"display":
			store.forget([SettingsStore.FULLSCREEN, SettingsStore.QUALITY, SettingsStore.FRAME_SMOOTHING, SettingsStore.WIDE_PICTURE], [], [],
				[SettingsStore.VIEW_ADD, SettingsStore.VSYNC, SettingsStore.FRAME_LIMIT])
		"comfort":
			store.forget([SettingsStore.REDUCED_MOTION, SettingsStore.REDUCE_FLASHES], [], [], [SettingsStore.TEXT_SIZE, SettingsStore.COLOUR_HELP])
		"look":
			store.forget([], SettingsStore.LOOK_DEFAULTS.keys(), [])
		"sound":
			store.forget([MUTE_ROW], [], SOUND.map(func(spec: Dictionary) -> String: return spec["bus"]))
			for spec: Dictionary in SOUND:
				_set_bus(_game, spec["bus"], SOUND_PLAIN[spec["bus"]])
			_set_muted(_game, false)
		"feel":
			store.forget([SettingsStore.SHAKE, SettingsStore.RUMBLE, "hitstop", SettingsStore.PUNCH, CARDS_ROW], [], [])
			for spec: Dictionary in FEEL:
				_set_comfort(_game, spec["comfort"], 1.0)
			_set_comfort(_game, PUNCH_ROW, SettingsStore.PUNCH_DEFAULT)
			var ceremony: Variant = _game.presentation.get("ceremony") if _game.presentation != null else null
			if ceremony != null:
				ceremony.short = false
	refresh()
	_say(RESET + page, RESET_DONE, false)


func read(id: String) -> Dictionary:
	var node = rows.get(id)
	if node is SettingRow:
		return node.data()
	if node is VolumeRow:
		return {"label": node.words, "value": "%d" % node.steps_filled(), "pip": SettingRow.NONE}
	return {"label": "", "value": "", "pip": SettingRow.NONE}


func _show_look(spec: Dictionary) -> void:
	var value := float(_store().look.get(spec["id"], SettingsStore.LOOK_DEFAULTS[spec["id"]]))
	if float(spec["per"]) <= 0.0:
		_row(spec["id"]).show_row(spec["words"], "", SettingRow.ON if value >= 0.5 else SettingRow.OFF)
	else:
		_row(spec["id"]).show_row(spec["words"], "%d%%" % roundi(value / float(spec["per"]) * 100.0))


func _step_look(id: String, direction: int, around: bool) -> void:
	var spec := _look_spec(id)
	var steps := look_steps(spec)
	var value := float(_store().look.get(id, SettingsStore.LOOK_DEFAULTS[id]))
	_store().set_look(id, steps[_stepped(_nearest(steps, value), direction, steps.size(), around)])
	_game.apply_look()
	_show_look(spec)


func press(id: String) -> void:
	_clear_notice()
	if _capturing != "":
		return
	var lower: bool = rows.get(id) is SettingRow and _row(id).take_lower()
	match id:
		"fullscreen":
			var on: bool = not _store().fullscreen()
			_store().set_comfort(SettingsStore.FULLSCREEN, 1.0 if on else 0.0)
			_game.set_fullscreen(on)
			_show_toggle("fullscreen", on)
		"quality":
			var level: int = 1 - _store().quality()
			_store().set_comfort(SettingsStore.QUALITY, float(level))
			_game.set_quality(level)
			_show_quality(level == 1)
		"reduced_motion":
			var calm: bool = not _store().reduced_motion()
			_store().set_comfort(SettingsStore.REDUCED_MOTION, 1.0 if calm else 0.0)
			_game.set_reduced_motion(calm)
			_show_toggle("reduced_motion", calm)
		"reduce_flashes":
			_step_flashes(-1 if lower else 1, not lower)
		SettingsStore.VSYNC:
			var wait: bool = _store().shown(SettingsStore.VSYNC) < 0.5
			_store().set_display(SettingsStore.VSYNC, 1.0 if wait else 0.0)
			_show_toggle(SettingsStore.VSYNC, wait)
		SettingsStore.COLOUR_HELP:
			var apart: bool = _store().shown(SettingsStore.COLOUR_HELP) < 0.5
			_store().set_display(SettingsStore.COLOUR_HELP, 1.0 if apart else 0.0)
			_show_toggle(SettingsStore.COLOUR_HELP, apart)
		SettingsStore.VIEW_ADD, SettingsStore.FRAME_LIMIT, SettingsStore.TEXT_SIZE:
			_step_display(id, -1 if lower else 1, not lower)
		"frame_smoothing":
			var smooth: bool = not _store().frame_smoothing()
			_store().set_comfort(SettingsStore.FRAME_SMOOTHING, 1.0 if smooth else 0.0)
			_game.set_frame_smoothing(smooth)
			_show_toggle("frame_smoothing", smooth)
		"wide_picture":
			var wide: bool = not _store().wide_picture()
			_store().set_comfort(SettingsStore.WIDE_PICTURE, 1.0 if wide else 0.0)
			_game.set_wide_picture(wide)
			_show_toggle("wide_picture", wide)
		"reset":
			_game.reset_bindings()
			refresh()
		MUTE_ROW:
			var audio = _game.audio()
			var was_muted := float(_store().comfort.get(MUTE_ROW, 0.0)) >= 0.5
			if audio != null and "muted" in audio:
				was_muted = bool(audio.muted)
			var next_muted := not was_muted
			_store().set_comfort(MUTE_ROW, 1.0 if next_muted else 0.0)
			_set_muted(_game, next_muted)
			_show_sound()
		PUNCH_ROW:
			_step_punch(-1 if lower else 1, not lower)
		CARDS_ROW:
			_toggle_cards()
		"back":
			back_requested.emit()
			return
		_:
			if not _look_spec(id).is_empty():
				_step_look(id, -1 if lower else 1, not lower)
			elif id.begins_with(RESET):
				reset_page(id.trim_prefix(RESET))
			elif row_of(id) in VERBS or MOVES.has(id):
				_capturing = id
				rows[id].set_waiting(true)
				_say(id, _ask_words(id), false)
	focus(id)


func _caption(id: String) -> String:
	return Bindings.display_name(MOVES.get(row_of(id), row_of(id)))


func _clear_notice() -> void:
	if _taken != "":
		var id := _taken
		_taken = ""
		rows[id].text = ""
		rows[id].set_alert(false)
	_notice.visible = false


func _capture_end() -> void:
	if _capturing != "":
		rows[_capturing].text = ""
		rows[_capturing].set_waiting(false)
		_capturing = ""
		_notice.visible = false


func _ask_words(id: String) -> String:
	if id.begins_with("pad_"):
		return "Press a pad button for %s." % _caption(id)
	return "Press a key or mouse button for %s." % _caption(id)


func _say(id: String, words: String, refused: bool) -> void:
	_notice.text = words
	_notice.add_theme_color_override("font_color", UiTokens.ALERT if refused else UiTokens.TEXT)
	_notice.visible = true
	_place_under(_notice, id)


func _place_under(line: Label, id: String) -> void:
	var node: Node = rows.get(id)
	if node == null:
		return
	var box: Node = null
	for page in PAGES:
		if _boxes[page].is_ancestor_of(node):
			box = _boxes[page]
	if box == null:
		return
	while node.get_parent() != box:
		node = node.get_parent()
	if line.get_parent() != null:
		line.get_parent().remove_child(line)
	box.add_child(line)
	box.move_child(line, node.get_index() + 1)
	_scroll_to.call_deferred(line, box)


func _scroll_to(line, box) -> void:
	if not is_instance_valid(line) or not is_instance_valid(box):
		return
	if line is Control and line.is_inside_tree() and line.visible:
		for page in PAGES:
			if _boxes[page] == box:
				_scrolls[page].ensure_control_visible(line)


func _holder_words(row: String, event: InputEvent) -> String:
	var own := action_of(row)
	for action in Bindings.actions():
		if action == own:
			continue
		for held in InputMap.action_get_events(action):
			if (event is InputEventKey and held is InputEventKey and held.physical_keycode == event.physical_keycode) \
					or (event is InputEventMouseButton and held is InputEventMouseButton and held.button_index == event.button_index) \
					or (event is InputEventJoypadButton and held is InputEventJoypadButton and held.button_index == event.button_index):
				return _action_words(action)
	return ""


func _action_words(action: String) -> String:
	for verb in VERBS:
		if action_of(verb) == action:
			return _caption(verb)
	return Bindings.display_name(action)


func handle(event: InputEvent) -> bool:
	if _capturing != "":
		return _capture(event)
	if event is InputEventKey:
		if not event.pressed:
			return false
		var code: int = event.physical_keycode
		if code == KEY_W or code == KEY_UP:
			_move(-1)
		elif code == KEY_S or code == KEY_DOWN:
			_move(1)
		elif code == KEY_A or code == KEY_LEFT:
			_nudge(-1)
		elif code == KEY_D or code == KEY_RIGHT:
			_nudge(1)
		elif event.echo:
			pass
		elif code == KEY_Q:
			_tab_pressed(_page_index - 1)
		elif code == KEY_E:
			_tab_pressed(_page_index + 1)
		elif code == KEY_ESCAPE:
			_clear_notice()
			back_requested.emit()
		elif code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE:
			_accept()
		return true
	if event is InputEventJoypadMotion:
		return _stick_moved(event)
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_tab_pressed(_page_index - 1)
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			_tab_pressed(_page_index + 1)
		elif _direction_of(event) != "":
			_hold(_direction_of(event))
		elif event.is_action_pressed("ui_accept"):
			_accept()
		elif event.is_action_pressed("ui_cancel"):
			_clear_notice()
			back_requested.emit()
		return true
	return false


func _capture(event: InputEvent) -> bool:
	var id := _capturing
	var pad_row := id.begins_with("pad_")
	if event is InputEventKey:
		if event.pressed and not event.echo:
			if event.physical_keycode == KEY_ESCAPE:
				_cancel()
			elif not pad_row:
				var key := InputEventKey.new()
				key.physical_keycode = event.physical_keycode
				_commit(id, key)
		return true
	if event is InputEventMouseButton:
		if event.pressed and not pad_row and event.button_index in MOUSE_OK:
			var click := InputEventMouseButton.new()
			click.button_index = event.button_index
			_commit(id, click)
			return true
		return event.pressed
	if event is InputEventJoypadButton:
		if event.pressed:
			if event.button_index == JOY_BUTTON_B:
				_cancel()
			elif pad_row and pad_cap(event.button_index) != "":
				var pad := InputEventJoypadButton.new()
				pad.button_index = event.button_index
				_commit(id, pad)
		return true
	if event is InputEventJoypadMotion:
		if pad_row and verb_of(id) in TRIGGER_VERBS and event.axis in Bindings.TRIGGER_AXES and event.axis_value >= TRIGGER_PULL:
			var trigger := InputEventJoypadMotion.new()
			trigger.axis = event.axis
			trigger.axis_value = 1.0
			_commit(id, trigger)
			return true
	return false


func _cancel() -> void:
	_capture_end()


func _held_elsewhere(row: String, event: InputEvent) -> bool:
	return _holder_words(row, event) != ""


func _commit(id: String, event: InputEvent) -> void:
	_capturing = ""
	var verb := verb_of(id)
	_free_arrow(id, event)
	if _held_elsewhere(row_of(id), event):
		_taken = id
		rows[id].refuse()
		var holder := _holder_words(row_of(id), event)
		var kind := "key" if event is InputEventKey else "button"
		var line := "%s uses that %s. Press the cap again for another" % [holder, kind]
		if (VERBS + MOVES.keys()).any(func(other): return _caption(other) == holder):
			line += ", or move %s first" % holder
		_say(id, line + ".", true)
		return
	var action := action_of(row_of(id))
	if event is InputEventJoypadMotion:
		_hand_over_trigger(verb, event.axis)
	_store().merge_binding(action, [event] + _arrow_beside(id, event))
	_game.apply_binding(action, _store().binding_events(action))
	_notice.visible = false
	_rebuild(id)


# The arrow key a direction holds beside its own, as long as nothing else took it.
func _arrow_beside(id: String, event: InputEvent) -> Array:
	if not MOVES.has(id):
		return []
	var arrow := InputEventKey.new()
	arrow.physical_keycode = Bindings.VERBS["roll"]["actions"][MOVES[id]]["keys"][1]
	return [] if arrow.is_match(event) or _held_elsewhere(id, arrow) else [arrow]


# That arrow is a spare: it goes to whoever asks for it.
func _free_arrow(id: String, event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var wanted := (event as InputEventKey).physical_keycode
	for move: String in MOVES:
		var held := InputMap.action_get_events(MOVES[move]).filter(func(one: InputEvent) -> bool: return one is InputEventKey)
		if move == id or held.size() < 2:
			continue
		var own: InputEventKey = held[0]
		if own.physical_keycode == wanted:
			continue
		if held.any(func(one: InputEventKey) -> bool: return one.physical_keycode == wanted):
			_keep_binding(MOVES[move], own)


func _keep_binding(action: String, event: InputEvent) -> void:
	_store().merge_binding(action, [event])
	_game.apply_binding(action, [event])


func _trigger_axis(action: String) -> int:
	for held in InputMap.action_get_events(action):
		if held is InputEventJoypadMotion and held.axis in Bindings.TRIGGER_AXES:
			return held.axis
	return -1


func _hand_over_trigger(verb: String, axis: int) -> void:
	var leaving := _trigger_axis(action_of(verb))
	for other in TRIGGER_VERBS:
		var other_action := action_of(other)
		if other == verb or leaving == -1 or _trigger_axis(other_action) != axis:
			continue
		var moved := InputEventJoypadMotion.new()
		moved.axis = leaving as JoyAxis
		moved.axis_value = 1.0
		_keep_binding(other_action, moved)
		_rebuild("pad_" + other)


func _move(direction: int) -> void:
	var index := _order.find(focused_id())
	index = 0 if index < 0 else posmod(index + direction, _order.size())
	rows[_order[index]].grab_focus()


const DIRECTIONS := ["ui_up", "ui_down", "ui_left", "ui_right"]


static func _direction_of(event: InputEvent) -> String:
	for action: String in DIRECTIONS:
		if event.is_action_pressed(action, true):
			return action
	return ""


# A stick sends many events on its way out: only the first one past the middle is a push.
func _stick_moved(event: InputEventJoypadMotion) -> bool:
	var action := _direction_of(event)
	if action == "" and absf(event.axis_value) >= STICK_ON:
		return false
	var was: String = _stick.get(event.axis, "")
	_stick[event.axis] = action
	if action == "":
		return false
	if action != was:
		_hold(action)
	return true


func _hold(action: String) -> void:
	_held = action
	_held_s = -REPEAT_FROM
	_go(action)


func _go(action: String) -> void:
	match action:
		"ui_up":
			_move(-1)
		"ui_down":
			_move(1)
		"ui_left":
			_nudge(-1)
		"ui_right":
			_nudge(1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_stick.clear()


# The pad has no key repeat of its own.
func _process(delta: float) -> void:
	if _held == "":
		return
	if _capturing != "" or not is_visible_in_tree() or not Input.is_action_pressed(_held):
		_held = ""
		return
	_held_s += delta
	while _held_s >= REPEAT_S:
		_held_s -= REPEAT_S
		_go(_held)


func _nudge(direction: int) -> void:
	var id := focused_id()
	if id == PUNCH_ROW:
		_step_punch(direction, false)
	elif id == "reduce_flashes":
		_step_flashes(direction, false)
	elif STEPPED.has(id):
		_step_display(id, direction, false)
	elif _page_index == PAGES.find("controls") and rows.get(id) is ChoiceButton and rows[id].about_key:
		_beside(id, direction)
	elif not _look_spec(id).is_empty():
		_step_look(id, direction, false)
	elif rows.get(id) is VolumeRow:
		rows[id].step(direction)


func _beside(id: String, direction: int) -> void:
	var cap: Control = rows[id]
	var caps := cap.get_parent() as Control
	var next := cap.get_index() + direction
	if next >= 0 and next < caps.get_child_count():
		(caps.get_child(next) as Control).grab_focus()


func _accept() -> void:
	var id := focused_id()
	if id != "":
		press(id)
