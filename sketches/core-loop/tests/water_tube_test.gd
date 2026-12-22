extends SceneTree
# smoke: fixed-fps=90

# The closed tube with running water (src/world/water_tube.gd) in its real place, park_sinkhole's
# corkscrew_1, and with the 60 degree bend another room may ask for. Rules:
# - a plain roll goes in, over the ceiling and out at 60, 90 and 120 Hz, and nothing gets through the wall
# - a ball that stands still anywhere inside is carried out with no key held
# - the lens stays inside the bore while the ball is in it, with and without reduced motion
# - the ball stays in the picture all the way, at the default tilt and with the lens tilted further down
# - things are set down on the rock over the tube, and a thing inside it still finds the tube's own floor
# - the tube goes up in pieces, one a frame
# Plants: still water leaves a resting ball inside, slow water never reaches the ceiling, a ball
# outside the bore counts as a leak, a lens nobody holds leaves the bore, and a lens that never falls
# back loses the ball over the top of the picture.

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
const LENS_BACK := Vector3(0.0, 4.0, -9.0)
const BOOSTED := 38.0


class NearLens extends Chase:
	func _in_picture(_ball: Vector3, desired: Vector3) -> Vector3:
		return desired


class BlindLens extends Chase:
	func _room_cost(ball: Vector3, lens: Vector3) -> float:
		return _room_miss(ball, lens)


# Runs after the lens, as the presentation does, and keeps how far up the picture the ball's top and foot
# reached and how much of the ball the wall hid.
class Picture extends Node:
	var lens: Chase
	var tube: WaterTube
	var top := 0.0
	var foot := 0.0
	var hidden := 0.0

	func _process(_delta: float) -> void:
		var ball: Vector3 = lens.target.shown_position()
		lens.set_room(tube if tube.has_lens(ball) else null)
		lens.frame_pod()
		var seen := lens.cam.to_local(ball)
		if tube.contains(ball):
			var edge := maxf(-seen.z, 0.1) * tan(deg_to_rad(lens.cam.fov) * 0.5)
			top = maxf(top, (absf(seen.y) + 1.0) / edge)
			foot = maxf(foot, (absf(seen.y) - 1.0) / edge)
			hidden = maxf(hidden, tube.hides(ball, lens.cam.global_position))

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
	_lens(tube)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var rides := await _ride(tube, _rolls(tube.course))
		t.check("%d Hz: every plain roll goes over the ceiling and out" % hz, rides.all(func(r): return r.out and r.over), str(rides.map(_line)))
		t.check("%d Hz: no ball gets through the wall" % hz, rides.all(func(r): return not r.leak), str(rides.map(_line)))
	Engine.physics_ticks_per_second = 90
	var rests := await _ride(tube, _rests(tube.course))
	t.check("a resting ball is carried out hands off", rests.all(func(r): return r.out and not r.leak), str(rests.map(_line)))
	for calm: bool in [false, true]:
		var view := "reduced motion" if calm else "full motion"
		var level := await _picture(tube, -0.30, Chase.new(), calm)
		t.check("%s: the whole ball stays in the picture" % view, level.top < 1.0, str(level))
		t.check("%s: the wall never hides the middle of the ball" % view, level.hidden < 1.0, str(level))
		var steep := await _picture(tube, -0.45, Chase.new(), calm)
		t.check("%s: looking steeply down, the ball is never lost over the edge or behind the wall" % view,
			steep.foot < 1.0 and steep.hidden < 1.0, str(steep))
	var lost := await _picture(tube, -0.45, NearLens.new())
	t.check("plant: a lens that never falls back loses the ball", lost.top > 1.0, str(lost))
	var blind := await _picture(tube, -0.30, BlindLens.new())
	t.check("plant: a lens that falls back without minding the wall hides the ball", blind.hidden > 1.0, str(blind))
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
	var slow := await _bench(spec, {"water": 12}, 2)
	var low := await _ride(slow, _rolls(slow.course), 8.0)
	t.check("plant: slow water never reaches the ceiling", low.all(func(r): return not r.over), str(low.map(_line)))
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
		if rig.next_ready():
			rig.build_next()
		most = maxi(most, tube.get_child_count() - had)
		had = tube.get_child_count()
		frames += 1
	t.eq("the park's builder makes the tube", rig.tubes.size(), 4)
	t.check("one frame never makes more than one piece of it", had >= 6 and most == 1, "%d pieces, %d at once" % [had, most])
	t.eq("and it is the park's row", rig.tubes[0]["spec"]["id"], spec["id"])
	rig.free()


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


func _picture(tube: WaterTube, tilt: float, lens: Chase, calm := false) -> Dictionary:
	var picture := Picture.new()
	var begin := func(ball: Player) -> void:
		world.add_child(lens)
		lens.setup(ball, Tuning.new())
		lens.reduced_motion = calm
		lens.snap(tube.course.first.z, tilt)
		lens.cam.current = true
		picture.lens = lens
		picture.tube = tube
		world.add_child(picture)
	await _ride(tube, _rolls(tube.course, BOOSTED).slice(1, 2), RIDE_S, begin)
	var out := {"top": picture.top, "foot": picture.foot, "hidden": picture.hidden}
	lens.free()
	picture.free()
	return out


func _rolls(way: WaterTube.Course, speed := 14.0) -> Array:
	var out := []
	for x in [-6.0, 0.0, 6.0]:
		var at := way.frame(-way.mouth_m + 8.0).origin
		out.append({"at": Vector3(at.x, at.y + 2.0, at.z) + way.first.x * x, "v": way.first.z * speed, "move": Vector2(0, 1)})
	return out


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
		begin.call(rides[0].ball)
	for k in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		for ride in rides:
			if ride.out:
				continue
			var p: Vector3 = ride.ball.ball_position()
			# The body's push is the park's own, so a bench without a park adds it here.
			ride.ball.add_external_accel(tube.push(p, ride.ball.state.velocity))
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
