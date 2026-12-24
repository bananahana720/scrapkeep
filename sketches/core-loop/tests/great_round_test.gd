extends SceneTree

# PLANT --plant-early -> [until they are on their way down it stands still]
# PLANT --plant-late -> [the first pass goes through just before them, near enough to be felt, and does not touch them]
# PLANT --plant-soft -> [a crew in its way is flattened, once for one pass]

# The great ball in its own park, in the real run: it waits for the player, crosses in front of them, and rolls over
# whatever stands on its groove.

const Game := preload("res://src/game.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatRound := preload("res://src/world/great_round.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const STAGE := 8
const MEETS := Vector3(0, 0, -345)
var t := T.new("great_round_test")


class Crew:
	extends Node3D
	var kind := "chaser"
	var hp := 100.0
	var hits := 0
	var half_height := 1.0

	func take_damage(amount: float) -> void:
		hits += 1
		hp -= amount

	func is_dead() -> bool:
		return hp <= 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "beyond"
	root.add_child(game)
	await process_frame
	Harness.boot(game)
	await physics_frame
	var hand := Intent.Scripted.new()
	game.player.source = hand
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	t.check("no other park has it", game.world.great_ball == null)
	game.player.set_frozen(true)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	game.player.set_frozen(true)
	await physics_frame
	var stone: GreatRound = game.world.great_ball
	t.check("its own park has it, and its fires", stone != null and game.world.heat_works != null and game.world.heat_works.rows.size() == 6)
	if T.plant_active("--plant-early"):
		stone.go()
	var stood := stone.centre()
	# The flight to the way in passes over the meeting place.
	var spawn: Vector3 = game.player.ball_position()
	game.player.reset_to(MEETS + Vector3.UP * 50.0, Vector3.ZERO)
	game.player.set_frozen(true)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	t.check("until they are on their way down it stands still", stone.waiting() and stone.centre().distance_to(stood) < 0.01)
	game.player.reset_to(spawn, Vector3.ZERO)
	game.player.set_frozen(false)
	if T.plant_active("--plant-late"):
		stone.clock -= 6.0
	game.camera.snap(Vector3.BACK)
	hand.hold = {"move": Vector2(0, 1)}
	var nearest := INF
	var hits: Array[String] = []
	var heard := func(blow: Dictionary) -> void: hits.append(blow.source)
	game.events.player_blow.connect(heard)
	for i in Engine.physics_ticks_per_second * 20:
		await physics_frame
		var at: Vector3 = game.player.ball_position()
		if absf(stone.centre().x) < 6.0 and stone.centre().z < -300.0:
			nearest = minf(nearest, at.distance_to(stone.centre()))
		if at.z > -330.0:
			break
	game.events.player_blow.disconnect(heard)
	t.check("the first pass goes through just before them, near enough to be felt, and does not touch them",
		nearest > 10.0 and nearest < 60.0 and not hits.has(GreatRound.SOURCE), "%.0f m, %s" % [nearest, hits])
	game.player.reset_to(Vector3(0, 120, 95), Vector3.ZERO)
	for i in 5:
		await physics_frame
	var crew := Crew.new()
	root.add_child(crew)
	var soon: Dictionary = stone.path.where(stone.clock + 1.0)
	crew.global_position = stone.to_global(soon.at) + Vector3.UP * (200.0 if T.plant_active("--plant-soft") else 1.0)
	crew.add_to_group("enemy")
	for i in 180:
		await physics_frame
	t.check("a crew in its way is flattened, once for one pass", crew.hits == 1, "%d" % crew.hits)
	crew.queue_free()
	var hp: float = game.run.hp
	soon = stone.path.where(stone.clock + 1.5)
	hand.hold = {}
	var blows: Array[String] = []
	game.events.player_blow.connect(func(blow: Dictionary) -> void: blows.append(blow.source))
	game.player.reset_to(stone.to_global(soon.at) + Vector3.UP * 1.3, Vector3.ZERO)
	var fastest := 0.0
	for i in 200:
		await physics_frame
		fastest = maxf(fastest, game.player.state.velocity.length())
	t.check("whoever stands in its way is thrown clear, and hurt once", fastest > 20.0 and blows.count(GreatRound.SOURCE) == 1 and game.run.alive(), "%.0f m/s, %s, hp %.0f of %.0f" % [fastest, blows, game.run.hp, hp])
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	t.check("it goes with its stage", not is_instance_valid(stone) and game.world.great_ball == null)
	game.free()
	quit(t.verdict())
