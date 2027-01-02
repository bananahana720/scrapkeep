extends SceneTree
# smoke: fixed-fps=15 (every wait is counted in physics frames; none reads the wall clock)
# guards: src/boss/waking_floors.gd descend
# guards: src/boss/mind.gd _enter_phase

const SimClock := preload("res://src/core/sim_clock.gd")
const Game := preload("res://src/game.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")

const THREAT_S := 6.0
# The ball arrives at the edge of the room. Nobody strikes the blow that ends a phase from there.
const NEARER := Vector3.FORWARD * 6.0

var checks := T.new("boss_last_phase_threat_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SimClock.ticks = true
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	Harness.boot(game)
	var ball: PlayerBall = game.player
	for world: int in [2, 3]:
		Harness.enter_world(game, world)
		await physics_frame
		var boss := Harness.module(game, world)
		ball.reset_to(ball.shown_position() + NEARER, Vector3.ZERO)
		boss.call("jump_to_phase", 4)
		var ticks := 0
		var marks: Array = []
		while marks.is_empty() and ticks < THREAT_S * Engine.physics_ticks_per_second:
			await physics_frame
			ticks += 1
			marks = boss.call("active_hazards")
		var _passed := checks.check("%s: the fourth phase threatens a ball that stands still within 6 s" % boss.name,
			boss.get("phase") == 4 and not marks.is_empty(), "%.2f s" % (float(ticks) / Engine.physics_ticks_per_second))
		boss.call("exit_arena")
		await physics_frame
	game.queue_free()
	await process_frame
	await process_frame
	SimClock.reset_for_tests()
	quit(checks.verdict())
