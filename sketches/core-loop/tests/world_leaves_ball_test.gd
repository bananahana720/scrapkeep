extends SceneTree
# smoke: timeout=180s fixed-fps=60
# guards: src/world/world.gd _physics_process

# The world's own step, in every park a player rolls through, never slows a rolling ball and never turns it.
# world_momentum_test drives each force by itself and counts the calls in the source, so it does not notice a brake
# that is added to a call it has counted. This one asks the running world what it did to the ball.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const ROLLS_MPS := 20.0
const WAYS := 8
# m/s lost in a second. Far less than a hand feels.
const LEAST := 0.1

var _t := T.new("world_leaves_ball_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "beyond"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for stage: int in range(1, game.flow.run_stage_count() + 1):
		game.flow.enter_stage(stage, Vector3.ZERO, true)
		# The park's water, weather and machines are on, as for a player.
		game.ctx.calm = false
		for i in 3:
			await physics_frame
		_weigh(game, stage)
	game.free()
	quit(_t.verdict())


func _weigh(game: Game, stage: int) -> void:
	var spawn: Vector3 = game.ctx.terrain.spawn_point(stage)
	var ground: Vector3 = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	var body: Object = game.player.body()
	var slowed := 0.0
	var turned := 0.0
	for k in WAYS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / WAYS)
		game.player.reset_to(ground, way * ROLLS_MPS)
		var before: Vector3 = body.external_accel
		game.world._physics_process(1.0 / Engine.physics_ticks_per_second)
		var push: Vector3 = (body.external_accel - before).slide(Vector3.UP)
		slowed = maxf(slowed, -push.dot(way))
		turned = maxf(turned, push.slide(way).length())
	_t.check("stage %d: the world takes no speed from a rolling ball and does not turn it" % stage, slowed <= LEAST and turned <= LEAST,
		"%.2f m/s lost and %.2f m/s aside in a second" % [slowed, turned])
