extends SceneTree
# smoke: fixed-fps=90

# The tray high on the wall of the Sinkhole's corkscrew (src/world/tube_find.gd). Rules:
# - a ball that only rolls through never has what lies in it in its picture, and never takes it,
#   even while its lens passes through the tray
# - a ball that holds W and A from the mouth on carves up the wall. Without ever aiming half of
#   them reach it, all who do have seen it before, and nobody takes it twice. Which ones do turns on
#   centimetres of ground, so 114 balls are asked: 19 lanes at six speeds. Ten were too few: the
#   ground before the tube was cut anew and one of the ten missed, while 66 of the 114 got there on both
# - it slows nobody, and it is back for the next visit
# - the park pays one rare part for it
# Plants: without its rims the thing in the tray is in the picture of a ball that only rolls through, and
# drawn for a lens inside the tray it is in the picture of one too. Without
# the tube's help in steering, holding W and A takes a fast ball nowhere near it.
# PLANT --plant-first-place -> [half the balls that only hold two keys reach it]: hung 30 m down the tube, where it first was

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const TubeFind := preload("res://src/world/tube_find.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Chase := preload("res://src/movement/chase_camera.gd")

const START_Z := -340.0
const CLIMB := Vector2(-30.0, 80.0)
const SEEN_S := 0.15
const IN_VIEW_M := 45.0
const GEM_HALF := 0.35
const LANES := 19
const CLIMB_SPEEDS := [20.0, 24.0, 28.0, 32.0, 36.0, 40.0]
const FIRST_PLACE := 30.0
# A climb never gets slower than this, and a ball that comes in slow keeps this share of its speed at the mouth. The 80 m
# of ground before the tube give slow balls speed and take it from fast ones, so what each started with says little.
const ROLLS_ON := 20.0
const KEEPS := 0.8


class Rider extends Node:
	var ball: Player
	var lens: Chase
	var tube: WaterTube
	var find: TubeFind
	var climbs := false
	var helped := true
	var seen_s := 0.0
	var bare_s := 0.0
	var drawn_s := 0.0
	var seen_first := false
	var takes := 0
	var slowest := INF
	var came := 0.0

	func _process(delta: float) -> void:
		var at := ball.shown_position()
		lens.cam.current = true
		lens.set_room(tube if tube.has_lens(at) else null)
		lens.frame_pod()
		# Each rider has its own lens, so it says what its own tray draws.
		if find.has_method("veil"):
			find.veil(lens.cam.global_position)
		if takes == 0 and tube.contains(lens.cam.global_position) and _framed():
			bare_s += delta
			if not _covered():
				drawn_s += delta
				if not find.has_method("shows") or find.shows():
					seen_s += delta

	func roll(delta: float) -> void:
		var at: Vector3 = ball.ball_position()
		var s := tube.course.locate(at).x
		ball.source.hold = {"move": Vector2(-0.7, 0.7) if climbs and s > CLIMB.x and s < CLIMB.y else Vector2(0, 1)}
		ball.add_external_accel(tube.push(at, ball.state.velocity))
		if tube.steers(at):
			ball.steered_by_ground()
		if helped:
			ball.add_external_accel(tube.steer(at, ball.state.velocity, ball.held_heading()))
		if find.step(at, ball.state.velocity, delta):
			takes += 1
			seen_first = seen_s > 0.0
		if s > 0.0 and s < tube.course.total:
			if slowest == INF:
				came = ball.state.velocity.length()
			slowest = minf(slowest, ball.state.velocity.length())

	func _framed() -> bool:
		var to := lens.cam.to_local(find.place())
		var half := tan(deg_to_rad(lens.cam.fov) * 0.5)
		return -to.z > 0.0 and -to.z < IN_VIEW_M and absf(to.y) < -to.z * half and absf(to.x) < -to.z * half * 16.0 / 9.0

	func _covered() -> bool:
		var eye := find.global_transform.affine_inverse() * lens.cam.global_position
		var gem := find.global_transform.affine_inverse() * find.place()
		return [Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK, Vector3.ZERO].all(func(way: Vector3) -> bool:
			return TubeFind.boxes().any(func(box: AABB) -> bool: return box.intersects_segment(eye, gem + way * GEM_HALF) != null))


var t := T.new("tube_find_test")
var world: Node3D
var terrain


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	world = Node3D.new()
	root.add_child(world)
	# The ground's plugin asks for the camera as it is built.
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

	var rolls := await _ride(tube, [[-6.0, 16.0], [6.0, 16.0], [-6.0, 36.0], [0.0, 36.0], [6.0, 36.0],
		[-9.0, 24.0], [-7.5, 16.0], [-4.5, 28.0], [-3.0, 24.0], [-1.5, 28.0], [0.0, 24.0], [1.5, 28.0], [3.0, 16.0], [4.5, 16.0], [9.0, 16.0]], false)
	t.check("a ball that only rolls through never sees it", rolls.all(func(r): return r.seen_s == 0.0), str(rolls.map(_line)))
	t.check("and never takes it", rolls.all(func(r): return r.takes == 0), str(rolls.map(_line)))
	t.check("plant: with no rims it would be in the picture", rolls.any(func(r): return r.bare_s > SEEN_S), str(rolls.map(_line)))
	t.check("plant: drawn for a lens in the tray it would be in the picture", rolls.any(func(r): return r.drawn_s > 0.0), str(rolls.map(_line)))
	var climbs := []
	var slowed := []
	for speed: float in CLIMB_SPEEDS:
		var rides := await _ride(tube, range(LANES).map(func(k: int) -> Array: return [k - 9.0, speed]), true)
		climbs.append_array(rides)
		slowed.append_array(rides.filter(func(r): return r.slowest <= minf(ROLLS_ON, r.came * KEEPS)))
	var took := climbs.filter(func(r): return r.takes > 0)
	t.check("half the balls that only hold two keys reach it", took.size() * 2 >= climbs.size(), "%d of %d" % [took.size(), climbs.size()])
	t.check("they see it first", took.all(func(r): return r.seen_first and r.seen_s >= SEEN_S), str(climbs.map(_line)))
	t.check("and take it once", climbs.all(func(r): return r.takes <= 1), str(climbs.map(_line)))
	t.check("and rolls on", slowed.is_empty(), str(slowed.map(_line)))
	var alone := await _ride(tube, [[-3.0, 28.0], [3.0, 28.0], [0.0, 36.0]], true, false)
	t.check("plant: with no help in steering nobody gets there", alone.all(func(r): return r.takes == 0), str(alone.map(_line)))
	var find: TubeFind = tube.get_node("Find")
	await _lens(find)
	find.step(find.place(), Vector3.ZERO, 0.0)
	t.check("nothing is left where it was", tube.takes(find.place(), Vector3.ZERO, 0.0).is_empty())
	tube.reset()
	t.eq("it is back for the next visit, and is a rare part", tube.takes(find.place(), Vector3.ZERO, 0.0).get("rarities"), ["rare"])
	quit(t.verdict())


# The game's own camera, not one the test hands over.
func _lens(find: TubeFind) -> void:
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.current = true
	camera.global_position = find.place()
	await process_frame
	await process_frame
	var inside := not find.has_method("shows") or find.shows()
	camera.global_position = find.place() + Vector3.UP * 4.0
	await process_frame
	await process_frame
	t.check("not drawn for a lens inside the tray, drawn again outside", not inside and find.has_method("shows") and find.shows())
	camera.queue_free()


# Every ball has its own tray, so one never takes another's.
func _ride(tube: WaterTube, starts: Array, climbs: bool, helped := true) -> Array:
	var riders := []
	for start in starts:
		var events := Events.new()
		world.add_child(events)
		var r := Rider.new()
		r.ball = Player.new()
		world.add_child(r.ball)
		var at := Vector3(start[0], terrain.floor_height(start[0], START_Z) + 1.1, START_Z)
		r.ball.setup(Tuning.new(), events, at)
		r.ball.source = Intent.Scripted.new()
		r.ball.drive_basis = Basis(Vector3.UP, PI)
		r.ball.set_process(false)
		r.ball.reset_to(at, Vector3(0.0, 0.0, start[1]))
		for other in riders:
			r.ball.body().add_collision_exception_with(other.ball.body())
		r.lens = Chase.new()
		world.add_child(r.lens)
		r.lens.setup(r.ball, Tuning.new())
		r.lens.snap(Vector3.BACK, -0.30)
		r.tube = tube
		r.climbs = climbs
		r.helped = helped
		r.find = TubeFind.new()
		world.add_child(r.find)
		var row: Dictionary = tube.spec["find"]
		r.find.build(row, tube.course.seat(FIRST_PLACE if T.plant_active("--plant-first-place") else float(row["at"]), float(row["share"])), null)
		world.add_child(r)
		riders.append(r)
	for k in int(9.0 * Engine.physics_ticks_per_second):
		await physics_frame
		for r in riders:
			r.roll(1.0 / Engine.physics_ticks_per_second)
		if riders.all(func(r): return tube.course.locate(r.ball.ball_position()).x > 100.0):
			break
	for r in riders:
		r.process_mode = Node.PROCESS_MODE_DISABLED
		r.ball.queue_free()
		r.lens.queue_free()
		r.find.queue_free()
	return riders


func _line(r: Rider) -> String:
	return "seen %.3f s (%.2f drawn, %.2f bare), taken %d, slowest %.2f, came in with %.1f" % [r.seen_s, r.drawn_s, r.bare_s, r.takes, r.slowest, r.came]
