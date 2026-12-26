# smoke: solo fixed-fps=90 timeout=400s
extends SceneTree

# Behind the return wall of the Warden's yard nothing leans over the ball. Two newcomers hung there in the first fight:
# from the dam's side, slanting toward the Warden, the ball slid under the wall and stayed. Now a bank fills that room.
# A ball at rest behind the wall is in the yard or far off within OUT_S, whichever way toward the yard it is steered,
# and one that rolls past along the wall keeps rolling and is not thrown.
# PLANT --plant-hollow -> [60 Hz, from (-12, 616), 30 degrees aside: out within 3 s]: the room behind the wall is open again
const Game := preload("res://src/game.gd")
const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const Intent := preload("res://src/movement/intent.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const WALL := "return_wall"
const FROM: Array[Vector2] = [Vector2(-11.0, 612.0), Vector2(-12.0, 616.0), Vector2(-21.0, 612.0)]
# Degrees from straight at the yard toward the east, where the Warden hangs.
const ASIDE: Array[float] = [15.0, 30.0, 45.0]
const OUT_S := 3.0
const OUT_M := 14.0
# Rolls past: where from and where to, west to east and back, along the foot of the bank.
const PAST := [[Vector2(-36.0, 612.0), Vector2(6.0, 616.0)], [Vector2(2.0, 611.0), Vector2(-36.0, 613.0)]]
const SPEEDS: Array[float] = [14.0, 26.0]
const PAST_S := 1.5
# A ball on a bank of 35 degrees rises with at most this share of its speed.
const RISES := 0.65
# Hands off it may climb the ground there. What it has in speed and height together stays at least this share.
const KEEPS := 0.7
var t := T.new("dam_wall_back_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _begin()
		for from in FROM:
			for aside in ASIDE:
				await _leaves(hz, from, aside)
		for way: Array in PAST:
			for mps in SPEEDS:
				await _passes(hz, way[0], way[1], mps)
	game.free()
	quit(t.verdict())


func _begin() -> void:
	game.ctx.given.begin()
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await _ticks(3)
	t.check("in the fight the wall stands", game.world.pipe_works.stands(WALL))
	if T.plant_active("--plant-hollow"):
		var row: Dictionary = game.world.pipe_works.plan()[0].filter(func(r: Dictionary) -> bool: return r["id"] == WALL)[0].duplicate()
		row.erase("back")
		game.world.pipe_works.sink([WALL], false)
		var works := PipeWorks.new()
		game.world.add_child(works)
		works.build([row], game.player, game.run, Callable(game.ctx.terrain, "height"))
		await _ticks(3)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


# On whatever lies there, the bank or the ground.
func _on(at: Vector2) -> Vector3:
	var top := 4.0 if T.plant_active("--plant-hollow") else 25.0
	var ask := PhysicsRayQueryParameters3D.create(Vector3(at.x, top, at.y), Vector3(at.x, -5.0, at.y), 1)
	var hit: Dictionary = game.player.get_world_3d().direct_space_state.intersect_ray(ask)
	return hit.position + hit.normal * (Tuning.RADIUS + 0.03)


func _leaves(hz: int, from: Vector2, aside: float) -> void:
	var at := _on(from)
	var toward := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(aside))
	game.player.source.hold = {}
	game.player.reset_to(at)
	game.camera.snap(toward)
	game.player.source.hold = {"move": Vector2(0.0, 1.0)}
	var gone := 0.0
	var ticks := 0
	while gone < OUT_M and ticks < OUT_S * hz:
		await physics_frame
		ticks += 1
		gone = Vector2(game.player.shown_position().x - at.x, game.player.shown_position().z - at.z).length()
	t.check("%d Hz, from (%.0f, %.0f), %.0f degrees aside: out within %.0f s" % [hz, from.x, from.y, aside, OUT_S], gone >= OUT_M,
		"%.1f m in %.1f s" % [gone, float(ticks) / hz])


func _passes(hz: int, from: Vector2, to: Vector2, mps: float) -> void:
	var way := Vector3(to.x - from.x, 0.0, to.y - from.y).normalized()
	game.player.source.hold = {}
	game.player.reset_to(_on(from), way * mps)
	game.camera.snap(way)
	var low: float = game.player.shown_position().y
	var slowest := INF
	var rises := 0.0
	for i in int(PAST_S * hz):
		await physics_frame
		var climbed: float = game.player.shown_position().y - low
		slowest = minf(slowest, sqrt(maxf(0.0, game.player.state.velocity.length_squared() + 2.0 * PipeSweep.GRAVITY * climbed)))
		rises = maxf(rises, game.player.state.velocity.y)
	var says := "%d Hz, past it at %.0f m/s toward the %s: " % [hz, mps, "east" if way.x > 0.0 else "west"]
	t.check(says + "it keeps rolling", slowest >= mps * KEEPS, "slowest %.1f m/s" % slowest)
	t.check(says + "and is not thrown", rises <= mps * RISES, "up at %.1f m/s" % rises)
