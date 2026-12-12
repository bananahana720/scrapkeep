extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Push := preload("res://tests/workshop/push.gd")

# A valid stage entrance makes Continue the default. New run stays a separate choice.

const DIR := "user://ui_continue_test/"
const PATH := DIR + "run.json"

var _game
var _failures := 0


func _initialize() -> void:
	_wipe()
	_run.call_deferred()


func _wipe() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _boot() -> void:
	if _game != null:
		_game.free()
	_game = Game.new()
	_game.test_mode = true
	_game.run_store_path = PATH
	root.add_child(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	await _frames(3)


func _buttons() -> Array:
	var out := []
	for id in ["continue", "start"]:
		var button: Button = _game.screens.button_for(id)
		out.append([id, button.text if button != null else ""])
	return out


# Boots a game that starts a run and leaves at stage 1's entrance, so the file holds a run.
func _save_a_run() -> void:
	await _boot()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(2)


func _bad_file(label: String, text: String, cause: String) -> void:
	_wipe()
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	await _boot()
	var body: String = _game.screens.body_text()
	var no_continue: bool = _game.screens.button_for("continue") == null
	var start: Button = _game.screens.button_for("start")
	_game.screen_key(KEY_C)
	# The title says the run would not load in a sentence; the cause id stays data on the flow (wave 36).
	_report(label, no_continue and start != null and start.text == "New run" and body.contains("The saved run would not load.")
			and _game.flow.saved_run_cause == cause and _game.flow.state_name() == "title",
		"title body \"%s\"; cause %s; buttons %s; after C flow %s" % [body.replace("\n", " | "), _game.flow.saved_run_cause, _buttons(), _game.flow.state_name()])


func _run() -> void:
	await _boot()
	_game.screen_key(KEY_C)
	_report("no saved run", _game.screens.button_for("continue") == null and _game.screens.button_for("start").text == "Play"
			and _game.flow.state_name() == "title",
		"buttons %s; after C flow %s" % [_buttons(), _game.flow.state_name()])

	await _save_a_run()
	await _boot()
	var first: Node = _game.screens.button_for("continue")
	var leads: bool = first != null and first.get_index() == 0 and _game.screens.button_for("start").text == "New run"
	_game.screen_key(KEY_C)
	_report("keyboard continue", leads and _game.flow.state_name() == "stage" and _game.run.stage == 1,
		"buttons before %s, Continue first %s; after C flow %s stage %d" % [["continue", "New run"], leads, _game.flow.state_name(), _game.run.stage])

	await _boot()
	Push.pad(root, JOY_BUTTON_DPAD_DOWN)
	await _frames(2)
	var focus := root.gui_get_focus_owner()
	var on_continue: bool = focus != null and focus == _game.screens.button_for("continue")
	Push.pad(root, JOY_BUTTON_A)
	await _frames(2)
	_report("pad continue", on_continue and _game.flow.state_name() == "stage",
		"d-pad focus on Continue %s; after A flow %s" % [on_continue, _game.flow.state_name()])

	var run_id: String = _game.run.run_id
	for key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		await _boot()
		_game.screen_key(key)
		_report("%s confirms Continue without prior navigation" % OS.get_keycode_string(key),
			_game.flow.in_play() and _game.run.run_id == run_id, _game.flow.state_name())
		_report("the title clears before the kit opens", not _game.screens.visible, str(_game.screens.visible))
	await _boot()
	var start: Button = _game.screens.button_for("start")
	_report("the saved menu shows both shortcuts", start.key == "key_n" and _game.screens.button_for("continue").key == "key_space", str(_buttons()))
	_game.screen_key(KEY_N)
	_report("N still offers a new pilot", _game.flow.state_name() == "class_select", _game.flow.state_name())
	await _boot()
	var confirm := InputEventJoypadButton.new()
	confirm.button_index = JOY_BUTTON_A
	confirm.pressed = true
	root.gui_release_focus()
	_game.screen_key(_game.pad_screen_key(confirm))
	_report("A without focus resumes the same run", _game.flow.in_play() and _game.run.run_id == run_id, _game.flow.state_name())

	await _bad_file("corrupt file", "{ not json", "unreadable")
	await _bad_file("newer schema", JSON.stringify({"schema": 99, "generation": 1, "run": {}}), "newer_schema")
	await _bad_file("invalid run", JSON.stringify({"schema": 1, "generation": 1, "run": {"schema": 1}}), "invalid_run")

	_game.free()
	_wipe()
	print("ui_continue_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
