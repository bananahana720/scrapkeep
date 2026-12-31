extends SceneTree
# guards: src/world/water_tube.gd _lap _lay_apron
# smoke: fixed-fps=90

# The ground beside the rim of park_sinkhole's corkscrew, where the shaped ground in front of the mouth meets the rock
# behind it. Rules:
# - a ball let down there anywhere lies on ground or rock, never in a gap between them
# - a ball that rolls at the rim from the rock, from the road or along it, at 7, 14 and 28 m/s, falls in nowhere
# - one that crosses from rock to road or from road to rock goes on: it keeps its speed, a change of height counted in,
#   as well as the same roll on a flat floor
# Plants: without the shaped ground balls end between, and a kerb along the rim costs the crossing balls their speed.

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
const SPEEDS := [7.0, 14.0, 28.0]
const FALL_M := 40.0
const ROLL_S := 3.0
# Metres behind the rim's plane, between the shaped ground's own edge and the rock: where a crossing is measured. It
# ends half a ball before the edge, because there the iron collar's corner slows a ball that comes within its reach.
const CROSS := Vector2(0.5, 3.0)
const KEEPS := 0.9
const NEVER := INF
# [name, metres to the side of the middle, metres from the rim's plane, way outward, way down the tube, the least speed
# that takes a ball across]. From the road a slower one rolls back down before it is there.
const LANES := [
	["from the rock", 24.5, 7.0, 0.0, -1.0, 0.0], ["from the rock", 25.5, 7.0, 0.0, -1.0, 0.0], ["from the rock", 27.0, 7.0, 0.0, -1.0, 0.0],
	["from the rock, inward", 27.0, 7.0, -0.4, -1.0, NEVER], ["from the rock, outward", 25.0, 7.0, 0.4, -1.0, NEVER],
	["from the road", 25.0, -7.0, 0.0, 1.0, 28.0], ["from the road", 26.0, -7.0, 0.0, 1.0, NEVER], ["from the road", 28.0, -7.0, 0.0, 1.0, NEVER],
	["from the road, inward", 28.0, -7.0, -0.4, 1.0, NEVER], ["from the road, outward", 23.0, -7.0, 0.4, 1.0, NEVER],
	["along it, outward", 25.0, 1.0, 1.0, 0.0, NEVER], ["along it, inward", 30.0, 1.0, -1.0, 0.0, NEVER],
	["along the rim's face", 14.0, -1.2, 1.0, 0.0, NEVER], ["along the rim's face, inward", 30.0, -1.2, -1.0, 0.0, NEVER]]

var t := T.new("tube_rim_test")
var world: Node3D
var terrain
var course
var gravity: float = Tuning.new().f("gravity")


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
	course = rig.tubes[0]["tube"].course
	await physics_frame
	await physics_frame
	var deep := _deep()
	t.check("a ball let down beside the rim lies on ground or rock", deep.is_empty(), str(deep))
	var rides := await _roll()
	for ride in rides if OS.has_environment("RIM_ROLLS") else []:
		print("ROLL %s side %d, %.1f m out, %d m/s: %s, keeps %.2f of %.2f, lowest %.1f, ends %s" % [ride.name, ride.side, ride.out, ride.speed, "FELL IN" if ride.fell else "", ride.kept, ride.flat, ride.low, ride.ball_at])
	var fell := rides.filter(func(r): return r.fell)
	t.check("no ball that rolls at the rim falls in", fell.is_empty(), _names(fell))
	var over := rides.filter(func(r): return r.crosses)
	var lost := over.filter(func(r): return r.kept < r.flat * KEEPS)
	t.check("a ball that crosses keeps its speed as on a flat floor", over.size() == 20 and lost.is_empty(), _names(lost))
	var kerbs := [_kerb(-1), _kerb(1)]
	var held := (await _roll()).filter(func(r): return r.crosses and r.kept < r.flat * KEEPS)
	t.check("plant: a kerb along the rim costs them their speed", not held.is_empty())
	for kerb in kerbs:
		kerb.free()
	rig.free()
	var row: Dictionary = terrain.map().contraptions.filter(func(r): return r["id"] == "corkscrew_1")[0]
	var apron = row["apron_m"]
	row["apron_m"] = 0
	rig = Contraptions.new()
	world.add_child(rig)
	rig.setup(terrain.map(), terrain.ground_callable(1), 14.0, 26.0)
	await physics_frame
	await physics_frame
	t.check("plant: without the shaped ground balls end between", not _deep().is_empty())
	row["apron_m"] = apron
	quit(t.verdict())


func _kerb(side: int) -> StaticBody3D:
	var kerb := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	holder.shape = BoxShape3D.new()
	holder.shape.size = Vector3(12, 24, 0.5)
	kerb.add_child(holder)
	kerb.position = _at(side * 27.0, 1.0)
	world.add_child(kerb)
	return kerb


func _names(rides: Array) -> String:
	return "; ".join(rides.map(func(r): return "%s side %d %.1f m out at %d m/s: %.2f of %.2f, %s" % [r.name, r.side, r.out, r.speed, r.kept, r.flat, r.ball_at]))


# The place `side` metres to the side of the middle and `along` metres down the tube from the rim's plane.
func _at(side: float, along: float) -> Vector3:
	return course.start + course.first.x * side + course.first.z * (along - course.mouth_m)


# Where a ball let down from above comes to lie.
func _rest(at: Vector3) -> Vector3:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = BALL_R
	query.motion = Vector3.DOWN * FALL_M
	at.y = course.start.y + course.mouth.y * 2.0
	query.transform.origin = at
	at.y -= FALL_M * world.get_world_3d().direct_space_state.cast_motion(query)[0]
	return at


# In the space under the shaped ground, or between it and the rock.
func _under(ball: Vector3) -> bool:
	var off: Vector3 = ball - course.start
	var side := absf(off.dot(course.first.x))
	var along: float = off.dot(course.first.z) + course.mouth_m
	if along < -course.apron_m or along > 10.0 or side > course.mouth.x + 6.0:
		return false
	if along > 0.0:
		return side > course.mouth.x and ball.y < course.start.y - course.bore.y * 0.5
	return ball.y < course.apron(side, terrain.height(ball.x, ball.z), 1.0 + along / course.apron_m) - 0.5


func _deep() -> Array:
	var out := []
	for side: int in [-1, 1]:
		for step in range(0, 25):
			for along in range(-4, 13):
				var at := _rest(_at(side * (20.0 + step * 0.25), along * 0.5))
				if _under(at):
					out.append(at.snapped(Vector3.ONE * 0.1))
	return out


func _roll() -> Array:
	var events := Events.new()
	world.add_child(events)
	var rides := []
	for lane: Array in LANES:
		for side: int in [-1, 1]:
			for speed: float in SPEEDS:
				var way: Vector3 = (course.first.x * side * lane[3] + course.first.z * lane[4]).normalized()
				var ball := Player.new()
				world.add_child(ball)
				var at := _rest(_at(side * lane[1], lane[2])) + Vector3.UP * 0.05
				ball.setup(Tuning.new(), events, at)
				ball.source = Intent.Scripted.new()
				ball.set_process(false)
				ball.reset_to(at, way * speed)
				ball.body().collision_layer = 0
				rides.append({"ball": ball, "name": lane[0], "side": side, "out": lane[1], "speed": speed, "crosses": speed >= lane[5], "to": signf(lane[4]),
					"fell": false, "low": INF, "measured": false, "kept": 0.0, "flat": 1.0, "ball_at": Vector3.ZERO})
	var hz := float(Engine.physics_ticks_per_second)
	for k in int(ROLL_S * hz):
		await physics_frame
		for ride in rides:
			var at: Vector3 = ride.ball.ball_position()
			ride.low = minf(ride.low, at.y)
			ride.ball_at = at.snapped(Vector3.ONE * 0.1)
			ride.fell = ride.fell or _under(at)
			if not ride.crosses or ride.kept > 0.0:
				continue
			var along: float = (at - course.start).dot(course.first.z) + course.mouth_m
			var first: float = CROSS.x if ride.to > 0.0 else CROSS.y
			var last: float = CROSS.y if ride.to > 0.0 else CROSS.x
			var worth: float = ride.ball.state.velocity.length_squared() + 2.0 * gravity * at.y
			if not ride.measured and (along - first) * ride.to >= 0.0:
				ride.measured = true
				ride.worth = worth
				ride.in_y = at.y
				ride.in_s = k / hz
			elif ride.measured and (along - last) * ride.to >= 0.0:
				var came := sqrt(maxf(0.01, ride.worth - 2.0 * gravity * ride.in_y))
				ride.kept = sqrt(maxf(0.0, worth - 2.0 * gravity * ride.in_y)) / came
				ride.took = k / hz - ride.in_s
				ride.came = came
	for ride in rides:
		ride.ball.queue_free()
	await _flat(rides.filter(func(r): return r.kept > 0.0), events)
	events.queue_free()
	return rides


# The same speed for the same time on a flat floor, high over the park.
func _flat(rides: Array, events: Node) -> void:
	var floor_body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	holder.shape = BoxShape3D.new()
	holder.shape.size = Vector3(400, 2, 400)
	floor_body.add_child(holder)
	floor_body.position = Vector3(0, 299, 0)
	world.add_child(floor_body)
	await physics_frame
	for ride in rides:
		var ball := Player.new()
		world.add_child(ball)
		var at := Vector3(0, 300 + BALL_R + 0.05, 0)
		ball.setup(Tuning.new(), events, at)
		ball.source = Intent.Scripted.new()
		ball.set_process(false)
		ball.reset_to(at, Vector3.FORWARD * ride.came)
		ball.body().collision_layer = 0
		ride.ball = ball
	var hz := float(Engine.physics_ticks_per_second)
	for k in int(ROLL_S * hz):
		await physics_frame
		for ride in rides:
			if k / hz <= ride.took:
				ride.flat = ride.ball.state.velocity.length() / ride.came
	for ride in rides:
		ride.ball.queue_free()
	floor_body.queue_free()
