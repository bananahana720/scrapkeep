extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Finale := preload("res://src/boss/waking_finale.gd")
const T := preload("res://tests/support/t.gd")

# The double beat from the deep in the Waking's own fight. A beat that is on its way when the
# player enters the arena or dies there never lands: no blow of a place that is gone. In the last
# scene it lands twice, long then short, and the bolts jump with it. A pause in the middle cuts it
# off and it comes again from its first blow. Always: no blow that nobody announced, nothing left
# booked, each blow once per announcement.
#
# Evidence limit: the beat is asked for by the test, the death is dealt by the test. No human play.

var t := T.new("waking_beat_test")
var game
var blows: Array = []
var booked: Array = []
var unannounced := 0
var ticks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	game.ctx.deep_beat.falls.connect(func(_beat: Dictionary): booked = [1, 2])
	game.ctx.deep_beat.struck.connect(func(blow: int, _beat: Dictionary):
		blows.append([blow, ticks])
		if booked.is_empty() or booked[0] != blow:
			unannounced += 1
		booked.erase(blow))
	if t.check("a beat that ends early says so", game.ctx.deep_beat.has_signal("dropped")):
		game.ctx.deep_beat.connect("dropped", func(_beat: Dictionary): booked.clear())
	for blow in [1, 2]:
		await _enter_before(blow)
		await _die_before(blow)
	await _ending()
	for blow in [1, 2]:
		await _ending_paused(blow)
	game.free()
	quit(t.verdict())


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		ticks += 1


# Lets a beat fall and stops just before the given blow.
func _on_its_way(blow: int) -> bool:
	game.ctx.deep_beat.drop()
	blows.clear()
	var due: float = game.ctx.deep_beat.upcoming()["in_s"] + (game.ctx.deep_beat.GAP_S if blow == 2 else 0.0)
	var asked: bool = game.ctx.deep_beat.fall("test")
	await _wait(maxf(0.0, due - 0.06))
	return asked and blows.size() == blow - 1 and game.ctx.deep_beat.falling()


func _enter_before(blow: int) -> void:
	game.flow.enter_stage(game.ctx.stages.last_of(2), Vector3.ZERO, false)
	await _wait(0.3)
	var ready: bool = await _on_its_way(blow)
	blows.clear()
	game.flow.enter_boss(Vector3.ZERO)
	await _wait(2.0)
	t.check("a beat on its way to blow %d does not land in the Waking" % blow, ready and blows.is_empty() and booked.is_empty(), "on its way %s, landed %s, booked %s" % [ready, blows, booked])


func _die_before(blow: int) -> void:
	var boss = Harness.module(game, 2)
	var ready: bool = await _on_its_way(blow)
	blows.clear()
	var fighting: bool = boss.active()
	game.run.damage(game.run.SCRIPTED_KILL * 2.0, "waking_bite")
	await _wait(2.0)
	t.check("a beat on its way to blow %d does not land after a death in the Waking" % blow,
		ready and fighting and not game.run.alive() and blows.is_empty() and booked.is_empty(), "on its way %s, alive %s, landed %s, booked %s" % [ready, game.run.alive(), blows, booked])
	game.flow.new_run()


func _last_scene():
	Harness.boot(game)
	Harness.enter_world(game, 2)
	var boss = Harness.module(game, 2)
	boss.jump_to_phase(4)
	await _wait(1.0)
	blows.clear()
	booked.clear()
	unannounced = 0
	boss.seat_bolt()
	return boss


# The pause comes just before the given blow of the last scene.
func _ending_paused(blow: int) -> void:
	var boss = await _last_scene()
	var spoke := [0.0]
	var hear := func(line: String): spoke[0] = boss.seating() if line == "waking.downstairs" else spoke[0]
	game.events.boss_spoke.connect(hear)
	while boss.active() and not game.ctx.deep_beat.falling():
		await physics_frame
		ticks += 1
	while boss.active() and blows.size() < blow - 1:
		await physics_frame
		ticks += 1
	await _wait(0.05)
	var early := blows.size() == blow - 1
	paused = true
	await _wait(0.9)
	var silent := blows.size() == blow - 1 and booked.is_empty()
	paused = false
	while boss.active():
		await physics_frame
		ticks += 1
	game.events.boss_spoke.disconnect(hear)
	var order := blows.map(func(b): return b[0])
	t.check("a pause before blow %d: silence, then the whole beat once more" % blow,
		early and silent and order == ([1, 2] if blow == 1 else [1, 1, 2]), "early %s, silent %s, %s" % [early, silent, order])
	t.check("a pause before blow %d: nothing unannounced, nothing left booked, and the scene ends" % blow,
		unannounced == 0 and booked.is_empty() and spoke[0] > 0.0, "%d unannounced, booked %s, spoke at %.1f" % [unannounced, booked, spoke[0]])


func _ending() -> void:
	var boss = await _last_scene()
	var nearest := INF
	var farthest := 0.0
	game.player.set_velocity_now(Vector3.RIGHT * 14.0)
	var high := [0.0, 0.0]
	while boss.seating() < Finale.KNOCK + 2.5 and boss.active():
		await physics_frame
		ticks += 1
		if not blows.is_empty():
			high[blows.size() - 1] = maxf(high[blows.size() - 1], boss.bolts_up())
		if boss.seating() > 1.0 and boss.seating() < Finale.PLACE:
			var way: float = ((boss.finale_at() - game.player.shown_position()) * Vector3(1, 0, 1)).length()
			nearest = minf(nearest, way)
			farthest = maxf(farthest, way)
	var gap: float = float(blows[1][1] - blows[0][1]) / Engine.physics_ticks_per_second if blows.size() == 2 else 0.0
	t.check("in the last scene the beat lands twice, long then short", blows.size() == 2 and absf(gap - Finale.GAP) < 0.03, "%s, %.3f s apart" % [blows, gap])
	t.check("the bolts jump with it, once high and once low", high[0] > 1.2 and high[1] > 0.4 and high[1] < high[0] * 0.6, str(high))
	t.check("until its work is done the machine keeps beside the ball, never on it", nearest > 8.0 and farthest < 26.0, "%.1f to %.1f m" % [nearest, farthest])
