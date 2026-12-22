extends SceneTree

# Rule: while something loads, only the keys on the screen count. Every other press is swallowed,
# also one that was made during a freeze and arrives once the load is over.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const LoadingKeys := preload("res://src/ui/loading_keys.gd")

var t := T.new("loading_keys_test")


class Ear extends Node:
	var heard: Array[int] = []

	func _input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed:
			heard.append(event.physical_keycode)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _any_screen()
	await _title()
	quit(t.verdict())


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		root.push_input(event)


func _any_screen() -> void:
	var state := {"loading": true, "back": 0}
	var keys := LoadingKeys.new()
	root.add_child(keys)
	keys.set_process(false)
	keys.add(func() -> bool: return state.loading, func(event: InputEvent) -> void:
		state.back += int(event.physical_keycode == KEY_ESCAPE))
	var ear := Ear.new()
	root.add_child(ear)
	keys.step(0)
	_press(KEY_N)
	_press(KEY_ESCAPE)
	t.eq("a later node does not hear a press while something loads", ear.heard, [] as Array[int])
	t.eq("the key the screen shows still acts, once", state.back, 1)
	state.loading = false
	_press(KEY_K)
	keys.step(5000000)
	_press(KEY_K)
	t.eq("presses out of a frozen frame are swallowed after the load too", ear.heard, [] as Array[int])
	t.eq("and do not reach the screen that waited", state.back, 1)
	keys.step(5016000)
	_press(KEY_K)
	t.eq("after one short frame the keys are back", ear.heard, [KEY_K] as Array[int])
	keys.queue_free()
	ear.queue_free()
	await process_frame


func _title() -> void:
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or not game.gameplay_ready():
		await process_frame
	await process_frame
	game.staged_boot_override = true
	game.screen_key(KEY_K)
	t.check("the title waits for Camp", game.play_pending())
	var live: Array = game.screens.find_children("*", "BaseButton", true, false).filter(
		func(button): return button.is_visible_in_tree() and not button.disabled)
	t.eq("no button of the title can be pressed meanwhile", live.size(), 0)
	for key in [KEY_N, KEY_O, KEY_L, KEY_SPACE]:
		_press(key)
	t.check("no other key changes where it goes", game.play_pending() and game.flow.state_name() == "title"
		and not game.screens.overlay_open() and game.camp_hub != null)
	_press(KEY_ESCAPE)
	t.check("Esc takes the wish back", not game.play_pending())
	for i in 30:
		await process_frame
	t.check("and Camp does not open later", not game.camp_hub.walking and not game.screens.button_for("start").disabled)
	game.queue_free()
	await process_frame
