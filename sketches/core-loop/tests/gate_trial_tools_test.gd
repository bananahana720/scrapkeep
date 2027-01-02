extends SceneTree
# guards: tools/alpha_gate/behavioral_probe.gd reset_trial_arena

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Probe := preload("res://tools/alpha_gate/behavioral_probe.gd")

# The completeness gate plays many trials in one game: a tool the ball won in one must not go off in the next.

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")

const SLAM_MPS := 24.0

var t := T.new("gate_trial_tools_test")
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
	for i in 30:
		await physics_frame
	var origin: Vector3 = _game.player.ball_position()
	for i in 2:
		var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", origin + Vector3(60.0 + i * 30.0, 12.0, 60.0))
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
		enemy.hp = 1.0
		_game.ctx.spawner.strike(enemy, "slam", SLAM_MPS)
		await physics_frame
	t.check("two wrecks put two tools on the ball", _game.build.torn_tools.live().size() == 2, str(_game.build.torn_tools.live()))
	await Probe.reset_trial_arena(self, _game, origin)
	t.check("the next trial starts without them", _game.build.torn_tools.live().is_empty(), str(_game.build.torn_tools.live()))
	_game.free()
	quit(t.verdict())
