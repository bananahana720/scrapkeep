extends SceneTree
# smoke: fixed-fps=90

# The way into park_sinkhole's corkscrew: the two curved walls (src/world/catch_wall.gd) that stand
# either side of the mouth. Balls start 47 m out, up to 30 m to either side of the middle, at a plain
# roll, a boosted roll and a fast boosted one, with the stick straight ahead or held to one side. Rules:
# - every ball finds the mouth, whichever way the stick is held
# - a ball that lets the walls do the work is never brought to a stop
# - each wall ends inside the opening, so none hands its ball to the flat of the rim
# - at 60, 90 and 120 ticks a second a ball from anywhere in front, from 5 to 60 m/s, comes in
# - so does a fast ball from every quarter metre before the west wall. A wall it meets at a steeper slant throws it 30 m
#   up, against the rim over the mouth and back over the east wall
# Plants: with the walls ending at the rim's edge, balls stick between wall and rim. With a west wall that
# starts nearer and leans over, slow and fast balls rest between it and the apron's slope.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const CatchWall := preload("res://src/world/catch_wall.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")

const FROM_Z := -340.0
const LANES := [-30.0, -29.0, -27.0, -25.0, -23.0, -19.0, -15.0, 15.0, 18.0, 21.0, 24.0, 27.0, 30.0]
const SPEEDS := [14.0, 24.0, 34.0]
const STICKS := [Vector2(0, 1), Vector2(-0.7, 0.7), Vector2(0.7, 0.7)]
const IN_S := 10.0
const ROLLING := 7.0
const WIDE_SPEEDS := [5.0, 14.0, 34.0, 60.0]
const FAST := [55.0, 60.0]
const STEEP_WALL := {"mouth_wing_west": {"from": [-38, -335], "heading_deg": 28, "radius": 200, "turn_deg": 12, "lean": 0}}
const RATES := [60, 90, 120]
const NEAR_WALL := {"from": [-23, -326], "heading_deg": 0, "radius": 60, "turn_deg": 32, "lead": [20, 8], "lean": 1.5, "end_share": 0.3}
const AT_THE_RIM := {"mouth_wing_east": {"from": [11, -383], "lean": 1, "end_share": 0.3, "grip": -1},
	"mouth_wing_west": {"from": [-26, -326], "heading_deg": 0, "radius": 60, "turn_deg": 32, "lead": [20, 8], "lean": 1.5, "end_share": 0.3, "grip": -1}}

var t := T.new("tube_mouth_test")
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
	var rides := await _arrive({}, SPEEDS, LANES)
	var out := rides.filter(func(r): return r.in_s < 0.0)
	t.check("every ball finds the mouth", out.is_empty(), str(out))
	var ahead := rides.filter(func(r): return r.stick == Vector2(0, 1) and r.slowest < ROLLING)
	t.check("no ball that just rolls ahead is stopped by a wall", ahead.is_empty(), str(ahead))
	var thrown := []
	var west_lanes := range(25).map(func(k): return -28.0 + 0.25 * k)
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		var wide := await _arrive({}, WIDE_SPEEDS, range(-30, 31, 5))
		var lost := wide.filter(func(r): return r.in_s < 0.0)
		t.check("at %d a second a ball from anywhere in front comes in" % rate, wide.size() == 156 and lost.is_empty(), str(lost))
		var west := (await _arrive({}, FAST, west_lanes)).filter(func(r): return r.in_s < 0.0)
		t.check("at %d a second a fast ball comes in from every lane before the west wall" % rate, west.is_empty(), str(west))
		thrown += (await _arrive(STEEP_WALL, FAST, west_lanes)).filter(func(r): return r.in_s < 0.0)
	Engine.physics_ticks_per_second = usual
	t.check("plant: a steeper west wall throws a fast ball past the mouth", not thrown.is_empty(), "all came in")
	var held := await _arrive({"mouth_wing_west": NEAR_WALL}, WIDE_SPEEDS, [-30.0])
	t.check("plant: a wall that starts near and leans over traps balls", held.any(func(r): return r.in_s < 0.0 and r.slowest < 0.5), "none rested")
	var old := await _arrive(AT_THE_RIM, [24.0], LANES)
	t.check("plant: walls that end at the rim stop a ball", old.any(func(r): return r.in_s < 0.0), "all came in")
	t.check("plant: and slow one that just rolls ahead", old.any(func(r): return r.stick == Vector2(0, 1) and r.slowest < ROLLING))
	quit(t.verdict())


# Sends one ball down every lane; `change` holds the fields to change per wall row.
func _arrive(change: Dictionary, speeds: Array, lanes: Array) -> Array:
	var rows: Array = terrain.map().contraptions
	var kept := rows.duplicate(true)
	for row in rows:
		row.merge(change.get(row["id"], {}), true)
	var rig := Contraptions.new()
	world.add_child(rig)
	rig.setup(terrain.map(), terrain.ground_callable(1), 14.0, 26.0)
	var tube = rig.tubes[0]["tube"]
	if change.is_empty() and lanes == LANES:
		_ends(rows, tube.course)
	await physics_frame
	var rides := []
	for stick: Vector2 in STICKS:
		for speed: float in speeds:
			for x: float in lanes:
				rides.append(_ball(x, speed, stick))
	var hz := Engine.physics_ticks_per_second
	for k in int(IN_S * hz):
		await physics_frame
		for ride in rides.filter(func(r): return r.in_s < 0.0):
			var at: Vector3 = ride.ball.ball_position()
			ride.ball.add_external_accel(tube.push(at, ride.ball.state.velocity, ride.ball.held_heading()) + tube.steer(at, ride.ball.state.velocity, ride.ball.held_heading()))
			if tube.steers(at):
				ride.ball.steered_by_ground()
			if tube.course.locate(at).x > 0.0 and tube.contains(at):
				ride.in_s = float(k) / hz
				ride.ball.queue_free()
			elif k > 4 and ride.ball.state.velocity.length() < ride.slowest:
				ride.slowest = ride.ball.state.velocity.length()
				ride.where = at.round()
		if rides.all(func(r): return r.in_s >= 0.0):
			break
	for ride in rides:
		if ride.in_s < 0.0:
			ride.ball.queue_free()
		ride.events.queue_free()
		ride.erase("ball")
		ride.erase("events")
	rig.free()
	for i in rows.size():
		rows[i].assign(kept[i])
	await physics_frame
	return rides


func _ball(x: float, speed: float, stick: Vector2) -> Dictionary:
	var events := Events.new()
	world.add_child(events)
	var ball := Player.new()
	world.add_child(ball)
	var at := Vector3(x, terrain.height(x, FROM_Z) + 1.1, FROM_Z)
	ball.setup(Tuning.new(), events, at)
	ball.source = Intent.Scripted.new()
	ball.source.hold = {"move": stick}
	ball.drive_basis = Basis(Vector3.UP, PI)
	ball.set_process(false)
	ball.reset_to(at, Vector3(0, 0, speed))
	ball.body().collision_layer = 0
	return {"ball": ball, "events": events, "x": x, "speed": speed, "stick": stick, "in_s": -1.0, "slowest": INF, "where": Vector3.ZERO}


# Where each wall's face ends, a ball's width and more inside the mouth's own half width.
func _ends(rows: Array, way) -> void:
	var walls := rows.filter(func(r): return r["kind"] == CatchWall.KIND and r["site"] == "tube_mouth")
	t.eq("two walls stand at the mouth", walls.size(), 2)
	for row in walls:
		var turn := deg_to_rad(float(row["turn_deg"]))
		var first := Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(float(row["heading_deg"])))
		var out := -first.rotated(Vector3.UP, PI * 0.5 * signf(turn))
		var end := Vector3(row["from"][0], 0.0, row["from"][1]) + (out.rotated(Vector3.UP, turn) - out) * float(row["radius"])
		var across := absf((end - way.start).dot(way.first.x))
		t.check("%s ends inside the opening" % row["id"], across < way.mouth.x - 5.0, "%.1f of %.1f" % [across, way.mouth.x])
