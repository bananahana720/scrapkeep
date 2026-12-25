extends SceneTree
# smoke: solo timeout=360s fixed-fps=90

# The same ride through a return tube feels the same every time: hands off, balls in at one speed
# leave at one speed, none goes through the wall, and neither the way in nor the leg back to the
# way out takes a hard knock off a ball. The turning part between them is not judged.
# Plant: with a step standing round the bore of the leg back, the same rides are red.

const T := preload("res://tests/support/t.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const SweptRock := preload("res://src/world/swept_rock.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Run := preload("res://src/core/run_state.gd")

# A tube that climbs, turns over and runs back above its mouth, on flat ground.
const ROW := {"id": "half_turn", "kind": "water_tube", "from": [0.0, 8.0, 0.0], "heading_deg": 0.0,
	"bore": [4, 8], "mouth": [14, 9, 18], "lip": [5, 8, 12], "lead_m": 6, "turns": 1, "turn_m": 42,
	"tail_m": 3, "rise_deg": 60, "yaw_deg": 0, "bend_r": 12, "water": 35, "grip": 0.4, "roof": 0,
	"apron_m": 14, "bank_y": -0.2, "return_m": 68}
const ENTRIES := [14.0, 20.0, 28.0]
const LANES := [-2.0, -0.6, 0.6, 2.0]
# The most one tick may take: at the way in, and on the leg back, where a landing from the ceiling
# costs up to a fifth and a catch on an edge or on full grip costs two.
const MOST_IN := 0.05
const MOST_BACK := 0.25
const IN_M := 10.0
# Exits of one entry lie this close to each other, as a share of the fastest.
const SPREAD := 0.1
const RIDE_S := 20.0
# Metres short of the way out.
const STEP_SHORT := 25.0
const STEP_HIGH := 2.0

var t := T.new("tube_pace_test")
var world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	world.add_child(Camera3D.new())
	var tube := WaterTube.new()
	world.add_child(tube)
	tube.plan(ROW, func(x: float, z: float, _lift: float) -> Vector3: return Vector3(x, -0.5, z))
	tube.build()
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var rides := await _rides(tube)
		t.check("%d Hz: no knock at the way in" % hz, rides.all(func(r): return r.in_lost <= MOST_IN),
			str(rides.map(func(r): return snappedf(r.in_lost, 0.01))))
		t.check("%d Hz: no hard knock on the leg back" % hz,
			rides.all(func(r): return r.worst <= MOST_BACK), _worst(rides))
		t.check("%d Hz: every ball is out at the far end, none through the wall" % hz,
			rides.all(func(r): return r.exit > 0.0 and not r.through),
			str(rides.map(func(r): return [r.speed, r.lane, snappedf(r.exit, 0.1), r.through])))
		for speed: float in ENTRIES:
			var exits := rides.filter(func(r): return r.speed == speed).map(func(r): return r.exit)
			t.check("%d Hz, in at %d m/s: out at one speed" % [hz, int(speed)],
				exits.min() >= exits.max() * (1.0 - SPREAD), str(exits.map(func(e): return snappedf(e, 0.1))))
	Engine.physics_ticks_per_second = rate
	_plant_step(tube.course)
	var planted := await _rides(tube)
	t.check("plant: a step round the bore is a knock", planted.any(func(r): return r.worst > MOST_BACK), _worst(planted))
	quit(t.verdict())


func _worst(rides: Array) -> String:
	var most: Dictionary = rides[0]
	for ride in rides:
		if ride.worst > most.worst:
			most = ride
	return "%.3f of the speed at %.1f m, in at %d m/s, %.1f aside" % [most.worst, most.at, int(most.speed), most.lane]


func _plant_step(way: WaterTube.Course) -> void:
	var step := SweptRock.new()
	var at := way.total - STEP_SHORT
	step.join(way.ring(at), way.ring(at + 0.1, -STEP_HIGH), Vector2(at, at + 0.1), true)
	world.add_child(step.body())


func _rides(tube: WaterTube) -> Array:
	var way := tube.course
	var rides := []
	for speed: float in ENTRIES:
		for lane: float in LANES:
			var events := Events.new()
			world.add_child(events)
			var run := Run.new(events)
			var ball := Player.new()
			world.add_child(ball)
			var at := way.frame(-way.mouth_m + 1.0).origin + way.first.x * lane
			at.y = way.bed(at) + Tuning.RADIUS + 0.16
			ball.setup(Tuning.new(), events, at)
			ball.mass_of = func(): return run.mass
			ball.heft_of = run.heft
			ball.source = Intent.Scripted.new()
			ball.drive_basis = way.first * Basis(Vector3.UP, PI)
			ball.set_process(false)
			ball.reset_to(at, way.first.z * speed)
			for other in rides:
				ball.body().add_collision_exception_with(other.ball.body())
			rides.append({"ball": ball, "events": events, "speed": speed, "lane": lane, "last": at,
				"was": speed, "worst": 0.0, "at": 0.0, "in_lost": 0.0, "exit": -1.0, "through": false})
	for tick in int(RIDE_S * Engine.physics_ticks_per_second):
		await physics_frame
		for ride in rides:
			if ride.exit >= 0.0:
				continue
			var ball: Player = ride.ball
			var p := ball.shown_position()
			var now: float = ball.body().linear_velocity.length()
			var s := way.locate(p).x
			if way.leaves(ride.last, p):
				ride.exit = now
			elif way.contains(p, 0.5):
				var lost: float = 1.0 - now / maxf(ride.was, 0.01)
				if s > -way.mouth_m + 2.0 and s < IN_M:
					ride.in_lost = maxf(ride.in_lost, lost)
				elif s > way.total - way.return_m and lost > ride.worst:
					ride.worst = lost
					ride.at = s
			elif s > 2.0 and s < way.total - 2.0:
				ride.through = true
			ball.add_external_accel(tube.push(p, ball.state.velocity))
			ride.last = p
			ride.was = now
		if rides.all(func(r): return r.exit >= 0.0):
			break
	for ride in rides:
		ride.ball.queue_free()
		ride.events.queue_free()
		ride.erase("ball")
	await physics_frame
	return rides
