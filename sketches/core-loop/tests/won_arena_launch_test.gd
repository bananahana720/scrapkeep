extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const WonRun := preload("res://tests/support/won_run.gd")
const T := preload("res://tests/support/t.gd")
const Flow := preload("res://src/core/flow.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")

# slow: the whole game, the arena of its third world, and the way out of it under the whole launch take
# guards: src/core/flow.gd _ride_under_cover
# guards: src/presentation/launch_take.gd _cover
# PLANT --plant-hard-cut -> [the launch take covers the way out]

# Out of the arena of the third world's boss the next park comes under the launch take, not in a hard cut: the park is
# built once the picture is covered, the take asks for the next park and not for the boss again, and it ends by itself.

const BOSS_WORLD := 3
const BOSS_STAGE := 6

var _t := T.new("won_arena_launch_test")
var _game: Game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "beyond"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.player.source = Intent.Scripted.new()
	var flow: Flow = _game.flow
	flow.press_start()
	flow.choose_class(1)
	await WonRun.frames(_game, 3)
	Harness.enter_world(_game, BOSS_WORLD)
	for i in 30:
		await physics_frame
	var take: LaunchTake = _game.launch_take
	take.force_live = not T.plant_active("--plant-hard-cut")
	flow.before_ride = Callable()
	var _r1 := _t.check("the fight is on in the last stage of its world", flow.state_name() == "boss" and _game.run.stage == BOSS_STAGE, _where())
	var body: Node3D = Harness.target(Harness.module(_game, BOSS_WORLD))
	var died: Signal = body.get("died")
	died.emit(body.global_position, 0)
	body.queue_free()
	await WonRun.until(_game, func() -> bool: return take.busy() or _game.run.stage > BOSS_STAGE)
	var _r2 := _t.check("the launch take covers the way out", take.busy(), _where())
	var _r3 := _t.check("while the arena still stands", _game.run.stage == BOSS_STAGE and flow.state_name() == "victory", _where())
	var stages: GDScript = _game.ctx.stages
	var next: Dictionary = stages.call("of", BOSS_STAGE + 1)
	var _r4 := _t.eq("it leads to the next park", take.bound_for, next.map)
	var covered := [0.0]
	var entered: Signal = _game.events.stage_entered
	var _e := entered.connect(func(_stage: int, _retry: bool) -> void: covered[0] = take.progress())
	await WonRun.until(_game, func() -> bool: return _game.run.stage > BOSS_STAGE)
	var _r5 := _t.check("then the next park is there", _game.run.stage == BOSS_STAGE + 1 and flow.state_name() == "stage", _where())
	var _r6 := _t.check("and nobody has seen the cut", covered[0] >= 1.0, str(covered[0]))
	var _r7 := _t.check("the take goes by itself", await WonRun.until(_game, func() -> bool: return not take.busy()), _where())
	var _r8 := _t.eq("and one stage further, not two", _game.run.stage, BOSS_STAGE + 1)
	quit(_t.verdict())


func _where() -> String:
	var flow: Flow = _game.flow
	return "%s, stage %d" % [flow.state_name(), _game.run.stage]
