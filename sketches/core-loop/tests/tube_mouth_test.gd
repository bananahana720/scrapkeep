extends SceneTree
# smoke: fixed-fps=90

# The way into park_sinkhole's corkscrew: the two curved walls (src/world/catch_wall.gd) that stand
# either side of the mouth. Balls start 47 m out, up to 30 m to either side of the middle, at a plain
# roll, a boosted roll and a fast boosted one, with the stick straight ahead or held to one side. Rules:
# - every ball finds the mouth, whichever way the stick is held
# - a ball that lets the walls do the work is never brought to a stop
# - each wall ends inside the opening, so none hands its ball to the flat of the rim
# Plant: with the walls ending at the rim's edge, balls stick between wall and rim.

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
const LANES := [-27.0, -23.0, -19.0, -15.0, 15.0, 18.0, 21.0, 24.0, 27.0, 30.0]
const SPEEDS := [14.0, 24.0, 34.0]
const STICKS := [Vector2(0, 1), Vector2(-0.7, 0.7), Vector2(0.7, 0.7)]
const IN_S := 10.0
const ROLLING := 7.0
const AT_THE_RIM := {"mouth_wing_east": {"from": [11, -383], "grip": -1}, "mouth_wing_west": {"from": [-26, -326], "grip": -1}}

var t := T.new()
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
	var rides := await _arrive({}, SPEEDS)
	var out := rides.filter(func(r): return r.in_s < 0.0)
	t.check("every ball finds the mouth", out.is_empty(), str(out))
	var ahead := rides.filter(func(r): return r.stick == Vector2(0, 1) and r.slowest < ROLLING)
	t.check("no ball that just rolls ahead is stopped by a wall", ahead.is_empty(), str(ahead))
	var old := await _arrive(AT_THE_RIM, [24.0])
	t.check("plant: walls that end at the rim stop a ball", old.any(func(r): return r.in_s < 0.0), "all came in")
	t.check("plant: and slow one that just rolls ahead", old.any(func(r): return r.stick == Vector2(0, 1) and r.slowest < ROLLING))
	quit(t.verdict())


# Sends one ball down every lane; `change` holds the fields to change per wall row.
func _arrive(change: Dictionary, speeds: Array) -> Array:
	var rows: Array = terrain.map().contraptions
	var kept := rows.duplicate(true)
	for row in rows:
		row.merge(change.get(row["id"], {}), true)
	var rig := Contraptions.new()
	world.add_child(rig)
	rig.setup(terrain.map(), terrain.ground_callable(1), 14.0, 26.0)
	var tube = rig.tubes[0]["tube"]
	if change.is_empty():
		_ends(rows, tube.course)
	await physics_frame
	var rides := []
	for stick: Vector2 in STICKS:
		for speed: float in speeds:
			for x: float in LANES:
				rides.append(_ball(x, speed, stick, rides))
	var hz := Engine.physics_ticks_per_second
	for k in int(IN_S * hz):
		await physics_frame
		for ride in rides.filter(func(r): return r.in_s < 0.0):
			var at: Vector3 = ride.ball.ball_position()
			ride.ball.add_external_accel(tube.push(at, ride.ball.state.velocity))
			if tube.course.locate(at).x > 0.0 and tube.contains(at):
				ride.in_s = float(k) / hz
			elif k > 4 and ride.ball.state.velocity.length() < ride.slowest:
				ride.slowest = ride.ball.state.velocity.length()
				ride.where = at.round()
		if rides.all(func(r): return r.in_s >= 0.0):
			break
	for ride in rides:
		ride.ball.queue_free()
		ride.events.queue_free()
		ride.erase("ball")
		ride.erase("events")
	rig.free()
	for i in rows.size():
		rows[i].assign(kept[i])
	await physics_frame
	return rides


func _ball(x: float, speed: float, stick: Vector2, others: Array) -> Dictionary:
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
	for other in others:
		ball.body().add_collision_exception_with(other.ball.body())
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
