extends SceneTree

# A fixed solid lower than the ball does not take its speed. A real ball rolls over each of the parks' low pieces on a
# bare floor, from every side and beside their middle too, and is compared with one that rolls over the bare floor.

const T := preload("res://tests/support/t.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const PitProps := preload("res://src/world/pit_props.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")
const TerrainFaces := preload("res://src/combat/terrain_faces.gd")
const ShapeBounds := preload("res://src/core/shape_bounds.gd")

const SWELLS := ["skylight_lip", "haulage_bed", "haulage_run"]
const RATES := [60, 90, 120]
const SPEED := 22.0
const FROM_M := 24.0
const KEPT := 0.95
const WAYS := 12
const BESIDE := [-5.0, 0.0, 5.0]
const HIGH_MOST := 0.6

var t := T.new("low_solids_test")
var world: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	var ground := BoxShape3D.new()
	ground.size = Vector3(300, 2, 300)
	_solid(ground, Vector3.DOWN)
	var pieces := {}
	for id: String in SWELLS:
		pieces[id] = _shape_of(id)
	var heap := ConvexPolygonShape3D.new()
	heap.points = PitProps.low_heap()
	pieces["fallen timber set"] = heap
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		var bare: float = (await _cross(null))[0].slowest
		for id: String in pieces:
			var shape: Shape3D = pieces[id]
			var slow := (await _cross(shape)).filter(func(r): return r.slowest < bare * KEPT)
			t.check("at %d a second a ball crosses the %s with its speed" % [rate, id], shape != null and slow.is_empty(), str(slow))
	Engine.physics_ticks_per_second = usual
	for id: String in pieces:
		var high := _high(pieces[id])
		t.check("the %s is lower than the ball" % id, high > 0.0 and high <= HIGH_MOST, "%.2f" % high)
	var bed: Shape3D = pieces["haulage_bed"]
	t.check("the rail bed is one closed body", bed is ConvexPolygonShape3D)
	var drawn := TerrainFaces.new()
	var entry: Dictionary = drawn.request(bed, Transform3D.IDENTITY, ShapeBounds.faces_of(bed))
	t.check("a danger mark lies on the rail bed", drawn.readable(entry) and not drawn.merged_faces_near(entry, AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)).is_empty())
	var step := BoxShape3D.new()
	step.size = Vector3(16, 0.6, 4)
	var alone: float = (await _cross(null))[0].slowest
	var caught := (await _cross(step)).filter(func(r): return r.slowest < alone * KEPT)
	t.check("plant: a square bed 0.3 m high takes the ball's speed", not caught.is_empty(), "%d of %d balls, a bare floor leaves %.1f" % [caught.size(), WAYS * BESIDE.size(), alone])
	quit(t.verdict())


# Balls of their own layer cross at once, each from another side.
func _cross(shape: Shape3D) -> Array:
	var body := _solid(shape, Vector3.ZERO) if shape != null else null
	var rides := []
	for k in WAYS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / WAYS)
		for beside: float in BESIDE:
			var at := -way * FROM_M + way.cross(Vector3.UP) * beside + Vector3.UP * 1.0
			var ride := _ball(at, way * SPEED)
			ride.merge({"way": roundi(360.0 * k / WAYS), "beside": beside, "slowest": INF})
			rides.append(ride)
	for tick in int(2.0 * FROM_M / SPEED * Engine.physics_ticks_per_second):
		await physics_frame
		for ride in rides:
			var v: Vector3 = ride.ball.state.velocity
			ride.slowest = minf(ride.slowest, v.length())
	for ride in rides:
		ride.ball.queue_free()
		ride.events.queue_free()
		ride.erase("ball")
		ride.erase("events")
	if body != null:
		body.free()
	await physics_frame
	return rides


func _high(shape: Shape3D) -> float:
	var points: PackedVector3Array = shape.points if shape is ConvexPolygonShape3D else shape.get_faces()
	var high := -INF
	for p in points:
		high = maxf(high, p.y)
	return high


# The solid that the park gives the piece.
func _shape_of(id: String) -> Shape3D:
	var row := {"id": id, "recipe": id, "at": [0.0, 0.0], "y": 0.0, "yaw_deg": 0.0, "size": [4.0, 0.5, 16.0]}
	var piece: Node3D = Recipes.place(row, world)
	var found := piece.find_children("*", "CollisionShape3D", true, false)
	var shape: Shape3D = found[0].shape if found.size() == 1 else null
	piece.free()
	return shape


func _solid(shape: Shape3D, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = at
	var holder := CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	world.add_child(body)
	return body


func _ball(at: Vector3, speed: Vector3) -> Dictionary:
	var events := Events.new()
	world.add_child(events)
	var ball := Player.new()
	world.add_child(ball)
	ball.setup(Tuning.new(), events, at)
	ball.source = Intent.Scripted.new()
	ball.drive_basis = Basis(Vector3.UP, PI)
	ball.set_process(false)
	ball.reset_to(at, speed)
	ball.body().collision_layer = 0
	return {"ball": ball, "events": events}
