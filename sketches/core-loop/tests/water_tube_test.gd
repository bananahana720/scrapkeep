extends SceneTree
# smoke: fixed-fps=90

# The closed tube with running water (src/world/water_tube.gd) in its real place, park_sinkhole's
# corkscrew_1, and with the 60 degree bend another room may ask for. Rules:
# - of many plain rolls every one goes in and out and nearly all go over the ceiling, at 60, 90 and 120 Hz,
#   and nothing gets through the wall
# - a ball that stands still anywhere inside is carried out with no key held
# - the lens stays inside the bore while the ball is in it, with and without reduced motion
# - at least three quarters of the ball is seen all the way, straight ahead and with the view turned to
#   either side, with and without reduced motion; half of it when the player looks steeply down
# - things are set down on the rock over the tube, and a thing inside it still finds the tube's own floor
# - the tube goes up in pieces, one a frame
# Plants: still water leaves a resting ball inside, slow water never reaches the ceiling, a ball
# outside the bore counts as a leak, a lens nobody holds leaves the bore, and a lens that never slides
# or slides without minding the wall loses the ball.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Chase := preload("res://src/movement/chase_camera.gd")

const CEILING_M := 2.0
const RIDE_S := 12.0
# Which way a single roll takes hangs on a few centimetres, so the rule is a share of many seeded ones.
const MANY := 20
const OVER_SHARE := 0.9
const LENS_BACK := Vector3(0.0, 4.0, -9.0)
const BOOSTED := 38.0
const FASTEST := 55.0


# Rays to this many points of the ball's outline, ring by ring: [share of the radius, points].
const DISC := [[0.35, 5], [0.7, 9], [0.95, 12]]
const RAY_AT := [0.15, 0.3, 0.45, 0.58, 0.7, 0.8, 0.88, 0.95]
const TURNED := [-25.0, 0.0, 25.0]
const LOST_MOST := 0.25
const LOST_STEEP := 0.5
const LOST_SOME := 0.1
const LOST_S := 0.2


class NearLens extends Chase:
	func _in_picture(_ball: Vector3, desired: Vector3) -> Vector3:
		return desired


class BlindLens extends Chase:
	func _room_cost(ball: Vector3, lens: Vector3) -> float:
		return _room_miss(ball, lens)


# Runs after the lens, as the presentation does, and keeps the largest share of the ball that was
# behind the wall or off the picture, and for how long it was more than a little.
class Picture extends Node:
	var lens: Chase
	var tube: WaterTube
	var most := 0.0
	var some_s := 0.0
	var ground: Callable
	var _eye := Vector3.INF

	func _process(delta: float) -> void:
		var ball: Vector3 = lens.target.shown_position()
		lens.cam.current = true
		lens.set_room(tube if tube.has_lens(ball) else null)
		lens.frame_pod(ground, Callable(), _eye)
		_eye = lens.cam.global_position - ball
		if tube.contains(ball) and tube.has_lens(ball):
			var gone := _lost(ball)
			most = maxf(most, gone)
			some_s += delta if gone > LOST_SOME else 0.0

	func _lost(ball: Vector3) -> float:
		var eye := lens.cam.global_position
		var side := (eye - ball).cross(Vector3.UP).normalized()
		var up := side.cross(eye - ball).normalized()
		var half := tan(deg_to_rad(lens.cam.fov) * 0.5)
		var gone := 0
		var all := 0
		for ring: Array in DISC:
			for i in int(ring[1]):
				var turn := TAU * i / float(ring[1])
				var point: Vector3 = ball + (side * cos(turn) + up * sin(turn)) * float(ring[0])
				var seen := lens.cam.to_local(point)
				var off := absf(seen.y) > -seen.z * half or absf(seen.x) > -seen.z * half * 16.0 / 9.0
				gone += int(off or RAY_AT.any(func(k: float) -> bool: return _in_rock(eye.lerp(point, k))))
				all += 1
		return float(gone) / all

	func _in_rock(at: Vector3) -> bool:
		var s := tube.course.locate(at).x
		return s > -tube.course.mouth_m and s < tube.course.total and not tube.contains(at)

var t := T.new("water_tube_test")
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
	var spec: Dictionary = terrain.map().contraptions.filter(func(c): return c["kind"] == WaterTube.KIND)[0]
	await _pieces(spec)
	var tube := _tube(spec)
	await _until_planned(tube)
	tube.build()
	_cover(tube.course)
	_holds()
	_lens(tube)
	t.check("a boosted ball passes fewer than three rings of lamps a second", FASTEST / WaterTube.LAMP_GAP_M < 3.0)
	t.check("the lamps come on ahead of the ball", WaterTube.LAMP_AHEAD_M > WaterTube.LAMP_GAP_M)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var rides := await _in_turn(tube, _many(tube.course))
		print("%d Hz plain rolls: %s" % [hz, _tally(rides)])
		t.check("%d Hz: every plain roll comes out, nearly all over the ceiling" % hz, _carried(rides), _tally(rides))
		t.check("%d Hz: no ball gets through the wall" % hz, rides.all(func(r): return not r.leak), str(rides.map(_line)))
	Engine.physics_ticks_per_second = 90
	var rests := await _ride(tube, _rests(tube.course))
	t.check("a resting ball is carried out hands off", rests.all(func(r): return r.out and not r.leak), str(rests.map(_line)))
	for calm: bool in [false, true]:
		var view := "reduced motion" if calm else "full motion"
		var level := await _pictures(tube, -0.30, func() -> Chase: return Chase.new(), calm)
		t.check("%s: a quarter of the ball at most is ever out of sight" % view, level.all(func(p): return p.most <= LOST_MOST), str(level))
		t.check("%s: and more than a little of it only for a moment" % view, level.all(func(p): return p.some_s <= LOST_S), str(level))
		var steep := await _pictures(tube, -0.45, func() -> Chase: return Chase.new(), calm)
		t.check("%s: looking steeply down, half the ball or more is seen" % view, steep.all(func(p): return p.most < LOST_STEEP), str(steep))
	var near := await _pictures(tube, -0.30, func() -> Chase: return NearLens.new(), true)
	t.check("plant: a lens that never slides loses the ball", near.any(func(p): return p.most > LOST_STEEP), str(near))
	var blind := await _pictures(tube, -0.30, func() -> Chase: return BlindLens.new())
	t.check("plant: a lens that slides without minding the wall hides the ball", blind.any(func(p): return p.most > LOST_MOST), str(blind))
	tube.free()
	await physics_frame

	var bent := await _bench(spec, {"rise_deg": 0, "yaw_deg": 60, "lip": [12, 8, 20], "tail_m": 20}, 0)
	var bends := await _ride(bent, _rolls(bent.course, 28.0))
	t.check("a 60 degree bend carries a roll over the ceiling and out", bends.all(func(r): return r.out and r.over and not r.leak), str(bends.map(_line)))
	bent.free()
	var still := await _bench(spec, {"water": 0.001}, 1)
	var stuck := await _ride(still, _rests(still.course).slice(1, 3), 5.0)
	t.check("plant: still water leaves a resting ball inside", stuck.all(func(r): return not r.out), str(stuck.map(_line)))
	still.free()
	var slow := await _bench(spec, {"water": 8}, 2)
	var low := await _in_turn(slow, _many(slow.course), 8.0)
	print("slow water rolls: %s" % _tally(low))
	t.check("plant: slow water never reaches the ceiling", low.all(func(r): return not r.over), _tally(low))
	t.check("plant: and so fails the rule for plain rolls", not _carried(low), _tally(low))
	slow.free()
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _tube(spec: Dictionary, ground := Callable()) -> WaterTube:
	var tube := WaterTube.new()
	world.add_child(tube)
	tube.plan(spec, ground if ground.is_valid() else terrain.ground_callable(1))
	return tube


func _until_planned(tube: WaterTube) -> void:
	while not tube.planned():
		await physics_frame


func _bench(spec: Dictionary, change: Dictionary, slot: int) -> WaterTube:
	var row := spec.duplicate(true)
	row.merge(change, true)
	row.merge({"from": [slot * 400.0, 300.0, 0.0], "roof": 0, "apron_m": 0}, true)
	var tube := _tube(row, func(x: float, z: float, _y: float) -> Vector3: return Vector3(x, 0.0, z))
	await _until_planned(tube)
	tube.build()
	return tube


func _pieces(spec: Dictionary) -> void:
	var rig := Contraptions.new()
	world.add_child(rig)
	rig.begin(terrain.map(), terrain.ground_callable(1), 14.0, 26.0)
	var most := 0
	var tube: WaterTube
	for child in rig.get_children():
		if child is WaterTube and child.spec.id == spec.id:
			tube = child
	await _until_planned(tube)
	var had := 0
	var frames := 0
	while rig.unbuilt() and frames < 2000:
		# How long a worker takes to shape the next tube hangs on the machine, so waiting does not count.
		if not rig.next_ready():
			await physics_frame
			continue
		rig.build_next()
		most = maxi(most, tube.get_child_count() - had)
		had = tube.get_child_count()
		frames += 1
	t.eq("the park's builder makes the tube", rig.tubes.size(), 4)
	t.check("one frame never makes more than one piece of it", had >= 6 and most == 1, "%d pieces, %d at once" % [had, most])
	t.eq("and it is the park's row", rig.tubes[0]["spec"]["id"], spec["id"])
	rig.finish()
	await _retry_lens(rig, tube)
	rig.free()


# A retry may place the ball elsewhere before its next physics step.
func _retry_lens(rig: Contraptions, tube: WaterTube) -> void:
	var inside := tube.course.frame(70.0).origin
	var events := Events.new()
	world.add_child(events)
	var ball := Player.new()
	world.add_child(ball)
	ball.setup(Tuning.new(), events, inside)
	var lens := Chase.new()
	world.add_child(lens)
	lens.setup(ball, ball.tuning)
	var step := 1.0 / Engine.physics_ticks_per_second
	lens.set_room(tube)
	rig.step(step, inside, Vector3.ZERO, ball.kit, false)
	await process_frame
	await process_frame
	t.eq("the tube has the lens", lens.arm.collision_mask, 0)
	rig.reset()
	ball.reset_to(terrain.spawn_point(1))
	lens.snap(Vector3.BACK)
	t.check("the first retry picture uses the rock camera", lens.room() == null and lens.arm.collision_mask != 0)
	var again := rig.step(step, inside, Vector3.ZERO, ball.kit, false)
	t.check("the same tube can take the lens again", again.any(func(f): return f.kind == "lens_room" and f.room == tube))
	lens.free()
	ball.free()
	events.free()


# holds() is contains() or under_lip() in one look, over every tube of this park and well past both its ends.
func _holds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var off := []
	var kinds := [0, 0, 0]
	for row: Dictionary in terrain.map().contraptions.filter(func(c): return c["kind"] == WaterTube.KIND):
		var course := WaterTube.Course.new(row)
		for i in 4000:
			var s := rng.randf_range(-course.mouth_m - 10.0, course.total + 10.0)
			var at: Vector3 = course.frame(s) * Vector3(rng.randf_range(-20.0, 20.0), rng.randf_range(-20.0, 20.0), 0.0)
			var inside := course.contains(at)
			var lip := course.under_lip(at)
			kinds[0 if inside else (1 if lip else 2)] += 1
			if course.holds(at) != (inside or lip):
				off.append([row.get("id", row.get("name", "")), at])
	print("holds(): ", kinds)
	t.check("holds() agrees with contains() or under_lip()", off.is_empty(), str(off.slice(0, 5)))
	t.check("the points lay inside, under the lip and outside", kinds.min() > 50, str(kinds))


func _cover(way: WaterTube.Course) -> void:
	for s in [-20.0, 20.0, 77.0, 120.0]:
		var at := way.frame(s).origin
		var over: float = terrain.height(at.x, at.z)
		var roof := way.top(s)
		t.check("things are set down on the rock at %d m" % s, over > roof, "%.1f over %.1f" % [over, roof])
		t.check("a thing inside finds the floor under it at %d m" % s, float(terrain.ground_below(at)) < at.y, str(terrain.ground_below(at)))
	var far := way.frame(60.0).origin + way.first.x * 88.0
	t.near("open ground beside the hill is untouched", terrain.height(far.x, far.z), terrain.floor_height(far.x, far.z), 0.01)


func _lens(tube: WaterTube) -> void:
	var way := tube.course
	var held := true
	var free := 0
	for s in range(12, int(way.total) - 26, 2):
		for q in 12:
			var size := way.half(s) - Vector2.ONE
			var turned := Basis(Vector3.BACK, way.twist(s))
			var ball := way.frame(s) * (turned * Vector3(sin(TAU * q / 12) * size.x, -cos(TAU * q / 12) * size.y, 0) + Vector3(0, way.lift(s), 0))
			var want := ball + way.first * LENS_BACK
			free += 0 if way.contains(want) else 1
			for calm in [0.0, 1.0]:
				held = held and way.contains(tube.hold_lens(want, calm))
	t.check("the lens stays in the bore wherever the ball is", held)
	t.check("plant: a lens nobody holds leaves the bore", free > 50, str(free))
	t.check("plant: a ball beside the bore counts as a leak", not way.contains(way.frame(60.0).origin + way.first.x * 10.0, 1.0))


# A boosted ball on either side of the middle for each way of looking, all in the tube at once.
func _pictures(tube: WaterTube, tilt: float, make: Callable, calm := false) -> Array:
	var pictures := []
	var begin := func(rides: Array) -> void:
		for i in rides.size():
			var lens: Chase = make.call()
			world.add_child(lens)
			lens.setup(rides[i].ball, Tuning.new())
			lens.reduced_motion = calm
			lens.snap(tube.course.first.z.rotated(Vector3.UP, deg_to_rad(TURNED[i % TURNED.size()])), tilt)
			var picture := Picture.new()
			picture.lens = lens
			picture.tube = tube
			picture.ground = terrain.floor_height
			world.add_child(picture)
			pictures.append(picture)
	var starts := []
	for x in [-4.0, 3.0]:
		for yaw in TURNED:
			var start: Dictionary = _rolls(tube.course, BOOSTED)[1]
			start["at"] += tube.course.first.x * x
			starts.append(start)
	await _ride(tube, starts, RIDE_S, begin)
	var out := []
	for picture in pictures:
		out.append({"most": snappedf(picture.most, 0.01), "some_s": snappedf(picture.some_s, 0.01)})
		picture.lens.free()
		picture.free()
	return out


func _rolls(way: WaterTube.Course, speed := 14.0) -> Array:
	var out := []
	for x in [-6.0, 0.0, 6.0]:
		var at := way.frame(-way.mouth_m + 8.0).origin
		out.append({"at": Vector3(at.x, at.y + 2.0, at.z) + way.first.x * x, "v": way.first.z * speed, "move": Vector2(0, 1)})
	return out


# The plain rolls, each a little off in place and speed, the same every run.
func _many(way: WaterTube.Course) -> Array:
	var out := []
	for n in MANY:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + n
		var start: Dictionary = _rolls(way, 14.0 + rng.randf_range(-0.5, 0.5))[n % 3]
		start["at"] += way.first.x * rng.randf_range(-0.5, 0.5) + way.first.z * rng.randf_range(-0.5, 0.5)
		out.append(start)
	return out


# One ball in the tube at a time, so that none can touch or see another.
func _in_turn(tube: WaterTube, starts: Array, seconds := RIDE_S) -> Array:
	var rides := []
	for start in starts:
		rides.append_array(await _ride(tube, [start], seconds))
	return rides


func _carried(rides: Array) -> bool:
	return rides.all(func(r): return r.out) and rides.filter(func(r): return r.over).size() >= OVER_SHARE * rides.size()


func _tally(rides: Array) -> String:
	return "%d rolls, %d out, %d over" % [rides.size(), rides.filter(func(r): return r.out).size(), rides.filter(func(r): return r.over).size()]


func _rests(way: WaterTube.Course) -> Array:
	var out := []
	for s in [-10.0, 30.0, 77.0, 110.0, 140.0]:
		out.append({"at": Vector3(way.frame(s).origin.x, way.bed(way.frame(s).origin) + 1.2, way.frame(s).origin.z), "v": Vector3.ZERO, "move": Vector2.ZERO})
	return out


func _ride(tube: WaterTube, starts: Array, seconds := RIDE_S, begin := Callable()) -> Array:
	var way := tube.course
	var rides := []
	for start in starts:
		var events := Events.new()
		world.add_child(events)
		var ball := Player.new()
		world.add_child(ball)
		ball.setup(Tuning.new(), events, start.at)
		ball.source = Intent.Scripted.new()
		ball.source.hold = {"move": start.move}
		ball.drive_basis = way.first * Basis(Vector3.UP, PI)
		ball.set_process(false)
		ball.reset_to(start.at, start.v)
		for other in rides:
			ball.body().add_collision_exception_with(other.ball.body())
		rides.append({"ball": ball, "events": events, "out": false, "over": false, "leak": false, "t": 0.0, "speed": 0.0})
	if begin.is_valid():
		begin.call(rides)
	for k in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		for ride in rides:
			if ride.out:
				continue
			var p: Vector3 = ride.ball.ball_position()
			# The body's push is the park's own, so a bench without a park adds it here.
			ride.ball.add_external_accel(tube.push(p, ride.ball.state.velocity, ride.ball.held_heading()) + tube.steer(p, ride.ball.state.velocity, ride.ball.held_heading()))
			if tube.steers(p):
				ride.ball.steered_by_ground()
			var at := way.locate(p)
			ride.over = ride.over or (at.x > way.lead and p.y > way.frame(at.x).origin.y + CEILING_M)
			ride.out = at.x >= way.total - 0.5
			ride.leak = ride.leak or (not ride.out and at.x > 0.0 and not way.contains(p, 1.0))
			ride.t = float(k) / Engine.physics_ticks_per_second
			ride.speed = ride.ball.state.velocity.length()
		if rides.all(func(r): return r.out):
			break
	if begin.is_valid():
		for node in world.get_children().filter(func(n): return n is Picture or n is Chase):
			node.process_mode = Node.PROCESS_MODE_DISABLED
	for ride in rides:
		ride.ball.queue_free()
		ride.events.queue_free()
	await physics_frame
	return rides


func _line(ride: Dictionary) -> String:
	return "%s%s%s %.1f s %.0f m/s" % ["out" if ride.out else "in", " over" if ride.over else "", " LEAK" if ride.leak else "", ride.t, ride.speed]
