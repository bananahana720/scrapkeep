extends SceneTree

const Game := preload("res://src/game.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Intent := preload("res://src/movement/intent.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const T := preload("res://tests/support/t.gd")

# IN3: pad rebinding on the settings page's Controls page. A pad row waits for a pad button
# (B cancels) and, for fire and harpoon, a trigger; the button commits as a pad:<n> token
# through the store and apply_binding; a button another verb holds reads Taken; the row
# shows the pad cap. A key row ignores the pad. Fire and harpoon swap triggers.

var _t := T.new("ui_settings_pad_rebind_test")
var _game
var _page


func _initialize() -> void:
	var dir := "user://test-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	var file := dir.path_join(SettingsStore.FILE)
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _saved() -> SettingsStore:
	return SettingsStore.new(_game.storage_dir)


func _button(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		root.push_input(event)


func _pull(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	root.push_input(event)


func _pads(action: String) -> Array:
	var out := []
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			out.append(event.button_index)
	out.sort()
	return out


func _triggers(action: String) -> Array:
	var out := []
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadMotion:
			out.append(event.axis)
	out.sort()
	return out


func _has_key(action: String, code: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and event.physical_keycode == code:
			return true
	return false


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.screen_key(KEY_G)
	_page = _game.screens.settings_page()
	_page.show_page(1)
	_t.check("the settings page is open on Controls", _game.screens.settings_open() and _page.current_page() == "controls", "page %s" % _page.current_page())

	_t.eq("start: jump holds pad A", _pads("cl_jump"), [JOY_BUTTON_A])
	_t.eq("start: the jump pad row shows A", _page.row("pad_jump").key, "pad_a")
	_t.eq("start: the fire pad row shows RT", _page.row("pad_fire").key, "pad_rt")
	_t.eq("start: the harpoon pad row shows LT", _page.row("pad_harpoon").key, "pad_lt")

	_t.eq("The standard pad and rear paddle can both pull a line", _pads("cl_winch"), [JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_PADDLE1])
	var exposed: bool = _page.rows.has("winch") and _page.rows.has("pad_winch")
	_t.check("Winch is adjustable on both devices", exposed)
	if exposed:
		_t.eq("The standard controller prompt describes an available button", _page.row("pad_winch").key, "key_r3")
		_t.eq("Winch keeps its own key", _page.row("winch").key, "key_z")
		_page.press("pad_fire")
		_button(JOY_BUTTON_RIGHT_STICK)
		_t.check("Moving the stick click first requires freeing it", _page.row("pad_fire").text.contains("Taken") and _page.notice_text().begins_with("Reel uses"))
		_page.press("pad_winch")
		_button(JOY_BUTTON_PADDLE1)
		_t.eq("Committing the paddle-only option frees the stick", _pads("cl_winch"), [JOY_BUTTON_PADDLE1])
		_t.eq("The saved paddle replaces its standard prompt", _page.row("pad_winch").key, "pad_p1")
		_t.check("Pad reassignment preserves the keyboard split", _has_key("cl_haul", KEY_CTRL) and _has_key("cl_winch", KEY_Z))

	# A free button commits as pad:<n>.
	_page.press("pad_jump")
	_t.check("a pad row waits for a button", _page.capturing(), "capturing")
	_button(JOY_BUTTON_LEFT_STICK)
	_t.eq("L3 commits as pad:7 in the file", _saved().binding("cl_jump"), "pad:%d" % JOY_BUTTON_LEFT_STICK)
	_t.eq("L3 is on cl_jump at once and A is not", _pads("cl_jump"), [JOY_BUTTON_LEFT_STICK])
	_t.check("the row shows the new cap", _page.row("pad_jump").key == "key_l3" and not _page.capturing(), "key %s" % _page.row("pad_jump").key)
	_t.check("the key row still holds Space", _has_key("cl_jump", KEY_SPACE), "events")
	_t.eq("the run did not start under the page", _game.flow.state_name(), "title")

	# B cancels.
	_page.press("pad_haul")
	_button(JOY_BUTTON_B)
	_t.check("B cancels and changes nothing", not _page.capturing() and _pads("cl_haul") == [JOY_BUTTON_X] and _saved().binding("cl_haul") == "" and _page.row("pad_haul").text == "", "pads %s text %s" % [_pads("cl_haul"), _page.row("pad_haul").text])

	# Taken against held pad buttons.
	_page.press("pad_boost")
	_button(JOY_BUTTON_X)
	_t.check("a button another verb holds reads Taken", _page.row("pad_boost").text.contains("Taken") and _pads("cl_boost") == [JOY_BUTTON_B] and _saved().binding("cl_boost") == "", "text %s" % _page.row("pad_boost").text)
	_page.press("pad_boost")
	_button(JOY_BUTTON_START)
	_t.check("the pause button is Taken too", _page.row("pad_boost").text.contains("Taken") and _pads("cl_boost") == [JOY_BUTTON_B], "text %s" % _page.row("pad_boost").text)
	_page.press("pad_boost")
	_button(JOY_BUTTON_RIGHT_SHOULDER)
	_t.check("the right shoulder, which starts no new run any more, is free", _page.row("pad_boost").text == "" and _pads("cl_boost") == [JOY_BUTTON_RIGHT_SHOULDER], "text %s, pads %s" % [_page.row("pad_boost").text, _pads("cl_boost")])

	# The freed A can be taken.
	_page.press("pad_boost")
	_button(JOY_BUTTON_A)
	_t.check("the button jump left is free", _pads("cl_boost") == [JOY_BUTTON_A] and _saved().binding("cl_boost") == "pad:%d" % JOY_BUTTON_A and _page.row("pad_boost").key == "pad_a", "pads %s" % [_pads("cl_boost")])
	_t.eq("the run still did not start", _game.flow.state_name(), "title")

	# A key row ignores the pad; a pad row ignores keys.
	_page.press("haul")
	_button(JOY_BUTTON_RIGHT_STICK)
	_t.check("a key row ignores a pad button", _page.capturing() and _pads("cl_haul") == [JOY_BUTTON_X], "capturing %s" % _page.capturing())
	_button(JOY_BUTTON_B)
	_t.check("B cancels a key row too", not _page.capturing(), "capturing")
	_page.press("pad_haul")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_G
	key.pressed = true
	_page.handle(key)
	_t.check("a pad row ignores a key", _page.capturing() and not _has_key("cl_haul", KEY_G), "capturing %s" % _page.capturing())
	_button(JOY_BUTTON_B)

	# A key rebind keeps the saved pad rebind, and the file reads back whole.
	_page.press("jump")
	_page.handle(key)
	var saved := _saved()
	_t.check("a key rebind keeps the pad token", saved.binding("cl_jump").contains("pad:7") and saved.binding("cl_jump").contains("key:G"), "saved %s" % saved.binding("cl_jump"))
	_t.check("the file decodes to both", saved.binding_events("cl_jump").size() == 2, "events %d" % saved.binding_events("cl_jump").size())

	# Triggers: fire and harpoon only, a real pull only.
	_page.press("pad_jump")
	_pull(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_t.check("a trigger does not bind jump", _page.capturing() and _triggers("cl_jump") == [], "triggers %s" % [_triggers("cl_jump")])
	_button(JOY_BUTTON_B)
	_page.press("pad_fire")
	_pull(JOY_AXIS_TRIGGER_LEFT, 0.3)
	_pull(JOY_AXIS_RIGHT_X, 1.0)
	_t.check("a light pull and a stick are ignored", _page.capturing(), "capturing")
	_pull(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_t.check("LT binds fire", _triggers("cl_fire") == [JOY_AXIS_TRIGGER_LEFT] and _saved().binding("cl_fire") == "axis:%d" % JOY_AXIS_TRIGGER_LEFT and not _page.capturing(), "triggers %s saved %s" % [_triggers("cl_fire"), _saved().binding("cl_fire")])
	_t.check("harpoon takes the trigger fire left", _triggers("cl_harpoon") == [JOY_AXIS_TRIGGER_RIGHT] and _saved().binding("cl_harpoon") == "axis:%d" % JOY_AXIS_TRIGGER_RIGHT, "triggers %s" % [_triggers("cl_harpoon")])
	_t.check("the rows show LT on fire and RT on harpoon", _page.row("pad_fire").key == "pad_lt" and _page.row("pad_harpoon").key == "pad_rt", "%s %s" % [_page.row("pad_fire").key, _page.row("pad_harpoon").key])
	_t.check("the mouse button on fire stays", _has_mouse("cl_fire", MOUSE_BUTTON_LEFT), "events")
	_page.press("pad_fire")
	_button(JOY_BUTTON_RIGHT_STICK)
	_t.check("a button on fire adds beside the trigger", _pads("cl_fire") == [JOY_BUTTON_RIGHT_STICK] and _triggers("cl_fire") == [JOY_AXIS_TRIGGER_LEFT] and _page.row("pad_fire").key == "key_r3", "pads %s key %s" % [_pads("cl_fire"), _page.row("pad_fire").key])

	# Tokens round trip.
	var text := Bindings.encode([_pad(JOY_BUTTON_Y), _trigger(JOY_AXIS_TRIGGER_RIGHT)])
	_t.eq("encode writes pad and axis tokens", text, "pad:%d,axis:%d" % [JOY_BUTTON_Y, JOY_AXIS_TRIGGER_RIGHT])
	var back := Bindings.decode(text + ",axis:0")
	_t.check("decode reads them and refuses a stick axis", back.size() == 2 and back[0] is InputEventJoypadButton and back[1] is InputEventJoypadMotion, "decoded %d" % back.size())

	# Reset keys restores every default, triggers included.
	_page.press("reset")
	_t.check("Reset keys restores the pad defaults", _pads("cl_jump") == [JOY_BUTTON_A] and _pads("cl_boost") == [JOY_BUTTON_B] and _triggers("cl_fire") == [JOY_AXIS_TRIGGER_RIGHT] and _triggers("cl_harpoon") == [JOY_AXIS_TRIGGER_LEFT] and _saved().bindings.is_empty(), "bindings %s" % [_saved().bindings])
	_t.check("the rows show the defaults again", _page.row("pad_jump").key == "pad_a" and _page.row("pad_fire").key == "pad_rt", "%s" % _page.row("pad_jump").key)

	_t.eq("Reset restores the standard winch too", _pads("cl_winch"), [JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_PADDLE1])
	var legacy = _saved()
	legacy.merge_binding("cl_fire", [_pad(JOY_BUTTON_RIGHT_STICK)])
	Bindings.register_actions()
	Bindings.apply_saved_bindings(legacy)
	_t.eq("A returning pilot keeps their stick assignment", _pads("cl_fire"), [JOY_BUTTON_RIGHT_STICK])
	_t.eq("No dual input for an old binding", _pads("cl_winch"), [JOY_BUTTON_PADDLE1])
	_t.eq("A previous assignment also updates the Controls hint", _page.pad_glyph_of("winch"), "pad_p1")
	legacy.clear_binding("cl_fire")
	Bindings.register_actions(true)
	_t.eq("Recording a playtest keeps both stick clicks free for a marker", _pads("cl_winch"), [JOY_BUTTON_PADDLE1])
	_t.eq("The marker layout still shows a usable paddle", _page.pad_glyph_of("winch"), "pad_p1")
	_game.reset_bindings()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event


func _trigger(axis: JoyAxis) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	return event


func _has_mouse(action: String, button: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton and event.button_index == button:
			return true
	return false
