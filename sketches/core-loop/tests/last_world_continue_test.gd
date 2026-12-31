extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const WonRun := preload("res://tests/support/won_run.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Worlds := preload("res://src/core/worlds.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const RunState := preload("res://src/core/run_state.gd")
const Profile := preload("res://src/core/profile.gd")
const Screens := preload("res://src/ui/screens.gd")
const VictoryLap := preload("res://src/world/victory_lap.gd")

# slow: the game is closed and started again at each point of the way, and stands in its last parks every time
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
var _c: Continued
var _wins := 0


func _initialize() -> void:
	_c = Continued.new(self, "last_world_continue_test")
	var _booted := _c.booted.connect(func(game: Game) -> void:
		var ended: Signal = game.events.run_ended
		var _e := ended.connect(func(won: bool) -> void: _wins += int(won)))
	_run.call_deferred()


func _run() -> void:
	# The six stages first: the longer table stays once it has been asked for.
	await _c.start(6)
	Harness.enter_world(_c.game, 3)
	await _c.ticks(30)
	if T.plant_active("--plant-home-early"):
		_c.game.flow.boss_row_override[3] = Worlds.boss_of(3).merged({"seen": HOME})
	await _fell(3)
	var _r1 := _t.check("and nobody is home yet", not _home())
	var _r2 := _t.check("the third world's boss has fallen", _flow().state_name() == "victory" and _flow().run_stage_count() == 6)
	var _r3 := _t.check("the first win comes with it", _profile().earned("first_win") and not _profile().earned("clean_win"))
	_long(not T.plant_active("--plant-six-stages"))
	# As a game left it that gave the first win only at the end of the run.
	_c.forget("first_win")
	if T.plant_active("--plant-old-save"):
		_c.forget("mind_quieted")
	var on: bool = await _again() and _at(7)
	var _r4 := _t.check("Continue goes on into the next world", on, _where())
	if not on:
		quit(_t.verdict())
		return
	var _r5 := _t.check("an older save of the fallen boss still brings the first win", _profile().earned("first_win"))
	await _park(7)
	await _gates(7)
	var _r6 := _t.check("the launch leads to the last stage", await _again() and _at(8), _where())
	await _park(8)
	await _refused()
	await _gates(8)
	var _r7 := _t.check("the last stage's way out leads into the last fight", await _again() and _flow().state_name() == "boss" and _c.game.ctx.boss.phase == 1, _where())
	await _fight()
	await _to_supper()
	await _lost()
	_c.close()
	quit(_t.verdict())


func _long(on: bool) -> void:
	_c.table = LONG if on else Game.LAUNCH_TABLE


func _flow() -> Flow:
	return _c.game.flow


func _run_state() -> RunState:
	return _c.game.run


func _profile() -> Profile:
	return _c.game.ctx.profile


func _screens() -> Screens:
	return _c.game.screens


func _again() -> bool:
	return await _c.again()


func _at(stage: int) -> bool:
	return _flow().state_name() == "stage" and _c.game.run.stage == stage


func _home() -> bool:
	return _profile().is_seen(HOME)


func _where() -> String:
	return "%s, stage %d of %d" % [_flow().state_name(), _c.game.run.stage, _flow().run_stage_count()]


# The boss falls, and the save that waits for the pay is on the disk.
func _fell(world: int) -> void:
	var body: Node3D = Harness.target(Harness.module(_c.game, world))
	var died: Signal = body.get("died")
	died.emit(body.global_position, 0)
	body.queue_free()
	await _c.ticks(3)


# What was picked up is still there after a Continue, and a Warden that was not beaten is whole.
func _park(stage: int) -> void:
	await _c.built()
	var game: Game = _c.game
	# The first start after a first win pays the second paint coats. That is over before anything is compared.
	_flow().keep_now()
	var _r8 := _t.check("%d: a first Continue goes on" % stage, await _again() and _at(stage), _where())
	await _c.built()
	game = _c.game
	_run_state().add_cogs(500 + stage)
	_flow().keep_now()
	var before: Dictionary = _c.held()
	var _r9 := _t.check("%d: Continue goes on in the park" % stage, await _again() and _at(stage), _where())
	await _c.built()
	var _r10 := _t.eq("%d: the park is as it was" % stage, Continued.difference(before, _c.held()), "")


func _gates(stage: int) -> void:
	_flow().unseal()
	await _c.ticks(3)
	_flow().keep_now()
	var _r11 := _t.check("%d: open gates stay open" % stage, await _again() and _flow().state_name() == "gates" and _c.game.run.stage == stage, _where())
	await _c.built()
	_flow().save_cleared(FLIGHT)


# A game with six stages cannot go on with this run. It says so and leaves the file alone.
func _refused() -> void:
	ParkDefs.reset()
	_long(false)
	var _r12 := _t.check("a game with six stages refuses it", not await _again() and _c.game.flow.saved_run_cause == "invalid_run", _c.game.flow.saved_run_cause)
	_long(true)
	var _r13 := _t.check("and one with eight still goes on with it", await _again() and _at(8), _where())
	await _c.built()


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
