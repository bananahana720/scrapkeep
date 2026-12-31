# smoke: fixed-fps=60
extends SceneTree
# guards: src/ui/screens.gd accepts_yet _on_flow_changed
# guards: src/game.gd pad_screen_key screen_key
# guards: src/core/flow.gd _forget_last_run

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const WonRun := preload("res://tests/support/won_run.gd")
const T := preload("res://tests/support/t.gd")

# After the ride in the hole "To supper" is the only button, so every accept key takes it, sent the way
# a device sends it (src/game.gd), but not one that was on its way as the page opened. A supper broken off for the title leaves nothing behind: a later
# won run's pictures close on its numbers (src/ui/screens.gd).

var _game
var _t := T.new("summary_supper_keys_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	await _accepts("gamepad A", pad)
	var enter := InputEventKey.new()
	enter.keycode = KEY_KP_ENTER
	enter.physical_keycode = KEY_KP_ENTER
	await _accepts("the numpad's Enter", enter)
	await _too_soon("gamepad A", pad)
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.physical_keycode = KEY_SPACE
	await _too_soon("Space", space)
	await _broken_off()
	quit(_t.verdict())


func _accepts(name: String, event: InputEvent) -> void:
	await _start()
	await _to_supper_numbers()
	# A test's game ignores devices; from here the event has to travel as a player's does.
	_game.test_mode = false
	await _tap(event)
	var seq = _game.screens.ending_sequence
	_t.check("%s takes the player to supper" % name, is_instance_valid(seq) and seq.active and not _game.flow.supper_due,
		"supper due %s, pictures %s" % [_game.flow.supper_due, is_instance_valid(seq)])
	_game.free()


# The player is still tapping jump as the ride ends: the first tap leaves the numbers up, a later one leads on.
func _too_soon(name: String, event: InputEvent) -> void:
	await _start()
	await WonRun.beat(_game, WonRun.final_world(_game))
	_t.check("the won run reaches its numbers", await WonRun.ride_to_summary(_game), _game.flow.state_name())
	_game.step_summary_latch()
	_t.check("nothing held keeps the page shut", not _game.summary_shut())
	_game.test_mode = false
	await _tap(event)
	_t.check("%s does nothing as the numbers open" % name, _game.flow.supper_due
		and not is_instance_valid(_game.screens.ending_sequence))
	await WonRun.frames(_game, 40)
	await _tap(event)
	_t.check("%s leads on once they have stood a moment" % name, not _game.flow.supper_due
		and is_instance_valid(_game.screens.ending_sequence))
	_game.free()


func _tap(event: InputEvent) -> void:
	var press := event.duplicate()
	press.set("pressed", true)
	Input.parse_input_event(press)
	await WonRun.frames(_game, 5)
	var release := event.duplicate()
	release.set("pressed", false)
	Input.parse_input_event(release)
	await WonRun.frames(_game, 5)


func _broken_off() -> void:
	await _start()
	await _to_supper_numbers()
	_game.flow.go_to_supper()
	await WonRun.frames(_game, 10)
	_t.check("supper is up", is_instance_valid(_game.screens.ending_sequence))
	_game.flow.show_title()
	await WonRun.frames(_game, 5)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await WonRun.frames(_game, 5)
	_game.flow.victory_lap = false
	await WonRun.beat(_game, WonRun.final_world(_game))
	await WonRun.until(_game, func(): return _game.flow.state_name() == "summary")
	_t.check("the later run ends in its pictures", is_instance_valid(_game.screens.ending_sequence))
	await WonRun.skip_pictures(_game)
	_t.eq("and they close on its numbers, not on the title", _game.flow.state_name(), "summary")
	_game.free()


func _start() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await WonRun.frames(_game, 2)
	Harness.boot(_game)
	await WonRun.frames(_game, 5)


func _to_supper_numbers() -> void:
	await WonRun.beat(_game, WonRun.final_world(_game))
	_t.check("the won run reaches its numbers", await WonRun.ride_to_summary(_game), _game.flow.state_name())
	_t.check("and they owe a supper", _game.flow.supper_due)
	await WonRun.frames(_game, 60)
	_game.step_summary_latch()
