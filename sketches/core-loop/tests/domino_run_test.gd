extends SceneTree

# The Flume's run of slabs (domino_run.gd, domino_fall.gd) and the first trough (flume_chute.gd), on the baked
# ground with no drawn world.
# (a) the rows are valid, and a ramp steeper than a ball climbs is named;
# (b) no slab, standing or at any point of its fall, comes into the space a ball rides in either trough,
#     this one or the wide mouth of the big one that takes the ball out of the yard;
# (c) all of them lie inside 9 s at 60, 90 and 120 Hz, each struck no later after the last than that one was,
#     and they end in the same place at every rate, whether the wedge was hit gently or hard;
# (d) the last lies 22 degrees or less and its road runs from the ground to the ledge;
# (e) a ball rolling the trough keeps its speed, counted with the height it has at the same mark, through the head-gate boards, the rails, the logs and the wedge;
# (f) a ball parked under a slab is never touched or pinned, and the run still finishes;
# (g) the mortar crew's machine is broken by the slab that reaches it;
# (h) a run built again stands again;
# (i) a ball climbs the fallen ramp to the ledge from a 40 m flat run-up, at cruise and slow.
# (j) the real stage builds the run and the breakables on its own ground;
# (k) what the run and the trough draw builds, the slabs in the shared rock slot;
# (l) on the real stage no moving piece wears a finish whose pattern is fixed in the world;
# (m) the number plates show their paint and lie on the slabs' faces, so a fallen slab carries nothing in the air.
# (n) no leg of the first trough stands where the ball lands beside it, and the legs next to that place still stand;
#     its grapple towers all stand down in the yard, none in the landing's way and none on the mesa the ball falls from.
# PLANT --plant-legs -> [(n) no leg stands where the ball lands]: the pair is left out 36 m further along instead
# PLANT --plant-tower -> [(n) every tower stands in the yard]: the field reaches back to the mesa
# PLANT --plant-stop -> [(b) no slab comes into the ride], [(e) and keeps its speed, from 24 on lane 0]: a slab stands in the trough and the ball runs into it
# PLANT --plant-late -> [(c) all lie inside 9 s at 60 Hz, wedge hit at 14]: the run takes longer than 9 s
# PLANT --plant-short -> [(d) its road ends on the ledge]: the last slab falls short of it
# PLANT --plant-walls -> [(k) every slab's upper half shows from the ride], [(k) the lit window shows from the trough]: walls built up 60 m and across the far end hide the slabs and the window from the ride

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const ParkGround := preload("res://tests/support/park_ground.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const DominoRun := preload("res://src/world/domino_run.gd")
const Trough := preload("res://src/world/trough.gd")
const DominoFall := preload("res://src/world/domino_fall.gd")
const FlumeChute := preload("res://src/world/flume_chute.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")

const PARK := "res://src/world/park/park_flume.json"
const ALL_DOWN_S := 9.0
const LANDING_LONG_M := 10.0
const LANDING_HIGH_M := 3.0
const LANDING_ROOM_M := 24.0
const LANES := [-3.0, 0.0, 3.0]
const SPEEDS := [14.0, 24.0]
# A rolling solid ball carries 2/5 of its speed's energy again in its spin.
const ROLLING_SHARE := 1.4
const EYE_UP_M := 4.0
const EYE_STEP_M := 20.0
const SEEN_RAYS := 3
const SCREEN_M := 60.0
const PLATE_PROUD_M := 0.3
# The top third of a slab breaks off as it lands (domino_slab_fallen).
const PLATE_TOP_M := 34.0


# Holds the stick toward a point on the ground.
class Steer extends Intent.Source:
	var ball: Node3D
	var target := Vector3.ZERO

	func poll(out) -> void:
		out.clear()
		var way: Vector3 = target - ball.shown_position()
		out.move = Vector2(way.x, -way.z).normalized()


class Ctx extends RefCounted:
	var destructibles: Node
	var player: Node
	var camera: Node
	var root := Node.new()


var t := T.new("domino_run_test")
var park := {}
var row := {}
var chute_row := {}
var ground := Callable()
var _ran := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	park = ParkSchema.read_file(PARK).data
	row = (park.domino_rows[0] as Dictionary).duplicate(true)
	chute_row = (park.chute_rows[0] as Dictionary).duplicate(true)
	ground = ParkGround.ground("park_flume")
	_rows()
	if T.plant_active("--plant-stop"):
		var on: Vector3 = FlumeChute.trough_of(chute_row).line.at(340.0)
		row.slabs[2] = [on.x, on.z]
	if T.plant_active("--plant-late"):
		row.first_s = 2.4
	if T.plant_active("--plant-short"):
		row.slabs[-1] = [float(row.slabs[-1][0]) + 4.0, float(row.slabs[-1][1]) - 9.0]
	_clear_of_the_trough()
	_beat()
	_ramp()
	_machine()
	var yard := _yard()
	await _climbs()
	await _rides()
	yard.free()
	_landing()
	await _parked()
	_again()
	_drawn()
	await _stage()
	# A script error ends only the function it is in, so a section cut short would leave its checks unmade and the run green.
	t.eq("every section ran to its end", _ran, ["_rows", "_clear_of_the_trough", "_beat", "_ramp", "_machine", "_climbs", "_rides", "_landing", "_parked", "_again", "_drawn", "_stage"])
	quit(t.verdict())


func _fresh(ctx: Ctx = null) -> DominoRun:
	var run := DominoRun.new()
	root.add_child(run)
	run.setup(ctx, row, ground, Callable())
	return run


func _rows() -> void:
	t.eq("(a) the park file is valid", ParkSchema.validate(park), [])
	var steep := park.duplicate(true)
	steep.domino_rows[0].ramp_deg = 30.0
	t.check("(a) a ramp too steep to climb is named", ParkSchema.validate(steep).any(func(e): return e.id == row.id and e.rule == "range"))
	var lost := park.duplicate(true)
	lost.domino_rows[0].smash = [{"slab": 6, "piece": "camp_nobody"}]
	t.check("(a) a machine no home has is named", ParkSchema.validate(lost).any(func(e): return e.id == row.id and e.rule == "reference"))
	_ran.append("_rows")


# Where a ball can be while it rides: across the flat and up the walls, to a jump's height.
func _ride_space() -> PackedVector3Array:
	var trough = FlumeChute.trough_of(chute_row)
	var out := PackedVector3Array()
	var d: float = 2.0
	while d < trough.line.total:
		for off: float in [-6.0, -3.0, 0.0, 3.0, 6.0]:
			for up: float in [1.0, 3.5, 6.0]:
				if up < trough.radius * (1.0 - cos(asin(clampf((absf(off) - 1.0) / trough.radius, 0.0, 1.0)))):
					continue
				out.append(trough.line.at(d) + trough.line.side(d) * off + Vector3.UP * up)
		d += 2.0
	return out


func _clear_of_the_trough() -> void:
	var fall := DominoFall.new(row, ground)
	var space := _ride_space()
	var nearest := INF
	var which := ""
	for i in fall.slabs.size():
		for k in 25:
			var pose := fall.pose(i, fall.slabs[i].rest * k / 24.0)
			for p in space:
				var d := DominoFall.distance(p, pose)
				if d < nearest:
					nearest = d
					which = "slab %d at %d/24" % [i + 1, k]
	t.check("(b) no slab comes into the ride", nearest > 1.0, "%.1f m, %s" % [nearest, which])
	nearest = INF
	space = _mouth_space()
	for i in fall.slabs.size():
		for k in 25:
			var pose := fall.pose(i, fall.slabs[i].rest * k / 24.0)
			for p in space:
				var d := DominoFall.distance(p, pose)
				if d < nearest:
					nearest = d
					which = "slab %d at %d/24" % [i + 1, k]
	t.check("(b) nor into the big trough's mouth", nearest > 0.0, "%.1f m, %s" % [nearest, which])
	_ran.append("_clear_of_the_trough")


# The legs as built, looked at from the ground up to a ball's height, round the foot the left-out pair would have.
func _landing() -> void:
	var line = FlumeChute.trough_of(chute_row).line
	var open_d: float = line.locate(Vector3(chute_row.open_at[0], 0.0, chute_row.open_at[1])).x
	var built := chute_row.duplicate(true)
	if T.plant_active("--plant-legs"):
		var on: Vector3 = line.at(open_d + 36.0)
		built.open_at = [on.x, on.z]
	var chute := FlumeChute.new()
	root.add_child(chute)
	chute.setup(built, ground, null, Callable())
	var faces: PackedVector3Array = (chute.get_node("Legs").get_child(0) as CollisionShape3D).shape.get_faces()
	var near := {-1: INF, 1: INF}
	var beside := INF
	for i in range(0, faces.size(), 3):
		var low := minf(faces[i].y, minf(faces[i + 1].y, faces[i + 2].y))
		var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		if low > float(ground.call(middle.x, middle.z)) + LANDING_HIGH_M:
			continue
		var at: Vector3 = line.locate(middle)
		var along := absf(at.x - open_d)
		if along < LANDING_LONG_M:
			var side := 1 if at.y > 0.0 else -1
			near[side] = minf(near[side], along)
		elif along < LANDING_LONG_M * 2.0:
			beside = minf(beside, along)
	t.check("(n) no leg stands where the ball lands", near[-1] == INF and near[1] == INF, str(near))
	t.check("(n) the legs beside it still stand", beside < INF, "%.1f m along" % beside)
	chute.free()
	var rows: Array = park.park_rows.duplicate(true)
	var field := rows.find_custom(func(r: Dictionary) -> bool: return r.id == "weir_trestles")
	if T.plant_active("--plant-tower"):
		rows[field].at = [-340.3, -549.9]
		rows[field].size[0] = 140
	var foot: Vector3 = line.at(open_d) + line.side(open_d) * LANDING_ROOM_M * 0.5
	var land := float(ground.call(foot.x, foot.z))
	var towers: PackedVector2Array = ParkRecipes.field_posts(rows, ParkRecipes.clear_zones(park))[field]
	var wrong := Array(towers).filter(func(at: Vector2) -> bool:
		return absf(float(ground.call(at.x, at.y)) - land) > LANDING_HIGH_M or at.distance_to(Vector2(foot.x, foot.z)) < LANDING_ROOM_M)
	t.check("(n) every tower stands in the yard", towers.size() > 0 and wrong.is_empty(), "%d towers, wrong %s" % [towers.size(), wrong])
	_ran.append("_landing")


# Where a ball is between the walls over the big trough's first stretch.
func _mouth_space() -> PackedVector3Array:
	var big := {}
	for r in park.trough_rows:
		if r.id == "trough_big":
			big = r
	var trough := Trough.from_row(big)
	var out := PackedVector3Array()
	var d := 0.0
	while d < 180.0:
		var half: float = trough.inside_half(d)
		var off := -half
		while off <= half:
			out.append(trough.line.at(d) + trough.line.side(d) * off + Vector3.UP * 1.2)
			off += 1.5
		d += 2.0
	return out


func _beat() -> void:
	for speed: float in SPEEDS:
		var ends := []
		for hz: int in [60, 90, 120]:
			var run := _fresh()
			run.knock(speed)
			var struck := []
			var seen := 0
			var far := Vector3(0.0, 500.0, 0.0)
			var tick := 0
			while run.lying() < run.count() and tick < 20 * hz:
				run.step(1.0 / hz, far, Vector3.ZERO)
				tick += 1
				while seen < run.count() and run.started(seen):
					struck.append(run.seconds())
					seen += 1
			var took := float(tick) / hz
			t.check("(c) all lie inside 9 s at %d Hz, wedge hit at %d" % [hz, speed], run.lying() == run.count() and took <= ALL_DOWN_S, "%.2f s" % took)
			var waits := []
			for i in range(1, struck.size()):
				waits.append(struck[i] - struck[i - 1])
			var quicker := waits.size() == run.count() - 1
			for i in range(1, waits.size()):
				quicker = quicker and waits[i] <= waits[i - 1] + 1.01 / hz
			t.check("(c) each struck sooner than the one before at %d Hz, wedge at %d" % [hz, speed], quicker, str(waits.map(func(w): return snappedf(w, 0.01))))
			ends.append(range(run.count()).map(func(i): return run.body_of(i).global_transform))
			run.free()
		var same := true
		for i in ends[0].size():
			same = same and ends[0][i].is_equal_approx(ends[1][i]) and ends[1][i].is_equal_approx(ends[2][i])
		t.check("(c) the same end at 60, 90 and 120 Hz, wedge at %d" % speed, same)
	_ran.append("_beat")


func _ramp() -> void:
	var fall := DominoFall.new(row, ground)
	var last := fall.slabs.size() - 1
	var pose := fall.pose(last, fall.slabs[last].rest)
	var up: float = rad_to_deg(asin(clampf((-pose.basis.z).normalized().y, -1.0, 1.0)))
	var slope := rad_to_deg(asin(clampf(absf((pose.basis.y).normalized().y), 0.0, 1.0)))
	t.check("(d) the last slab is 22 degrees or less", slope <= 22.0 and slope > 5.0, "%.1f (%.1f)" % [slope, up])
	var top := pose * Vector3(0.0, DominoFall.HEIGHT_M, DominoFall.THICK_M)
	var ledge: float = ground.call(top.x, top.z)
	var foot: float = ground.call(pose.origin.x, pose.origin.z)
	t.check("(d) its road ends on the ledge", ledge - foot > 12.0 and top.y >= ledge - 0.1 and top.y - ledge < 1.2,
		"end %.2f, ledge %.2f, ground %.2f" % [top.y, ledge, foot])
	# Where the road comes out of the ground, there is no step to climb.
	var step := INF
	var s := 0.0
	while s < 12.0:
		var p := pose * Vector3(0.0, s, DominoFall.THICK_M)
		if p.y >= float(ground.call(p.x, p.z)):
			step = p.y - float(ground.call(p.x, p.z))
			break
		s += 0.5
	t.check("(d) its foot meets the ground", step < 0.45, "%.2f m at %.1f m along" % [step, s])
	_ran.append("_ramp")


func _machine() -> void:
	var post := []
	for home in park.home_rows:
		if home.id == "weir_lobbers":
			post = home.post.at
	var ctx := Ctx.new()
	root.add_child(ctx.root)
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build({"destructible_rows": []}, {"no_visuals": true})
	var at := Vector3(float(post[0]), float(ground.call(post[0], post[1])), float(post[1]))
	var size := EnemyCampBodies.size_for("lobber")
	pieces.add_piece({"id": "camp_weir_lobbers", "tier": 3, "at": at + Vector3.UP * size.y * 0.5, "size": size, "hp": 80.0, "break_by": "slam"})
	ctx.destructibles = pieces
	var run := _fresh(ctx)
	run.knock(18.0)
	var broke_at := -1.0
	while run.lying() < run.count() and run.seconds() < 20.0:
		run.step(1.0 / Engine.physics_ticks_per_second, Vector3(0.0, 500.0, 0.0), Vector3.ZERO)
		if broke_at < 0.0 and pieces.state_of("camp_weir_lobbers") == "shattered":
			broke_at = run.seconds()
	var reach := INF
	for x in 7:
		for z in 7:
			for y in 7:
				var p := at + Vector3((x / 6.0 - 0.5) * size.x, y / 6.0 * size.y, (z / 6.0 - 0.5) * size.z)
				reach = minf(reach, DominoFall.distance(p, run.transform_of(5)))
	t.check("(g) the slab that lies across the table reaches the machine", reach <= 0.01, "%.2f m" % reach)
	t.check("(g) and breaks it", broke_at > 0.0, "%.2f s" % broke_at)
	run.free()
	pieces.free()
	ctx.root.free()
	_ran.append("_machine")


func _again() -> void:
	var run := _fresh()
	run.knock(18.0)
	while run.lying() < run.count() and run.seconds() < 20.0:
		run.step(1.0 / Engine.physics_ticks_per_second, Vector3(0.0, 500.0, 0.0), Vector3.ZERO)
	run.free()
	var again := _fresh()
	t.check("(h) built again, they stand", again.lying() == 0 and not again.knocked() and again.body_of(0).global_basis.y.y > 0.999)
	again.free()
	_ran.append("_again")


func _ball(at: Vector3, velocity: Vector3) -> PlayerBall:
	var ball := PlayerBall.new()
	root.add_child(ball)
	var events := GameEvents.new()
	ball.add_child(events)
	ball.setup(Tuning.new(), events, at)
	ball.reset_to(at, velocity)
	return ball


# The same ball down the same trough, once through everything and once through an empty one.
func _rides() -> void:
	var hz := Engine.physics_ticks_per_second
	for speed: float in SPEEDS:
		for lane: float in LANES:
			print("RIDE speed=%d lane=%d" % [speed, lane])
			var through := await _ride(speed, lane, true, hz)
			var empty := await _ride(speed, lane, false, hz)
			var label := "from %d on lane %d" % [speed, lane]
			t.check("(e) the wedge goes, %s" % label, through.knocked, "at %.1f m/s, d=%.0f" % [through.ram, through.ram_at])
			t.check("(e) the ball stays in the trough, %s" % label, through.stayed, "off %.1f" % through.widest)
			var worst := 1.0
			for i in mini(through.speeds.size(), empty.speeds.size()):
				worst = minf(worst, _speed_at_height_of(through, empty, i) / maxf(empty.speeds[i], 0.1))
			t.check("(e) and keeps its speed, %s" % label, worst >= 0.95 and through.speeds.size() == empty.speeds.size(),
				"%.1f%% of the empty trough's, %d boards broke" % [worst * 100.0, through.boards])
			t.check("(c) all lie inside 9 s with the ball riding on, %s" % label, through.nine > 0.0 and through.nine <= ALL_DOWN_S, "%.2f s" % through.nine)
			print("DRIVE speed=%d lane=%d wedge=%.1f nine=%.2f leads=%s boards=%d bits=%d off=%.1f end=%.1f" % [speed, lane,
				through.ram, through.nine, str(through.leads), through.boards, through.bits, through.widest, through.end])
	_ran.append("_rides")


# In a bend the same ball passes a mark a little higher or lower up the wall, and has the speed that goes with it.
func _speed_at_height_of(ride: Dictionary, other: Dictionary, i: int) -> float:
	var higher: float = ride.heights[i] - other.heights[i]
	var fall: float = 2.0 * Tuning.new().f("gravity") / ROLLING_SHARE * higher
	return sqrt(maxf(0.0, ride.speeds[i] * ride.speeds[i] + fall))


func _ride(speed: float, lane: float, dressed: bool, hz: int) -> Dictionary:
	var chute := FlumeChute.new()
	root.add_child(chute)
	var pieces: Destructibles = null
	if dressed:
		pieces = Destructibles.new()
		root.add_child(pieces)
		pieces.build({"destructible_rows": []}, {"no_visuals": true})
	chute.setup(chute_row, ground, pieces, Callable())
	var run: DominoRun = _fresh() if dressed else null
	var line = chute.trough.line
	var start: Vector3 = line.at(3.0) + line.side(3.0) * lane + Vector3.UP * (1.05 + absf(lane) * 0.3)
	var ball := _ball(start, line.tangent(3.0) * speed)
	var out := {"knocked": false, "ram": 0.0, "ram_at": 0.0, "stayed": true, "widest": 0.0, "speeds": [], "heights": [], "nine": -1.0,
		"leads": [], "boards": 0, "bits": 0, "end": 0.0}
	var next_mark := 20.0
	var seen := 0
	var at := Vector3.ZERO
	for tick in 45 * hz:
		await physics_frame
		var p: Vector3 = ball.shown_position()
		var v: Vector3 = ball.state.velocity
		if dressed:
			pieces.on_ball(p, v, 1, 1.0 / hz)
			var push := run.step(1.0 / hz, p, v)
			if push != Vector3.ZERO:
				ball.add_external_accel(push)
			if run.knocked() and not out.knocked:
				out.knocked = true
				out.ram = v.length()
				out.ram_at = at.x
			# How far ahead of the ball each slab is as it starts to go, along the run.
			while seen < run.count() and run.started(seen):
				var along: Vector3 = (run.fall.slabs[-1].pivot - run.fall.slabs[0].pivot).normalized()
				out.leads.append(roundi((run.fall.slabs[seen].pivot - p).dot(along)))
				seen += 1
			if run.lying() == run.count() and out.nine < 0.0:
				out.nine = run.seconds()
		# Past the end of the trough the ball carries on into the yard until the last slab lies.
		if out.end > 0.0:
			if not dressed or not run.knocked() or out.nine >= 0.0 or run.seconds() > 20.0:
				break
			continue
		at = line.locate(p)
		out.widest = maxf(out.widest, absf(at.y))
		if absf(at.y) > 10.0 or at.z < -2.0:
			out.stayed = false
			break
		if at.x >= next_mark:
			out.speeds.append(v.length())
			out.heights.append(p.y)
			next_mark += 20.0
		if at.x >= line.total - 3.0:
			out.end = v.length()
	if dressed:
		for i in 8:
			out.bits += 1 if pieces.state_of("chute_rail_%d" % (i + 1)) == "shattered" else 0
		for i in 5:
			out.bits += 1 if pieces.state_of("chute_log_%d" % (i + 1)) == "shattered" else 0
		for i in 6:
			if pieces.state_of("chute_board_%d" % (i + 1)) == "shattered":
				out.boards += 1
		run.free()
		pieces.free()
	ball.free()
	chute.free()
	return out


# The baked ground between the trough's end and the ledge, as a body.
func _yard() -> StaticBody3D:
	var faces := PackedVector3Array()
	var x := -360.0
	while x < -170.0:
		var z := -400.0
		while z < -170.0:
			var c := []
			for o in [Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)]:
				c.append(Vector3(x + o.x, float(ground.call(x + o.x, z + o.y)), z + o.y))
			for v in [0, 1, 2, 0, 2, 3]:
				faces.append(c[v])
			z += 2.0
		x += 2.0
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.add_child(holder)
	root.add_child(body)
	return body


# Holds the stick at the ramp's foot, then up it, until the ball stands on the ledge or has had long enough.
func _climb(ball: PlayerBall, run: DominoRun, hz: int) -> Dictionary:
	var fall := run.fall
	var last := run.count() - 1
	var lies := fall.pose(last, fall.slabs[last].rest)
	var axis := Vector3(-lies.basis.z.x, 0.0, -lies.basis.z.z).normalized()
	var top := lies * Vector3(0.0, DominoFall.HEIGHT_M, DominoFall.THICK_M)
	var foot := fall.slabs[last].pivot
	var steer := Steer.new()
	steer.ball = ball
	ball.source = steer
	var out := {"reached": false, "seconds": -1.0, "speed": 0.0}
	var on_ramp := false
	var trace := []
	for tick in 25 * hz:
		await physics_frame
		var p: Vector3 = ball.shown_position()
		var along := (p - foot).dot(axis)
		# Line up on the ramp's own axis before taking it.
		steer.target = top + axis * 8.0 if on_ramp else foot - axis * 14.0
		if not on_ramp and Vector2(p.x - steer.target.x, p.z - steer.target.z).length() < 9.0:
			on_ramp = true
		if on_ramp and out.speed == 0.0 and along > 0.0:
			out.speed = ball.state.velocity.length()
		var push := run.step(1.0 / hz, p, ball.state.velocity)
		if push != Vector3.ZERO:
			ball.add_external_accel(push)
		if tick % hz == 0:
			trace.append("%d:%s along=%.0f side=%.1f y=%.1f v=%.1f" % [tick / hz, "R" if on_ramp else "-", along,
				(p - foot).dot(axis.cross(Vector3.UP)), p.y, ball.state.velocity.length()])
		if p.y > top.y + 0.6 and Vector2(p.x - top.x, p.z - top.z).length() < 10.0:
			out.reached = true
			out.seconds = float(tick) / hz
			break
	if not out.reached:
		print("CLIMB ", " | ".join(trace))
	return out


# From a standing run of the slabs, a ball coming at the foot, at cruise and nearly stopped, with the stick held.
func _climbs() -> void:
	var hz := Engine.physics_ticks_per_second
	for speed: float in [14.0, 6.0]:
		var run := _fresh()
		run.knock(18.0)
		while run.lying() < run.count() and run.seconds() < 20.0:
			run.step(1.0 / hz, Vector3(0.0, 500.0, 0.0), Vector3.ZERO)
		var last := run.count() - 1
		var lies := run.fall.pose(last, run.fall.slabs[last].rest)
		var axis := Vector3(-lies.basis.z.x, 0.0, -lies.basis.z.z).normalized()
		var start := run.fall.slabs[last].pivot - axis * 40.0
		start.y = float(ground.call(start.x, start.z)) + Tuning.RADIUS + 0.4
		var ball := _ball(start, axis * speed)
		var got := await _climb(ball, run, hz)
		t.check("(i) a ball arriving at %d m/s climbs the ramp" % speed, got.reached, str(got))
		print("DRIVE ramp from=%d foot=%.1f reached=%s after=%.1f" % [speed, got.speed, got.reached, got.seconds])
		ball.free()
		run.free()
	_ran.append("_climbs")


# A ball standing still in the worst places: in the middle of each slab's road, where it comes down first.
func _parked() -> void:
	var hz := Engine.physics_ticks_per_second
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(60.0, 1.0, 60.0)
	floor_body.add_child(shape)
	root.add_child(floor_body)
	var fall := DominoFall.new(row, ground)
	var worst := INF
	var worst_at := ""
	var tried := 0
	var trapped := []
	var unfinished := []
	for i in fall.slabs.size():
		for where: Vector2 in [Vector2(20.0, 0.0), Vector2(12.0, 7.1)]:
			var along := where.x
			var pose := fall.pose(i, 0.0)
			var spot := pose.origin - pose.basis.z * along + pose.basis.x * where.y
			spot.y = float(ground.call(spot.x, spot.z)) + Tuning.RADIUS + 0.02
			floor_body.global_position = spot + Vector3.DOWN * (Tuning.RADIUS + 0.52)
			# Only places the slab actually reaches.
			if DominoFall.distance(spot, fall.pose(i, fall.slabs[i].rest)) > Tuning.RADIUS and where.y == 0.0:
				continue
			# Nor places where a slab already stands: no ball can be there.
			var taken := false
			for k in fall.slabs.size():
				taken = taken or DominoFall.distance(spot, fall.pose(k, 0.0)) < Tuning.RADIUS + 0.2
			if taken:
				continue
			tried += 1
			var run := _fresh()
			run.knock(18.0)
			var ball := _ball(spot, Vector3.ZERO)
			await physics_frame
			var nearest := INF
			for tick in 16 * hz:
				await physics_frame
				var p: Vector3 = ball.shown_position()
				var push := run.step(1.0 / hz, p, ball.state.velocity)
				if push != Vector3.ZERO:
					ball.add_external_accel(push)
				for k in run.count():
					nearest = minf(nearest, DominoFall.distance(p, run.transform_of(k)) if run.started(k) else INF)
				if run.lying() == run.count():
					break
			if nearest < worst:
				worst = nearest
				worst_at = "slab %d at %d,%d m" % [i + 1, along, where.y]
			var final := ball.shown_position()
			if run.lying() < run.count():
				unfinished.append("slab %d at %d,%d m, %d down" % [i + 1, along, where.y, run.lying()])
			if DominoFall.distance(final, run.transform_of(i)) < Tuning.RADIUS - 0.05:
				trapped.append("slab %d at %d m" % [i + 1, along])
			ball.free()
			run.free()
	floor_body.free()
	t.check("(f) a parked ball is never touched", tried >= 8 and worst >= Tuning.RADIUS - 0.05,
		"nearest centre %.2f m at %s, %d places" % [worst, worst_at, tried])
	t.check("(f) nor left under a slab", trapped.is_empty(), str(trapped))
	t.check("(f) and the run still finishes", unfinished.is_empty(), str(unfinished))
	_ran.append("_parked")


# A headless stage hands the set pieces no materials, so what they draw is built here with stand-ins.
func _drawn() -> void:
	var dress := func(_kind: String) -> Material: return StandardMaterial3D.new()
	var run := DominoRun.new()
	root.add_child(run)
	run.setup(null, row, ground, dress)
	var slots := run.find_children("*", "MultiMeshInstance3D", true, false).map(
		func(n: MultiMeshInstance3D) -> String: return n.material_override.resource_name if n.material_override != null else "")
	t.eq("(k) both slab shapes wear the shared rock", slots.count("world_rock_loose"), 2)
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build({"destructible_rows": []}, {"no_visuals": true})
	var chute := FlumeChute.new()
	root.add_child(chute)
	chute.setup(chute_row, ground, pieces, dress)
	var staves := chute.find_child("Staves", true, false) as MeshInstance3D
	var corners: PackedVector3Array = staves.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var up := 0
	for i in range(0, corners.size(), 3):
		# Godot draws the side from which a triangle's corners run clockwise.
		up += int((corners[i + 2] - corners[i]).cross(corners[i + 1] - corners[i]).normalized().y > 0.7)
	t.check("(k) the trough's floor is drawn facing the ball", up * 20 > corners.size() / 3, "%d of %d faces" % [up, corners.size() / 3])
	_sightlines(corners)
	chute.free()
	pieces.free()
	run.free()
	_ran.append("_drawn")


# From a ball's eye somewhere on the ride, what stands beside it shows past the trough's walls.
func _sightlines(drawn: PackedVector3Array) -> void:
	var trough = FlumeChute.trough_of(chute_row)
	if T.plant_active("--plant-walls"):
		drawn = drawn + _screens(trough)
	var fall := DominoFall.new(row, ground)
	var hidden := []
	for i in fall.slabs.size():
		var best := 0
		var d := 0.0
		while d < trough.line.total and best < SEEN_RAYS:
			var eye: Vector3 = trough.line.at(d) + Vector3.UP * EYE_UP_M
			var clear := 0
			for up: float in [30.0, 40.0, 48.0]:
				for across: float in [-4.0, 0.0, 4.0]:
					clear += int(_sees(eye, fall.pose(i, 0.0) * Vector3(across, up, 0.0), drawn))
			best = maxi(best, clear)
			d += EYE_STEP_M
		if best < SEEN_RAYS:
			hidden.append("slab %d %d/9" % [i + 1, best])
	t.check("(k) every slab's upper half shows from the ride", hidden.is_empty(), str(hidden))
	# The lit window of the house the last slab leads to, from anywhere along the second stretch.
	var at: Array = row.house.at
	var window := Vector3(float(at[0]) - 1.4, float(ground.call(at[0], at[1])) + 2.3, float(at[1]) - 2.6)
	var from := []
	for d in range(200, int(trough.line.total), 20):
		var eye: Vector3 = trough.line.at(d) + Vector3.UP * EYE_UP_M
		if _sees(eye, window, drawn):
			from.append(d)
	t.check("(k) the lit window shows from the trough", from.size() >= 2, "from %s" % [from])


# Boards SCREEN_M high along both lips of the trough and across its end, the fault the two checks above are there to catch.
func _screens(trough) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var up := Vector3.UP * SCREEN_M
	var d := 0.0
	while d < trough.line.total:
		var next := minf(d + EYE_STEP_M, trough.line.total)
		for out: float in [-8.0, 8.0]:
			var a: Vector3 = trough.line.at(d) + trough.line.side(d) * out
			var b: Vector3 = trough.line.at(next) + trough.line.side(next) * out
			faces.append_array([a, b, a + up, b, b + up, a + up])
		d = next
	var end: float = trough.line.total
	var left: Vector3 = trough.line.at(end) - trough.line.side(end) * 8.0
	var right: Vector3 = trough.line.at(end) + trough.line.side(end) * 8.0
	faces.append_array([left, right, left + up, right, right + up, left + up])
	return faces


# Nothing of the drawn trough nor of the ground stands between the two points.
func _sees(eye: Vector3, at: Vector3, drawn: PackedVector3Array) -> bool:
	for step in range(1, 100):
		var p := eye.lerp(at, step / 100.0)
		if float(ground.call(p.x, p.z)) > p.y:
			return false
	for i in range(0, drawn.size(), 3):
		if Geometry3D.segment_intersects_triangle(eye, at, drawn[i], drawn[i + 1], drawn[i + 2]) != null:
			return false
	return true


# Nothing that moves in the run wears a finish whose pattern is fixed in the world: it would swim over the piece.
func _finishes_ride(run: Node) -> void:
	var moving: Array[Node] = []
	for named in ["Number*", "Wedge", "Stay", "*"]:
		for node: Node in run.view.find_children(named, "", false, false):
			if named == "*":
				if node is MultiMeshInstance3D:
					moving.append(node)
			else:
				moving.append_array([node] if node is MeshInstance3D else node.find_children("*", "MeshInstance3D", true, false))
	var swimming := []
	var riding := 0
	for node: GeometryInstance3D in moving:
		var worn := node.material_override as ShaderMaterial
		if worn == null or not worn.resource_name.begins_with("w1_"):
			continue
		if worn.shader.code.contains("#define RIDES_PIECE"):
			riding += 1
		else:
			swimming.append("%s wears %s" % [node.get_parent().name + "/" + node.name, worn.resource_name])
	t.eq("(l) no moving piece's surface swims", swimming, [])
	t.check("(l) and the pieces that move carry their own finish", riding > 0, "%d of %d parts" % [riding, moving.size()])


# A plate moves with its slab's own pose, so where it sits on the standing slab is where it sits on the lying one.
func _plates_lie_flat(run: Node) -> void:
	var wrong := []
	var plates: Array[Node] = run.view.find_children("Number*", "", false, false)
	for plate: Node3D in plates:
		var meshes := plate.find_children("*", "MeshInstance3D", true, false)
		if meshes.is_empty():
			wrong.append("%s draws nothing" % plate.name)
		for view: MeshInstance3D in meshes:
			var box := view.get_aabb()
			var proud := maxf(-box.position.z, box.end.z - DominoFall.THICK_M)
			if proud > PLATE_PROUD_M:
				wrong.append("%s stands %.2f m off the face" % [plate.name, proud])
			if box.position.x < -DominoFall.WIDTH_M * 0.5 or box.end.x > DominoFall.WIDTH_M * 0.5:
				wrong.append("%s reaches past the slab's edge" % plate.name)
			if box.position.y < 0.0 or box.end.y > PLATE_TOP_M:
				wrong.append("%s runs onto the part that breaks off (%.1f m up)" % [plate.name, box.end.y])
			var worn := view.material_override
			if worn == null or worn.resource_name != "w1_flat_paint":
				wrong.append("%s does not show its paint" % plate.name)
	t.eq("(m) every slab's number plate", plates.size(), run.count())
	t.eq("(m) lies flat on its slab, in its paint", wrong, [])


# Every check above hands the set pieces their ground itself. This one boots the game, so the world's own ground and
# breakables are the ones they are built on.
func _stage() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	var waited := 0
	while waited < 3000 and not (game.ctx.terrain.rows_ready(2) and game.ctx.terrain.is_ready(2) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	for i in 30:
		await physics_frame
	var runs: Array = game.world.domino_runs
	if t.check("(j) the real stage builds the slab run", runs.size() == 1, "%d runs" % runs.size()):
		t.eq("(j) with all its slabs", runs[0].count(), row.slabs.size())
		var astray := []
		for i in runs[0].count():
			var at: Vector3 = runs[0].transform_of(i).origin
			if absf(at.y - float(ground.call(at.x, at.z))) > 6.0:
				astray.append("slab %d at %.1f" % [i + 1, at.y])
		t.check("(j) standing on the stage's ground", astray.is_empty(), str(astray))
	if runs.size() == 1:
		_finishes_ride(runs[0])
		_plates_lie_flat(runs[0])
	var pieces = game.ctx.destructibles
	for id in ["chute_board_1", "chute_rail_1", "chute_log_1", "window_strongbox_1", "camp_weir_lobbers"]:
		t.check("(j) %s stands to be broken" % id, pieces.has_piece(id))
	game.free()
	_ran.append("_stage")
