extends SceneTree

const SaveFolder := preload("res://src/core/save_folder.gd")
const Game := preload("res://src/game.gd")
const DevConsole := preload("res://src/dev/dev_console.gd")
const Page := preload("res://src/dev/sandbox_page.gd")
const Values := preload("res://src/dev/sandbox_values.gd")
const Director := preload("res://src/world/director.gd")
const Parts := preload("res://src/build/parts.gd")
const Recorder := preload("res://src/dev/run_telemetry.gd")
const WordBudget := preload("res://src/core/word_budget.gd")
const T := preload("res://tests/support/t.gd")

const MET := "chaser"
const UNMET := "lobber"

var _t := T.new("sandbox_page_test")
var _game
var _console
var _page
var _real := "user://sandbox-page-test-%d" % OS.get_process_id()
var _found := ""
var _unfound := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_untouched_director()
	_check_camera_values()
	_check_save_folders()
	_write_real_save()
	var before := _real_bytes()

	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_check_plain_dev()
	_game.sandbox = true
	_mount()
	_check_nothing_met()
	_page.known.read(_real, "park")
	_check_locked()
	_start_run()
	await process_frame
	await _check_actions()
	await _check_nudge()
	_check_own_sheets()
	_check_room()
	_check_everything()
	_check_new_run_marks()
	_t.eq("reading the real save changes no byte of it", _real_bytes(), before)

	_console.free()
	_check_plain_marks()
	_check_log_keeps_the_mark()
	for file in DirAccess.get_files_at(_real):
		DirAccess.remove_absolute(_real.path_join(file))
	DirAccess.remove_absolute(_real)
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _mount() -> void:
	_console = DevConsole.new()
	_game.add_child(_console)
	_console.setup(_game)
	_page = _console.sandbox


func _write_real_save() -> void:
	var ids: Array = Parts.all_rows().keys()
	_found = ids[0]
	_unfound = ids[1]
	DirAccess.make_dir_recursive_absolute(_real)
	_put("profile.json", JSON.stringify({"stats": {"met.%s" % MET: 1.0, "met.%s" % UNMET: 0.0}}))
	_put("reward-finds.json", JSON.stringify([_found]))
	_put("runs.ndjson", "\n".join([
		JSON.stringify({"table": "park", "stages": [{"stage": 1, "part_ids_at_exit": null}, {"stage": 2, "part_ids_at_exit": []}]}),
		JSON.stringify({"table": "alpha", "stages": [{"stage": 4}]}),
		JSON.stringify({"table": "park", "sandbox": true, "stages": [{"stage": 5, "part_ids_at_exit": [_unfound]}]}),
		"{broken"]))


func _put(file: String, text: String) -> void:
	var out := FileAccess.open(_real.path_join(file), FileAccess.WRITE)
	out.store_string(text)
	out.close()


func _real_bytes() -> Dictionary:
	var out := {}
	for file in DirAccess.get_files_at(_real):
		out[file] = FileAccess.get_file_as_bytes(_real.path_join(file)).hex_encode()
	return out


# Every word the drawer holds, tooltips and hints too.
func _words() -> String:
	var out := PackedStringArray()
	for node in _console.find_children("*", "", true, false):
		if node.is_queued_for_deletion() or not node is Control:
			continue
		out.append(node.tooltip_text)
		for field in ["text", "placeholder_text", "prefix"]:
			if field in node and node.is_visible_in_tree():
				out.append(String(node.get(field)))
	return "\n".join(out)


func _log() -> String:
	return _console.find_children("*", "RichTextLabel", true, false)[0].get_parsed_text()


func _typing() -> bool:
	for box in _console.find_children("*", "LineEdit", true, false):
		if box.is_visible_in_tree() and "help" in box.placeholder_text:
			return true
	return "Tab completes" in _words()


func _button(text: String) -> Button:
	for node in _console.find_children("*", "Button", true, false):
		if node.text == text and not node.is_queued_for_deletion():
			return node
	return null


func _press(text: String) -> void:
	var button := _button(text)
	_t.check("the page has the button '%s'" % text, button != null, "")
	if button != null:
		button.pressed.emit()


func _ask(line: String) -> Dictionary:
	return _console.commands.run_one_detailed(line)


func _marks() -> Array:
	return _game.run.get_meta("sandbox_log", []).map(func(row): return row.what)


func _start_run() -> void:
	_game.flow.press_start()
	_game.flow.choose_class(0)


func _check_untouched_director() -> void:
	var plain := Director.new(7)
	var handed_back := Director.new(7)
	for key in Director.PRESSURE_KEYS:
		handed_back.set_dev_scale(key, 1.7)
		handed_back.set_dev_scale(key, 1.0)
	var same := true
	for breath in [""] + Director.BREATH.keys():
		for d in [plain, handed_back]:
			d.breath = breath
			d.pressure_row = {"pack_scale": 1.1, "interval_scale": 0.9, "elite_rate": 1.3}
			for key in Director.PRESSURE_KEYS:
				var row: Dictionary = Director.BREATH.get(breath, Director.BREATH_NORMAL)
				same = same and d.scale(key) == float(d.pressure_row.get(key, 1.0)) * float(row.get(key, 1.0))
	_t.check("without a sandbox value every director factor is the park's own, to the last bit", same, "")
	var sent := [[], []]
	for i in 6000:
		sent[0].append_array(plain.advance(1.0 / 60.0, 3, Vector2.ZERO, Vector2(9.0, 2.0)))
		sent[1].append_array(handed_back.advance(1.0 / 60.0, 3, Vector2.ZERO, Vector2(9.0, 2.0)))
	_t.check("the director sends enemies in that time", not sent[0].is_empty(), "")
	_t.check("a value handed back leaves the same enemies in the same places", sent[0] == sent[1], "")
	plain.set_dev_scale("interval_scale", 0.5)
	_t.check("a director value acts", plain.scale("interval_scale") == handed_back.scale("interval_scale") * 0.5, "")

	var clock := Director.new(7)
	clock.set_clock(100.0)
	clock.set_clock(300.0)
	_t.eq("minute 5 is step 6", clock.tier(), 6)
	_t.eq("a jump tells one rise", clock.take_threat_rises(), [6])
	clock.advance(1.0 / 60.0, 0)
	_t.eq("and no more after it", clock.take_threat_rises(), [])
	clock.set_clock(0.0)
	_t.eq("a jump back tells none", [clock.tier(), clock.take_threat_rises()], [0, []])
	clock.advance(46.0, 0)
	_t.eq("the next step is told again", clock.take_threat_rises(), [1])


class Sheet:
	extends Resource
	@export_range(4.5, 12.0, 0.1) var rest_arm := 7.5
	@export_range(1.0, 3.0, 0.5) var another := 2.0


func _check_camera_values() -> void:
	var sheet := Sheet.new()
	var values := Values.new()
	values.add_sheet(Values.CAMERA, sheet)
	_t.eq("the camera's sheet brings its range", [values.keys_of(Values.CAMERA), values.rows["rest_arm"].min, values.rows["rest_arm"].max,
		values.rows["rest_arm"].step], [["rest_arm"], 4.5, 12.0, 0.1])
	values.write("rest_arm", 99.0)
	_t.eq("a value stays in it", [sheet.rest_arm, values.read("rest_arm"), values.all_changed()], [12.0, 12.0, ["rest_arm"]])
	_t.eq("it copies as a command", values.command("rest_arm"), "camera rest_arm 12")
	values.reset("rest_arm")
	_t.eq("reset gives the shipped one back", sheet.rest_arm, 7.5)


# The real sheets, through the typed commands: the live copy changes, the shipped file does not.
func _check_own_sheets() -> void:
	for row in [[Values.FEEL, Values.FEEL_LABELS, "jump_buffer", 0.3], [Values.CAMERA, Values.CAMERA_LABELS, "rest_arm", 9.0]]:
		var head: String = row[0]
		var key: String = row[2]
		var path: String = Values.SHEETS[head]
		if not ResourceLoader.exists(path):
			continue
		var sheet = load(path)
		var shipped: float = load(sheet.SHIPPED).get(key)
		_t.eq("%s: every named value is there" % head, _page.values.keys_of(head).size(), row[1].size())
		_ask("%s %s %s" % [head, key, row[3]])
		_t.eq("%s: the game's live copy changes, the shipped one stays" % head, [sheet.live().get(key), load(sheet.SHIPPED).get(key)], [row[3], shipped])
		_ask("%s %s reset" % [head, key])
		_t.eq("%s: and goes back" % head, sheet.live().get(key), shipped)


func _check_save_folders() -> void:
	for row in [[true, "user://sandbox"], [false, SaveFolder.DIR]]:
		var game = Game.new()
		game.table = "park"
		game.sandbox = row[0]
		game.choose_save_folder()
		_t.eq("the save folder with sandbox %s" % row[0], game.storage_dir, row[1])
		game.free()
	_t.check("the sandbox has its folder", DirAccess.dir_exists_absolute("user://sandbox"), "")


func _check_plain_dev() -> void:
	_mount()
	_console.set_open(true)
	_console.show_tab("Sandbox")
	_t.check("under plain --dev the page says how to start it", Page.CLOSED in _words(), "")
	_t.eq("and holds that one line", _console.find_children("Pinned*", "", true, false).size() + int(_button("Show everything") != null), 0)
	_t.check("its commands are not there", not _console.commands.has("minute") and not _console.commands.gate.is_valid(), "")
	_t.check("the other tabs are", _button("Look").is_visible_in_tree(), "")
	_page.known.read(_real, "park")
	_console.show_tab("Fight")
	_t.check("the Fight tab offers an enemy that was met", _button(_console.fight.label(MET)) != null, "")
	_t.check("and says nothing of one that was not", _button(_console.fight.label(UNMET)) == null and not UNMET in _words(), "")
	_press("Show everything")
	_t.check("there too it asks first", Page.ASK in _words() and _button(_console.fight.label(UNMET)) == null, "")
	_press("Show them")
	_t.check("and then shows it, on the same tab", _button(_console.fight.label(UNMET)) != null, "")
	_console.set_open(false)
	_console.free()


func _check_nothing_met() -> void:
	_page.known.read("user://no-such-folder", "park")
	_console.set_open(true)
	_t.check("with no save the page says so", Page.NOTHING in _words(), "")
	_t.eq("and lists nothing", [_page.enemies(), _page.items(), _page.stages()], [[], [], []])


func _check_locked() -> void:
	_console.show_tab("Sandbox")
	_t.eq("only what the real save met is listed", [_page.enemies(), _page.items(), _page.stages()], [[MET], [_found], [1, 2]])
	_t.check("the command line, its hint and the tabs are hidden",
		not _typing() and not _button("Fight").is_visible_in_tree(), "")
	for line in ["spawn %s" % UNMET, "spawn lob", "spawn %s 1 zzz" % MET, "give %s" % _unfound, "give a", "stage 3", "stage crown", "kinds", "help",
			"catalog", "boss", "tune", "tune zzz 1", "nonsense", "panel zzz", "relic zzz"]:
		_t.eq("'%s' is refused without a name" % line, _ask(line).text, "!" + Page.HIDDEN)
	var said := _words() + "\n" + _log()
	for kind in _console.fight.kinds():
		if kind != MET:
			var label: String = _console.fight.label(kind)
			_t.check("the shut page does not say %s" % kind, not label in said and (kind == UNMET or not kind in said), "")
	for i in range(3, int(_game.ctx.stages.COUNT) + 1):
		_t.check("nor the name of park %d" % i, not String(_game.ctx.stages.of(i).name) in said, "")
	_t.check("nor a part that was not found", not Parts.display_name(_unfound) in said, "")
	for node in _page.get_parent().find_children("*", "Label", true, false):
		if node.is_visible_in_tree() and node.get_theme_font_size("font_size") < WordBudget.CAPTION_MIN_PX:
			_t.check("words are large enough", false, node.text)


func _check_actions() -> void:
	_t.check("a sandbox run is marked from its start", _game.run.get_meta("sandbox", false) and _game.run.extra.get("sandbox") == true, "")
	_t.eq("with an empty log", _marks(), [])
	var before: int = _console.fight.living().size()
	_press(_console.fight.label(MET))
	_t.eq("an enemy button brings one", _console.fight.living().size(), before + 1)
	_press(Parts.display_name(_found))
	_t.check("an item button gives it", _found in _game.run.parts, str(_game.run.parts))
	_t.eq("both are in the run's log", _marks(), ["spawn", "give"])

	var times := [_game.run.run_time, _game.run.stage_time]
	_press("5")
	_t.eq("a minute button sets the director's clock", _game.world.director.stage_time, 300.0)
	_t.eq("and no clock of the run", [_game.run.run_time, _game.run.stage_time], times)
	_t.check("the page tells the pressure", "Minute 5.0: step 6." in _words(), "")

	_t.check("director value set", _ask("director interval_scale 0.5").ok and _ask("director near_cap 9").ok, "")
	var slider: HSlider = _console.find_children("cruise", "HSlider", true, false).filter(func(n): return not n.is_queued_for_deletion())[0]
	slider.value = 20.0
	_t.eq("a slider sets the movement value at once", _game.tuning.base("cruise"), 20.0)
	slider.drag_ended.emit(true)
	_t.eq("letting it go is logged", _marks().slice(2), ["minute", "director", "director", "tune"])
	var log_row: Dictionary = _game.run.get_meta("sandbox_log")[-1]
	_t.eq("a log row has its three fields", [log_row.keys(), log_row.args], [["t", "what", "args"], "cruise 20"])
	var copied: String = _ask("values copy").text
	for line in ["interval_scale = 0.5 (was 1)", "director near_cap 9", "cruise = 20 (was 14)", "tune cruise 20"]:
		_t.check("the copy holds '%s'" % line, line in copied, copied)
	_t.check("and nothing unchanged", not "gravity" in copied, copied)

	var old = _game.world.director
	_press("2. %s" % _game.ctx.stages.of(2).name)
	await process_frame
	_t.eq("a park button goes there", _game.run.stage, 2)
	var director = _game.world.director
	_t.check("the new park has its own director", director != old, "")
	_t.eq("the values are still set there", [director.dev_scale("interval_scale"), director.near_fighter_cap, _game.tuning.base("cruise")], [0.5, 9, 20.0])
	_t.check("its clock is its own", director.stage_time < 300.0, "")
	_press("Reset all values")
	_t.eq("reset returns the defaults", [director.dev_scale("interval_scale"), director.near_fighter_cap, _game.tuning.base("cruise"),
		_page.values.all_changed()], [1.0, Director.NEAR_FIGHTER_CAP, 14.0, []])


func _key(code: Key, pressed: bool) -> bool:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	return _page.nudged_by(event)


func _check_nudge() -> void:
	_console.set_open(false)
	_t.check("with nothing pinned the keys stay the volume's", not _key(KEY_BRACKETRIGHT, true), "")
	_ask("pin gravity")
	var logged := _marks().size()
	_t.check("a pinned value takes the keys", _key(KEY_BRACKETRIGHT, true) and _key(KEY_BRACKETRIGHT, true), "")
	_t.eq("] adds a step each time", _game.tuning.base("gravity"), 27.0)
	_t.check("the readout names it", "Gravity 27" in _words() and "was 26" in _words(), "")
	_t.eq("nothing is logged while the key is down", _marks().size(), logged)
	_key(KEY_BRACKETRIGHT, false)
	_t.eq("one line when it is let go", _marks().slice(logged), ["tune"])
	_key(KEY_BRACKETLEFT, true)
	_key(KEY_BRACKETLEFT, false)
	_t.eq("[ takes one away", _game.tuning.base("gravity"), 26.5)
	_ask("values reset")
	_ask("pin off")
	_t.check("unpinned, the keys are free again", not _key(KEY_BRACKETRIGHT, true), "")
	await process_frame


class Room:
	extends Node
	var entries := [{"title": "One"}, {"title": "Two"}]
	var turned := -1

	func turn_to(index: int) -> void:
		turned = index


func _check_room() -> void:
	_console.set_open(true)
	_console.show_tab("Sandbox")
	_t.check("without a test room the page has no word of it", not "Prototypes" in _words(), "")
	var room := Room.new()
	room.name = Page.ROOM
	_game.add_child(room)
	_console.show_tab("Sandbox")
	_press("Two")
	_t.eq("a prototype's button turns the room to it", room.turned, 1)
	room.free()


func _check_everything() -> void:
	_console.set_open(true)
	_console.show_tab("Sandbox")
	_press("Show everything")
	_t.check("it asks first", Page.ASK in _words() and _page.shut(), "")
	_press("Keep them hidden")
	_t.check("and can be told no", _page.shut() and not Page.ASK in _words(), "")
	_press("Show everything")
	_press("Show them")
	_t.check("everything is shown after the yes", not _page.shut() and UNMET in _page.enemies() and _unfound in _page.items(), "")
	_t.eq("every park is listed", _page.stages().size(), int(_game.ctx.stages.COUNT))
	_t.check("the command line and the tabs are back", _typing() and _button("Fight").is_visible_in_tree(), "")
	_t.check("an unmet enemy can be called", _ask("spawn %s" % UNMET).ok, "")
	_press("Hide what I have not met")
	_t.check("hiding wipes the log", _page.shut() and _log() == "" and _console.commands.history.is_empty(), "")


func _check_new_run_marks() -> void:
	_game.events.run_started.emit("x")
	_t.eq("a new sandbox run is marked with a fresh log", [_game.run.get_meta("sandbox", false), _marks()], [true, []])


func _check_plain_marks() -> void:
	_game.sandbox = false
	_game.ctx.calm = false
	_game.run.extra.erase("sandbox")
	_mount()
	_game.events.run_started.emit("x")
	_t.check("a run under plain --dev starts clean", not _game.run.has_meta("sandbox"), "")
	for line in ["status", "help", "tune cruise", "tune", "kinds", "parts", "nonsense", "spawn zzz", "stage 99"]:
		_ask(line)
	_t.check("asking and failing leave it clean", not _game.run.has_meta("sandbox"), str(_marks()))
	for line in ["tune cruise 15", "heal", "spawn chaser", "god on"]:
		_ask(line)
	_t.eq("each change marks it", _marks(), ["tune", "heal", "spawn", "god"])
	_t.check("and the mark is set", _game.run.get_meta("sandbox", false) and _game.run.extra.get("sandbox") == true, "")
	_game.events.run_started.emit("x")
	_game.run.extra.erase("sandbox")
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	_t.eq("what is still on marks the next run", [_marks(), _game.run.get_meta("sandbox_log")[0].args], [["carried"], "god cruise"])
	_ask("god off")
	_ask("tune reset")
	_console.free()


# The console wipes the mark when a new run starts, and at that same signal the run log writes the old run's last row.
# The game mounts the log first, so the log is told first.
func _check_log_keeps_the_mark() -> void:
	var recorder = Recorder.new()
	_game.add_child(recorder)
	recorder.setup(_game)
	recorder.dir = _real
	_mount()
	_game.events.run_started.emit("x")
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	_ask("heal")
	_game.events.run_started.emit("x")
	recorder.finish_writing()
	var ends := Array(FileAccess.get_file_as_string(recorder.file.path).split("\n", false)).map(JSON.parse_string).filter(
		func(row): return row["k"] == "end")
	_t.check("a new run leaves the mark on the old run's last row", ends.size() == 1 and ends[0]["sandbox"] == true, str(ends))
	_t.check("and the new run starts without it", not _game.run.has_meta("sandbox"), "")
	_console.free()

	# Continued without the console: only the save still knows.
	_game.events.run_started.emit("x")
	_game.run.extra["sandbox"] = true
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	recorder.finish_writing()
	var first = JSON.parse_string(FileAccess.get_file_as_string(recorder.file.path).get_slice("\n", 0))
	_t.check("a changed run that goes on without the console is still marked in the log", first["k"] == "run" and first["sandbox"] == true, str(first))
	_game.ctx.run_log.abandon_open_run()
	var lines := FileAccess.get_file_as_string(_game.storage_dir.path_join("runs.ndjson")).split("\n", false)
	_t.check("and in the list of runs", not lines.is_empty() and JSON.parse_string(lines[-1]).get("sandbox") == true, str(lines.size()))
	recorder.free()
