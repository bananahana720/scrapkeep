extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Profile := preload("res://src/core/profile.gd")
const PrologueRows := preload("res://src/core/prologue_rows.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const T := preload("res://tests/support/t.gd")

# Play means rolling.
#   S1 a fresh save goes from the title into the first park: no pilot page, no kit card, no start card.
#   S2 a pilot and a kit chosen once come back on the next run, after a death and after a new launch.
#   S3 the pilot page stays one key away, and a saved run is never given up by the Play key.
#   S4 a held restart key starts over in the first minute and never after it.
#   S5 a profile from before kits were kept loads and starts.

const DIR := "user://straight_in_test/"
const PATH := DIR + "run.json"
# A call already on the air is heard out first.
const RADIO_WAIT_S := 15

var _t := T.new("straight_in_test")
var _game


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_wipe()
	_run.call_deferred()


func _wipe() -> void:
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)


func _boot() -> void:
	if _game != null:
		_keep_profile_over(_game)
	_game = Game.new()
	_game.test_mode = true
	# A bot keeps no kit and is told no morning, and test mode counts as one.
	_game.bot_driven = false
	_game.table = "park"
	_game.run_store_path = PATH
	root.add_child(_game)
	_game.player.source = Intent.Scripted.new()
	await _frames(3)


# A test game deletes its own folder when it goes, so what a player's folder would keep is put back.
func _keep_profile_over(old) -> void:
	var path: String = old.storage_dir.path_join("profile.json")
	var kept := FileAccess.get_file_as_bytes(path)
	BackgroundLoads.settle()
	old.free()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(kept)
	file.close()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _picks() -> Array:
	return Array(_game.player.tree.path())


func _run() -> void:
	await _boot()
	_game.get_node("Workshop").armed = true
	_t.check("S1 a fresh title has no pilot button", _game.screens.button_for("pilot") == null)
	_game.screen_key(KEY_SPACE)
	_t.check("S1 Play is in the first park at once", _game.flow.in_stage() and _game.run.stage == 1, _game.flow.state_name())
	var sable: String = _game.flow.classes[0].id
	_t.eq("S1 with the first pilot", _game.run.class_id(), sable)
	await _frames(4)
	var first: Array = _picks()
	_t.eq("S1 one kit is taken along", first.size(), 1)
	var shop = _game.get_node("Workshop")
	_t.check("S1 no card holds the ball", not shop.pick.is_open() and not shop.pausing() and not paused and not _game.flow.start_pick_open(),
		"weapon %s, workshop %s, paused %s, start pick %s, waits %s, yard %s" % [shop.pick.is_open(), shop.pausing(), paused, _game.flow.start_pick_open(), _game.flow.start_pick_waits(), _game.flow.start_pick_at_yard()])
	for i in Engine.physics_ticks_per_second * RADIO_WAIT_S:
		if not _game.screens.prologue_due():
			break
		await physics_frame
	_t.check("S1 the pilot page's note is said over the radio instead", not _game.screens.prologue_due())

	_t.check("S4 a young run may start over", _game.flow.restart_open())
	var young: String = _game.run.run_id
	_game.step_restart_hold(_game.RESTART_HOLD + 0.1, true)
	_t.check("S4 holding the key does it", _game.run.run_id != young and _game.flow.in_stage())
	_t.eq("S4 and keeps the kit", _picks(), first)
	_game.step_restart_hold(0.0, false)
	_game.run.run_time = _game.flow.RESTART_WINDOW
	var old: String = _game.run.run_id
	for i in 50:
		_game.step_restart_hold(0.1, true)
	_t.check("S4 after a minute the key cannot lose the run", _game.run.run_id == old and _game.restart_hold_fraction() == 0.0,
		"fraction %.2f" % _game.restart_hold_fraction())
	_game.step_restart_hold(0.0, false)

	# The pilot page asks for a kit, and the answer is kept.
	_game.flow.end_run_summary(false)
	_game.flow.show_title()
	await _frames(2)
	_t.check("S3 a second title offers the pilot page", _game.screens.button_for("pilot") != null)
	_game.screen_key(KEY_P)
	_t.eq("S3 and its key opens it", _game.flow.state_name(), "class_select")
	_game.flow.choose_class(0)
	var tree = _game.player.tree
	_t.check("S2 the pilot page leaves the kit open", tree.pending() and _picks().is_empty(), str(_picks()))
	var other: String = tree.offered(tree.class_id, 1)[1]["id"]
	_t.check("S2 the other kit is a different one", other != first[0], other)
	tree.pick(other)
	_game.run.damage(9999.0, "test")
	await _frames(3)
	_game.flow.new_run()
	_t.eq("S2 the kit stays after a death", _picks(), [other])
	_game.flow.show_title()
	await _frames(2)

	var saved: String = _game.run.run_id
	await _boot()
	_t.check("S3 a saved run is the first choice", _game.flow.continue_ready and _game.screens.button_for("pilot") == null)
	_game.screen_key(KEY_N)
	_t.eq("S3 giving it up goes by the pilot page", _game.flow.state_name(), "class_select")
	_game.flow.show_title()
	_game.screen_key(KEY_SPACE)
	_t.eq("S3 Space goes on with it", _game.run.run_id, saved)
	_game.flow.end_run_summary(false)

	await _boot()
	_game.screen_key(KEY_SPACE)
	_t.eq("S2 the kit stays after a new launch", _picks(), [other])
	_t.eq("S2 and so does the pilot", _game.run.class_id(), sable)

	_old_profile()
	BackgroundLoads.settle()
	_game.free()
	_wipe()
	quit(_t.verdict())


func _old_profile() -> void:
	var path := DIR + "old-profile.json"
	var profile = Profile.new(path)
	profile.load_profile()
	profile.set_last_pilot("runner_gunner")
	profile.save()
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	doc.erase("kits")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(doc))
	file.close()
	var read = Profile.new(path)
	_t.check("S5 a profile without kits loads", read.load_profile() and read.last_pilot() == "runner_gunner", read.last_error)
	_t.eq("S5 and has none", read.kept_kit("runner_gunner"), "")
	read.keep_kit("runner_gunner", "r_one")
	_t.check("S5 a kit saves", read.save(), read.last_error)
	var again = Profile.new(path)
	again.load_profile()
	_t.eq("S5 and comes back", again.kept_kit("runner_gunner"), "r_one")
