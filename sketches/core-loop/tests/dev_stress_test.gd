extends SceneTree

const Game := preload("res://src/game.gd")
const DevConsole := preload("res://src/dev/dev_console.gd")
const BuildRead := preload("res://src/ui/build_read.gd")
const LineScroll := preload("res://src/ui/line_scroll.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("dev_stress_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	_t.eq("a normal start has no console, so no stress switch", game.get_node_or_null("DevConsole"), null)
	var console := DevConsole.new()
	game.add_child(console)
	console.setup(game)

	_t.check("stress before a run is refused", console.commands.run_one("stress on").begins_with("!"), "")
	game.flow.press_start()
	game.flow.choose_class(0)
	await process_frame
	console.commands.run_one("parts clear")
	console.commands.run_one("give long_spool")
	var before: Array = game.run.parts.duplicate()
	_t.check("off before on is refused", console.commands.run_one("stress off").begins_with("!"), "")

	var reply: String = console.commands.run_one("stress on")
	var held: Array = game.run.parts.duplicate()
	var ids := {}
	for id in held:
		ids[id] = true
	_t.check("at least 25 more items are held", held.size() - before.size() >= 25, reply)
	_t.check("and 25 of them are different", ids.size() - before.size() >= 25, str(held))
	_t.check("on twice is refused", console.commands.run_one("stress on").begins_with("!"), "")
	_t.eq("the second on adds nothing", game.run.parts.size(), held.size())
	for i in 30:
		await process_frame

	await _ledger(game)
	await _pause_list(game)
	await _stick_and_tall_line()
	console.commands.run_one("stress off")
	_t.eq("off leaves only what was held before", game.run.parts, before)
	console.commands.run_one("stress on")
	_t.eq("the same items come each time", game.run.parts, held)
	console.commands.run_one("give tread_plating")
	before.append("tread_plating")
	console.commands.run_one("stress off")
	_t.eq("an item found meanwhile stays", game.run.parts, before)
	console.commands.run_one("stress on 5")
	_t.eq("a smaller number can be asked for", game.run.parts.size() >= before.size() + 5 and game.run.parts.size() < 20, true)
	game.run.parts.clear()
	_t.check("empty hands, as in a new run, count as off", not console.commands.run_one("stress on").begins_with("!"), "")
	_t.check("and it comes on again", game.run.parts.size() >= 25, str(game.run.parts.size()))

	quit(_t.verdict())


# The end page's list of a run with 25 items is several windows long: the controller must read all of it.
func _ledger(game) -> void:
	var was: String = game.flow.state_name()
	game.ctx.events.flow_changed.emit("dead")
	for i in 30:
		await process_frame
	var found: Array = game.screens.find_children("*", "ScrollContainer", true, false).filter(func(node): return node is LineScroll and node.is_visible_in_tree())
	_t.eq("the end page has its list", found.size(), 1)
	var list: LineScroll = found[0]
	var bar := list.get_v_scroll_bar()
	var end: float = bar.max_value - bar.page
	_t.check("25 items are more than fit", end > bar.page, "%s of %s" % [bar.page, bar.max_value])
	var frame: PanelContainer = list.get_parent()
	var plain: Color = frame.get_theme_stylebox("panel").border_color
	list.grab_focus()
	_t.check("the plate shows that it is chosen", frame.get_theme_stylebox("panel").border_color != plain, "")
	var seen := 0.0
	for i in 20:
		if not list.has_focus() or bar.value >= end:
			break
		var from := bar.value
		await _push(JOY_BUTTON_DPAD_DOWN)
		_t.check("down turns at most a window, so no line is passed over", bar.value > from and bar.value <= from + bar.page, "%s to %s" % [from, bar.value])
		seen = bar.value
	_t.near("down reaches the last line", seen, end, 1.0)
	await _push(JOY_BUTTON_DPAD_DOWN)
	_t.check("at the end down leaves the list", not list.has_focus(), "")
	list.grab_focus()
	for i in 20:
		await _push(JOY_BUTTON_DPAD_UP)
	_t.eq("up comes back to the first line", bar.value, 0.0)
	game.ctx.events.flow_changed.emit(was)
	await process_frame


func _pause_list(game) -> void:
	var menu = game.get_node("PauseMenu")
	menu.open()
	for i in 10:
		await process_frame
	var read: Control = menu.find_children("*", "PanelContainer", true, false).filter(func(node): return node is BuildRead)[0]
	var scroll: ScrollContainer = read.find_children("*", "ScrollContainer", true, false)[0]
	var bar := scroll.get_v_scroll_bar()
	_t.check("the pause list scrolls", bar.is_visible_in_tree(), "")
	var under: Array = scroll.find_children("*", "Label", true, false).filter(func(label): return label.get_global_rect().end.x > bar.get_global_rect().position.x - 4.0)
	_t.check("no count touches the scroll bar", under.is_empty(), str(under.map(func(label): return label.text)))
	menu.close()
	await process_frame


func _push(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame


# A list alone: short lines around one that is taller than the window.
func _stick_and_tall_line() -> void:
	var list := LineScroll.new()
	list.size = Vector2(300.0, 110.0)
	var column := VBoxContainer.new()
	list.add_child(column)
	for i in 14:
		var line := Control.new()
		line.custom_minimum_size = Vector2(100.0, 250.0 if i == 10 else 40.0)
		column.add_child(line)
	root.add_child(list)
	for i in 3:
		await process_frame
	list.grab_focus()
	await _tilt([0.3, 0.55, 0.6, 0.8, 1.0, 0.9])
	var once := list.scroll_vertical
	_t.check("a slow tilt of the stick turns the list once", once > 0 and once <= 110, str(once))
	await _tilt([0.0, 0.7, 1.0])
	_t.check("the next tilt turns it again", list.scroll_vertical > once, str(list.scroll_vertical))
	await _tilt([0.0])
	for i in 20:
		if list.has_focus():
			await _push(JOY_BUTTON_DPAD_DOWN)
	var bar := list.get_v_scroll_bar()
	_t.near("down goes through a line taller than the window", bar.value, bar.max_value - bar.page, 1.0)
	list.grab_focus()
	for i in 20:
		await _push(JOY_BUTTON_DPAD_UP)
	_t.eq("and up comes out of it again", list.scroll_vertical, 0)
	list.queue_free()


func _tilt(steps: Array) -> void:
	for at in steps:
		var event := InputEventJoypadMotion.new()
		event.axis = JOY_AXIS_LEFT_Y
		event.axis_value = at
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
