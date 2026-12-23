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
# Round the outside of the three return tubes' half turns, in through the mouth and out over the lip, every camera
# on the same ball: the one in use beside the trunk's, which has no slide.
# - a view up to 50 degrees aside: in every picture the lens is inside the bore, the ball is in the picture, and the
#   lens is 2 m or more from the ball
# - no more steps of the eye over half a metre than the trunk's, and none longer than its longest
# - a view of 90 or 180: the lens leaves the bore no more often, loses the ball no more often and comes no
#   nearer to it than the trunk's, and steps no oftener and no longer
# - outside a tube the picture is the trunk's, picture for picture
# Plants: slid and not drawn in, the lens leaves the bore; the trunk's camera loses the ball.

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


class NotDrawnIn extends Chase:
	func _drawn_in(ball: Vector3, line: Vector3) -> Vector3:
		return ball + line


# The camera as the trunk has it.
class NotSlid extends Chase:
	func _room_place(point: Vector3, _ball: Vector3) -> Vector3:
		return _inside(point)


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
	# Over the pictures the tube holds the lens: the lens out of the bore, the ball out of the picture, the eye's
	# steps over half a metre and the longest, and how near the lens comes to the ball.
	var pictures := 0
	var outside := 0
	var off := 0
	var big := 0
	var jump := 0.0
	var near := INF
	var closest := ""
	var lost := ""
	var eyes: Array[Vector3] = []
	var keeps_eyes := false
	var _age := 0.0
	var _was := Vector3.INF
	var _held := false
	var _since := 1000

	func _process(delta: float) -> void:
		super(delta)
		_since += 1
		var held := lens.room() != null
		# A ride starts with the lens snapped to its usual place, which is not yet the tube's.
		_age += delta
		if (held or _held) and _age > 0.5:
			_judge()
		if keeps_eyes:
			eyes.append(_eye)
		if held != _held and _was.is_finite():
			changes += 1
			_since = 0
		_held = held
		if _since < NEAR_CHANGE and _was.is_finite():
			if _eye.distance_to(_was) > step:
				step = _eye.distance_to(_was)
				where = "%d m, %d pictures after" % [tube.metres(lens.target.shown_position()), _since]
		_was = _eye
		opened = maxf(opened, lens.cam.fov - Chase.FOV_CAP)
		turned = maxf(turned, Vector2(lens.yaw, lens.pitch).distance_to(look))


	func _judge() -> void:
		var ball: Vector3 = lens.target.shown_position()
		var eye: Vector3 = lens.cam.global_position
		var s := tube.course.locate(eye).x
		pictures += 1
		outside += int(s > -tube.course.mouth_m and s < tube.course.total and not tube.course.contains(eye, 0.05))
		var seen := lens.cam.to_local(ball)
		var half := tan(deg_to_rad(lens.cam.fov) * 0.5)
		if seen.z >= 0.0 or absf(seen.y) > -seen.z * half or absf(seen.x) > -seen.z * half * 16.0 / 9.0:
			off += 1
			lost = "%s at %d m" % [tube.name, tube.metres(ball)]
		if _was.is_finite():
			big += int(_eye.distance_to(_was) > 0.5)
			jump = maxf(jump, _eye.distance_to(_was))
		if _eye.length() < near:
			near = _eye.length()
			closest = "%s at %d m" % [tube.name, tube.metres(ball)]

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
	await _half_turns()
	await _open_ground(tube)
	quit(t.verdict())


# Every return tube's half turn taken on the outside, with the view ahead, to a side and far round.
func _half_turns() -> void:
	var tubes := []
	for spec: Dictionary in terrain.map().contraptions.filter(func(c): return c.has("return_m")):
		var more := WaterTube.new()
		world.add_child(more)
		more.plan(spec, terrain.ground_callable(1))
		while not more.planned():
			await physics_frame
		more.build()
		tubes.append(more)
	await physics_frame
	t.eq("three return tubes", tubes.size(), 3)
	var names := ["in use", "slid, not drawn in", "trunk"]
	var makes := [func() -> Chase: return Chase.new(), func() -> Chase: return NotDrawnIn.new(), func() -> Chase: return NotSlid.new()]
	for group: Array in [["near", [-50.0, -25.0, 0.0, 25.0, 50.0]], ["wide", [-90.0, 90.0, 180.0]]]:
		var wide: bool = group[0] == "wide"
		var all := {}
		for label: String in names:
			all[label] = {"pictures": 0, "outside": 0, "off": 0, "big": 0, "jump": 0.0, "near": INF, "closest": "", "lost": "", "rides_off": 0}
		var rides := 0
		for tube: WaterTube in tubes:
			# In from the open ground before the mouth, so both mouths are passed.
			var way := tube.course
			var starts := []
			for speed in [24.0, BOOSTED]:
				for x: float in [-3.0, 3.0]:
					var at := way.frame(-way.mouth_m).origin - way.first.z * 14.0 + way.first.x * x
					at.y = maxf(terrain.height(at.x, at.z), way.bed(at)) + 1.1
					starts.append({"at": at, "v": way.first.z * speed, "move": Vector2(0, 1)})
			var out := await _watch(tube, starts, group[1], makes)
			rides += out.size() / makes.size()
			for ride: Dictionary in out:
				var sum: Dictionary = all[names[ride.who]]
				for key in ["pictures", "outside", "off", "big"]:
					sum[key] += ride[key]
				sum.rides_off += int(ride.off > 0)
				if ride.off > 0:
					sum.lost = "%s, view %d, %d m/s" % [ride.lost, ride.look, ride.v.length()]
				sum.jump = maxf(sum.jump, ride.jump)
				if ride.near < sum.near:
					sum.near = ride.near
					sum.closest = "%s, view %d, %d m/s" % [ride.closest, ride.look, ride.v.length()]
		for label: String in names:
			print("LENS %s, %d rides, %s: %s" % [group[0], rides, label, str(all[label])])
		var used: Dictionary = all["in use"]
		var trunk: Dictionary = all["trunk"]
		t.check("%s views: there were pictures to judge" % group[0], used.pictures > 1000 and used.pictures == trunk.pictures,
			"%d and %d" % [used.pictures, trunk.pictures])
		t.check("%s views: no more steps over half a metre than the trunk" % group[0], used.big <= trunk.big, "%d, trunk %d" % [used.big, trunk.big])
		t.check("%s views: and none longer than its longest" % group[0], used.jump <= trunk.jump + 0.05, "%.2f m, trunk %.2f" % [used.jump, trunk.jump])
		if wide:
			t.check("wide views: the lens leaves the bore no more than the trunk's", used.outside <= trunk.outside, "%d, trunk %d" % [used.outside, trunk.outside])
			t.check("wide views: the ball is out of the picture no more than for the trunk", used.off <= trunk.off, "%d, trunk %d" % [used.off, trunk.off])
			t.check("wide views: the lens comes no nearer the ball than the trunk's", used.near >= trunk.near,
				"%.2f m at %s, trunk %.2f m at %s" % [used.near, used.closest, trunk.near, trunk.closest])
		else:
			t.eq("near views: the lens is inside the bore in every picture", used.outside, 0)
			t.check("near views: the ball is in every picture", used.off == 0, "%d pictures, last at %s" % [used.off, used.lost])
			t.check("near views: the lens is 2 m or more from the ball", used.near >= 2.0, "%.2f m at %s" % [used.near, used.closest])
			t.check("plant: slid and not drawn in, the lens leaves the bore", all["slid, not drawn in"].outside > 0, str(all["slid, not drawn in"].outside))
			t.check("plant: the trunk's camera loses the ball", trunk.off > 0, "%d pictures, %d rides" % [trunk.off, trunk.rides_off])


# Out in the open nothing of this is reached: the eye is the trunk's in every picture.
func _open_ground(tube: WaterTube) -> void:
	var way := tube.course
	var at := way.frame(-way.mouth_m).origin - way.first.z * 40.0
	at.y = terrain.height(at.x, at.z) + 1.1
	# Rolling away from the mouth with S held, the view still on the tube, so no tube takes the ball.
	var starts := [{"at": at, "v": -way.first.z * 20.0, "move": Vector2(0, -1)}]
	var out := await _watch(tube, starts, [-25.0, 25.0], [func() -> Chase: return Chase.new(), func() -> Chase: return NotSlid.new()], true)
	for i in out.size() / 2:
		var mine: Array = out[i * 2].eyes
		var trunk: Array = out[i * 2 + 1].eyes
		var apart := 0.0
		for k in mini(mine.size(), trunk.size()):
			apart = maxf(apart, mine[k].distance_to(trunk[k]))
		t.check("in the open the eye is the trunk's, view %d" % out[i * 2].look, mine.size() > 100 and mine.size() == trunk.size() and apart == 0.0
			and out[i * 2].pictures == 0, "%d pictures, %.6f m apart, %d held by a tube" % [mine.size(), apart, out[i * 2].pictures])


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


func _watch(tube: WaterTube, starts: Array, looks: Array, make: Variant, keeps_eyes := false) -> Array:
	var makes: Array = make if make is Array else [make]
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
			for who in makes.size():
				var lens: Chase = makes[who].call()
				world.add_child(lens)
				lens.setup(ball, Tuning.new())
				lens.snap(tube.course.first.z.rotated(Vector3.UP, deg_to_rad(look)), TILT)
				var watch := Watch.new()
				watch.lens = lens
				watch.tube = tube
				watch.ground = terrain.floor_height
				watch.look = Vector2(lens.yaw, lens.pitch)
				watch.keeps_eyes = keeps_eyes
				world.add_child(watch)
				rides.append({"look": look, "v": start.v.round(), "ball": ball, "events": events, "watch": watch, "who": who})
	for k in int(RIDE_S * Engine.physics_ticks_per_second):
		await physics_frame
		for ride in rides:
			if ride.who > 0:
				continue
			ride.ball.add_external_accel(tube.push(ride.ball.ball_position(), ride.ball.state.velocity)
					+ tube.steer(ride.ball.ball_position(), ride.ball.state.velocity, ride.ball.held_heading()))
			if tube.steers(ride.ball.ball_position()):
				ride.ball.steered_by_ground()
	var out := []
	for ride in rides:
		var w: Watch = ride.watch
		out.append({"look": ride.look, "v": ride.v, "changes": w.changes, "step": snappedf(w.step, 0.01), "where": w.where, "turned": w.turned,
			"most": snappedf(w.most, 0.01), "some_s": snappedf(w.some_s, 0.01), "opened": snappedf(w.opened, 0.1),
			"who": ride.who, "pictures": w.pictures, "outside": w.outside, "off": w.off, "big": w.big, "jump": w.jump, "near": w.near,
			"closest": w.closest, "lost": w.lost, "eyes": w.eyes})
		w.lens.free()
		w.free()
		if ride.who == makes.size() - 1:
			ride.ball.queue_free()
			ride.events.queue_free()
	await physics_frame
	return out
