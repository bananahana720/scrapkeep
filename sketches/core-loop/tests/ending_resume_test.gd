extends SceneTree

const Game := preload("res://src/game.gd")
const RunStore := preload("res://src/core/run_store.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const T := preload("res://tests/support/t.gd")

# A quit after the Mind falls and before the ending is over: Continue plays the ending again,
# and the pictures hand over to a live ball in the very old hole.

const DIR := "user://ending_resume_test/"
const PATH := DIR + "run.json"

var _game
var _t := T.new("ending_resume_test")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	_run.call_deferred()


func _boot():
	var game := Game.new()
	game.test_mode = true
	game.run_store_path = PATH
	root.add_child(game)
	return game


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	_game = _boot()
	await _frames(2)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(5)
	_game.flow.enter_stage(StageDefs.COUNT, Vector3(0.0, 0.0, 14.0), false)
	_game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
	await _frames(30)
	_game.events.boss_defeated.emit()
	await _frames(30)
	var in_beat: bool = _game.flow.state_name() == "victory"
	var marked: bool = RunStore.new(PATH).load().has("boss_won")
	_game.free()

	_game = _boot()
	await _frames(2)
	var resumed: bool = _game.flow.resume_run()
	await _frames(2)
	var seq = _game.screens.ending_sequence
	_t.check("Continue after the fall opens the ending's pictures",
		in_beat and marked and resumed and _game.flow.state_name() == "victory" and is_instance_valid(seq) and seq.prelude,
		"in beat %s, marked %s, resumed %s, flow %s, pictures %s" % [in_beat, marked, resumed, _game.flow.state_name(), is_instance_valid(seq)])
	await _frames(120)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	_game.screens._input(key)
	await _frames(2)
	_t.eq("a key hands the pictures over to the hole", _game.flow.state_name(), "lap")
	var lap = _game.flow.lap
	var at: Vector3 = _game.player.ball_position()
	_t.check("the ball is live above the hole", is_instance_valid(lap) and not _game.player.frozen()
		and at.distance_to(lap.entry_point()) < 12.0, "ball %s, frozen %s" % [at, _game.player.frozen()])
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	_game.free()
	quit(_t.verdict())
