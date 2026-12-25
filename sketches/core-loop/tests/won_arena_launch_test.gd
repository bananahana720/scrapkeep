extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const WonRun := preload("res://tests/support/won_run.gd")
const Worlds := preload("res://src/core/worlds.gd")
const T := preload("res://tests/support/t.gd")

# PLANT --plant-hard-cut -> [the launch take covers the way out]
# PLANT --plant-win-page -> [and no win page opens under it]

# Out of the arena of a boss whose row "launches" the next park comes under the launch take, not in a hard cut: the park is
# built once the picture is covered, the take asks for the next park and not for the boss again, and it ends by itself.

const BOSS_WORLD := 3
const BOSS_STAGE := 6

var _t := T.new("won_arena_launch_test")
var _game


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
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await WonRun.frames(_game, 3)
	Harness.enter_world(_game, BOSS_WORLD)
	for i in 30:
		await physics_frame
	var flow = _game.flow
	var take = _game.launch_take
	take.force_live = true
	if T.plant_active("--plant-hard-cut"):
		flow.boss_row_override[BOSS_WORLD] = Worlds.boss_of(BOSS_WORLD).merged({"launches": false}, true)
	_t.check("the fight is on in the last stage of its world", flow.state_name() == "boss" and _game.run.stage == BOSS_STAGE, _where())
	var body = Harness.target(Harness.module(_game, BOSS_WORLD))
	body.died.emit(body.global_position, 0)
	body.queue_free()
	await WonRun.until(_game, func() -> bool: return take.busy() or _game.run.stage > BOSS_STAGE)
	_t.check("the launch take covers the way out", take.busy(), _where())
	_t.check("while the arena still stands", _game.run.stage == BOSS_STAGE and flow.state_name() == "victory", _where())
	_t.eq("it leads to the next park", take.bound_for, _game.ctx.stages.of(BOSS_STAGE + 1).map)
	var covered := [0.0]
	_game.events.stage_entered.connect(func(_stage, _retry) -> void: covered[0] = take.progress())
	if T.plant_active("--plant-win-page"):
		_game.screens.visible = true
	var page := [_game.screens.visible]
	await WonRun.until(_game, func() -> bool:
		page[0] = page[0] or (_game.screens.visible and _game.run.stage == BOSS_STAGE)
		return _game.run.stage > BOSS_STAGE)
	_t.check("and no win page opens under it", not page[0], _where())
	_t.check("then the next park is there", _game.run.stage == BOSS_STAGE + 1 and flow.state_name() == "stage", _where())
	_t.check("and nobody has seen the cut", covered[0] >= 1.0, str(covered[0]))
	_t.check("the take goes by itself", await WonRun.until(_game, func() -> bool: return not take.busy()), _where())
	_t.eq("and one stage further, not two", _game.run.stage, BOSS_STAGE + 1)
	quit(_t.verdict())


func _where() -> String:
	return "%s, stage %d" % [_game.flow.state_name(), _game.run.stage]
