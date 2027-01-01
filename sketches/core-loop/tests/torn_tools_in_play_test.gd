extends SceneTree
# guards: src/build/build.gd setup
# guards: src/build/torn_tools.gd _on_struck

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# What a player gets out of two wrecks (src/build/torn_tools.gd): the next ram also hurts a machine the ball never touched.

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")

const FAST_MPS := 24.0

var t := T.new("torn_tools_in_play_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _wait(0.5)
	SimClock.movie_input = true
	_game.player.process_mode = Node.PROCESS_MODE_DISABLED
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		t.near("%d after one wreck a ram hurts only what it hits" % hz, await _bystander_lost(1), 0.0, 0.01)
		var lost := await _bystander_lost(2)
		t.check("%d after two wrecks it hurts the machine behind as well" % hz, lost > 10.0, "lost %.1f" % lost)
	Engine.physics_ticks_per_second = 90
	SimClock.reset_for_tests()
	_game.free()
	quit(t.verdict())


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _machine(kind: String, off: Vector3, hp: float) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy(kind, _game.player.ball_position() + off + Vector3.UP * 12.0)
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	enemy.hp = hp
	return enemy


# What a machine ten metres behind the rammed one loses, after so many wrecks by the ball.
func _bystander_lost(wrecks: int) -> float:
	_game.events.stage_content_cleared.emit("test")
	for enemy in root.get_tree().get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _wait(0.1)
	_game.player.state.velocity = Vector3(0.0, 0.0, -FAST_MPS)
	for i in wrecks:
		_game.ctx.spawner.strike(_machine("chaser", Vector3(60.0 + i * 30.0, 0.0, 60.0), 1.0), "slam", FAST_MPS)
		await _wait(0.05)
	var behind := _machine("chaser", Vector3(0.0, 0.0, -40.0), 500.0)
	await _wait(0.05)
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0), 500.0), "ram", FAST_MPS)
	await _wait(0.7)
	var lost: float = 500.0 - behind.hp
	return lost
