extends SceneTree
# smoke: fixed-fps=90

# The lens in park_sinkhole's corkscrew where the ride is hardest to show. Rules:
# - when the tube takes the lens or gives it back, the eye does not step against the ball, whichever way the
#   player looks, for a ball that rolls in, out, or back out after it was sent in backwards
# - beside a return tube's mouth the eye never jumps, for a ball that slants in at its edge or slips back out of it,
#   with the view to a side or back into the tube, whose wall is then between the eye and its next place
# - the tube's rock is no ramp: an eye in it is not lifted onto the tube's top, metres off
# - the look stays the player's own: nothing here turns it
# - with the view 50 degrees to a side some of the ball is seen all the way, with 35 most of it
# - the picture opens for that only when it must: a ride looked at within 25 degrees opens it a little at most
# Plants: without the easing the eye steps by more than half a metre, and a picture that never opens loses the
# whole ball at 50 degrees. A lens put into the bore in one picture jumps, and so does one that passes the
# tube's wall in one.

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
# A metre of eye in one picture reads as a cut.
const JUMP_MOST := 1.0
const BRUSH_S := 3.0
const RETURN_TUBE := "ring_tube_2"
const RIDE_S := 16.0
const BOOSTED := 38.0
const LITTLE_DEG := 10.0


class StepLens extends Chase:
	func _ease_room(_ball: Vector3, _floor_at: Callable) -> void:
		pass


# Through the tube's wall in one picture.
class CutLens extends Chase:
	func _through_room_wall(_from: Vector3, to: Vector3, _most: float) -> Vector3:
		return to


class RampLens extends Chase:
	func lifts(at: Vector3, floor_at: Callable) -> bool:
		return _ramp_over(at, floor_at) > -INF


# In the bore at once.
class SnapLens extends Chase:
	func _ease_room(ball: Vector3, floor_at: Callable) -> void:
		super(ball, floor_at)
		cam.global_position = _inside(cam.global_position)


class FixedPicture extends Chase:
	func _open_picture(_seen: Vector3) -> void:
		pass


# Keeps the longest step of the eye against the ball just after the lens changes hands, and how far the picture opened.
class Watch extends TubeTest.Picture:
	var step := 0.0
	# The longest step at any time since the first change.
	var jump := 0.0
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
		if changes > 0 and _was.is_finite():
			jump = maxf(jump, _eye.distance_to(_was))
		_was = _eye
		opened = maxf(opened, lens.cam.fov - Chase.FOV_CAP)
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
	var specs: Array = terrain.map().contraptions.filter(func(c): return c["kind"] == WaterTube.KIND)
	var tube := await _tube(specs[0])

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

	var back := await _tube(specs.filter(func(c): return c["id"] == RETURN_TUBE)[0])
	var into := _slants(back.course, [55.0, -55.0], 20.0, false)
	var away := _slants(back.course, [95.0, -95.0, -120.0], 22.0, true)
	var mouth := await _watch(back, into + away, [90.0, -90.0], func() -> Chase: return Chase.new(), BRUSH_S)
	t.check("the return tube takes the lens of balls at its mouth", mouth.filter(func(w): return w.changes > 0).size() >= mouth.size() / 2, str(mouth))
	t.check("beside the mouth the eye never jumps", mouth.all(func(w): return w.jump < JUMP_MOST), str(mouth))
	var turned_back := await _watch(back, away, [180.0, 135.0, -135.0], func() -> Chase: return Chase.new(), BRUSH_S)
	t.check("nor with the view back into the tube", turned_back.filter(func(w): return w.changes > 0).size() > 0 and turned_back.all(func(w): return w.jump < JUMP_MOST), str(turned_back))
	var cut := await _watch(back, away, [180.0, 135.0, -135.0], func() -> Chase: return CutLens.new(), BRUSH_S)
	t.check("plant: an eye that passes the wall at once jumps", cut.any(func(w): return w.jump > JUMP_MOST), str(cut))
	t.check("the tube's rock is no ramp", _lifted(back) == 0, "%d places lift the eye" % _lifted(back))
	back.remove_from_group(WaterTube.GROUP)
	t.check("plant: rock nobody knows as a tube is one", _lifted(back) > 0, "%d places lift the eye" % _lifted(back))
	back.add_to_group(WaterTube.GROUP)
	var snapped := await _watch(back, into, [90.0, -90.0], func() -> Chase: return SnapLens.new(), BRUSH_S)
	t.check("plant: a lens put into the bore at once jumps", snapped.any(func(w): return w.jump > JUMP_MOST), str(snapped))
	quit(t.verdict())


# How many places round the mouth, most of them in the tube's own rock, lift an eye onto its top.
func _lifted(tube: WaterTube) -> int:
	var lens := RampLens.new()
	world.add_child(lens)
	var count := 0
	var mouth: Vector3 = tube.course.frame(-tube.course.mouth_m).origin
	for x in range(-16, 17, 2):
		for z in range(-16, 17, 2):
			for y in range(-2, 15, 2):
				count += int(lens.lifts(mouth + Vector3(x, y, z), terrain.floor_height))
	lens.free()
	return count


func _tube(spec: Dictionary) -> WaterTube:
	var tube := WaterTube.new()
	world.add_child(tube)
	tube.plan(spec, terrain.ground_callable(1))
	while not tube.planned():
		await physics_frame
	tube.build()
	await physics_frame
	return tube


# Balls that slant in at the mouth's edges, or slip back out from just inside it.
func _slants(way: WaterTube.Course, turns: Array, speed: float, out_again: bool) -> Array:
	var out := []
	var mouth := way.frame(-way.mouth_m)
	for turn: float in turns:
		var go := mouth.basis.z.rotated(Vector3.UP, deg_to_rad(turn))
		for at: Vector3 in ([3.0, 10.0].map(func(deep: float) -> Vector3: return way.frame(-way.mouth_m + deep).origin) if out_again
				else [-3.0, 0.0, 3.0].map(func(side: float) -> Vector3: return mouth.origin + mouth.basis.x * side - go * speed * 0.7)):
			var bed := way.bed(at) if out_again else maxf(terrain.height(at.x, at.z), way.bed(mouth.origin))
			out.append({"at": Vector3(at.x, bed + 1.1, at.z), "v": go * speed, "move": Vector2.ZERO})
	return out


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


func _watch(tube: WaterTube, starts: Array, looks: Array, make: Callable, seconds := RIDE_S) -> Array:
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
	for k in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		for ride in rides:
			ride.ball.add_external_accel(tube.push(ride.ball.ball_position(), ride.ball.state.velocity)
					+ tube.steer(ride.ball.ball_position(), ride.ball.state.velocity, ride.ball.held_heading()))
			if tube.steers(ride.ball.ball_position()):
				ride.ball.steered_by_ground()
	var out := []
	for ride in rides:
		var w: Watch = ride.watch
		out.append({"look": ride.look, "v": ride.v, "changes": w.changes, "step": snappedf(w.step, 0.01), "where": w.where, "turned": w.turned, "jump": snappedf(w.jump, 0.01),
			"most": snappedf(w.most, 0.01), "some_s": snappedf(w.some_s, 0.01), "opened": snappedf(w.opened, 0.1)})
		w.lens.free()
		w.free()
		ride.ball.queue_free()
		ride.events.queue_free()
	await physics_frame
	return out
