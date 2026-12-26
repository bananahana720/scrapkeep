extends SceneTree

# smoke: timeout=200s
# A key hint shows what the button in hand does right now.
#   HINT-1  with a controller, no menu draws a keyboard key: every cap drawn on every menu page is a controller's
#           (the controls page of the settings names both sets on purpose);
#   HINT-2  the caps are true: A on the chosen button, the page's own button on the others, and B goes back;
#   HINT-3  the page that is up redraws when the player takes the other device;
#   HINT-4  Help draws the controller, with one line for each thing it does, and a rebound button moves its line.
#
# PLANT --plant-desk-caps -> [title draws no keyboard key]

const Screens := preload("res://tests/support/menu_screens.gd")
const CampMenu := preload("res://src/ui/camp_menu.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const PadDiagram := preload("res://src/ui/pad_diagram.gd")
const RadioDial := preload("res://src/ui/radio_dial.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

const NAMES_BOTH := ["title settings page 1", "pause settings page 1"]
const PAD_CAPS_NAMED_KEY := ["key_l3", "key_r3"]

var _t := T.new("controller_hints_test")
var _kit := Screens.new()
var _caps: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# Every cap the page draws when all of it is drawn afresh.
func _drawn(scope: Node) -> Array[String]:
	_caps.clear()
	for node in scope.find_children("*", "CanvasItem", true, false):
		node.queue_redraw()
	await _frames(2)
	return _caps.duplicate()


static func _desk(caps: Array) -> Array:
	return caps.filter(func(cap): return cap.begins_with("key_") and not cap in PAD_CAPS_NAMED_KEY)


func _check(name: String, scope: Node, showing: bool) -> void:
	if not _t.check("%s: is the screen showing" % name, showing) or name in NAMES_BOTH:
		return
	var drawn := _desk(await _drawn(scope))
	_t.check("%s draws no keyboard key" % name, drawn.is_empty(), str(drawn))


func _device(pad: bool) -> void:
	var event: InputEvent = InputEventJoypadButton.new() if pad else InputEventKey.new()
	_kit.game.note_device(event)
	if pad and T.plant_active("--plant-desk-caps"):
		Glyphs.device = "kbm"


func _run() -> void:
	await _kit.start(self)
	Keycap.witness = func(_canvas, key: String): _caps.append(key)
	var game = _kit.game
	var screens = _kit.screens
	_device(true)
	await _kit.visit(_check)
	await _more_pages()
	await _true_caps()

	# HINT-3
	game.flow.show_title()
	await _frames(3)
	_caps.clear()
	_device(false)
	await _frames(2)
	_t.check("the title redraws with keys when a key is pressed", _caps.has("key_k"), str(_caps))
	_caps.clear()
	_device(true)
	await _frames(2)
	_t.check("and with the controller's when a button is", _caps.has("pad_a") and _desk(_caps).is_empty(), str(_caps))

	await _help()
	await _field_notes()
	var dial := RadioDial.new()
	dial.teach()
	_t.check("the radio teaches no keys to a controller", not dial.teaching())
	_device(false)
	_t.check("and does to a keyboard", dial.teaching())
	dial.free()
	Keycap.witness = Callable()
	Glyphs.reset_for_tests()
	await _kit.finish()
	quit(_t.verdict())


func _more_pages() -> void:
	var game = _kit.game
	var screens = _kit.screens
	game.flow.show_title()
	await _frames(2)
	screens.toggle_work_orders()
	await _frames(3)
	for i in 4:
		await _check("work orders tab %d" % i, screens, screens.work_orders_open())
		Push.pad(root, JOY_BUTTON_RIGHT_SHOULDER)
		await _frames(2)
	screens.toggle_work_orders()
	screens.toggle_logbook()
	await _frames(3)
	await _check("logbook", screens, screens.logbook_open())
	screens.toggle_logbook()
	await _frames(2)
	var camp := CampMenu.new()
	root.add_child(camp)
	camp.refresh(game)
	await _frames(2)
	await _check("camp menu", camp, camp.visible and not camp.walk)
	for walked in [false, true]:
		camp.walked = walked
		camp.set_walk(true)
		await _check("camp walk, been there %s" % walked, camp, camp.walk)
		camp.set_walk(false)
	camp.customize.open(game.ctx.profile, game.progress)
	await _frames(3)
	await _check("customize", camp.customize, camp.customize.visible)
	camp.customize.close()
	camp.queue_free()
	await _frames(1)


func _true_caps() -> void:
	var game = _kit.game
	var screens = _kit.screens
	game.flow.show_title()
	await _frames(3)
	if root.gui_get_focus_owner() != null:
		root.gui_get_focus_owner().release_focus()
	var play: ChoiceButton = screens.button_for("start")
	var quit: ChoiceButton = screens.button_for("quit")
	_t.eq("A is Play's while nothing is chosen", play.shown_key(), "pad_a")
	_t.eq("Quit has no button of its own", quit.shown_key(), "")
	quit.grab_focus()
	_t.eq("A is the chosen button's", [quit.shown_key(), play.shown_key()], ["pad_a", ""])
	quit.release_focus()

	game.flow.open_class_select()
	var wait := 1.0
	while wait > 0.0:
		await process_frame
		wait -= root.get_process_delta_time()
	Push.pad(root, JOY_BUTTON_B)
	await _frames(2)
	_t.eq("B leaves pilot select for the title", game.flow.state_name(), "title")

	# Each cap the end pages draw is what the game does with that button.
	game.flow.press_start()
	game.pick_pilot(0)
	await _frames(3)
	var presses := {"pad_a": JOY_BUTTON_A, "pad_b": JOY_BUTTON_B, "pad_x": JOY_BUTTON_X, "pad_y": JOY_BUTTON_Y}
	for state in ["dead", "summary"]:
		game.flow.state = game.flow.DEAD if state == "dead" else game.flow.SUMMARY
		game.events.flow_changed.emit(state)
		game.summary_latched = false
		await _frames(2)
		if root.gui_get_focus_owner() != null:
			root.gui_get_focus_owner().release_focus()
		var seen := 0
		for id in ["new", "again", "class", "camp"]:
			var button: ChoiceButton = screens.button_for(id)
			if button == null or button.pad_key == "":
				continue
			seen += 1
			var event := InputEventJoypadButton.new()
			event.button_index = presses[button.pad_key]
			event.pressed = true
			_t.eq("%s: %s does what its cap says" % [state, button.text], "key_" + OS.get_keycode_string(game.pad_screen_key(event)).to_lower(), button.key)
		_t.check("%s: buttons with a cap of their own" % state, seen >= 2, str(seen))


func _help() -> void:
	var game = _kit.game
	var screens = _kit.screens
	game.flow.show_title()
	screens.toggle_help()
	await _frames(3)
	var help = screens.help_page()
	_t.check("Help shows the controller, not the keyboard", help.pad_diagram.visible and not help.diagram.visible)
	var rows: Array = PadDiagram.rows()
	var caps := rows.map(func(row): return row.cap)
	for want in ["pad_a", "pad_b", "pad_x", "pad_y", "pad_lt", "pad_rt", "pad_lb", "pad_ls", "pad_rs", "pad_start", "pad_back"]:
		_t.check("Help has a line for %s" % want, caps.has(want), str(caps))
	_t.check("every line ends on the drawn controller", rows.all(func(row): return row.spot.is_finite()), str(rows))
	var board := Rect2(Vector2.ZERO, help.pad_diagram.size)
	_t.check("every line starts inside the board", help.pad_diagram.placed().all(func(row): return board.has_point(row.at)))
	var was := InputMap.action_get_events("cl_jump")
	InputMap.action_erase_events("cl_jump")
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_RIGHT_SHOULDER
	InputMap.action_add_event("cl_jump", event)
	var jump: Dictionary = PadDiagram.rows().filter(func(row): return row.words == "jump")[0]
	_t.eq("a rebound jump moves its line", [jump.cap, jump.spot], ["pad_rb", PadDiagram.SPOTS["pad_rb"]])
	InputMap.action_erase_events("cl_jump")
	for old in was:
		InputMap.action_add_event("cl_jump", old)
	_device(false)
	await _frames(2)
	_t.check("a key press brings the keyboard back", help.diagram.visible and not help.pad_diagram.visible)
	_device(true)
	await _frames(2)
	screens.toggle_help()


func _field_notes() -> void:
	var game = _kit.game
	var notes = game.notes
	game.flow.choose_class(0)
	await _frames(5)
	game.hold_notes(true)
	notes.show_page(0)
	await _frames(3)
	await _check("the Keys page of the field notes", notes, game.notes_held())
	_t.check("it shows the keyboard's picture only to a keyboard", not notes.diagram().is_visible_in_tree())
	_device(false)
	await _frames(3)
	_t.check("and changes with the thing in hand", notes.diagram().is_visible_in_tree())
	_device(true)
	await _frames(3)
	game.hold_notes(false)
