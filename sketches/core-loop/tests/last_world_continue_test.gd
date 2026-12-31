extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const WonRun := preload("res://tests/support/won_run.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Worlds := preload("res://src/core/worlds.gd")
const T := preload("res://tests/support/t.gd")

# PLANT --plant-six-stages -> [Continue goes on into the next world]
# PLANT --plant-lost-file -> [7: open gates stay open]
# PLANT --plant-old-save -> [an older save of the fallen boss still brings the first win]
# PLANT --plant-home-early -> [and nobody is home yet]
# PLANT --plant-never-home -> [and all are home]

# The way through the last world with the game closed and continued at each point of it: from the third world's boss, through
# both parks, their gates, the last fight, the ride and the numbers to the supper. A run saved by a game with six stages
# goes on in one with eight, and one saved in the last world is refused by a game with six and not lost.

const FLIGHT := Vector3(0.0, 4.0, 20.0)
const LONG := "beyond"
const HOME := "all_home"

var _t := T.new("last_world_continue_test")
var _c
var _wins := 0


func _initialize() -> void:
	_c = Continued.new(self, "last_world_continue_test")
	_c.booted.connect(func(game) -> void: game.events.run_ended.connect(func(won: bool) -> void: _wins += int(won)))
	_run.call_deferred()


func _run() -> void:
	# The six stages first: the longer table stays once it has been asked for.
	await _c.start(6)
	Harness.enter_world(_c.game, 3)
	await _c.ticks(30)
	if T.plant_active("--plant-home-early"):
		_c.game.flow.boss_row_override[3] = Worlds.boss_of(3).merged({"seen": HOME})
	await _fell(3)
	_t.check("and nobody is home yet", not _home())
	_t.check("the third world's boss has fallen", _c.game.flow.state_name() == "victory" and _c.game.flow.run_stage_count() == 6)
	_t.check("the first win comes with it", _c.game.ctx.profile.earned("first_win") and not _c.game.ctx.profile.earned("clean_win"))
	_long(not T.plant_active("--plant-six-stages"))
	# As a game left it that gave the first win only at the end of the run.
	_c.forget("first_win")
	if T.plant_active("--plant-old-save"):
		_c.forget("mind_quieted")
	var on: bool = await _again() and _at(7)
	_t.check("Continue goes on into the next world", on, _where())
	if not on:
		quit(_t.verdict())
		return
	_t.check("an older save of the fallen boss still brings the first win", _c.game.ctx.profile.earned("first_win"))
	await _park(7)
	await _gates(7)
	_t.check("the launch leads to the last stage", await _again() and _at(8), _where())
	await _park(8)
	await _refused()
	await _gates(8)
	_t.check("the last stage's way out leads into the last fight", await _again() and _c.game.flow.state_name() == "boss" and _c.game.ctx.boss.phase == 1, _where())
	await _fight()
	await _to_supper()
	await _lost()
	_c.close()
	quit(_t.verdict())


func _long(on: bool) -> void:
	_c.table = LONG if on else _c.Game.LAUNCH_TABLE


func _again() -> bool:
	return await _c.again()


func _at(stage: int) -> bool:
	return _c.game.flow.state_name() == "stage" and _c.game.run.stage == stage


func _home() -> bool:
	return _c.game.ctx.profile.is_seen(HOME)


func _where() -> String:
	return "%s, stage %d of %d" % [_c.game.flow.state_name(), _c.game.run.stage, _c.game.flow.run_stage_count()]


# The boss falls, and the save that waits for the pay is on the disk.
func _fell(world: int) -> void:
	var body = Harness.target(Harness.module(_c.game, world))
	body.died.emit(body.global_position, 0)
	body.queue_free()
	await _c.ticks(3)


# What was picked up is still there after a Continue, and a Warden that was not beaten is whole.
func _park(stage: int) -> void:
	await _c.built()
	var game = _c.game
	# The first start after a first win pays the second paint coats. That is over before anything is compared.
	game.flow.keep_now()
	_t.check("%d: a first Continue goes on" % stage, await _again() and _at(stage), _where())
	await _c.built()
	game = _c.game
	game.run.add_cogs(500 + stage)
	game.flow.keep_now()
	var before: Dictionary = _c.held()
	_t.check("%d: Continue goes on in the park" % stage, await _again() and _at(stage), _where())
	await _c.built()
	_t.eq("%d: the park is as it was" % stage, _c.difference(before, _c.held()), "")


func _gates(stage: int) -> void:
	_c.game.flow.unseal()
	await _c.ticks(3)
	_c.game.flow.keep_now()
	_t.check("%d: open gates stay open" % stage, await _again() and _c.game.flow.state_name() == "gates" and _c.game.run.stage == stage, _where())
	await _c.built()
	_c.game.flow.save_cleared(FLIGHT)


# A game with six stages cannot go on with this run. It says so and leaves the file alone.
func _refused() -> void:
	ParkDefs.reset()
	_long(false)
	_t.check("a game with six stages refuses it", not await _again() and _c.game.flow.saved_run_cause == "invalid_run", _c.game.flow.saved_run_cause)
	_long(true)
	_t.check("and one with eight still goes on with it", await _again() and _at(8), _where())
	await _c.built()


# Closed in the middle of it, the fight begins again. Won, it is won.
func _fight() -> void:
	await _c.ticks(5)
	var boss = _c.game.ctx.boss
	boss.fight.bout.band_burst.emit(1, Vector3.ZERO)
	_t.eq("the fight goes on to its next phase", boss.phase, 2)
	_t.check("closed in the fight, it begins again", await _again() and _c.game.flow.state_name() == "boss" and _c.game.ctx.boss.phase == 1, _where())
	await _c.ticks(5)
	_t.check("before the win nobody is home", not _home())
	if T.plant_active("--plant-never-home"):
		_c.game.flow.boss_row_override[4].erase("seen")
	_c.game.ctx.boss.fight.rest.gone_up.emit()
	await _c.ticks(3)
	_t.eq("through the hole it is won", _c.game.flow.state_name(), "victory")
	_t.check("and all are home", _home())


# Closed right after the win, during the ride and on the numbers: the win counts once and the supper comes once.
func _to_supper() -> void:
	_wins = 0
	_t.check("closed right after the win, Continue leads to the ride", await _again())
	var game = _c.game
	_t.check("all are home in the game that was started again", _home())
	_t.check("the ride begins", await WonRun.until(game, func() -> bool: return game.flow.state_name() == "lap"), _where())
	_t.check("without the pictures of the other worlds", game.screens.ending_sequence == null)
	_t.check("the run is won, once", _wins == 1 and game.ctx.profile.earned("clean_win"), "%d times" % _wins)
	game.flow.lap.leave()
	_t.check("then come the numbers", await WonRun.until(game, func() -> bool: return game.flow.state_name() == "summary"), _where())
	_t.check("the run is not continued from there", not await _again())
	game = _c.game
	await WonRun.frames(game, 10)
	var supper = game.screens.ending_sequence
	_t.check("the supper is served instead", is_instance_valid(supper) and supper.active and not supper.prelude and supper.phase == "credits", _where())
	await WonRun.skip_pictures(game)
	_t.eq("and ends at the title", game.flow.state_name(), "title")
	_t.check("and all stay home", _home())
	_t.check("it comes only once", not await _again() and not is_instance_valid(_c.game.screens.ending_sequence))
	_t.eq("and the win too", _wins, 1)
	_c.close()


# A death in the last world ends the run like any other.
func _lost() -> void:
	await _c.start(8)
	_c.game.run.damage(99999.0, "test")
	await _c.frames(2)
	_t.check("a death there ends the run", _c.game.run.over and not _c.game.flow.run_won)
	await _c.ticks(3)
	_t.check("and says that the third world's boss stays beaten", _c.game.screens.said_body().contains(Worlds.boss_of(3).victory), _c.game.screens.said_body())
	_t.check("and nothing goes on", not await _again())
