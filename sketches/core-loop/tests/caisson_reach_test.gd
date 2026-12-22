extends SceneTree
# smoke: solo fixed-fps=90

# The lit mouth is the whole fight: from anywhere on the bowl floor, W and steering put the
# ball in it inside four seconds, or six when it starts turned away, which takes honest rolling
# to undo. Every ball here holds W and turns its view toward the marker,
# leading it against its own drift as a player does. "In it" is where the fight takes the ride.
const Fight := preload("res://src/combat/caisson_fight.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")

const AROUND := 8
const SPEED := 16.0
const TURN := PI  # how fast a hand turns the view, radians a second
const SECONDS := 4.0
# A ball that starts more than a right angle off the mouth has to turn round first.
const AWAY_SECONDS := 6.0
# Longer than asked, so a slow start still reports the time it took.
const WATCH := 8.0

var t := T.new("caisson_reach_test")
var world := Node3D.new()
var terrain
var tubes := []
var centre: Vector3


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(d): return d["map"] == "park_sinkhole")})
	terrain.build(world)
	terrain.use(1)
	for row in terrain.map().contraptions:
		if row.has("return_m"):
			var tube := WaterTube.new()
			world.add_child(tube)
			tube.plan(row, terrain.ground_callable(1))
			tubes.append(tube)
	for tube in tubes:
		tube.build()
	centre = Vector3(0.0, terrain.height(0.0, 350.0), 350.0)
	await physics_frame
	var fight := Fight.new()
	for tube in tubes:
		fight.ways.append(tube.course)
	fight.centre = centre
	fight.bowl = Fight.dish(terrain, centre)
	print("BOWL radius %.0f depth %.0f, floor in the middle %.2f" % [fight.bowl.x, fight.bowl.y, centre.y])
	for i in tubes.size():
		await _mouth(fight, i)
	quit(t.verdict())


# Name, place, velocity, first view. The middle of the floor first: standing, turned every way,
# and rolling every way. Then round the floor at a third and two thirds of the bowl's radius.
func _starts(radius: float) -> Array:
	var out := []
	var floors := func(at: Vector3) -> Vector3:
		return Vector3(at.x, terrain.height(at.x, at.z) + Tuning.RADIUS + 0.2, at.z)
	for k in AROUND:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * k / AROUND)
		out.append(["standing, view %d" % (k * 360 / AROUND), floors.call(centre), Vector3.ZERO, way])
		out.append(["16 m/s from the middle toward %d" % (k * 360 / AROUND), floors.call(centre), way * SPEED, way])
	for share: float in [0.35, 0.7]:
		for k in AROUND:
			var out_way := Vector3.BACK.rotated(Vector3.UP, TAU * k / AROUND)
			var at: Vector3 = floors.call(centre + out_way * radius * share)
			var side := out_way.cross(Vector3.UP)
			for way: Vector3 in [side, -side, -out_way]:
				out.append(["at %d m bearing %d" % [int(radius * share), k * 360 / AROUND], at, way * SPEED, way])
	return out


func _mouth(fight: Fight, index: int) -> void:
	var balls := []
	var events := Events.new()
	world.add_child(events)
	var tube := tubes[index] as WaterTube
	for start: Array in _starts(fight.bowl.x):
		var ball := Player.new()
		world.add_child(ball)
		ball.setup(Tuning.new(), events, start[1])
		ball.source = Intent.Scripted.new()
		ball.set_process(false)
		ball.reset_to(start[1], start[2])
		for other in balls:
			ball.body().add_collision_exception_with(other.ball.body())
		var line := (tube.course.frame(-tube.course.mouth_m).origin - (start[1] as Vector3)) * Vector3(1, 0, 1)
		var away := (start[3] as Vector3).dot(line) < -0.01
		balls.append({"ball": ball, "name": start[0], "view": start[3], "in": -1.0, "away": away, "path": [],
			"limit": AWAY_SECONDS if away else SECONDS})
	var way := tube.course
	var hz := Engine.physics_ticks_per_second
	var step := TURN / hz
	for tick in int(WATCH * hz):
		for one in balls:
			if one.in >= 0.0:
				continue
			var p: Vector3 = one.ball.shown_position()
			var toward := (fight.approach(index, p) - p) * Vector3(1, 0, 1)
			var want: Vector3 = (toward.normalized() * SPEED - one.ball.planar_velocity() * 0.48).normalized()
			var view: Vector3 = one.view
			view = view.rotated(Vector3.UP, clampf(view.signed_angle_to(want, Vector3.UP), -step, step))
			one.view = view
			one.ball.source.hold.move = Vector2(view.x, -view.z)
			one.ball.add_external_accel(tube.push(p, one.ball.state.velocity))
		await physics_frame
		for one in balls:
			if one.in >= 0.0:
				continue
			var p: Vector3 = one.ball.shown_position()
			if tick % (hz / 4) == 0:
				one.path.append([float(tick + 1) / hz, p, one.ball.state.velocity.length(), terrain.height(p.x, p.z)])
			if way.contains(p) and way.locate(p).x >= 1.0 - way.mouth_m:
				one.in = float(tick + 1) / hz
				one.ball.body().freeze = true
	var late := balls.filter(func(b): return b.in < 0.0 or b.in > b.limit)
	for one in late:
		print("LATE mouth %d, %s%s: %s" % [index, one.name, " (turned away)" if one.away else "",
			"not in after %d s, at %s" % [int(WATCH), str(one.ball.shown_position().round())] if one.in < 0.0 else "%.2f s" % one.in])
	# One trace says why: the way of the first ball that never gets there.
	var lost := balls.filter(func(b): return b.in < 0.0)
	if not lost.is_empty():
		for mark: Array in lost[0].path:
			var at: Vector3 = mark[1]
			print("TRACE mouth %d, %s, %.2f s: at %s, %.1f m/s, %.1f m over the ground" % [index, lost[0].name, mark[0],
				str(at.snapped(Vector3.ONE * 0.1)), mark[2], at.y - Tuning.RADIUS - mark[3]])
	for away: bool in [false, true]:
		var group := balls.filter(func(b): return b.away == away)
		var slowest := 0.0
		for one in group:
			slowest = maxf(slowest, one.in)
		t.check("mouth %d: in inside %d s %s" % [index, int(AWAY_SECONDS if away else SECONDS), "turned away" if away else "facing it"],
			group.all(func(b): return b.in >= 0.0 and b.in <= b.limit),
			"%d of %d late, slowest entry %.2f s" % [group.filter(func(b): return late.has(b)).size(), group.size(), slowest])
	for one in balls:
		one.ball.queue_free()
	await physics_frame
