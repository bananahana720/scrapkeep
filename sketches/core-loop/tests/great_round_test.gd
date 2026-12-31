extends SceneTree

# PLANT --plant-early -> [until they are on their way down it stands still]
# PLANT --plant-late -> [the first pass goes through just before them, near enough to be felt, and does not touch them]
# PLANT --plant-by-the-clock -> [at 60 m/s it is across in front of them, or lets them by]
# PLANT --plant-soft -> [a crew in its way is flattened, once for one pass]

# The great ball in its own park, in the real run: it waits for the player, crosses in front of them, and rolls over
# whatever stands on its groove.

const Game := preload("res://src/game.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatRound := preload("res://src/world/great_round.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Terrain := preload("res://src/world/terrain.gd")
const RunState := preload("res://src/core/run_state.gd")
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


# Down the way in at a speed that is held, or that changes evenly from the first to the second. The ball goes on rails: what
# counts here is only where the stone is when they come.
func _first_pass(game: Game, spawn: Vector3, fast: Vector2) -> void:
	var flow: Flow = game.flow
	var player: PlayerBall = game.player
	var events: GameEvents = game.events
	var terrain: Terrain = game.world.terrain
	flow.enter_stage(STAGE, Vector3.ZERO, false)
	player.set_frozen(false)
	var stone: GreatRound = game.world.great_ball
	if T.plant_active("--plant-by-the-clock"):
		stone.go()
		stone.pace = 1.0
		stone.clock -= 1.6
	var tick := 1.0 / Engine.physics_ticks_per_second
	var at := spawn
	var hits: Array[String] = []
	var heard := func(blow: Dictionary) -> void: hits.append(blow.source)
	var _r1 := events.player_blow.connect(heard)
	var nearest := INF
	var ahead := false
	var stood := false
	while at.z < MEETS.z + 60.0:
		var speed := lerpf(fast.x, fast.y, clampf(inverse_lerp(spawn.z, MEETS.z, at.z), 0.0, 1.0))
		at.z += speed * tick
		at.y = terrain.height(at.x, at.z) + 1.3
		player.reset_to(at, Vector3.BACK * speed)
		await physics_frame
		nearest = minf(nearest, at.distance_to(stone.centre()))
		if at.z < MEETS.z and stone.centre().x > 12.0:
			ahead = true
		stood = stood or (at.z > MEETS.z - 5.0 and stone.now.speed < 1.0)
	events.player_blow.disconnect(heard)
	var says := "%.0f to %.0f m/s" % [fast.x, fast.y] if fast.x != fast.y else "%.0f m/s" % fast.x
	t.check("at %s it is across in front of them, or lets them by" % says, nearest > 12.0 and not hits.has(GreatRound.SOURCE) and (ahead or stood),
		"%.0f m, %s, %s" % [nearest, "ahead" if ahead else "let by" if stood else "neither", hits])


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
	var flow: Flow = game.flow
	var player: PlayerBall = game.player
	flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	t.check("no other park has it", game.world.great_ball == null)
	player.set_frozen(true)
	flow.enter_stage(STAGE, Vector3.ZERO, false)
	player.set_frozen(true)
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
		stone.go()
		stone.clock -= 3.0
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
	hand.hold = {}
	for fast: Vector2 in [Vector2(20, 20), Vector2(40, 40), Vector2(60, 60), Vector2(20, 60), Vector2(50, 15)]:
		await _first_pass(game, spawn, fast)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	stone = game.world.great_ball
	stone.go()
	game.player.set_frozen(false)
	game.player.reset_to(Vector3(0, 120, 95), Vector3.ZERO)
	for i in 100:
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
	soon = stone.path.where(stone.clock + 3.0)
	var stands: Vector3 = stone.to_global(soon.at) + Vector3.UP * 1.3
	var blows: Array[String] = []
	game.events.player_blow.connect(func(blow: Dictionary) -> void: blows.append(blow.source))
	# The ground there needs a moment to be laid.
	while stone.centre().distance_to(stands) > 30.0:
		game.player.reset_to(stands, Vector3.ZERO)
		await physics_frame
	# Whatever hit them before is long over.
	var run: RunState = game.run
	run.advance(1.0)
	var fastest := 0.0
	for i in 100:
		await physics_frame
		fastest = maxf(fastest, game.player.state.velocity.length())
	t.check("whoever stands in its way is thrown clear, and hurt once", fastest > 20.0 and blows.count(GreatRound.SOURCE) == 1 and game.run.alive(), "%.0f m/s, %s, hp %.0f of %.0f" % [fastest, blows, game.run.hp, hp])
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var _r2 := t.check("it goes with its stage", not is_instance_valid(stone) and game.world.great_ball == null)
	game.free()
	quit(t.verdict())
