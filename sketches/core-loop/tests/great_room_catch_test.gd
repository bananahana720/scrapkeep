extends SceneTree
# smoke: fixed-fps=90

# The great room's curved wall under park_sinkhole's corkscrew (src/world/catch_wall.gd): it turns a ball that
# flies out of the lip toward the way down. Balls leave 2 m inside the lip with nobody at the stick, 48 m/s along
# the tube and 0 to 24 m/s sideways, from the middle and from both sides, at 60, 90 and 120 ticks a second. Rules:
# - after its last touch a ball rolls on with 70 percent of the speed over the ground it came with. It may leave
#   the wall high up its curve, so its best ground speed until the end counts
# - no touch, first or later, takes more than a quarter of the speed at once
# - a ball 5 m to the right is turned up to 17 m/s sideways, beyond the wall's near end it flies on
# - a ball that rolls in from the east drift passes the wall's near end
# Plants: with the wall that starts nearer, stands at once and grips, a wide flight loses most of its speed.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")

const WALL := "great_room_catch"
const RATES := [60, 90, 120]
const ALONG := 48.0
const SIDEWAYS := [0.0, 5.0, 9.0, 13.0, 17.0, 18.0, 19.0, 20.0, 21.0, 22.0, 24.0]
const OFFSETS := [-5.0, 0.0, 5.0, 8.0]
const WATCH_S := 7.0
const KEPT := 0.7
const HARD := 0.25
const OLD_WALL := {"from": [14, -20], "heading_deg": -8, "radius": 90, "turn_deg": -58, "lead": [30, 14], "rise_m": 0, "grip": -1}

var t := T.new("great_room_catch_test")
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
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		var flights := await _fly({}, OFFSETS, SIDEWAYS)
		var slow := flights.filter(func(f): return f.touched and f.kept < KEPT)
		t.check("at %d a second every turned ball keeps its speed" % rate, slow.is_empty(), str(slow))
		var hard := flights.filter(func(f): return f.hardest > HARD)
		t.check("at %d a second no touch is hard" % rate, hard.is_empty(), str(hard))
		var past := flights.filter(func(f): return f.off == 5.0 and f.side <= 17.0 and not (f.touched and f.end.x < 0.0))
		t.check("at %d a second the wall turns the review's flights toward the way down" % rate, past.is_empty(), str(past))
	Engine.physics_ticks_per_second = usual
	var old := await _fly(OLD_WALL, [5.0], [13.0])
	t.check("plant: the nearer wall takes most of a wide flight's speed", old[0].kept < 0.5 and old[0].hardest > HARD, str(old))
	await _drift()
	quit(t.verdict())


func _fly(change: Dictionary, offsets: Array, sideways: Array) -> Array:
	var row: Dictionary = terrain.map().contraptions.filter(func(r): return r["id"] == WALL)[0]
	var kept := row.duplicate(true)
	row.merge(change, true)
	var rig := _rig()
	var wall: Node = rig.get_node(WALL)
	var course = rig.tubes[0]["tube"].course
	var lip: Transform3D = course.frame(course.total - 2.0)
	await physics_frame
	var flights := []
	for off: float in offsets:
		for side: float in sideways:
			var push: Vector3 = lip.basis.z * ALONG + Vector3.RIGHT * side
			var flight := _ball(lip.origin + Vector3.RIGHT * off, push)
			flight.merge({"off": off, "side": side, "was": Vector2(push.x, push.z).length(), "first": 0.0, "touched": false, "kept": 1.0, "hardest": 0.0, "end": Vector3.ZERO})
			flights.append(flight)
	for k in int(WATCH_S * Engine.physics_ticks_per_second):
		await physics_frame
		for f in flights:
			var v: Vector3 = f.ball.state.velocity
			if f.ball.body().get_colliding_bodies().any(func(b): return wall.is_ancestor_of(b)):
				if not f.touched:
					f.touched = true
					f.first = f.was
				# A rounded foot turns speed along the ground into speed up the wall, which is not lost.
				f.hardest = maxf(f.hardest, 1.0 - v.length() / maxf(f.was, 0.01))
				f.kept = 0.0
			f.was = Vector2(v.x, v.z).length()
			if f.touched:
				f.kept = maxf(f.kept, f.was / f.first)
	for f in flights:
		f.end = f.ball.ball_position().round()
		_drop(f)
	rig.free()
	row.assign(kept)
	await physics_frame
	return flights


# Rolls down the last 60 m of the east drift with the stick along it.
func _drift() -> void:
	var rig := _rig()
	await physics_frame
	var way := Vector3(-0.93, 0.0, 0.37)
	var from := Vector3(99.0, terrain.height(99.0, -47.2) + 1.1, -47.2)
	var ride := _ball(from, way * 26.0)
	ride.ball.source.hold = {"move": Vector2(-way.x, way.z)}
	var slowest := INF
	for k in 90 * 6:
		await physics_frame
		slowest = minf(slowest, ride.ball.state.velocity.length())
		if ride.ball.ball_position().x < 20.0:
			break
	t.check("a ball out of the east drift rolls past the wall", ride.ball.ball_position().x < 20.0 and slowest > 10.0, "%s, slowest %.1f" % [ride.ball.ball_position(), slowest])
	_drop(ride)
	rig.free()


func _rig() -> Contraptions:
	var rig := Contraptions.new()
	world.add_child(rig)
	rig.setup(terrain.map(), terrain.ground_callable(1), 14.0, 26.0)
	return rig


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
	ball.body().contact_monitor = true
	ball.body().max_contacts_reported = 8
	return {"ball": ball, "events": events}


func _drop(ride: Dictionary) -> void:
	ride.ball.queue_free()
	ride.events.queue_free()
	ride.erase("ball")
	ride.erase("events")
