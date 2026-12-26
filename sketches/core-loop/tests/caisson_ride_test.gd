extends SceneTree
# smoke: solo fixed-fps=90

const Augments := preload("res://src/movement/augments.gd")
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
const Run := preload("res://src/core/run_state.gd")

# What the tube itself must keep a ball at, pushing on or hands off.
const TUBE_M_S := 8.0
# Holding back is the player's own brake, so only this much is asked: not stuck, out in time.
const HELD_M_S := 5.0
const HELD_OUT_S := 12.0
# A tube too long for that is allowed its length at this pace: 13 s for the one of 224 m.
const HELD_PACE_M_S := 17.25
# How long after the way out a flight is followed.
const FLIGHT_S := 4.0
# The ball's middle this near to his is at his hull from every side, from below too.
const MEETS := 3.1
# The middle of the caisson's bowl. The floor there and the curve are the layout's.
const MIDDLE := Vector2(0, 350)

var t := T.new("caisson_ride_test")
var world := Node3D.new()
var terrain
var tubes := []
var floor_at := Vector3.ZERO
var curve := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(d): return d["map"] == "park_sinkhole")})
	terrain.build(world)
	terrain.use(1)
	floor_at = Vector3(MIDDLE.x, terrain.height(MIDDLE.x, MIDDLE.y), MIDDLE.y)
	var bowl := Fight.dish(terrain, floor_at)
	if not t.check("the layout draws a bowl at the caisson", bowl != Vector2.ZERO, str(bowl)):
		quit(t.verdict())
		return
	curve = Fight.curve_of(bowl)
	print("BOWL radius %.0f depth %.0f, floor in the middle %.2f" % [bowl.x, bowl.y, floor_at.y])
	for row in terrain.map().contraptions:
		if row.has("return_m"):
			var tube := WaterTube.new()
			world.add_child(tube)
			tube.plan(row, terrain.ground_callable(1))
			tubes.append(tube)
	t.eq("three mouths at the caisson", tubes.size(), 3)
	for tube in tubes:
		tube.build()
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _courses()
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _courses() -> void:
	print("Caisson ground at %d Hz" % Engine.physics_ticks_per_second)
	for tube in tubes:
		await _side_entry(tube)
		await _ride(tube)
		await _slip(tube)
		await _current(tube)
	await _bank_entry(tubes[1], Vector3(44.87, -95.12, 334.80), Vector3(17.42, 7.86, -23.65),
		"a jump wide of the east mouth")
	await _bank_entry(tubes[1], _on_bank(Vector3(41.79, -96.54, 331.67)), Vector3(12.18, 5.13, 2.95),
		"a roll that slides along the east edge")
	await _bank_entry(tubes[1], Vector3(39.24, -94.49, 329.23), Vector3(18.85, 3.58, -0.60),
		"a ball that skates across the east mouth")
	await _bank_entry(tubes[2], Vector3(-37.25, -97.10, 323.16), Vector3(-9.91, -0.19, -9.63),
		"a ball that skates across the high mouth")
	await _west_bank(tubes[0])
	await _climb(tubes[0], Vector3(-28.63, -106.66, 355.48), Vector3(-1.33, -0.8, -9.49))
	await _climb(tubes[0], Vector3(-29.84, -105.54, 352.34), Vector3(-0.84, 2.88, -3.64))


func _start(way: WaterTube.Course, lane: float, speed: float, mass: float) -> Dictionary:
	var events := Events.new()
	world.add_child(events)
	var run := Run.new(events)
	run.mass = mass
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
	return {"ball": ball, "mass": mass, "speed": speed, "lane": lane, "over": false, "out": -1.0, "miss": INF,
		"back": -1.0, "land": -1.0, "last": at, "near": INF, "low": INF}


func _on_bank(p: Vector3) -> Vector3:
	# The dry apron can stand above the terrain underneath it.
	p.y = terrain.height(p.x, p.z)
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p - Vector3.UP, Augments.WORLD_MASK)
	var floor_hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
	if not floor_hit.is_empty():
		p = floor_hit.position
	p.y += Tuning.RADIUS + 0.15
	return p


# Roll across the bank where a closed collar used to turn a near miss away.
func _side_entry(tube: WaterTube) -> void:
	var way := tube.course
	for side: float in [-1.0, 1.0]:
		var ball: Player = _start(way, 0.0, 14.0, 5046.25).ball
		var p := way.frame(-way.mouth_m + 3.0).origin + way.first.x * side * 16.0
		ball.reset_to(_on_bank(p), -way.first.x * side * 14.0)
		var entered := false
		for tick in 2 * Engine.physics_ticks_per_second:
			await physics_frame
			p = ball.shown_position()
			if way.contains(p) and absf(way.locate(p).y) < 6.0:
				entered = true
				break
		t.check("%s rolls in from side %d" % [tube.name, side], entered, str(way.locate(p)))
		ball.queue_free()
		await physics_frame


# From a hand run. Driving across the dry shoulder used to spill the
# ball into the pool just before it touched the running water.
func _west_bank(tube: WaterTube) -> void:
	var way := tube.course
	var ball: Player = _start(way, 0.0, 14.0, 5046.25).ball
	ball.reset_to(_on_bank(Vector3(-39.81, -99.01, 339.81)), Vector3(1.16, -0.09, 6.53))
	ball.drive_basis = Basis(Vector3.UP, deg_to_rad(-172.0))
	var hz := Engine.physics_ticks_per_second
	var caught := false
	var best := -INF
	for tick in 4 * hz:
		ball.source.hold.move = Vector2.DOWN if tick < 1.5 * hz else Vector2.ZERO
		ball.source.hold.shift_held = tick >= 0.83 * hz and tick < 1.5 * hz
		await physics_frame
		var p := ball.shown_position()
		var at := way.locate(p)
		ball.add_external_accel(tube.push(p, ball.state.velocity))
		if absf(at.y) < 8.0:
			best = maxf(best, at.x + way.mouth_m)
		if way.contains(p) and at.x >= 1.0 - way.mouth_m:
			caught = true
			break
	t.check("a roll that skims the west apron enters the mouth", caught, str(best))
	ball.queue_free()
	await physics_frame


# Two short attempts at west, with the ball already sliding sideways.
func _climb(tube: WaterTube, start: Vector3, velocity: Vector3) -> void:
	var way := tube.course
	var ball: Player = _start(way, 0.0, 14.0, 5046.25).ball
	ball.reset_to(_on_bank(start), velocity)
	ball.source.hold.move = Vector2.DOWN
	ball.source.hold.shift_held = true
	var entered := false
	var at := Vector3.ZERO
	for tick in 10 * Engine.physics_ticks_per_second:
		await physics_frame
		var p := ball.shown_position()
		at = way.locate(p)
		if at.x >= -way.mouth_m and way.contains(p):
			entered = true
			break
	t.check("a short roll climbs into west from " + str(start), entered, str(at))
	ball.queue_free()
	await physics_frame


# Bank approaches that carried the ball outside the closed bore.
func _bank_entry(tube: WaterTube, start: Vector3, velocity: Vector3, label: String) -> void:
	var way := tube.course
	var ball: Player = _start(way, 0.0, 14.0, 5046.25).ball
	ball.reset_to(start, velocity)
	var at := Vector3.ZERO
	var caught := false
	for tick in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		var p := ball.shown_position()
		at = way.locate(p)
		if at.x >= way.lead and way.contains(p):
			caught = true
			break
	t.check(label + " lands inside the bore", caught, str(at))
	ball.queue_free()
	await physics_frame


func _ride(tube: WaterTube) -> void:
	var way := tube.course
	var rides := []
	for mass in [0.0, 5046.25]:
		for speed in [14.0, 24.0]:
			for lane in [-6.0, -3.5, -1.0, 1.0, 3.5, 6.0]:
				var ride := _start(way, lane, speed, mass)
				for other in rides:
					ride.ball.body().add_collision_exception_with(other.ball.body())
				rides.append(ride)
	var hz := Engine.physics_ticks_per_second
	for tick in 24 * hz:
		await physics_frame
		for ride in rides:
			if ride.back >= 0.0:
				continue
			var ball: Player = ride.ball
			var p := ball.shown_position()
			var at := way.locate(p)
			var seconds := float(tick) / hz
			ball.add_external_accel(tube.push(p, ball.state.velocity))
			var previous: Vector3 = ride.last
			ride.last = p
			if at.x >= way.lead and at.x < way.straight:
				ride.over = ride.over or p.y > way.start.y + 2.0
				if p.y - way.start.y > ride.get("rise", -INF):
					ride.rise = p.y - way.start.y
					ride.rise_at = at.x
			if ride.out < 0.0:
				if way.leaves(previous, p):
					ride.out = seconds
					ride.meet = floor_at + Vector3.UP * 11 + way.first.z * 6
					ride.bottom = floor_at + Vector3.UP * 4 + Vector3.BACK * 6
				continue
			if ride.land < 0.0:
				if seconds - ride.out <= 0.55 + 1.0 / hz:
					ride.high_goal = Fight.landing(floor_at, p, ball.body().linear_velocity, false, curve)
					ride.low_goal = Fight.landing(floor_at, p, ball.body().linear_velocity, true, curve)
				ride.meet = ride.meet.move_toward(ride.high_goal, Fight.STEP_SPEED / hz)
				ride.bottom = ride.bottom.move_toward(ride.low_goal, Fight.STEP_SPEED / hz)
				ride.near = minf(ride.near, p.distance_to(ride.meet))
				ride.low = minf(ride.low, p.distance_to(ride.bottom))
				ride.miss = minf(ride.miss, p.distance_to(floor_at + Vector3.UP * 15.0))
				if p.y < -96.0 and ball.state.grounded:
					ride.land = seconds
					ride.touch = p
				continue
			var mouth := way.frame(-way.mouth_m + 6.0).origin
			var wish: Vector3 = mouth - p - ball.planar_velocity() * 0.48
			ball.source.hold.shift_held = true
			ball.source.hold.move = Vector2(-wish.dot(way.first.x), wish.dot(way.first.z)).normalized()
			if way.contains(p) and at.x >= -way.mouth_m:
				ride.back = seconds - ride.land
		if rides.all(func(r): return r.back >= 0.0):
			break
	for r in rides:
		r.ball.queue_free()
		r.erase("ball")
		print("RIDE ", tube.name, " ", JSON.stringify(r))
	# Nothing is built in the bore for a ball to clear: how far it climbs the turning wall is the
	# ride's look, so it is printed, and the outcome is judged.
	t.check("clears " + tube.name, rides.all(func(r): return r.out > 0.0))
	t.check("a ride through %s that stays low still hits" % tube.name,
		rides.all(func(r): return r.over or r.near <= MEETS),
		str(rides.filter(func(r): return not r.over).map(func(r): return [snappedf(r.rise, 0.01), snappedf(r.near, 0.1)])))
	t.check("most flights intercept the tender", rides.filter(func(r): return r.near <= MEETS).size() >= 13)
	await physics_frame


# Reproduce a slow entry that falls away from the outside wall in the elbow.
func _up_the_bore(push: Vector3, bore: Basis) -> bool:
	return push.y > 0.0 and push.normalized().dot(bore.z) > 0.999


func _slip(tube: WaterTube) -> void:
	var way := tube.course
	var ride := _start(way, 0.0, 14.0, 5046.25)
	var ball: Player = ride.ball
	var station := way.straight + way.bend_r * PI / 2.0
	var prev := way.frame(station).origin
	var falling := Vector3.DOWN * 12.0
	# The current takes it on up the bore: it lifts, and it never moves the line the player holds
	# across the bore.
	var bore := way.frame(station).basis
	var push := tube.push(prev, falling)
	t.check("a slipping ball is carried up the bore", _up_the_bore(push, bore), "%s along %s" % [push, bore.z])
	t.check("plant: a push across the bore is not that", not _up_the_bore(push + bore.x * push.length() * 0.2, bore))
	ball.reset_to(prev, falling)
	var over := -1.0
	var out := -1.0
	var hz := Engine.physics_ticks_per_second
	for i in 14 * hz:
		await physics_frame
		var p := ball.shown_position()
		ball.add_external_accel(tube.push(p, ball.state.velocity))
		if over < 0.0 and way.locate(p).x >= way.total - way.return_m:
			over = float(i) / hz
		if way.leaves(prev, p):
			out = float(i) / hz
			break
		prev = p
	t.check("recovers from a fall inside " + tube.name + " within ten seconds", over > 0.0 and over < 10.0, str(over))
	t.check("rides the upper return hands off", out > over, str(out))
	ball.queue_free()
	await physics_frame


# From the first metre of the bore to the way out no ball falls under 8 m/s, pushing on or hands
# off: the tube never brakes a ball. A player who holds back brakes it themselves, so that ride
# is asked only never to fall under 5 m/s, to come out in time and fast enough to hit.
func _current(tube: WaterTube) -> void:
	var way := tube.course
	# The longer the tube, the longer a braked ball is in it.
	var due := maxf(HELD_OUT_S, way.total / HELD_PACE_M_S)
	var rides := []
	var holds := {"pushing on": Vector2.DOWN, "hands off": Vector2.ZERO, "holding back": Vector2.UP}
	for label: String in holds:
		for speed in [9.0, 24.0]:
			var ride := _start(way, 0.0, speed, 5046.25)
			for other in rides:
				ride.ball.body().add_collision_exception_with(other.ball.body())
			var at := way.frame(1.0).origin
			at.y = way.bed(at) + Tuning.RADIUS + 0.16
			ride.ball.reset_to(at, way.first.z * speed)
			ride.ball.source.hold.move = holds[label]
			var held: bool = holds[label] == Vector2.UP
			ride.merge({"label": "%s from %d m/s" % [label, int(speed)], "slow": INF, "where": 0.0, "bore": true, "last": at, "path": [],
				"held": held, "least": HELD_M_S if held else TUBE_M_S, "goal": Vector3.ZERO, "meet": Vector3.INF}, true)
			rides.append(ride)
	var hz := Engine.physics_ticks_per_second
	for tick in 20 * hz:
		await physics_frame
		for ride in rides:
			var ball: Player = ride.ball
			var p := ball.shown_position()
			if ride.out >= 0.0:
				# The flight after, S still held: the Warden steps under it as in the fight.
				var since: float = float(tick) / hz - ride.out
				if ride.held and since <= FLIGHT_S:
					if since <= 0.55 + 1.0 / hz:
						ride.goal = Fight.landing(floor_at, p, ball.body().linear_velocity, false, curve)
					ride.meet = ride.meet.move_toward(ride.goal, Fight.STEP_SPEED / hz)
					ride.near = minf(ride.near, p.distance_to(ride.meet))
				continue
			var push := tube.push(p, ball.state.velocity)
			ball.add_external_accel(push)
			if tick % (Engine.physics_ticks_per_second / 4) == 0:
				var here := way.locate(p)
				var along: Vector3 = way.frame(here.x).basis.z
				ride.path.append("%.2f s: %d m, %.1f m/s (%.1f onwards), %.1f across %.1f up, pushed %.0f%s%s" % [
					float(tick) / Engine.physics_ticks_per_second, int(here.x), ball.state.velocity.length(),
					ball.state.velocity.dot(along), here.y, here.z, push.length(),
					", on its floor" if ball.state.grounded else "", "" if way.contains(p) else ", outside the bore"])
			if way.leaves(ride.last, p):
				ride.out = float(tick) / hz
				ride.meet = floor_at + Vector3.UP * 11 + way.first.z * 6
			elif ball.state.velocity.length() < ride.slow:
				ride.slow = ball.state.velocity.length()
				ride.where = way.locate(p).x
				ride.bore = way.contains(p)
			ride.last = p
	for ride in rides:
		var said := "slowest %.1f m/s at %d m%s, out after %.1f s" % [ride.slow, int(ride.where), "" if ride.bore else " outside the bore", ride.out]
		t.check("%s, %s: through at %d m/s or more" % [tube.name, ride.label, int(ride.least)],
			ride.out > 0.0 and ride.slow >= ride.least, said)
		if ride.held:
			t.check("%s, %s: out within %.0f s and can still hit" % [tube.name, ride.label, due],
				ride.out > 0.0 and ride.out <= due and ride.near <= MEETS, "%s, passed %.1f m off" % [said, ride.near])
		print("SLOW %s, %s at %d Hz: %s" % [tube.name, ride.label, hz, said])
		if ride.out <= 0.0 or ride.slow < ride.least:
			print("SLOWEST %s, %s at %d Hz:\n  %s" % [tube.name, ride.label, Engine.physics_ticks_per_second, "\n  ".join(ride.path)])
		ride.ball.queue_free()
	await physics_frame
