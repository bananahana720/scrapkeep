extends SceneTree

# PLANT --plant-never -> [the way out is open: the last turn is offered]
# PLANT --plant-in-the-air -> [a ball in the air is not held up]

# In the real run of all worlds: the last turn of the craft is offered when the way out of the last park opens, once the ball
# is down, and never before. The parks before it and a pilot without a last turn get none.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const LAST := 8
const SABLE := "pylon_engineer"
const THREE := ["turn_s_standing", "turn_s_fence", "turn_s_home"]
const UP := Vector3.UP * 30.0

var t := T.new("last_turn_at_door_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "beyond"
	root.add_child(game)
	await process_frame
	Harness.boot(game)
	await physics_frame
	var ids: Array = game.flow.classes.map(func(c): return c.id)
	await _start(ids.find(SABLE), THREE, LAST)
	var tree = game.player.tree
	t.check("in the last park nothing is offered yet", Array(tree.turns) == THREE and not tree.turn_pending(), str(tree.turns))
	var place: Vector3 = game.player.ball_position()
	game.player.reset_to(place + UP)
	game.flow.unseal()
	if T.plant_active("--plant-never"):
		game.events.flow_changed.emit("stage") # the world takes the way out for shut again
	if T.plant_active("--plant-in-the-air"):
		game.world.offer_last_turn()
	await _ticks(3)
	t.check("a ball in the air is not held up", game.flow.state == game.flow.GATES and not game.player.state.grounded and not tree.turn_pending())
	game.player.reset_to(place)
	await _until(func(): return tree.turn_pending())
	t.check("the way out is open: the last turn is offered", tree.turn_pending() and tree.next_depth() == -4, "depth %d" % tree.next_depth())
	tree.pick("turn_s_storm")
	await _ticks(20)
	t.check("once", not tree.turn_pending() and tree.turns.size() == 4, str(tree.turns))

	await _start(ids.find(SABLE), THREE, 6)
	game.flow.unseal()
	await _ticks(60)
	t.check("not at the door of the world before", not game.player.tree.turn_pending())
	await _start(ids.find("runner_gunner"), [], LAST)
	await _ticks(10) # the turns it has earned on the way are dealt first
	var had: int = game.player.tree.turns_allowed
	game.flow.unseal()
	await _ticks(60)
	t.check("nor for a pilot without one", game.player.tree.turns_allowed == had, "%d" % had)
	game.free()
	quit(t.verdict())


func _start(pilot: int, turns: Array, stage: int) -> void:
	game.flow.show_title()
	game.flow.press_start()
	game.flow.choose_class(pilot)
	game.player.tree.restore_turns(turns)
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _until(func(): return game.player.state.grounded)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _until(done: Callable) -> void:
	for i in 3 * Engine.physics_ticks_per_second:
		if done.call():
			return
		await physics_frame
