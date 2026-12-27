# smoke: fixed-fps=60 timeout=360s (boots the game about two dozen times; 144 to 196 s run alone on the Mac Studio)
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const WonRun := preload("res://tests/support/won_run.gd")
const T := preload("res://tests/support/t.gd")

# Whoever has won gets the supper. A quit after the last boss falls, by the menu, by closing the window or
# by the game being killed, leaves a mark in the profile (src/core/flow.gd): the next title has no Continue,
# serves the supper once, and never goes back into the ride. The win is written once.

const DIR := "user://supper_owed_test/"
const PATH := DIR + "run.json"
const MOMENTS := ["during the pictures", "during the ride", "on the numbers"]
const QUITS := ["by the menu", "by closing the window", "by the game being killed"]

var _game
var _runner := ""
var _wins := 0
var _t := T.new("supper_owed_test")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_run.call_deferred()


func _run() -> void:
	for moment in MOMENTS:
		for quit_way in QUITS:
			await _quit_then_boot(moment, quit_way)
	await _eaten_from_the_numbers()
	await _play_waits_for_supper()
	await _play_after_a_closed_ending()
	await _play_while_the_park_loads()
	quit(_t.verdict())


func _quit_then_boot(moment: String, quit_way: String) -> void:
	var where := "%s, quit %s" % [moment, quit_way]
	await _win_until(moment)
	_quit(quit_way)
	_game = await _boot()
	await WonRun.frames(_game, 10)
	_supper_is_served(where)
	var seq = _game.screens.ending_sequence
	if is_instance_valid(seq):
		_t.eq("the pilot who won is at the table (%s)" % where, seq.runner_id, _runner)
		_t.check("the ride's numbers are told only if it was ridden (%s)" % where,
			seq.lap.has("top_speed") == (moment == "on the numbers"), str(seq.lap))
	await _finish_supper(where)
	_game = await _boot()
	await WonRun.frames(_game, 10)
	_t.check("supper is not served twice (%s)" % where, not is_instance_valid(_game.screens.ending_sequence))
	_t.eq("the win is written once (%s)" % where, _wins, 1)
	_game.free()


func _eaten_from_the_numbers() -> void:
	await _win_until("on the numbers")
	_game.step_summary_latch()
	_game.flow.go_to_supper()
	await WonRun.frames(_game, 10)
	_t.check("supper is served from the numbers", is_instance_valid(_game.screens.ending_sequence))
	_quit("by the game being killed")
	_game = await _boot()
	await WonRun.frames(_game, 10)
	_t.check("killed during supper, the title does not serve it again", not is_instance_valid(_game.screens.ending_sequence))
	_game.free()


# The title's Play cannot start another run past a supper still owed.
func _play_waits_for_supper() -> void:
	await _win_until("during the ride")
	_quit("by the game being killed")
	_game = await _boot()
	_game.request_play("start")
	await WonRun.frames(_game, 10)
	_supper_is_served("asked to play")
	await _finish_supper("after asking to play")


# Won, closed at the ending, started again, Play pressed on the menu: the supper comes first and once, and
# only then the next run.
func _play_after_a_closed_ending() -> void:
	await _win_until("during the pictures")
	_quit("by closing the window")
	_game = await _boot()
	await WonRun.frames(_game, 10)
	_game.screen_key(KEY_ENTER)
	await WonRun.frames(_game, 10)
	_supper_is_served("Play pressed on the menu")
	await WonRun.skip_pictures(_game)
	_t.eq("the supper gives way to the menu", _game.flow.state_name(), "title")
	_game.screen_key(KEY_ENTER)
	await WonRun.frames(_game, 10)
	_t.eq("then Play rolls straight in", _game.flow.state_name(), "stage")
	_t.check("with no second supper", not _game.screens.ending_open())
	_shut()
	_game = await _boot()
	await WonRun.frames(_game, 10)
	_t.check("nor one at the next start", not _game.screens.ending_open())
	_game.free()


# Play asked while the park still loads shows the wait, and a Settings page left open keeps the supper back.
func _play_while_the_park_loads() -> void:
	await _win_until("during the ride")
	_quit("by the game being killed")
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = PATH
	_game.staged_boot_override = true
	root.add_child(_game)
	_t.check("the park is still loading", not _game.gameplay_ready())
	_game.screen_key(KEY_ENTER)
	var play: Button = _game.screens.button_for("start")
	_t.check("Play pressed meanwhile shows that something is coming", play.disabled and play.text == "Starting",
		"%s, disabled %s" % [play.text, play.disabled])
	_game.screens.toggle_settings()
	_t.check("the park finishes loading", await WonRun.until(_game, func(): return _game.gameplay_ready()))
	await WonRun.frames(_game, 10)
	_t.check("no supper starts over an open Settings page", not _game.screens.ending_open())
	_game.screens.toggle_settings()
	await WonRun.frames(_game, 10)
	_supper_is_served("Settings closed again")
	await WonRun.skip_pictures(_game)
	await WonRun.frames(_game, 60)
	play = _game.screens.button_for("start")
	_t.check("then the button says Play again", not play.disabled and play.text == "Play",
		"%s, disabled %s" % [play.text, play.disabled])
	_game.free()


func _win_until(moment: String) -> void:
	_wipe()
	_wins = 0
	_game = await _boot()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_runner = String(_game.run.class_def.id)
	await WonRun.frames(_game, 5)
	await WonRun.beat(_game, WonRun.final_world(_game))
	match moment:
		"during the pictures":
			await WonRun.until(_game, func(): return _game.screens.ending_sequence != null)
			_t.check("the pictures are up", _game.screens.ending_sequence != null and _game.screens.ending_sequence.prelude)
		"during the ride":
			await WonRun.until(_game, func(): return _game.screens.ending_sequence != null or _game.flow.state_name() == "lap")
			await WonRun.skip_pictures(_game)
			await WonRun.until(_game, func(): return _game.flow.state_name() == "lap")
			_t.eq("the ride is on", _game.flow.state_name(), "lap")
		_:
			_t.check("the numbers are up", await WonRun.ride_to_summary(_game), _game.flow.state_name())
	await WonRun.frames(_game, 30)


# A killed game writes nothing more, so the disk goes back to how it stood before the quit.
func _quit(way: String) -> void:
	var before := _disk() if way == "by the game being killed" else {}
	match way:
		"by the menu":
			var menu = _game.get_node("PauseMenu")
			menu.open()
			menu.confirm("quit")
		"by closing the window":
			_game.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_shut(before)


# In test mode a game that leaves the tree takes its save folder with it, which no quit of a player's does,
# so the disk is read first and put back.
func _shut(disk := {}) -> void:
	var kept := disk if not disk.is_empty() else _disk()
	_game.free()
	_game = null
	_wipe()
	DirAccess.make_dir_recursive_absolute(_storage())
	for file in kept:
		var out := FileAccess.open(file, FileAccess.WRITE)
		out.store_buffer(kept[file])
		out.close()


func _disk() -> Dictionary:
	var disk := {}
	for file in _saves():
		disk[file] = FileAccess.get_file_as_bytes(file)
	return disk


# The run's save and the profile, wherever this process keeps them.
func _saves() -> Array[String]:
	var found: Array[String] = []
	for dir in [DIR, _storage()]:
		if DirAccess.dir_exists_absolute(dir):
			for file in DirAccess.get_files_at(dir):
				found.append(dir.path_join(file))
	return found


func _storage() -> String:
	return "user://test-%d/" % OS.get_process_id()


func _supper_is_served(where: String) -> void:
	var seq = _game.screens.ending_sequence
	_t.check("supper is served (%s)" % where, is_instance_valid(seq) and seq.active and not seq.prelude and seq.phase == "credits",
		"sequence %s" % (seq.phase if is_instance_valid(seq) else "missing"))
	_t.check("with no Continue and no ride (%s)" % where, not _game.flow.continue_ready and _game.flow.lap == null
		and _game.flow.state_name() == "title", "state %s" % _game.flow.state_name())


func _finish_supper(where: String) -> void:
	await WonRun.skip_pictures(_game)
	_t.eq("supper ends at the title (%s)" % where, _game.flow.state_name(), "title")
	_t.check("with no Continue after it (%s)" % where, not _game.flow.continue_ready)
	_shut()


func _boot():
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	game.run_store_path = PATH
	root.add_child(game)
	_game = game
	await WonRun.frames(game, 2)
	game.ctx.events.run_ended.connect(func(won: bool): _wins += 1 if won else 0)
	return game


func _wipe() -> void:
	for file in _saves():
		DirAccess.remove_absolute(file)
