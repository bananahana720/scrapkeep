extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const SettingsPages := preload("res://src/ui/settings_pages.gd")
const SettingRow := preload("res://src/ui/setting_row.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

# The settings page in six pages: Display, Controls (a key row and a pad row per verb, Reset
# keys, the fixed verbs), Look (speeds, inverts, dead zone, aim assist), Sound, Feel and Comfort. LB and RB, Q and E or a click on a tab switch pages; the
# d-pad reaches every row; Look rows step by Enter, A, a click and left and right; the page
# last shown is kept for the session and the pause menu's Settings entry opens on it.

var _t := T.new("ui_settings_paged_test")
var _game
var _page


func _initialize() -> void:
	var dir := "user://test-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	var file := dir.path_join(SettingsStore.FILE)
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _settle(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= _game.get_process_delta_time()


func _saved() -> SettingsStore:
	return SettingsStore.new(_game.storage_dir)


func _stick_down(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_Y
	event.axis_value = value
	root.push_input(event)


func _mouse_left(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position = at
	event.global_position = at
	root.push_input(event, true)


func _drag_to(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = at
	event.global_position = at
	root.push_input(event, true)


func _press_left_chevron(row: SettingRow) -> void:
	Push.hover(root, row)
	_mouse_left(row.get_global_transform() * row.chevron_rect(-1).get_center(), true)


# The stick let go while the page is closed, and a mouse press that ends beside its row.
func _check_left_over_input() -> void:
	var game: Game = _game
	var page: SettingsPages = _page
	_stick_down(1.0)
	var _pushed := _t.eq("a push of the stick moves the focus", page.focused_id(), "invert_y")
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_stick_down(0.0)
	var _took := game.screen_key(KEY_G)
	await _frames(2)
	var _opened := _t.eq("the page opens on its first row again", page.focused_id(), "stick_sensitivity")
	_stick_down(1.0)
	var _again := _t.eq("the first push after opening again moves the focus", page.focused_id(), "invert_y")
	_stick_down(0.0)

	var row: SettingRow = page.row("stick_sensitivity")
	game.settings_store().set_look(SettingsStore.STICK_SENSITIVITY, 2.6)
	_press_left_chevron(row)
	_mouse_left(row.get_global_transform() * row.chevron_rect(-1).get_center(), false)
	var _lower := _t.near("a click on the left chevron steps down", _saved().stick_sensitivity(), 2.47)
	_press_left_chevron(row)
	var outside := row.get_global_rect().end + Vector2(40.0, 40.0)
	_drag_to(outside)
	_mouse_left(outside, false)
	var _same := _t.near("a press dragged off the row changes nothing", _saved().stick_sensitivity(), 2.47)
	Push.key(root, KEY_ENTER)
	var _higher := _t.near("Enter after it steps up", _saved().stick_sensitivity(), 2.6)


func _walk(page) -> Array:
	var seen := []
	page.focus_first()
	seen.append(page.focused_id())
	for i in page.page_ids().size() - 1:
		Push.pad(root, JOY_BUTTON_DPAD_DOWN)
		seen.append(page.focused_id())
	return seen


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	await _settle(0.6)
	var screens = _game.screens
	_game.screen_key(KEY_G)
	await _settle(0.4)
	_page = screens.settings_page()

	_t.eq("six pages", SettingsPages.PAGES, ["display", "controls", "look", "sound", "feel", "comfort"])
	_t.eq("the session starts on Display", _page.current_page(), "display")
	_t.eq("Display holds its seven settings, its reset and Back", _page.page_ids(), ["fullscreen", "quality", "view_add", "vsync", "frame_limit", "frame_smoothing", "wide_picture", "reset_display", "back"])
	_t.check("the title's page is shown with its first row focused", screens.settings_open() and _page.focused_id() == "fullscreen", "focus %s" % _page.focused_id())
	_t.check("only the shown page's rows are visible", _page.row("fullscreen").is_visible_in_tree() and not _page.row("jump").is_visible_in_tree() and not _page.row("aim_assist").is_visible_in_tree(), "visibility")

	# E, Q, RB and LB switch pages, wrapping.
	Push.key(root, KEY_E)
	_t.eq("E goes to Controls", _page.current_page(), "controls")
	Push.key(root, KEY_E)
	_t.eq("E goes to Look", _page.current_page(), "look")
	Push.key(root, KEY_E)
	_t.eq("E goes to Sound", _page.current_page(), "sound")
	Push.key(root, KEY_E)
	_t.eq("E goes to Feel", _page.current_page(), "feel")
	Push.key(root, KEY_E)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	_t.eq("E goes to Comfort", _page.current_page(), "comfort")
	Push.key(root, KEY_E)
	_t.eq("E wraps to Display", _page.current_page(), "display")
	Push.key(root, KEY_Q)
	_t.eq("Q wraps back to Comfort", _page.current_page(), "comfort")
	Push.key(root, KEY_Q)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	_t.eq("Q goes to Feel", _page.current_page(), "feel")
	Push.key(root, KEY_Q)
	_t.eq("Q goes to Sound", _page.current_page(), "sound")
	Push.key(root, KEY_Q)
	_t.eq("Q goes to Look", _page.current_page(), "look")
	Push.key(root, KEY_Q)
	_t.eq("Q goes to Controls", _page.current_page(), "controls")
	Push.pad(root, JOY_BUTTON_RIGHT_SHOULDER)
	_t.eq("RB goes to Look", _page.current_page(), "look")
	Push.pad(root, JOY_BUTTON_RIGHT_SHOULDER)
	_t.eq("RB goes to Sound", _page.current_page(), "sound")
	Push.pad(root, JOY_BUTTON_RIGHT_SHOULDER)
	_t.eq("RB goes to Feel", _page.current_page(), "feel")
	Push.pad(root, JOY_BUTTON_RIGHT_SHOULDER)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	_t.eq("RB goes to Comfort", _page.current_page(), "comfort")
	Push.pad(root, JOY_BUTTON_RIGHT_SHOULDER)
	_t.eq("RB wraps to Display", _page.current_page(), "display")
	Push.pad(root, JOY_BUTTON_LEFT_SHOULDER)
	_t.eq("LB wraps back to Comfort", _page.current_page(), "comfort")
	Push.pad(root, JOY_BUTTON_LEFT_SHOULDER)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	_t.eq("LB goes to Feel", _page.current_page(), "feel")
	Push.pad(root, JOY_BUTTON_LEFT_SHOULDER)
	_t.eq("LB goes to Sound", _page.current_page(), "sound")
	Push.pad(root, JOY_BUTTON_LEFT_SHOULDER)
	_t.eq("LB goes to Look", _page.current_page(), "look")
	Push.pad(root, JOY_BUTTON_LEFT_SHOULDER)
	_t.eq("LB goes to Controls", _page.current_page(), "controls")
	_t.eq("a switch focuses the new page's first row", _page.focused_id(), "move_forward")
	_t.eq("the run did not start under the page", _game.flow.state_name(), "title")

	# A click on a tab switches too.
	await _frames(2)
	Push.click(root, _page._tabs["look"])
	_t.eq("a click on the Look tab opens Look", _page.current_page(), "look")
	await _frames(1)
	Push.click(root, _page._tabs["display"])
	_t.eq("a click on the Display tab opens Display", _page.current_page(), "display")

	# The d-pad reaches every row of every page, Back included. Re-pinned 2026-10-10 (wave 13 unit
	# B2, design-v3/SKILL-BAR.md section 6): the special's rows retired; the pick's three keys
	# (select_1 to select_3) and the ultimate each have a key row and a pad row.
	var want := {
		"display": ["fullscreen", "quality", "view_add", "vsync", "frame_limit", "frame_smoothing", "wide_picture", "reset_display", "back"],
		"controls": ["move_forward", "move_left", "move_back", "move_right", "jump", "pad_jump", "fire", "pad_fire", "harpoon", "pad_harpoon", "winch", "pad_winch", "haul", "pad_haul", "boost", "pad_boost",
			"select_1", "pad_select_1", "select_2", "pad_select_2", "select_3", "pad_select_3", "ultimate", "pad_ultimate",
			"active", "pad_active", "interact", "pad_interact", "reset", "back"],
		"look": ["stick_sensitivity", "invert_y", "stick_deadzone", "mouse_sensitivity", "mouse_invert_y", "aim_assist", "reset_look", "back"],
		"sound": ["overall", "music", "effects", "muted", "reset_sound", "back"],
		"feel": ["shake", "rumble", "hitstop", "punch", "ceremony", "reset_feel", "back"],
		"comfort": ["text_size", "colour_help", "reduced_motion", "reduce_flashes", "reset_comfort", "back"],
	}
	for index in SettingsPages.PAGES.size():
		var name: String = SettingsPages.PAGES[index]
		_page.show_page(index)
		await _frames(2)
		_t.eq("%s page rows" % name, _page.page_ids(), want[name])
		_t.eq("the d-pad walks every %s row" % name, _walk(_page), want[name])
		Push.pad(root, JOY_BUTTON_DPAD_DOWN)
		_t.eq("down from Back wraps on %s" % name, _page.focused_id(), want[name][0])

	# Look rows step by Enter, the d-pad, a click.
	_page.show_page(2)
	await _frames(2)
	_page.focus_first()
	var camera = _game.camera
	Push.key(root, KEY_ENTER)
	_t.near("Enter steps stick speed from 100 to 105 percent", _saved().stick_sensitivity(), 2.73)
	_t.near("the camera takes it at once", camera.stick_sensitivity, 2.73)
	_t.eq("the row reads 105 percent", _page.read("stick_sensitivity"), {"label": "Stick speed", "value": "105%", "pip": -1})
	Push.pad(root, JOY_BUTTON_DPAD_RIGHT)
	_t.near("d-pad right steps it up to 110 percent", _saved().stick_sensitivity(), 2.86)
	@warning_ignore("unsafe_method_access")
	_game.settings_store().set_look(SettingsStore.STICK_SENSITIVITY, 7.8)
	Push.pad(root, JOY_BUTTON_DPAD_RIGHT)
	_t.near("right stops at the top", _saved().stick_sensitivity(), 7.8)
	Push.key(root, KEY_A)
	_t.near("A steps it down", _saved().stick_sensitivity(), 7.54)
	Push.key(root, KEY_ENTER)
	Push.key(root, KEY_ENTER)
	_t.near("Enter wraps from the top to the bottom", _saved().stick_sensitivity(), 0.26)
	Push.pad(root, JOY_BUTTON_DPAD_DOWN)
	_t.eq("down moves to invert", _page.focused_id(), "invert_y")
	Push.pad(root, JOY_BUTTON_A)
	_t.check("A toggles invert Y", _saved().invert_y() and camera.invert_y and _page.read("invert_y") == {"label": "Invert stick up and down", "value": "", "pip": 1}, "read %s" % _page.read("invert_y"))
	Push.click(root, _page.row("mouse_sensitivity"))
	_t.near("a click steps mouse speed", _saved().mouse_sensitivity(), 0.00231)
	_t.near("the camera takes the mouse speed", camera.mouse_sensitivity, 0.00231)
	Push.click(root, _page.row("stick_deadzone"))
	_t.near("a click steps the dead zone to 0.25", _saved().stick_deadzone(), 0.25)
	_t.near("the deadzone reaches the look actions", InputMap.action_get_deadzone("cl_look_left"), 0.25)
	Push.click(root, _page.row("aim_assist"))
	_t.near("a click steps aim assist from 0.5 to 0.75", _saved().aim_assist(), 0.75)
	_t.near("the camera takes aim assist", camera.aim_assist, 0.75)
	_t.eq("the row reads 75 percent", _page.read("aim_assist"), {"label": "Aim assist", "value": "75%", "pip": -1})

	# The page is remembered: close from Look, reopen on Look.
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("Esc closes the page", not screens.settings_open(), "open")
	_t.eq("the last page is kept", SettingsPages.last_page, 2)
	_game.screen_key(KEY_G)
	await _frames(2)
	_t.check("the title's page reopens on Look with its first row focused", screens.settings_open() and _page.current_page() == "look" and _page.focused_id() == "stick_sensitivity", "page %s focus %s" % [_page.current_page(), _page.focused_id()])
	await _check_left_over_input()
	Push.key(root, KEY_Q)
	_t.eq("Q from Look goes to Controls", _page.current_page(), "controls")
	Push.key(root, KEY_ESCAPE)
	await _frames(2)

	# Into play for the pause menu.
	var workshop = _game.get_node("Workshop")
	var menu = _game.get_node("PauseMenu")
	workshop.armed = true
	Push.click(root, screens.button_for("start"))
	await _settle(0.6)
	var guard := 0
	while workshop.pick.is_open() and guard < 5:
		Push.key(root, KEY_ESCAPE)
		await _settle(0.5)
		guard += 1
	_t.check("play is running", _game.flow.in_play() and not paused, "in play %s" % _game.flow.in_play())
	Push.key(root, KEY_P)
	await _settle(0.5)
	_t.check("the pause menu is open", menu.is_open(), "open")
	Push.click(root, menu.row("settings"))
	await _settle(0.5)
	var pause_page = menu.settings_page()
	_t.check("the pause menu's Settings opens the last page", menu.settings_open() and pause_page.current_page() == "controls" and pause_page.focused_id() == "move_forward", "page %s focus %s" % [pause_page.current_page(), pause_page.focused_id()])
	Push.pad(root, JOY_BUTTON_RIGHT_SHOULDER)
	_t.check("RB works in the pause menu", pause_page.current_page() == "look" and menu.settings_open(), "page %s" % pause_page.current_page())
	Push.key(root, KEY_ESCAPE)
	await _settle(0.4)
	_t.check("Esc returns to the first page with Settings focused", not menu.settings_open() and menu.focused_id() == "settings", "focus %s" % menu.focused_id())
	Push.click(root, menu.row("settings"))
	await _settle(0.4)
	_t.check("Settings opens Look this time", pause_page.current_page() == "look" and pause_page.focused_id() == "stick_sensitivity", "page %s" % pause_page.current_page())

	_game.queue_free()
	await process_frame
	quit(_t.verdict())
