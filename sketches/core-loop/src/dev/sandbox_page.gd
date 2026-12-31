extends Node

# The Sandbox page of the dev console. It works only in a game started with --sandbox, which has a save of its own.
# Until "Show everything" is confirmed, the page and the commands know only what the player has met in the real game.

const AppShell := preload("res://src/core/app_shell.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const Known := preload("res://src/dev/sandbox_known.gd")
const Values := preload("res://src/dev/sandbox_values.gd")

const TAB := "Sandbox"
const REAL_SAVE := "user://"
const EVERYTHING_FLAG := "--show-everything"
# The test room for prototypes (src/dev/sandbox_room.gd) hangs itself under the game with this name, where there is one.
const ROOM := "SandboxRoom"
const CLOSED := "Start the game with --sandbox to use this page. It then keeps a save of its own."
const NOTHING := "Nothing met yet. Play first, or show everything."
const ASK := "This shows enemies, items and parks you have not met. Show them?"
const HIDDEN := "Not in the list. Show everything first."
const NO_RUN := "Start a run first."
const MAX_COUNT := 40
const MAX_MINUTE := 60.0
const MINUTES := [0, 1, 2, 3, 5, 8, 12, 20]
const FIND_FROM := 12
const REFRESH_S := 0.25
const LESS := KEY_BRACKETLEFT
const MORE := KEY_BRACKETRIGHT
const HAND := UiTokens.Hand.OLD_WORKS
# What may be typed or scripted before everything is shown, beside the lists' own ids.
const PLAIN := ["god", "heal", "clear", "time", "freeze", "calm", "minute", "director", "camera", "feel", "values", "pin", "tune", "unpause", "cls"]

var known := Known.new()
var values := Values.new()
var pinned := ""
var _game
var _console
var _everything := false
var _asking := false
var _count := 1
var _wait := 0.0
var _owed := false
var _clock: Label
var _readout: PanelContainer
var _readout_text: Label


func setup(game, console, real_save := REAL_SAVE) -> void:
	name = "SandboxPage"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_game = game
	_console = console
	_everything = AppShell.has_flag(EVERYTHING_FLAG)
	known.read(real_save, _table_id())
	if not _game.sandbox:
		return
	values.setup(game)
	_register(console.commands)
	console.commands.gate = refusal
	_game.events.stage_entered.connect(_on_stage_entered)
	_build_readout()


func _exit_tree() -> void:
	if _game != null and _game.events.stage_entered.is_connected(_on_stage_entered):
		_game.events.stage_entered.disconnect(_on_stage_entered)


func _on_stage_entered(_stage: int, _retry: bool) -> void:
	values.push_director()


# Only the Sandbox page may be seen now.
func shut() -> bool:
	return _game.sandbox and not _everything


func live() -> bool:
	return _game.sandbox and not values.all_changed().is_empty()


func show_everything(on: bool) -> void:
	_everything = on
	_asking = false
	_console.forget_lines()
	_console.sync_lock()
	_console.show_tab(_console.shown_tab())


func enemies(world := 0) -> Array:
	var kinds: Array = _console.fight.kinds(world)
	return kinds.filter(func(kind: String) -> bool: return _everything or known.enemies.has(kind))


func items() -> Array:
	var pilot: String = _game.run.class_id() if _game.run.class_def != null else ""
	var ids: Array = Parts.all_rows().keys()
	for relic in Relics.all_ids():
		if pilot == "" or Relics.fits(relic, pilot):
			ids.append(Relics.part_of(relic))
	return ids.filter(func(id: String) -> bool: return _everything or known.items.has(id))


func stages() -> Array:
	return range(1, int(_game.ctx.stages.COUNT) + 1).filter(func(i: int) -> bool: return _everything or known.stages.has(i))


# The answer names nothing: a name in it would be the first the player hears of that thing.
func refusal(command: String, args: Array[String]) -> String:
	if not shut():
		return ""
	var ok := command in PLAIN
	match command:
		"spawn":
			ok = args.size() in [1, 2] and args[0] in enemies() and (args.size() == 1 or args[1].is_valid_int())
		"give":
			ok = args.size() in [1, 2] and args[0] in items()
		"relic":
			ok = args.size() == 1 and Relics.has(args[0]) and Relics.part_of(args[0]) in items()
		"stage":
			ok = args.size() == 1 and args[0].is_valid_int() and args[0].to_int() in stages()
		"tune":
			ok = not args.is_empty() and (args[0] == "reset" or args[0] in Values.MOVEMENT)
	return "" if ok else HIDDEN


func _register(commands) -> void:
	commands.add("minute", "[minutes]", "set how long this park has been going, for the spawn director only", _cmd_minute)
	commands.add("director", "[key <value|reset>]", "read or change one spawn director value", _cmd_value.bind(Values.DIRECTOR))
	if not values.keys_of(Values.CAMERA).is_empty():
		commands.add("camera", "[key <value|reset>]", "read or change one camera value", _cmd_value.bind(Values.CAMERA))
	if not values.keys_of(Values.FEEL).is_empty():
		commands.add("feel", "[key <value|reset>]", "read or change how the ball answers a key", _cmd_value.bind(Values.FEEL))
	commands.add("pin", "[key|off]", "the value that [ and ] change while you roll", _cmd_pin)
	commands.add("values", "[copy|reset]", "copy every changed value, or put them all back", _cmd_values)


func _director() -> Variant:
	return _game.world.director if _game.flow.in_stage() else null


func pressure_text() -> String:
	var director = _director()
	if director == null:
		return NO_RUN
	return "Minute %.1f: step %d. A group every %.1f s, up to %d enemies at once." % [
		director.stage_time / 60.0, director.tier(), director.interval(), director.cap()]


func _cmd_minute(args: Array[String]) -> Variant:
	var director = _director()
	if director == null:
		return "!" + NO_RUN
	if not args.is_empty():
		if not args[0].is_valid_float() or args[0].to_float() < 0.0:
			return "!minute takes a number from 0 up"
		director.set_clock(minf(args[0].to_float(), MAX_MINUTE) * 60.0)
	return {"ok": true, "text": pressure_text(),
		"data": {"clock": director.stage_time, "tier": director.tier(), "interval": director.interval(), "cap": director.cap()}}


func _cmd_value(args: Array[String], head: String) -> String:
	var keys := values.keys_of(head)
	if args.is_empty():
		return "%s: %s" % [head, ", ".join(keys.map(func(key: String) -> String: return "%s %s" % [key, Values.text_of(values.read(key))]))]
	if not args[0] in keys:
		return "!%s takes %s" % [head, ", ".join(keys)]
	if args.size() < 2 or not (args[1] == "reset" or args[1].is_valid_float()):
		return "!%s %s takes a number, or reset" % [head, args[0]]
	if args[1] == "reset":
		values.reset(args[0])
	else:
		values.write(args[0], args[1].to_float())
	return _value_text(args[0])


func _value_text(key: String) -> String:
	return "%s = %s (was %s)" % [key, Values.text_of(values.read(key)), Values.text_of(values.rows[key].was)]


func _cmd_pin(args: Array[String]) -> String:
	if not args.is_empty():
		if args[0] != "off" and not (values.rows.has(args[0]) and _listed(args[0])):
			return "!no value of that name to pin"
		_settle()
		pinned = "" if args[0] == "off" else args[0]
		_sync_readout()
	return "nothing pinned" if pinned == "" else "pinned %s: [ less, ] more" % pinned


func _listed(key: String) -> bool:
	return values.rows[key].head != Values.TUNE or Values.MOVEMENT.has(key)


func _cmd_values(args: Array[String]) -> String:
	if not args.is_empty() and args[0] == "reset":
		for key in values.all_changed():
			values.reset(key)
		return "every value is back to what it was"
	var text := values.summary()
	if text == "":
		return "nothing is changed"
	if not args.is_empty() and args[0] == "copy" and DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(text)
	return text


# [ and ] turn the pinned value while the drawer is shut. They are the sound effects' volume keys otherwise.
func nudged_by(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or pinned == "" or not key.physical_keycode in [LESS, MORE] or not _game.flow.in_play():
		return false
	if key.pressed:
		values.nudge(pinned, 1 if key.physical_keycode == MORE else -1)
		_owed = true
		_sync_readout()
	else:
		_settle()
	return true


# One line in the log for a whole press, however long the key was down.
func _settle() -> void:
	if _owed:
		_owed = false
		_console.commands.run_one_detailed(values.command(pinned))


func _build_readout() -> void:
	_readout = PanelContainer.new()
	_readout.name = "PinnedValue"
	_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readout.add_theme_stylebox_override("panel", UiTokens.plate(UiTokens.ACCENT))
	_readout.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, UiTokens.GAP_L)
	_readout_text = _words("", UiTokens.BODY)
	_readout.add_child(_readout_text)
	add_child(_readout)
	_readout.visible = false


func _sync_readout() -> void:
	_readout.visible = pinned != "" and not _console.open and _game.flow.in_play()
	if _readout.visible:
		_readout_text.text = "[ less   %s %s   more ]   was %s" % [values.rows[pinned].label, Values.text_of(values.read(pinned)),
			Values.text_of(values.rows[pinned].was)]


func _process(delta: float) -> void:
	if not _game.sandbox:
		return
	_wait -= delta / maxf(Engine.time_scale, 0.05)
	if _wait > 0.0:
		return
	_wait = REFRESH_S
	_sync_readout()
	if _console.open:
		_settle()
	if is_instance_valid(_clock) and _console.shown_tab() == TAB:
		_clock.text = pressure_text()


func _table_id() -> String:
	for id in _game.TABLES:
		if _game.TABLES[id] == _game.ctx.stages:
			return id
	return ""


func fill(page: Control) -> void:
	if not _game.sandbox:
		page.add_child(_words(CLOSED))
		return
	fill_switch(page)
	_fill_help(page)
	_fill_room(page)
	var kinds := enemies()
	var parts := items()
	var parks := stages()
	if kinds.is_empty() and parts.is_empty() and parks.is_empty():
		page.add_child(_words(NOTHING))
	else:
		_fill_enemies(page, kinds)
		_fill_items(page, parts)
		_fill_stages(page, parks)
	_fill_clock(page)
	_section(page, "Spawning")
	_fill_rows(page, Values.DIRECTOR)
	_section(page, "Movement")
	_fill_rows(page, Values.TUNE)
	if not values.keys_of(Values.FEEL).is_empty():
		_section(page, "How the ball answers")
		_fill_rows(page, Values.FEEL)
	if not values.keys_of(Values.CAMERA).is_empty():
		_section(page, "Camera")
		_fill_rows(page, Values.CAMERA)
	var ends := _flow(page)
	ends.add_child(_button("Copy these values", _do.bind("values copy")))
	ends.add_child(_button("Reset all values", _do.bind("values reset")))


# The other tabs that name enemies have the same switch.
func fill_switch(page: Control) -> void:
	if _asking:
		page.add_child(_words(ASK))
		var answers := _flow(page)
		answers.add_child(_button("Show them", show_everything.bind(true)))
		answers.add_child(_button("Keep them hidden", _ask.bind(false)))
	elif _everything:
		_flow(page).add_child(_button("Hide what I have not met", show_everything.bind(false)))
	else:
		_flow(page).add_child(_button("Show everything", _ask.bind(true)))


func _fill_help(page: Control) -> void:
	var help := _flow(page)
	for pair in [["No damage: %s" % ("on" if _console.fight.god else "off"), "god"], ["Heal", "heal"], ["Clear enemies", "clear"]]:
		help.add_child(_button(pair[0], _do.bind(pair[1])))


func _fill_room(page: Control) -> void:
	var room = _game.get_node_or_null(ROOM)
	if room == null:
		return
	_section(page, "Prototypes")
	page.add_child(_words("F9 shows the card with their keys."))
	var rows := {}
	for i in room.entries.size():
		rows[room.entries[i].title] = room.turn_to.bind(i)
	_fill_list(page, rows)


func _ask(on: bool) -> void:
	_asking = on
	_console.show_tab(_console.shown_tab())


func _fill_enemies(page: Control, kinds: Array) -> void:
	_section(page, "Enemies")
	if kinds.is_empty():
		page.add_child(_words(NOTHING))
		return
	var count := SpinBox.new()
	count.min_value = 1
	count.max_value = MAX_COUNT
	count.value = _count
	count.prefix = "How many"  # gone-name-ok
	count.value_changed.connect(func(v: float): _count = int(v))
	page.add_child(count)
	var rows := {}
	for kind in kinds:
		rows[_console.fight.label(kind)] = func(): _do("spawn %s %d" % [kind, _count])
	_fill_list(page, rows)


func _fill_items(page: Control, ids: Array) -> void:
	_section(page, "Items")
	if ids.is_empty():
		page.add_child(_words(NOTHING))
		return
	var rows := {}
	for id in ids:
		var line := "relic %s" % Relics.relic_of(id) if Relics.is_relic(id) else "give %s" % id
		var label := Parts.display_name(id)
		rows[label if not rows.has(label) else "%s (%s)" % [label, id]] = _do.bind(line)
	_fill_list(page, rows)


func _fill_stages(page: Control, parks: Array) -> void:
	_section(page, "Parks")
	if parks.is_empty():
		page.add_child(_words(NOTHING))
		return
	var rows := {}
	for i in parks:
		rows["%d. %s" % [i, _game.ctx.stages.of(i).get("name", "Park")]] = _do.bind("stage %d" % i)
	_fill_list(page, rows)


func _fill_list(page: Control, rows: Dictionary) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	if rows.size() > FIND_FROM:
		var find := LineEdit.new()
		find.placeholder_text = "Find"
		find.add_theme_font_size_override("font_size", UiTokens.CAPTION)
		find.text_changed.connect(func(text: String):
			for button in grid.get_children():
				button.visible = text == "" or button.text.containsn(text))
		page.add_child(find)
	page.add_child(grid)
	for label in rows:
		var button := _button(label, rows[label])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		grid.add_child(button)


func _fill_clock(page: Control) -> void:
	_section(page, "Difficulty minute")
	_clock = _words(pressure_text())
	page.add_child(_clock)
	var minutes := _flow(page)
	for m in MINUTES:
		minutes.add_child(_button(str(m), _do.bind("minute %d" % m)))


func _fill_rows(page: Control, head: String) -> void:
	for key in values.keys_of(head):
		_fill_row(page, key)


func _fill_row(page: Control, key: String) -> void:
	var row: Dictionary = values.rows[key]
	var title := _words("")
	page.add_child(title)
	var line := HBoxContainer.new()
	page.add_child(line)
	var slider := HSlider.new()
	slider.name = key
	slider.min_value = row.min
	slider.max_value = row.max
	slider.step = row.step
	slider.set_value_no_signal(values.read(key))
	slider.scrollable = false
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(slider)
	var pin := _button("Unpin" if pinned == key else "Pin", _do.bind("pin %s" % ("off" if pinned == key else key)))
	pin.tooltip_text = "Then [ and ] change it while you roll."
	line.add_child(pin)
	var back := _button("Reset", _do.bind("tune %s %s" % [key, Values.text_of(row.was)] if row.head == Values.TUNE else "%s %s reset" % [row.head, key]))
	line.add_child(back)
	var sync := func():
		var on := values.changed(key)
		title.text = "%s  %s%s" % [row.label, Values.text_of(values.read(key)), "  (was %s)" % Values.text_of(row.was) if on else ""]
		back.disabled = not on
	sync.call()
	slider.value_changed.connect(func(v: float):
		values.write(key, v)
		sync.call())
	slider.drag_ended.connect(func(moved: bool):
		if moved:
			_do(values.command(key)))


func _do(line: String) -> void:
	_console.run(line, false)
	_console.show_tab(TAB)


func _section(page: Control, text: String) -> void:
	var label := _words(text, UiTokens.BODY)
	label.custom_minimum_size.y = 30.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	page.add_child(label)


func _flow(page: Control) -> HFlowContainer:
	var flow := HFlowContainer.new()
	page.add_child(flow)
	return flow


func _words(text: String, size := UiTokens.CAPTION) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if size == UiTokens.CAPTION else TextServer.AUTOWRAP_OFF
	label.add_theme_font_override("font", UiFonts.bold())
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", UiTokens.hand(HAND).ink)
	return label


func _button(text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", UiTokens.CAPTION)
	button.pressed.connect(pressed)
	return button
