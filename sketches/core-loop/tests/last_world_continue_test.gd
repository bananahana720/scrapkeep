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
# PLANT --plant-home-early -> [and nobody is home yet]

# The way through the last world with the game closed and continued at each point of it: from the third world's boss, through
# both parks, their gates, the last fight, the ride and the numbers to the supper. A run saved by a game with six stages
# goes on in one with eight, and one saved in the last world is refused by a game with six and not lost.

const FLIGHT := Vector3(0.0, 4.0, 20.0)
const LONG := "beyond"
const HOME := "all_home"

var _t: T
var _c: Continued
var _wins := 0


func _initialize() -> void:
	_t = T.new(_name())
	_c = Continued.new(self, _name())
	var _booted := _c.booted.connect(func(game: Game) -> void:
		var ended: Signal = game.events.run_ended
		var _e := ended.connect(func(won: bool) -> void: _wins += int(won)))
	_run.call_deferred()


func _name() -> String:
	return "last_world_continue_test"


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
	_long(not T.plant_active("--plant-six-stages"))
	var on: bool = await _again() and _at(7)
	var _r4 := _t.check("Continue goes on into the next world", on, _where())
	if not on:
		quit(_t.verdict())
		return
	await _park(7)
	await _gates(7)
	var _r6 := _t.check("the launch leads to the last stage", await _again() and _at(8), _where())
	await _park(8)
	await _refused()
	await _gates(8)
	var _r7 := _t.check("the last stage's way out leads into the last fight", await _again() and _flow().state_name() == "boss" and _c.game.ctx.boss.phase == 1, _where())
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
