extends SceneTree
# smoke: timeout=360s

# The walls of the pour channel start on the Flume's open yard. They stood 1 m over it, as high as the ball's middle, and
# stopped every ball that met one (13.6 m/s in, 3.2 out). park_recipes.gd sunk_walls ends them at the ground.
#
# In the running game: the walls' solid is nowhere over the yard, its floor is as high as the row says, and balls that
# cross the mouth from four sides keep their speed. By itself: a trough high over the ground, one with no ground beside
# it and any other recipe keep their walls. The old walls, put back beside the mouth, stop the same balls.
#
# Further on the trough sticks out over the cliff, and a ball from the yard flies over its channel. trough_bank.gd lowers
# and slopes the far wall, so that the ball lands on it and rolls on. The old far wall, put back, stops it with its rim.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const T := preload("res://tests/support/t.gd")

const RADIUS := 1.0
const SPEED_MPS := 14.0
const KEEPS := 0.9
const RUN_UP_M := 9.0
const PAST_M := 5.0
const WALL := Vector3(2.0, 1.0, 5.0)
const FAST_MPS := 26.0
const FAST_KEEPS := 0.88
# How far a ball's way over the channel leans down the trough, in degrees.
const LEANS: Array[float] = [-10.0, 0.0, 10.0, 20.0, 30.0]
const FAR_WALL := Vector3(2.1, 0.8, 5.0)

var t := T.new("trough_walls_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_alone()
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	var waited := 0
	while waited < 3000 and not (terrain.rows_ready(2) and terrain.is_ready(2) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	for i in 30:
		await physics_frame
	var trough := game.find_child("Park_pour_channel", true, false) as Node3D
	t.check("the Flume has its pour channel", trough != null)
	if trough == null:
		quit(t.verdict())
		return
	var row := _row(terrain.map().park)
	var faces := PackedVector3Array()
	for shape: CollisionShape3D in trough.get_node("Collider").find_children("*", "CollisionShape3D", true, false):
		faces.append_array(trough.global_transform * shape.transform * (shape.shape as ConcavePolygonShape3D).get_faces())
	var top := -INF
	for v in faces:
		top = maxf(top, v.y)
	var length := float(row["size"][0])
	var along := trough.global_basis.z.normalized()
	var mouth := trough.global_position - along * length * 0.5
	mouth.y = terrain.height(mouth.x, mouth.z)
	t.check("its walls end at the yard, not over it", top <= mouth.y and top > mouth.y - 0.1, "%.3f, yard %.3f" % [top, mouth.y])
	var middle := trough.global_position
	middle.y = mouth.y
	var bed := _ray(middle + along * 2.0 + Vector3.UP, middle + along * 2.0 + Vector3.DOWN * 6.0)
	var want := float(row["y"]) + float(row["size"][1])
	t.near("its floor is as high as the row says", float((bed.get("position", Vector3.INF) as Vector3).y), want, 0.02)

	var kept := await _over_the_channel(middle, along)
	t.check("fast balls that cross its channel over the cliff roll on", kept.min() >= FAST_KEEPS, str(kept))
	var old := _block(FAR_WALL, middle + along * 3.5 - trough.global_basis.x.normalized() * 2.95 + Vector3.DOWN * (0.04 + FAR_WALL.y * 0.5), trough)
	await physics_frame
	kept = await _over_the_channel(middle, along)
	t.check("planted: the old far wall stops them", kept.min() < 0.75, str(kept))
	old.free()
	await physics_frame

	kept = await _cross(mouth, along)
	t.check("balls that cross the mouth keep their speed", kept.min() >= KEEPS, str(kept))
	# The control: the walls as they were.
	for side: float in [-1.0, 1.0]:
		_block(WALL, mouth + along * WALL.z * 0.5 + trough.global_basis.x.normalized() * side * (2.0 + WALL.x * 0.5) + Vector3.UP * WALL.y * 0.5, trough)
	await physics_frame
	kept = await _cross(mouth, along)
	t.check("planted: the old walls stop them", kept.min() < 0.5, str(kept))
	quit(t.verdict())


func _block(size: Vector3, at: Vector3, trough: Node3D) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = size
	wall.add_child(box)
	game.world.add_child(wall)
	wall.global_transform = Transform3D(trough.global_basis.orthonormalized(), at)
	return wall


# What fast balls from the yard keep of their speed until they are over the far wall, on ways that lean down the trough.
func _over_the_channel(middle: Vector3, along: Vector3) -> Array[float]:
	var kept: Array[float] = []
	var over := along.cross(Vector3.UP)
	if over.dot(game.find_child("Park_pour_channel", true, false).global_basis.x) > 0.0:
		over = -over
	game.player.source.hold = {}
	for lean in LEANS:
		var way := over * cos(deg_to_rad(lean)) + along * sin(deg_to_rad(lean))
		var from := middle + along * 2.5 - way * 16.0
		game.player.reset_to(Vector3(from.x, middle.y + RADIUS + 0.02, from.z), way * FAST_MPS)
		var least := FAST_MPS
		for i in int(22.0 / FAST_MPS * Engine.physics_ticks_per_second):
			await physics_frame
			least = minf(least, (game.player.body() as RigidBody3D).linear_velocity.length())
		kept.append(snappedf(least / FAST_MPS, 0.01))
	return kept


# What balls keep of their speed on four lines over the yard in front of the mouth and beside it.
func _cross(mouth: Vector3, along: Vector3) -> Array[float]:
	var kept: Array[float] = []
	var over := along.cross(Vector3.UP)
	for line: Array in [[over, mouth + along], [-over, mouth + along], [along, mouth + over * 3.0 - along * 2.0], [along, mouth - over * 3.0 - along * 2.0]]:
		var way: Vector3 = line[0]
		var from: Vector3 = line[1] - way * RUN_UP_M
		game.player.reset_to(Vector3(from.x, mouth.y + RADIUS + 0.02, from.z), way * SPEED_MPS)
		var least := SPEED_MPS
		for i in int((RUN_UP_M + PAST_M) / SPEED_MPS * Engine.physics_ticks_per_second):
			var seen: Basis = game.player.drive_basis
			game.player.source.hold = {"move": Vector2(way.dot(seen.x), -way.dot(seen.z)).limit_length(1.0)}
			await physics_frame
			least = minf(least, (game.player.body() as RigidBody3D).linear_velocity.length())
		kept.append(snappedf(least / SPEED_MPS, 0.01))
	return kept


func _alone() -> void:
	var row := {"recipe": "flume_pour_spout", "size": [14.0, 5.0, 8.0]}
	var faces := PackedVector3Array([Vector3(-4, 5, 0), Vector3(4, 8, 0), Vector3(4, 8, 14)])
	var at := func(level: float) -> Callable: return func(_x: float, _z: float) -> float: return level
	var sunk: Transform3D = ParkRecipes.sunk_walls(row, faces, Transform3D.IDENTITY, at.call(7.0))
	t.near("a wall 1 m over the ground ends just under it", (sunk * Vector3(4, 8, 0)).y, 6.96, 0.001)
	t.near("the floor stays", (sunk * Vector3(0, 5, 0)).y, 5.0, 0.001)
	for level: Array in [["high over the ground", 2.0], ["with ground up to its floor", 5.5], ["under the ground", 8.5]]:
		t.check("a trough %s keeps its walls" % level[0], ParkRecipes.sunk_walls(row, faces, Transform3D.IDENTITY, at.call(level[1])) == Transform3D.IDENTITY)
	row["recipe"] = "flume_intake_16"
	t.check("another recipe keeps its walls", ParkRecipes.sunk_walls(row, faces, Transform3D.IDENTITY, at.call(7.0)) == Transform3D.IDENTITY)


func _row(park: Dictionary) -> Dictionary:
	for row: Dictionary in park["park_rows"]:
		if String(row["id"]) == "pour_channel":
			return row
	return {}


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b)
	query.exclude = [game.player.body().get_rid()]
	return game.player.get_world_3d().direct_space_state.intersect_ray(query)
