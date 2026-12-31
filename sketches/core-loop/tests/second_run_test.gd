extends SceneTree
# guards: src/core/flow.gd _forget_last_run
# guards: src/boss/boss.gd forget_run
# guards: src/boss/colossal_boss.gd forget_run

const Game := preload("res://src/game.gd")
const RunStore := preload("res://src/core/run_store.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const WonRun := preload("res://tests/support/won_run.gd")
const T := preload("res://tests/support/t.gd")

# A new run starts with nothing of the one before it: no supper owed, no victory, no boss left fallen
# and the first world's boss back in its place (src/core/flow.gd _forget_last_run). Continuing the run
# that was just left keeps all of that, and a quit between the last win and supper still ends in supper.

const DIR := "user://second_run_test/"
const PATH := DIR + "run.json"

var _game
var _first_boss
var _t := T.new("second_run_test")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_wipe()
	_run.call_deferred()


func _run() -> void:
	await _won_then_title()
	await _won_then_straight_on()
	await _died_then_again()
	await _left_and_continued()
	await _left_between_win_and_supper(false)
	await _left_between_win_and_supper(true)
	_wipe()
	quit(_t.verdict())


func _won_then_title() -> void:
	await _start()
	await _beat(_final_world() - 1)
	await _beat(_final_world())
	await _ride_to_summary()
	_t.check("the won run owes a supper", _game.flow.supper_due)
	await _eat()
	_t.eq("supper ends at the title", _game.flow.state_name(), "title")
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(10)
	_clean("after the title")
	_end()


func _won_then_straight_on() -> void:
	await _start()
	_game.flow.victory_lap = false
	await _beat(_final_world() - 1)
	await _beat(_final_world())
	await _until(func(): return _game.flow.state_name() == "summary")
	await WonRun.skip_pictures(_game)
	_t.check("the run is won", _game.flow.run_won)
	_game.flow.new_run()
	await _frames(10)
	_clean("straight into the next run")
	_end()


func _died_then_again() -> void:
	await _start()
	await _beat(_final_world() - 1)
	_game.run.damage(1.0e9, "test")
	await _until(func(): return _game.run.over and _game.flow.state_name() == "summary")
	_game.flow.new_run()
	await _frames(10)
	_clean("after a death")
	_end()


func _left_and_continued() -> void:
	await _start()
	await _beat(_final_world() - 1)
	var stage: int = _game.run.stage
	var id: String = _game.run.run_id
	var boss = _game.ctx.boss
	_game.flow.show_title()
	await _frames(5)
	_t.check("Continue takes the run up", _game.flow.resume_run())
	await _frames(10)
	_t.check("Continue is the same run at the same stage", _game.run.run_id == id and _game.run.stage == stage,
		"%s %d, was %s %d" % [_game.run.run_id, _game.run.stage, id, stage])
	_t.check("a continued run keeps its boss", _game.ctx.boss == boss)
	_t.check("a continued run keeps the bosses it beat", _fallen(Harness.module(_game, _final_world() - 1)))
	_end()


# Quit while the last win is still being told: to the title only, or out of the game.
func _left_between_win_and_supper(restart: bool) -> void:
	var where := "after a restart" if restart else "from the title"
	await _start()
	await _beat(_final_world())
	await _frames(30)
	_t.eq("the win is still being told", _game.flow.state_name(), "victory")
	if restart:
		_game.free()
		_game = _boot()
		await _frames(2)
	else:
		_game.flow.show_title()
		await _frames(5)
	_t.check("Continue takes the won run up %s" % where, _game.flow.resume_run())
	await _ride_to_summary()
	_t.check("supper is still owed %s" % where, _game.flow.supper_due)
	if not restart:
		var seal = _game.screens.find_child("VictorySeal", true, false)
		_t.check("the same sitting keeps the last boss's trophy", seal != null and seal.trophy == "foremans_iris")
	await _eat()
	_t.eq("supper is still served %s" % where, _game.flow.state_name(), "title")
	_end()


func _clean(where: String) -> void:
	_t.eq("a stage is running %s" % where, _game.flow.state_name(), "stage")
	_t.check("no supper is owed %s" % where, not _game.flow.supper_due)
	_t.check("no victory stands %s" % where, not _game.flow.run_won)
	_t.check("the first world's boss is back %s" % where, _game.ctx.boss == _first_boss,
		"ctx.boss is %s" % (_game.ctx.boss.get_script().resource_path.get_file() if _game.ctx.boss != null else "none"))
	var lamps = _game.ctx.get("lamps")
	if lamps == null:
		_t.skip("every lamp burns full again %s" % where, "this build has no run lamps")
	else:
		_t.near("every lamp burns full again %s" % where, lamps.share(), 1.0)
	for world in range(1, _final_world() + 1):
		_t.check("world %d's boss has not fallen %s" % [world, where], not _fallen(Harness.module(_game, world)))


func _fallen(boss) -> bool:
	return boss != null and boss.state == boss.DEFEATED


func _final_world() -> int:
	return WonRun.final_world(_game)


func _boot():
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	game.run_store_path = PATH
	root.add_child(game)
	return game


func _start() -> void:
	_wipe()
	_game = _boot()
	await _frames(2)
	_first_boss = _game.ctx.boss
	Harness.boot(_game)
	await _frames(5)


func _end() -> void:
	_game.free()
	_game = null


func _beat(world: int) -> void:
	await WonRun.beat(_game, world)
	if world == _final_world():
		_t.eq("the last world is won", _game.flow.state_name(), "victory")


func _ride_to_summary() -> void:
	_t.check("the won run reaches its numbers", await WonRun.ride_to_summary(_game), _game.flow.state_name())


func _eat() -> void:
	await _frames(60)
	_game.step_summary_latch()
	_game.screen_key(KEY_SPACE)
	await WonRun.skip_pictures(_game)


func _until(done: Callable) -> void:
	_t.check("the game got there", await WonRun.until(_game, done), _game.flow.state_name())


func _frames(n: int) -> void:
	await WonRun.frames(_game, n)


func _wipe() -> void:
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
