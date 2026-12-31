extends SceneTree
# guards: src/game.gd _on_settling_changed pause_wanted _setup_gameplay_controls

# A player who presses keys under the loading screen.
# - While it is up the start card is hidden and a key takes nothing from it; the same key afterwards does.
# - A change of state while it has time stopped frees the mouse; when it lets time go, the camera has the
#   mouse again, unless a menu holds the pointer.
# A test has no window, so PointerGame keeps the answer game.gd gives capture_mouse, as in
# start_card_pointer_test.

const Game := preload("res://src/game.gd")
const Profile := preload("res://src/core/profile.gd")
const T := preload("res://tests/support/t.gd")

class PointerGame extends "res://src/game.gd":
	var captured := false

	func capture_mouse(capture: bool) -> void:
		captured = capture

	func mouse_captured() -> bool:
		return captured


var t := T.new("loading_screen_input_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = PointerGame.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	var profile := Profile.new("user://loading_screen_input_test/unused.json")
	profile.load_profile()
	profile.can_save = false
	game.ctx.profile = profile
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.test_mode = false
	game.bot_driven = false
	# Where a rack stands the gift hangs on it and no card comes. The card is for a map without one.
	game.build.racks.clear()
	game.flow.show_start_card()
	await _frames(2)
	await _card_under_loading()
	_mouse_after_loading()
	game.free()
	quit(t.verdict())


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _press(code: Key) -> void:
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = code
	key.physical_keycode = code
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await _frames(2)


func _card_under_loading() -> void:
	var take = game.launch_take
	t.check("guard: the start card is up", game.flow.start_card.showing())
	# Held still, so that the screen stays up for as long as the key takes. The game asks for the
	# card again whenever something changes under it.
	take.process_mode = Node.PROCESS_MODE_DISABLED
	take.phase = take.HOLD
	game.flow.show_start_card()
	await _press(KEY_1)
	t.check("under the loading screen the card is hidden", not game.flow.start_card.showing())
	t.eq("a key there takes no card", String(game.run.start_pick.get("taken", "")), "")
	take.phase = take.IDLE
	take.process_mode = Node.PROCESS_MODE_INHERIT
	game.flow.show_start_card()
	await _press(KEY_1)
	t.check("the same key once the screen is gone takes it", String(game.run.start_pick.get("taken", "")) != "")


# The screen says when it stops time and when it lets it go.
func _settle(on: bool) -> void:
	game.launch_take.settling = on
	game.launch_take.settling_changed.emit()


func _mouse_after_loading() -> void:
	game.recapture_mouse()
	t.check("guard: a run in play holds the mouse", game.captured)
	_settle(true)
	t.check("guard: the loading screen stops time", paused)
	game.ctx.events.flow_changed.emit(game.flow.state_name())
	t.check("guard: a change of state under it frees the mouse", not game.captured)
	_settle(false)
	t.check("when it lets time go, the camera has the mouse again", game.captured and not paused)
	game.set_menu_held(true)
	game.capture_mouse(false)
	_settle(true)
	_settle(false)
	t.check("a menu that holds the pointer keeps it", not game.captured)
	game.set_menu_held(false)
