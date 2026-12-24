# smoke: fixed-fps=60 timeout=600s
extends SceneTree

# Play as a player presses it: the game starts in steps behind its card, nothing is switched to a test, and every key
# goes in at the window and comes up again. Only the question whether somebody watches is answered with yes.
#   - Play pressed while the game still loads waits, and the settings opened meanwhile take it back;
#   - so does Camp: the walk begins, no run does;
#   - pressed again it opens the day in Camp with the whole scene, whose first picture no early key prevents;
#   - the launch covers the picture, and one run begins in the first park.

const T := preload("res://tests/support/t.gd")

const WAIT_S := 120

var _t := T.new("play_real_way_test")
var _game
var _runs := [0]


class Watched extends "res://src/game.gd":
	func _take_live() -> bool:
		return not bot_driven


func _initialize() -> void:
	_run.call_deferred()


func _until(done: Callable) -> bool:
	for i in WAIT_S * 60:
		if done.call():
			return true
		await process_frame
	return done.call()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		root.push_input(key)
		await process_frame


func _shot() -> String:
	return _game.camp_morning.shot() if _game.morning_playing() else ""


func _run() -> void:
	_game = Watched.new()
	_game.staged_boot_override = true
	var folder := "user://play-real-way-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(folder)
	_game.storage_dir = folder
	_game.set_meta(&"intro_hold", true)
	root.add_child(_game)
	await _game.prepare()
	await _until(func(): return _game.screens.button_for("start") != null)
	_game.screens.button_for("start").grab_focus()
	await _key(KEY_SPACE)
	_t.check("Play waits while the game loads", _game.play_pending() and not _game.gameplay_ready())
	await _key(KEY_G)
	_t.check("the settings open meanwhile", _game.screens.settings_open())
	await _until(_game.gameplay_ready)
	_game.events.run_started.connect(func(_class_id: String): _runs[0] += 1)
	await _frames(30)
	_t.check("and take Play back", _game.screens.settings_open() and not _game.play_pending() and not _game.morning_playing() and _runs[0] == 0)
	await _key(KEY_ESCAPE)
	_t.check("they close again", not _game.screens.page_open())

	_game.screens.button_for("start").grab_focus()
	await _key(KEY_SPACE)
	_t.check("Play waits for Camp", _game.play_pending() and not _game.camp_hub.built)
	await _key(KEY_K)
	await _until(_game.screens.walking)
	await _frames(30)
	_t.check("Camp takes Play back: the walk begins and no run does", _game.screens.walking() and not _game.play_pending()
		and not _game.morning_playing() and _runs[0] == 0)
	await _key(KEY_ESCAPE)
	await _until(func(): return not _game.screens.walking())
	await _frames(60)

	_game.screens.button_for("start").grab_focus()
	await _key(KEY_SPACE)
	await _until(_game.morning_playing)
	for i in 3:
		await _key(KEY_F)
	_t.check("keys in the dark do not end the scene", _game.morning_playing() and not _game.camp_morning.seen())
	var seen := []
	for i in WAIT_S * 60:
		if _shot() != "" and (seen.is_empty() or seen[-1] != _shot()):
			seen.append(_shot())
		if not _game.morning_playing():
			break
		await process_frame
	_t.eq("the whole scene plays", seen, ["cup", "clock", "ball"])
	_t.check("the launch covers its end", _game.launch_take.busy() and _game.launch_take.live)
	await _until(func(): return _game.flow.in_stage())
	_t.check("and one run begins in the first park", _runs[0] == 1 and _game.run.stage == 1 and _game.camera.cam.current, "%d runs" % _runs[0])
	_t.check("the day counts", _game.camp_morning.seen())
	_game.free()
	quit(_t.verdict())
