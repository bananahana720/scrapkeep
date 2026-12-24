extends SceneTree
# smoke: timeout=900s fixed-fps=90

# A ball that is steered hard into the way in of a water tube does not end up standing against a wall.
# Every tube of every park, read from the parks' own rows. Balls start in front of the mouth, spread over one and a
# half times its width, at 10, 20 and 30 m/s, with forward and a side held together the whole time.
# Still means slower than 0.5 m/s for half a second with the keys held. From every such place the ball is then started
# again from rest, with forward alone and with forward and either side.
# A plain straight wall on flat ground, met square and at 45 degrees, is measured beside it. That is a table only:
# a ball held square into a wall may stop.
# The table names the steering it ran with, "new" or "old", read from ball_rules.gd.
# -- --hz=60 runs one clock rate only. Plant: -- --plant=pen (three walls in front of every mouth hold balls).
# Evidence limit: the view stands still, as in tube_mouth_test, so it does not turn with the ball as in play.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const Augments := preload("res://src/movement/augments.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")

const PARK_FILE := "res://src/world/park/%s.json"
const RULES := "res://src/movement/ball_rules.gd"
const RATES := [60, 90, 120]
const SPEEDS := [10.0, 20.0, 30.0]
const HELD := {"W+D": Vector2(0.7, 0.7), "W+A": Vector2(-0.7, 0.7)}
const FROM_REST := {"W": Vector2(0.0, 1.0), "W+D": Vector2(0.7, 0.7), "W+A": Vector2(-0.7, 0.7)}
const LANES := 13
# How far out the balls start, in lengths of the mouth, and how wide, in half widths.
const OUT := 1.4
const WIDE := 1.5
const IN_S := 10.0
const REST_S := 5.0
const STILL_M_S := 0.5
const STILL_S := 0.5
# A ball started from rest gets this long to come away.
const GRACE_S := 1.0
const WALL_S := 4.0
const WALL_LANES := 5
const WALL_RUN_M := 3.0
const WALL_LONG_M := 400.0

var t := T.new("steer_mouths_test")
var world := Node3D.new()
var steering := "new"
var rates := RATES


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	root.add_child(world)
	world.add_child(Camera3D.new())
	steering = "new" if FileAccess.get_file_as_string(RULES).contains("STEER_OPENS") else "old"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			rates = [int(arg.trim_prefix("--hz="))]
	print("MOUTH|steering|place|Hz|m/s|keys|balls|came in|still|still moving|blocked starts|where they stand")
	var usual := Engine.physics_ticks_per_second
	await _plain_wall()
	var seen := {}
	for def: Dictionary in Parks.DEFS:
		var park := String(def["map"])
		if not seen.has(park):
			seen[park] = _tubes_of(park)
			if not seen[park].is_empty():
				await _park(park, seen[park])
	Engine.physics_ticks_per_second = usual
	t.check("the parks have water tubes", seen.values().any(func(ids): return not ids.is_empty()), str(seen))
	quit(t.verdict())


static func _tubes_of(park: String) -> Array:
	var path := PARK_FILE % park
	if not FileAccess.file_exists(path):
		return []
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return []
	return data.get("contraption_rows", []).filter(func(row): return row.get("kind") == WaterTube.KIND).map(func(row): return String(row["id"]))


func _park(park: String, ids: Array) -> void:
	var terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(def): return def["map"] == park)})
	var place := Node3D.new()
	world.add_child(place)
	terrain.build(place)
	terrain.use(1)
	var rig := Contraptions.new()
	place.add_child(rig)
	rig.setup(terrain.map(), terrain.ground_callable(1), 14.0, 26.0)
	t.eq("%s builds every tube of its rows" % park, rig.tubes.map(func(item): return String(item["spec"]["id"])), ids)
	var tubes: Array = rig.tubes.map(func(item): return item["tube"])
	if T.plant_active("--plant=pen"):
		for tube in tubes:
			_pen(place, tube.course)
	for i in tubes.size():
		var stood := []
		var starts := 0
		for hz: int in rates:
			Engine.physics_ticks_per_second = hz
			await physics_frame
			await physics_frame
			var rides := []
			for speed: float in SPEEDS:
				for keys: String in HELD:
					rides.append_array(_before_mouth(terrain, tubes[i].course, speed, keys))
			starts += rides.filter(func(ride): return not ride.blocked).size()
			await _roll(rides, tubes, IN_S, 0.0)
			_tell(String(ids[i]), hz, rides)
			var still := rides.filter(func(ride): return ride.end == "still")
			stood.append_array(still)
			await _from_rest(String(ids[i]), hz, still, tubes)
		t.check("%s: at least half of the starts are free" % ids[i], starts * 2 >= LANES * SPEEDS.size() * HELD.size() * rates.size(), str(starts))
		t.check("%s: no ball held forward and to a side ends still at the mouth" % ids[i], stood.is_empty(),
			"%d of %d stand: %s" % [stood.size(), starts, _places(stood)])
	place.free()
	await physics_frame


# One ball for every lane, side by side in front of the mouth and headed straight down the tube.
func _before_mouth(terrain, way: WaterTube.Course, speed: float, keys: String) -> Array:
	var rides := []
	var rim := way.frame(-way.mouth_m).origin
	for lane in LANES:
		var share := lerpf(-WIDE, WIDE, float(lane) / (LANES - 1))
		var at := rim - way.first.z * OUT * way.mouth_m + way.first.x * share * way.mouth.x
		at = _on_ground(at, terrain.height(at.x, at.z))
		rides.append(_ball(at, way.first.z, speed, HELD[keys], keys))
	return rides


# The shaped ground in front of a tube can stand over the park's own.
func _on_ground(at: Vector3, ground: float) -> Vector3:
	at.y = ground
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 6.0, at - Vector3.UP, Augments.WORLD_MASK)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		at.y = hit["position"].y
	at.y += Tuning.RADIUS + 0.1
	return at


func _ball(at: Vector3, way: Vector3, speed: float, stick: Vector2, keys: String) -> Dictionary:
	var ride := {"ball": null, "events": null, "way": way, "speed": speed, "held": keys, "blocked": false,
		"end": "moving", "at": at, "slow_s": 0.0}
	var shape := SphereShape3D.new()
	shape.radius = Tuning.RADIUS * 0.9
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = shape
	room.transform.origin = at
	room.collision_mask = Augments.WORLD_MASK
	if speed > 0.0 and not world.get_world_3d().direct_space_state.intersect_shape(room, 1).is_empty():
		ride.blocked = true
		return ride
	ride.events = Events.new()
	world.add_child(ride.events)
	ride.ball = Player.new()
	world.add_child(ride.ball)
	ride.ball.setup(Tuning.new(), ride.events, at)
	ride.ball.source = Intent.Scripted.new()
	ride.ball.source.hold = {"move": stick}
	ride.ball.drive_basis = Basis.looking_at(way)
	ride.ball.set_process(false)
	ride.ball.reset_to(at, way * speed)
	ride.ball.body().collision_layer = 0
	return ride


# Runs all balls at once until each came in, stands still, or the time is over.
func _roll(rides: Array, tubes: Array, seconds: float, grace: float) -> void:
	var hz := Engine.physics_ticks_per_second
	var live := rides.filter(func(ride): return ride.ball != null)
	for tick in ceili(seconds * hz):
		if live.is_empty():
			break
		await physics_frame
		for ride: Dictionary in live:
			var ball: Player = ride.ball
			var at := ball.ball_position()
			var velocity: Vector3 = ball.state.velocity
			ride.at = at
			for tube in tubes:
				ball.add_external_accel(tube.push(at, velocity) + tube.steer(at, velocity, ball.held_heading()))
				if tube.steers(at):
					ball.steered_by_ground()
				if tube.course.locate(at).x > 0.0 and tube.contains(at):
					ride.end = "in"
			ride.slow_s = ride.slow_s + 1.0 / hz if velocity.length() < STILL_M_S and tick >= grace * hz else 0.0
			if ride.end != "in" and ride.slow_s >= STILL_S:
				ride.end = "still"
		for ride: Dictionary in live.filter(func(done): return done.end != "moving"):
			_take_away(ride)
		live = live.filter(func(ride): return ride.end == "moving")
	for ride: Dictionary in live:
		_take_away(ride)
	await physics_frame


func _take_away(ride: Dictionary) -> void:
	ride.ball.queue_free()
	ride.events.queue_free()
	ride.ball = null
	ride.events = null


func _from_rest(place: String, hz: int, stood: Array, tubes: Array) -> void:
	for held: String in HELD:
		var mine := stood.filter(func(ride): return ride.held == held)
		if mine.is_empty():
			continue
		var told := PackedStringArray()
		for keys: String in FROM_REST:
			var rides := []
			for ride: Dictionary in mine:
				rides.append(_ball(ride.at, ride.way, 0.0, FROM_REST[keys], keys))
			await _roll(rides, tubes, REST_S, GRACE_S)
			told.append("%s: %d in, %d still, %d moving" % [keys, _count(rides, "in"), _count(rides, "still"), _count(rides, "moving")])
		print("REST|%s|%s|%d|stopped with %s|%s" % [steering, place, hz, held, "|".join(told)])


func _count(rides: Array, end: String) -> int:
	return rides.filter(func(ride): return ride.end == end and not ride.blocked).size()


func _tell(place: String, hz: int, rides: Array) -> void:
	for speed: float in SPEEDS:
		for keys: String in HELD:
			var some := rides.filter(func(ride): return ride.speed == speed and ride.held == keys)
			var blocked := some.filter(func(ride): return ride.blocked).size()
			print("MOUTH|%s|%s|%d|%.0f|%s|%d|%d|%d|%d|%d|%s" % [steering, place, hz, speed, keys, some.size() - blocked, _count(some, "in"),
				_count(some, "still"), _count(some, "moving"), blocked, _places(some.filter(func(ride): return ride.end == "still"))])


func _places(rides: Array) -> String:
	return " ".join(rides.slice(0, 13).map(func(ride): return "%.0f,%.0f,%.0f" % [ride.at.x, ride.at.y, ride.at.z]))


# The wall's face is the plane z = 0 and the balls come from minus z.
func _plain_wall() -> void:
	var place := Node3D.new()
	world.add_child(place)
	_box(place, Vector3(0.0, -2.0, 0.0), Vector3(WALL_LONG_M, 4.0, WALL_LONG_M), Basis.IDENTITY)
	_box(place, Vector3(0.0, 10.0, 2.0), Vector3(WALL_LONG_M, 20.0, 4.0), Basis.IDENTITY)
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		await physics_frame
		for deg: float in [90.0, 45.0]:
			var way := Vector3(cos(deg_to_rad(deg)), 0.0, sin(deg_to_rad(deg)))
			var rides := []
			for speed: float in SPEEDS:
				for keys: String in HELD:
					for lane in WALL_LANES:
						# The lanes are a fifth of a step apart along the way, so they meet the wall at different moments.
						var back := Tuning.RADIUS / way.z + WALL_RUN_M + speed / hz * lane / WALL_LANES
						rides.append(_ball(Vector3(10.0 * lane - 20.0, Tuning.RADIUS + 0.02, 0.0) - way * back, way, speed, HELD[keys], keys))
			await _roll(rides, [], WALL_S, 0.0)
			_tell("plain wall at %.0f deg" % deg, hz, rides)
			await _from_rest("plain wall at %.0f deg" % deg, hz, rides.filter(func(ride): return ride.end == "still"), [])
	place.free()
	await physics_frame


func _box(place: Node3D, at: Vector3, size: Vector3, turned: Basis) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	var body := StaticBody3D.new()
	body.transform = Transform3D(turned, at)
	body.collision_layer = Augments.WORLD_MASK
	body.add_child(shape)
	place.add_child(body)


# Planted: a wall across the way to the mouth with a side wall at either end.
func _pen(place: Node3D, way: WaterTube.Course) -> void:
	var half := way.mouth.x * (WIDE + 0.3)
	var middle := way.frame(-way.mouth_m).origin - way.first.z * 4.0
	_box(place, middle, Vector3(half * 2.0, 60.0, 2.0), way.first)
	for side: float in [-1.0, 1.0]:
		_box(place, middle + way.first.x * side * half - way.first.z * 8.0, Vector3(2.0, 60.0, 18.0), way.first)
