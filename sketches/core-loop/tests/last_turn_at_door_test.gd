extends SceneTree

# slow: the whole game, and three parks built in it: the last one for a pilot with a last turn and for one without, and the last of the world before
# guards: src/world/world.gd _offer_at_door
# guards: src/world/world.gd offer_last_turn
# PLANT --plant-never -> [the way out is open: the last turn is offered]
# PLANT --plant-in-the-air -> [a ball in the air is not held up]

# In the real run of all worlds: the last turn of the craft is offered when the way out of the last park opens, once the ball
# is down, and never before. The parks before it and a pilot without a last turn get none.

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const World := preload("res://src/world/world.gd")
const LAST := 8
const SABLE := "pylon_engineer"
const THREE := ["turn_s_standing", "turn_s_fence", "turn_s_home"]
const UP := Vector3.UP * 30.0

var t := T.new("last_turn_at_door_test")
var game: Game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "beyond"
	root.add_child(game)
	await process_frame
	var classes: Array = _flow().classes
	var ids: Array = classes.map(func(c: ClassDef) -> Variant: return c.id)
	await _start(ids.find(SABLE), THREE, LAST)
	var tree := _tree()
	var _r1 := t.check("in the last park nothing is offered yet", Array(tree.turns) == THREE and not tree.turn_pending(), str(tree.turns))
	var place: Vector3 = _player().ball_position()
	_player().reset_to(place + UP)
	_flow().unseal()
	if T.plant_active("--plant-never"):
		var changed: Signal = game.events.flow_changed
		changed.emit("stage") # the world takes the way out for shut again
	if T.plant_active("--plant-in-the-air"):
		var world: World = game.world
		var _r2 := world.offer_last_turn()
	await _ticks(3)
	var _r3 := t.check("a ball in the air is not held up", game.flow.state == game.flow.GATES and not game.player.state.grounded and not tree.turn_pending())
	_player().reset_to(place)
	await _until(func() -> bool: return tree.turn_pending())
	var _r4 := t.check("the way out is open: the last turn is offered", tree.turn_pending() and tree.next_depth() == -4, "depth %d" % tree.next_depth())
	var _r5 := tree.pick("turn_s_storm")
	await _ticks(20)
	var _r6 := t.check("once", not tree.turn_pending() and tree.turns.size() == 4, str(tree.turns))

	await _start(ids.find(SABLE), THREE, 6)
	_flow().unseal()
	await _ticks(60)
	var _r7 := t.check("not at the door of the world before", not _tree().turn_pending())
	await _start(ids.find("tarn"), [], LAST)
	await _ticks(10) # the turns it has earned on the way are dealt first
	var had: int = game.player.tree.turns_allowed
	_flow().unseal()
	await _ticks(60)
	var _r8 := t.check("nor for a pilot without one", game.player.tree.turns_allowed == had, "%d" % had)
	var node: Node = game
	node.free()
	quit(t.verdict())


func _start(pilot: int, turns: Array, stage: int) -> void:
	_flow().show_title()
	_flow().press_start()
	_flow().choose_class(pilot)
	_tree().restore_turns(turns)
	_flow().enter_stage(stage, Vector3.ZERO, false)
	await _until(func() -> bool: return game.player.state.grounded)


func _flow() -> Flow:
	return game.flow


func _player() -> PlayerBall:
	return game.player


func _tree() -> UpgradeTree:
	return game.player.tree


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _until(done: Callable) -> void:
	for i in 3 * Engine.physics_ticks_per_second:
		if done.call():
			return
		await physics_frame
