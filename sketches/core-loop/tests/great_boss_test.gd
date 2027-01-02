extends SceneTree

# PLANT --plant-forget -> [tried again, it goes on at the phase it had come to]
# PLANT --plant-no-rest -> [a ball it touches all the time is hit again only after three seconds]
# PLANT --plant-unlit -> [with every arch of the round open all lamps of the climb burn, with one a third of them]
# PLANT --plant-loud -> [the screen is empty from over the top on]
# PLANT --plant-told -> [after it nothing is told: no pictures and no lines of the other worlds]

# The last fight inside the real run: the last stage's way out leads into it, it goes on where it was after a death, and it
# ends the run once, through the hole. The fight's own rules are great_bout_test, great_climb_test and great_rest_test.

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")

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


# The ball is put right before the stone on every tick, so it is touched all the time.
func _blows(boss: Object) -> void:
	var hits: Array[float] = []
	var clock := [0.0]
	var count := func(_amount: float, source: String) -> void:
		if source == GreatBout.GreatBall.CAUSE:
			hits.append(clock[0])
	game.events.player_hit.connect(count)
	boss.fight.begin(GreatBout.GROOVE)
	for i in 14 * Engine.physics_ticks_per_second:
		_lay(boss, boss.fight.stone_at() + boss.fight.bout.way() * (GreatBout.RADIUS + 1.2))
		if T.plant_active("--plant-no-rest"):
			boss.fight.bout.lands = func() -> bool: return game.run.big_hit(GreatBout.GreatBall.CAUSE)
		await physics_frame
		clock[0] += 1.0 / Engine.physics_ticks_per_second
	game.events.player_hit.disconnect(count)
	var gaps: Array[float] = []
	for i in range(1, hits.size()):
		gaps.append(snappedf(hits[i] - hits[i - 1], 0.01))
	t.check("a ball it touches all the time is hit again only after three seconds", gaps.size() >= 2 and gaps.min() >= 3.0 - 0.02, "after %s s" % [gaps])


# A still ball on the stone's way, and one beside that.
func _told(boss: Object) -> void:
	for beside: float in [0.0, 30.0]:
		boss.exit_arena()
		boss.enter_arena(Vector3(0, 0, 20))
		boss.fight.begin(GreatBout.GROOVE)
		await physics_frame
		# A quarter of a turn further on its ring.
		var middle: Vector3 = boss.fight.bout.global_position
		var at: Vector3 = (boss.fight.stone_at() - middle).slide(Vector3.UP).rotated(Vector3.UP, PI * 0.5)
		at = middle + at.normalized() * (at.length() - beside)
		var hit := [0]
		var count := func(_amount: float, _source: String) -> void: hit[0] += 1
		game.events.player_hit.connect(count)
		var shares: Array[float] = []
		var wrong := 0
		for i in 14 * Engine.physics_ticks_per_second:
			_lay(boss, at)
			var next: Dictionary = boss.coming_blow() if boss.has_method("coming_blow") else {}
			if not next.is_empty():
				wrong += int(next.at.distance_to(boss.fight.stone_at()) > 0.5 or (not shares.is_empty() and next.share < shares[-1]))
				shares.append(next.share)
			elif not shares.is_empty():
				wrong += 1
			await physics_frame
			if hit[0] > 0:
				break
		game.events.player_hit.disconnect(count)
		var seconds := float(shares.size()) / Engine.physics_ticks_per_second
		var seen := "%.2f s, %d wrong, last %s, %d hits" % [seconds, wrong, shares.slice(-1), hit[0]]
		if beside == 0.0:
			t.check("a still ball on its way is told where it is, nearer and nearer until it hits", hit[0] == 1 and seconds > 1.5 and wrong == 0 and shares[0] < 0.2 and shares[-1] >= 0.7, seen)
			t.check("and nothing while it is spared", not boss.has_method("coming_blow") or boss.coming_blow().is_empty())
		else:
			t.check("one beside its way is told nothing", shares.is_empty() and hit[0] == 0, seen)


# Puts the ball there, whole and at rest.
func _lay(boss: Object, at: Vector3) -> void:
	at.y = boss.ground_height_at(at) + 1.0
	game.player.reset_to(at, Vector3.ZERO)
	game.run.heal(1000.0)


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

	await _blows(boss)
	await _told(boss)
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
