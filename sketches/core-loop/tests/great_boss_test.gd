extends SceneTree

# PLANT --plant-forget -> [tried again, it goes on at the phase it had come to]
# PLANT --plant-unlit -> [with every arch of the round open all lamps of the climb burn, with one a third of them]
# PLANT --plant-loud -> [the screen is empty from over the top on]
# PLANT --plant-told -> [after it nothing is told: no pictures and no lines of the other worlds]

# The last fight inside the real run: the last stage's way out leads into it, it goes on where it was after a death, and it
# ends the run once, through the hole. The fight's own rules are great_bout_test, great_climb_test and great_rest_test.

const Game := preload("res://src/game.gd")
const BossContract := preload("res://src/boss/boss_contract.gd")
const GreatBout := preload("res://src/world/great_bout.gd")
const GreatRest := preload("res://src/world/great_rest.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const LAST := 8
var t := T.new("great_boss_test")
var game
var said: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "beyond"
	root.add_child(game)
	await process_frame
	var flow = game.ctx.flow
	Harness.boot(game)
	await physics_frame
	flow.enter_stage(LAST, Vector3.ZERO, false)
	await physics_frame
	game.events.boss_defeated.connect(func() -> void: said.append("won"))
	game.events.moment_seen.connect(func(id: String, _detail: Dictionary) -> void: said.append(id))
	t.check("the last stage of the world leads to it", flow.ctx.stages.is_world_last(LAST) and flow.ctx.stages.world_of(LAST) == 4)
	var open := ["siding/wind", "siding/water", "siding/hoist"]
	if T.plant_active("--plant-unlit"):
		open.clear()
	var given: Object = game.ctx.given
	for id: String in open.slice(0, 1):
		given.call("take", id)
	flow.enter_boss(Vector3(0, 0, 20))
	var boss = game.ctx.boss
	var some: int = boss.fight.lamps.burning
	for id: String in open:
		given.call("take", id)
	var arena: Object = boss
	arena.call("enter_arena", Vector3(0, 0, 20))
	var all: int = boss.fight.lamps.burning
	var _lamps := t.check("with every arch of the round open all lamps of the climb burn, with one a third of them", some == 12 and all == 36, "%d and %d" % [some, all])
	t.check("it is a boss like the others", BossContract.conforms(boss, BossContract.MODULE).is_empty(), str(BossContract.conforms(boss, BossContract.MODULE)))
	t.check("the fight is on, from its first phase", boss.active() and boss.phase == 1 and flow.state == flow.BOSS and boss.pieces_left() == 4)
	var floor_at: float = boss.ground_height_at(game.player.ball_position())
	t.check("the ball stands on its ground and rolls in", absf(game.player.ball_position().y - floor_at - 1.3) < 0.5 and game.player.state.velocity.length() > 13.0,
		"%.1f over it" % (game.player.ball_position().y - floor_at))
	t.check("the stage behind it is put away", game.ctx.terrain.is_parked_root(game.ctx.terrain.geometry_root(LAST)))

	t.check("and nothing is written over it", boss.objective_text() == "" and boss.plate_reading().quiet and flow.door_quiet())
	boss.fight.bout.band_burst.emit(1, Vector3.ZERO)
	boss.fight.bout.band_burst.emit(2, Vector3.ZERO)
	t.check("each phase takes a band and is remembered", boss.phase == 3 and boss.pieces_left() == 2)
	var hp: float = game.run.hp
	var lands: Callable = boss.fight.bout.lands
	t.check("the ball in its way is hurt, once for one blow", lands.call() and (game.run.hp < hp or game.run.armor_mode) and not lands.call())
	if T.plant_active("--plant-forget"):
		boss.exit_arena()
	flow.retry_stage()
	t.check("tried again, it goes on at the phase it had come to", boss.phase == 3 and boss.fight.bout.state == GreatBout.HOT, "phase %d" % boss.phase)
	await physics_frame

	if T.plant_active("--plant-loud"):
		boss.fight.home.disconnect(boss.fight.home.get_connections()[0].callable)
	boss.fight.begin(GreatBout.THROWN, 0)
	for i in 1200:
		await physics_frame
		if boss.fight.rest.state != GreatRest.WAITING:
			break
	t.check("the screen is empty from over the top on", game.hud.edge_markers.modulate.a == 0.0 and boss.door_quiet())
	t.check("the light brings one fact, and nothing is won yet", said == ["radio_back"], str(said))
	boss.fight.rest.gone_up.emit()
	boss.fight.rest.gone_up.emit()
	t.check("through the hole the run is won, once", said == ["radio_back", "won"] and flow.state == flow.VICTORY and not boss.active(), str(said))
	boss.exit_arena()
	t.check("afterwards nothing of the fight is left", boss.fight == null)
	for i: int in 12:
		await process_frame
	t.check("and so is the screen", game.hud.edge_markers.modulate.a == 1.0, str(game.hud.edge_markers.modulate.a))
	if T.plant_active("--plant-told"):
		game.run.stage = 6
	game.screens.start_ending_prelude()
	t.check("after it nothing is told: no pictures and no lines of the other worlds", game.screens.ending_sequence == null)
	game.free()
	quit(t.verdict())
