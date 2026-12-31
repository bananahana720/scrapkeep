# smoke: fixed-fps=90 (one physics tick a frame: over slow frames the ball rolls out of the board's reach)
extends SceneTree

const Game := preload("res://src/game.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("camp_interact_rebind_test")
var _game
var _hub
var _screens


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _put_in(id: String) -> void:
	var centre: Vector3 = _hub.zone_position(id)
	var toward: Vector3 = _hub.root.global_position - centre
	toward.y = 0.0
	var at: Vector3 = centre + toward.normalized() * 1.5
	at.y = 1.3
	_game.player.reset_to(at)
	_game.player.body().global_position = at
	await _physics(4)


func _set_interact_events(events: Array) -> void:
	InputMap.action_erase_events("cl_interact")
	for ev in events:
		InputMap.action_add_event("cl_interact", ev)


func _send(event: InputEvent) -> void:
	for down in [true, false]:
		var sent: InputEvent = event.duplicate()
		sent.pressed = down
		Input.parse_input_event(sent)
		Input.flush_buffered_events()


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button
	return event


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = Vector2(800, 450)
	event.global_position = event.position
	return event


func _close_board() -> void:
	if _screens.work_orders_open():
		_screens.toggle_work_orders()
	await _frames(2)


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(4)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_screens = _game.screens
	_hub = _game.camp_hub
	var saved_events: Array = InputMap.action_get_events("cl_interact").duplicate()
	var saved_device := Glyphs.device

	_game.screen_key(KEY_K)
	await _frames(3)
	_t.check("walk entered for rebind test", _screens.walk_live() and _hub.walking)

	var interact_stations := ["dispatch", "achieve", "pet"]
	for sid in interact_stations:
		_t.eq("%s binds to the interact verb" % sid, String(_hub._zones[sid].get("verb", "")), "interact")

	Glyphs.device = "kbm"
	await _put_in("dispatch")
	_t.eq("default Interact glyph on the shift board is key_e", _hub.card_for("dispatch").key, "key_e")

	var key_g := InputEventKey.new()
	key_g.physical_keycode = KEY_G
	var pad_y := InputEventJoypadButton.new()
	pad_y.button_index = JOY_BUTTON_Y
	_set_interact_events([key_g, pad_y])
	await _frames(2)
	_t.eq("rebound Interact to G updates the shift board prompt glyph to key_g", _hub.card_for("dispatch").key, "key_g")
	_t.eq("confirm_key reflects rebound G", _hub.confirm_key(), KEY_G)
	_t.check("old E no longer opens the board after rebinding to G", not _hub.press_key(KEY_E) and not _screens.work_orders_open())
	_t.check("rebound G opens the board", _hub.press_key(KEY_G) and _screens.work_orders_open())
	await _close_board()
	await _frames(2)

	Glyphs.device = "pad"
	_send(_pad(JOY_BUTTON_X))
	await _frames(1)
	_t.eq("a pad button Interact is not bound to leaves the board shut", _screens.work_orders_open(), false)
	_send(_pad(JOY_BUTTON_Y))
	await _frames(1)
	_t.eq("pad Y sent through the engine opens the board on the drawn pad_y prompt", _screens.work_orders_open(), true)
	await _close_board()
	await _frames(2)
	Glyphs.device = "kbm"
	var key_g_press := InputEventKey.new()
	key_g_press.physical_keycode = KEY_G
	_send(key_g_press)
	await _frames(1)
	_t.eq("rebound G sent through the engine opens the board", _screens.work_orders_open(), true)
	await _close_board()
	await _frames(2)

	Glyphs.device = "pad"
	await _frames(2)
	_t.eq("pad mode shows pad_y on the shift board prompt", _hub.card_for("dispatch").key, "pad_y")
	var pad_l3 := InputEventJoypadButton.new()
	pad_l3.button_index = JOY_BUTTON_LEFT_STICK
	_set_interact_events([key_g, pad_l3])
	await _frames(2)
	_t.eq("pad L3 rebind shows key_l3 instead of falling back to E", _hub.card_for("dispatch").key, "key_l3")

	Glyphs.device = "kbm"
	var mmb := InputEventMouseButton.new()
	mmb.button_index = MOUSE_BUTTON_MIDDLE
	_set_interact_events([mmb, pad_y])
	await _frames(2)
	_t.eq("middle mouse Interact binding draws key_mmb instead of key_e", Glyphs.of("interact"), "key_mmb")
	_send(_mouse(MOUSE_BUTTON_MIDDLE))
	await _frames(1)
	_t.eq("middle mouse sent through the engine opens the board when Interact is bound to it", _screens.work_orders_open(), true)
	await _close_board()
	await _frames(2)
	var mb4 := InputEventMouseButton.new()
	mb4.button_index = MOUSE_BUTTON_XBUTTON1
	_set_interact_events([mb4, pad_y])
	_t.eq("mouse button 4 Interact binding draws key_mb4 instead of key_e", Glyphs.of("interact"), "key_mb4")

	_set_interact_events(saved_events)
	Glyphs.device = saved_device
	_game.screen_key(KEY_K)
	await _frames(2)
	_game.free()
	quit(_t.verdict())
