# smoke: solo timeout=150s fixed-fps=60 (rolls a ball over the lines between ground tiles at 60, 90 and 120 Hz)
extends SceneTree

# The ground of a park is made of tiles, and nothing is to be felt where two of them meet: a ball at 30 m/s rolls over
# the line as it does over the ground beside it. The planted fault gives every tile its own body.
# PLANT --tiles-apart -> [60 Hz: the ball never hops on a line]
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const SPEED := 30.0
const REACH := 12.0
const SPOTS := 12
# The stretch is as straight as this, so a ball that rests on it lifts off by no more than LIFTS.
const BEND := 0.02
const LIFTS := 0.03
var t := T.new("park_ground_lines_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.one_body = not OS.get_cmdline_user_args().has("--tiles-apart")
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	for i in 3:
		await physics_frame
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 6:
		await physics_frame
	var spots := _spots(game)
	t.eq("the park has open, straight ground on its tile lines", spots.size(), SPOTS)
	var corner := _corner(game)
	t.check("and over a corner where four tiles meet", not corner.is_empty())
	if corner.is_empty():
		quit(t.verdict())
		return
	var was := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		await physics_frame
		var hops := 0
		var worst := 0.0
		var where := ""
		for spot in spots:
			var lift: float = await _lift(game, spot[0], spot[1], hz)
			hops += int(lift > LIFTS)
			if lift > worst:
				worst = lift
				where = str(spot[0])
		t.check("%d Hz: the ball never hops on a line" % hz, hops == 0, "%d of %d, at most %.3f m at %s" % [hops, spots.size(), worst, where])
		var lifted: float = await _lift(game, corner[0], corner[1], hz)
		t.check("%d Hz: nor on a corner of four tiles" % hz, lifted <= LIFTS, "%.3f m at %s" % [lifted, corner[0]])
	Engine.physics_ticks_per_second = was
	game.free()
	ParkTerrain.reset_for_tests()
	await physics_frame
	quit(t.verdict())


# How far the ball lifts off the ground from just before the line to the end of the stretch.
func _lift(game, at: Vector3, way: Vector3, hz: int) -> float:
	var ball = game.player
	var from := at - way * REACH
	ball.reset_to(Vector3(from.x, game.ctx.terrain.height(from.x, from.z) + Tuning.RADIUS + 0.01, from.z), way * SPEED)
	game.camera.snap(way)
	var most := 0.0
	for tick in ceili(hz * 2.0 * REACH / SPEED):
		await physics_frame
		var now: Vector3 = ball.shown_position()
		var along := (now - at).dot(way)
		if along > -2.0 and along < REACH:
			most = maxf(most, now.y - Tuning.RADIUS - game.ctx.terrain.height(now.x, now.z))
	return most


# Middles of tile edges, one for each line and direction, with nothing but straight ground before and behind.
func _spots(game) -> Array:
	var found := []
	for line in range(1, ParkTerrain.TILES_PER_SIDE):
		for way: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			for k in ParkTerrain.TILES_PER_SIDE:
				var across := -ParkTerrain.HALF + line * ParkTerrain.TILE_M
				var aside := -ParkTerrain.HALF + (k + 0.5) * ParkTerrain.TILE_M
				var at := Vector3(across, 0.0, aside) if way == Vector3.RIGHT else Vector3(aside, 0.0, across)
				if _open(game, at, way):
					found.append([at, way])
					break
			if found.size() == SPOTS:
				return found
	return found


func _corner(game) -> Array:
	for i in range(1, ParkTerrain.TILES_PER_SIDE):
		for j in range(1, ParkTerrain.TILES_PER_SIDE):
			var at := Vector3(i, 0.0, j) * ParkTerrain.TILE_M - Vector3(1.0, 0.0, 1.0) * ParkTerrain.HALF
			for way: Vector3 in [Vector3(1.0, 0.0, 1.0).normalized(), Vector3(1.0, 0.0, -1.0).normalized()]:
				if _open(game, at, way):
					return [at, way]
	return []


func _open(game, at: Vector3, way: Vector3) -> bool:
	var terrain = game.ctx.terrain
	var a := at - way * REACH
	var b := at + way * REACH
	a.y = terrain.height(a.x, a.z)
	b.y = terrain.height(b.x, b.z)
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	for k in int(2.0 * REACH) + 1:
		var on := a.lerp(b, k / (2.0 * REACH))
		if not absf(terrain.height(on.x, on.z) - on.y) < BEND:
			return false
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(on + Vector3.UP * 12.0, on + Vector3.DOWN, 1))
		if hit.is_empty() or not terrain.park_ground(1).is_ancestor_of(hit.collider):
			return false
	var up := Vector3.UP * Tuning.RADIUS
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a + up, b + up, 1)).is_empty()
