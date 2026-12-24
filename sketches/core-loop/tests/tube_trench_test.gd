extends SceneTree
# smoke: fixed-fps=90

# The trench park_sinkhole's corkscrew lies in: a ball that is in it rolls out into the great room with the stick held
# ahead, from ten places, within 15 s and with no jump. Plant: a wall across the way out keeps them in.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")

const BALL_R := 1.0
const SPOTS := [[-20, -289], [20, -289], [0, -284], [17, -276], [-14, -268], [8, -250], [-8, -225], [7, -180], [-7, -150], [12, -110]]
const OUT_Z := -95.0
const OUT_S := 15.0
const WALL_M := 5.0

var t := T.new("tube_trench_test")
var world: Node3D
var terrain


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	world = Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(d): return d["map"] == "park_sinkhole")})
	terrain.build(world)
	terrain.use(1)
	var rig := Contraptions.new()
	world.add_child(rig)
	rig.setup(terrain.map(), terrain.ground_callable(1), 14.0, 26.0)
	await physics_frame
	var kept := await _rolls()
	t.check("a ball in the trench rolls out ahead within %d s" % OUT_S, kept.is_empty(), str(kept))
	var wall := _wall()
	t.check("plant: a wall across the way out keeps balls in", not (await _rolls()).is_empty())
	wall.free()
	quit(t.verdict())


func _rolls() -> Array:
	var events := Events.new()
	world.add_child(events)
	var balls := {}
	for spot: Array in SPOTS:
		var ball := Player.new()
		world.add_child(ball)
		var at := Vector3(spot[0], terrain.height(spot[0], spot[1]) + BALL_R + 0.05, spot[1])
		ball.setup(Tuning.new(), events, at)
		ball.source = Intent.Scripted.new()
		ball.source.hold = {"move": Vector2(0, 1)}
		ball.drive_basis = Basis(Vector3.UP, PI)
		ball.set_process(false)
		ball.reset_to(at, Vector3.ZERO)
		ball.body().collision_layer = 0
		balls[spot] = ball
	for k in int(OUT_S * Engine.physics_ticks_per_second):
		await physics_frame
		for spot: Array in balls.keys():
			if balls[spot].ball_position().z > OUT_Z:
				balls[spot].queue_free()
				balls.erase(spot)
		if balls.is_empty():
			break
	var out := []
	for spot: Array in balls:
		out.append("%s stays at %s" % [spot, balls[spot].ball_position().snapped(Vector3.ONE * 0.1)])
		balls[spot].queue_free()
	events.queue_free()
	await physics_frame
	return out


func _wall() -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var holder := CollisionShape3D.new()
	holder.shape = BoxShape3D.new()
	holder.shape.size = Vector3(60, WALL_M * 2.0, 2)
	wall.add_child(holder)
	wall.position = Vector3(0, terrain.height(0, -100) + WALL_M, -100)
	world.add_child(wall)
	return wall
