extends "res://tests/last_world_continue_test.gd"

# slow: the game is closed and started again at each point of the last fight and after it
# PLANT --plant-never-home -> [and all are home]

# The second half of the way that last_world_continue_test begins: the last fight, the ride, the numbers and the supper.


func _name() -> String:
	return "last_fight_continue_test"


func _run() -> void:
	_long(true)
	await _c.start(8)
	await _gates(8)
	var _r7 := _t.check("the last stage's way out leads into the last fight", await _again() and _flow().state_name() == "boss" and _c.game.ctx.boss.phase == 1, _where())
	await _fight()
	if not T.plant_active("--plant-never-home"):
		await _to_supper()
		await _lost()
	_c.close()
	quit(_t.verdict())


# Closed in the middle of it, the fight begins again. Won, it is won.
func _fight() -> void:
	await _c.ticks(5)
	var boss: Variant = _c.game.ctx.boss
	var burst: Signal = boss.fight.bout.band_burst
	burst.emit(1, Vector3.ZERO)
	var _r14 := _t.eq("the fight goes on to its next phase", boss.phase, 2)
	var _r15 := _t.check("closed in the fight, it begins again", await _again() and _flow().state_name() == "boss" and _c.game.ctx.boss.phase == 1, _where())
	await _c.ticks(5)
	var _r16 := _t.check("before the win nobody is home", not _home())
	if T.plant_active("--plant-never-home"):
		var row: Dictionary = _flow().boss_row_override[4]
		var _seen := row.erase("seen")
	var up: Signal = _c.game.ctx.boss.fight.rest.gone_up
	up.emit()
	await _c.ticks(3)
	var _r17 := _t.eq("through the hole it is won", _flow().state_name(), "victory")
	var _r18 := _t.check("and all are home", _home())


# Closed right after the win, during the ride and on the numbers: the win counts once and the supper comes once.
func _to_supper() -> void:
	_wins = 0
	var _r19 := _t.check("closed right after the win, Continue leads to the ride", await _again())
	var game: Game = _c.game
	var _r20 := _t.check("all are home in the game that was started again", _home())
	var _r21 := _t.check("the ride begins", await WonRun.until(game, func() -> bool: return _flow().state_name() == "lap"), _where())
	var _r22 := _t.check("without the pictures of the other worlds", game.screens.ending_sequence == null)
	var _r23 := _t.check("the run is won, once", _wins == 1 and _profile().earned("clean_win"), "%d times" % _wins)
	var lap: VictoryLap = _flow().lap
	lap.leave()
	var _r24 := _t.check("then come the numbers", await WonRun.until(game, func() -> bool: return _flow().state_name() == "summary"), _where())
	var _r25 := _t.check("the run is not continued from there", not await _again())
	game = _c.game
	await WonRun.frames(game, 10)
	var supper: Variant = game.screens.ending_sequence
	var _r26 := _t.check("the supper is served instead", is_instance_valid(supper) and supper.active and not supper.prelude and supper.phase == "credits", _where())
	await WonRun.skip_pictures(game)
	var _r27 := _t.eq("and ends at the title", _flow().state_name(), "title")
	var _r28 := _t.check("and all stay home", _home())
	var _r29 := _t.check("it comes only once", not await _again() and not is_instance_valid(_c.game.screens.ending_sequence))
	var _r30 := _t.eq("and the win too", _wins, 1)
	_c.close()


# A death in the last world ends the run like any other.
func _lost() -> void:
	await _c.start(8)
	_run_state().damage(99999.0, "test")
	await _c.frames(2)
	var _r31 := _t.check("a death there ends the run", _c.game.run.over and not _c.game.flow.run_won)
	await _c.ticks(3)
	var _r32 := _t.check("and says that the third world's boss stays beaten", _screens().said_body().contains(Worlds.boss_of(3).victory), _screens().said_body())
	var _r33 := _t.check("and nothing goes on", not await _again())
