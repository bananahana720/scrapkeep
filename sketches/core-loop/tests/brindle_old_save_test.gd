# smoke: fixed-fps=60 timeout=120s (three clock rates; one saved run, continued twice at each)
extends SceneTree

# A run saved by the game from before Brindle's gates, right after his win with the part it offers still pending
# (FIXTURE), goes on with Continue: into the next world, with the pending part once, the other offer not at all, and
# no gates or second choice. A second Continue, from the save the first one left, gives the same.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const FIXTURE := "res://tests/fixtures/brindle_won_pending_run.json"
const DIR := "user://brindle_old_save_test/"
const PATH := DIR + "run.json"
# The part Brindle's win offered beside the pending one.
const OTHER := "ten_pin"

var _t := T.new("brindle_old_save_test")
var _game


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var run: Dictionary = saved["run"]
	var pending := String(run.get("brindle_cobalt_pending", ""))
	var stage := int(run.get("stage", 0))
	_t.check("the save is a won world 1 with a part pending", pending != "" and bool(run.get("boss_won", false)) and stage > 0,
		"pending %s, boss_won %s, stage %d" % [pending, run.get("boss_won"), stage])
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		_store(FileAccess.get_file_as_string(FIXTURE))
		var counts: Array = []
		var gates := false
		for i in 2:
			_game = _boot()
			await _frames(2)
			var resumed: bool = _game.flow.resume_run()
			await _frames(5)
			counts.append([resumed, _game.flow.state_name(), _game.run.stage, _count(pending), _count(OTHER),
				_game.run.extra.has("brindle_cobalt_pending")])
			gates = gates or _game.flow.choice_open() or root.find_child("BrindleCobaltGates", true, false) != null
			_game.free()
			await _frames(2)
		var once: Array = [true, "stage", stage + 1, 1, 0, false]
		_t.check("%dHz: Continue from the old save goes on with the pending part once, twice over, and no gates" % rate,
			counts == [once, once] and not gates,
			"each Continue [resumed, flow, stage, pending, other, still pending] %s; gates %s" % [counts, gates])
	Engine.physics_ticks_per_second = RATES[0]
	quit(_t.verdict())


func _store(text: String) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _boot():
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	game.run_store_path = PATH
	root.add_child(game)
	Harness.install(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	return game


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _count(part_id: String) -> int:
	return Array(_game.run.parts).count(part_id)
