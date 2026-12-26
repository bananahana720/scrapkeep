extends SceneTree
# smoke: fixed-fps=90

# The lens in park_sinkhole's corkscrew where the ride is hardest to show. Rules:
# - when the tube takes the lens or gives it back, the eye does not step against the ball, whichever way the
#   player looks, for a ball that rolls in, out, or back out after it was sent in backwards
# - the look stays the player's own: nothing here turns it
# - with the view 50 degrees to a side some of the ball is seen all the way, with 35 most of it
# - the picture opens for that only when it must: a ride looked at within 25 degrees opens it a little at most
# Plants: without the easing the eye steps by more than half a metre, and a picture that never opens loses the
# whole ball at 50 degrees.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const TubeTest := preload("res://tests/water_tube_test.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Chase := preload("res://src/movement/chase_camera.gd")

const TILT := -0.30
const STEP_MOST := 0.15
# Pictures watched after a change. A ball lands soon after it leaves, and a landing shakes the lens by design.
const NEAR_CHANGE := 4
const RIDE_S := 16.0
const BOOSTED := 38.0
const LITTLE_DEG := 10.0


class StepLens extends Chase:
	func _ease_room(_ball: Vector3, _floor_at: Callable) -> void:
		pass


class FixedPicture extends Chase:
	func _open_picture(_seen: Vector3) -> void:
		pass


# Keeps the longest step of the eye against the ball just after the lens changes hands, and how far the picture opened.
class Watch extends TubeTest.Picture:
	var step := 0.0
	var where := ""
	var changes := 0
	var opened := 0.0
	var look := Vector2.ZERO
	var turned := 0.0
	var _was := Vector3.INF
	var _held := false
	var _since := 1000

	func _process(delta: float) -> void:
		super(delta)
		_since += 1
		var held := lens.room() != null
		if held != _held and _was.is_finite():
			changes += 1
			_since = 0
		_held = held
		if _since < NEAR_CHANGE and _was.is_finite():
			if _eye.distance_to(_was) > step:
				step = _eye.distance_to(_was)
				where = "%d m, %d pictures after" % [tube.metres(lens.target.shown_position()), _since]
		_was = _eye
		opened = maxf(opened, lens.cam.fov - Chase.CameraTuning.live().fov_cap)
		turned = maxf(turned, Vector2(lens.yaw, lens.pitch).distance_to(look))

var t := T.new("tube_lens_test")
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
	var tube := WaterTube.new()
	world.add_child(tube)
	tube.plan(spec, terrain.ground_callable(1))
	while not tube.planned():
		await physics_frame
	tube.build()
	await physics_frame

	var ways := _changes(tube.course)
	var eased := await _watch(tube, ways, [0.0, 60.0, 180.0], func() -> Chase: return Chase.new())
	t.check("every one of them changes hands", eased.all(func(w): return w.changes > 0), str(eased))
	t.check("the eye does not step when the lens changes hands", eased.all(func(w): return w.step < STEP_MOST), str(eased))
	t.check("and the look stays the player's", eased.all(func(w): return w.turned < 0.001), str(eased))
	var stepped := await _watch(tube, ways, [0.0], func() -> Chase: return StepLens.new())
	t.check("plant: without the easing it steps", stepped.any(func(w): return w.step > 0.5), str(stepped))

	var rolls := _boosted(tube.course)
	var usual := await _watch(tube, rolls, [-25.0, 0.0, 25.0], func() -> Chase: return Chase.new())
	t.check("within 25 degrees the picture opens a little at most", usual.all(func(w): return w.opened < LITTLE_DEG), str(usual))
	var side := await _watch(tube, rolls, [-35.0, 35.0], func() -> Chase: return Chase.new())
	t.check("35 degrees to a side most of the ball is seen", side.all(func(w): return w.most < 0.5 and w.some_s < 0.25), str(side))
	var far := await _watch(tube, rolls, [-50.0, 50.0], func() -> Chase: return Chase.new())
	t.check("50 degrees to a side some of the ball is seen all the way", far.all(func(w): return w.most < 1.0 and w.some_s < 0.65), str(far))
	var fixed := await _watch(tube, rolls, [50.0], func() -> Chase: return FixedPicture.new())
	t.check("plant: a picture that never opens loses all of it", fixed.any(func(w): return w.most >= 1.0), str(fixed))
	quit(t.verdict())


# In through the mouth, out over the lip, and in at the lip backwards and out again by itself.
func _changes(way: WaterTube.Course) -> Array:
	var out := []
	for speed in [14.0, 34.0]:
		var at := Vector3(way.start.x + 3.0, 0.0, way.start.z - way.mouth_m - 20.0)
		at.y = terrain.height(at.x, at.z) + 1.1
		out.append({"at": at, "v": Vector3(0, 0, speed), "move": Vector2(0, 1)})
	for start in [[-20.0, 14.0], [-4.0, -34.0], [-4.0, -20.0]]:
		var f := way.frame(way.total + float(start[0]))
		out.append({"at": Vector3(f.origin.x, way.bed(f.origin) + 1.2, f.origin.z), "v": f.basis.z * float(start[1]), "move": Vector2.ZERO})
	return out


func _boosted(way: WaterTube.Course) -> Array:
	var at := way.frame(-way.mouth_m + 8.0).origin
	return [-4.0, 3.0].map(func(x: float) -> Dictionary:
		return {"at": at + Vector3.UP * 2.0 + way.first.x * x, "v": way.first.z * BOOSTED, "move": Vector2(0, 1)})


func _watch(tube: WaterTube, starts: Array, looks: Array, make: Callable) -> Array:
	var rides := []
	for start: Dictionary in starts:
		for look: float in looks:
			var events := Events.new()
			world.add_child(events)
			var ball := Player.new()
			world.add_child(ball)
			ball.setup(Tuning.new(), events, start.at)
			ball.source = Intent.Scripted.new()
			ball.source.hold = {"move": start.move}
			ball.drive_basis = tube.course.first * Basis(Vector3.UP, PI)
			ball.set_process(false)
			ball.reset_to(start.at, start.v)
			ball.body().collision_layer = 0
			var lens: Chase = make.call()
			world.add_child(lens)
			lens.setup(ball, Tuning.new())
			lens.snap(tube.course.first.z.rotated(Vector3.UP, deg_to_rad(look)), TILT)
			var watch := Watch.new()
			watch.lens = lens
			watch.tube = tube
			watch.ground = terrain.floor_height
			watch.look = Vector2(lens.yaw, lens.pitch)
			world.add_child(watch)
			rides.append({"look": look, "v": start.v.round(), "ball": ball, "events": events, "watch": watch})
	for k in int(RIDE_S * Engine.physics_ticks_per_second):
		await physics_frame
		for ride in rides:
			ride.ball.add_external_accel(tube.push(ride.ball.ball_position(), ride.ball.state.velocity)
					+ tube.steer(ride.ball.ball_position(), ride.ball.state.velocity, ride.ball.held_heading()))
			if tube.steers(ride.ball.ball_position()):
				ride.ball.steered_by_ground()
	var out := []
	for ride in rides:
		var w: Watch = ride.watch
		out.append({"look": ride.look, "v": ride.v, "changes": w.changes, "step": snappedf(w.step, 0.01), "where": w.where, "turned": w.turned,
			"most": snappedf(w.most, 0.01), "some_s": snappedf(w.some_s, 0.01), "opened": snappedf(w.opened, 0.1)})
		w.lens.free()
		w.free()
		ride.ball.queue_free()
		ride.events.queue_free()
	await physics_frame
	return out
