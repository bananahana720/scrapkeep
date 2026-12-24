extends SceneTree
# A ball that goes over the edge after the last blow comes back, as it does in the fight. The win used to
# leave it to fall: hundreds of metres under Brindle's bowl, past the last scene and the gates.
#
# Evidence limit: the ball is placed just outside the edge, and the last blow is dealt by the harness.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const ModuleHarness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")

# How far out of the middle the ball goes over: past the bowl's wall, off the pad, between the hall's wall and its limit.
const OUT := {1: 70.0, 2: 40.0, 3: 48.0}
const NAMES := {1: "Brindle", 2: "the Waking", 3: "the Mind"}
# One tick of falling fast, and no more.
const SLACK := 3.0
const LIMIT := 20.0

var _t := T.new("boss_win_fall_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for world: int in OUT:
			await _go_over(world, hz)
	quit(_t.verdict())


func _go_over(world: int, hz: int) -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.player.source = Intent.Scripted.new()
	Harness.start_run(game)
	if world == 1:
		Harness.enter(game, Vector3(18.0, 0.0, 0.0))
	else:
		ModuleHarness.enter_world(game, world)
	for tick in 10:
		await physics_frame
	var boss = game.ctx.boss
	var middle: Vector3 = boss.arena.global_position if world == 1 else boss.pad.global_position
	var tag := "%d Hz, %s: " % [hz, NAMES[world]]
	if world == 1:
		Harness.defeat(game)
	else:
		boss.warden.died.emit(boss.warden.global_position, 0)
	_t.eq(tag + "the fight is won", game.flow.state_name(), "victory")
	var net: float = boss.floor_y()
	Harness.put_ball(game, Vector3(middle.x + OUT[world], net + 12.0, middle.z))
	var lowest := INF
	var back := false
	var left := LIMIT
	while left > 0.0:
		await physics_frame
		left -= 1.0 / hz
		if game.flow.state_name() != "victory":
			break
		var ball: Vector3 = game.player.shown_position()
		lowest = minf(lowest, ball.y - net)
		back = Vector2(ball.x - middle.x, ball.z - middle.z).length() < OUT[world] - 5.0 and ball.y > net
	_t.check(tag + "the ball does not fall away", lowest > -SLACK, "%.1f m under the net" % -lowest)
	_t.check(tag + "it plays the win on the floor", back)
	_t.check(tag + "the win ends", left > 0.0)
	game.free()
	await physics_frame
