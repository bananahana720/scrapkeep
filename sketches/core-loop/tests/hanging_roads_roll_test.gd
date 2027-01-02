extends SceneTree
# smoke: solo fixed-fps=90 timeout=300s

# The roads laid through the open sky of the Islands and the Crown take a ball over every joint, also off their middle:
# no bank of one road stands in another or on a deck.
# PLANT --plant-kerb -> [park_crown storm_chute end of head at 7.0 m, 40 m/s]: the chute's bank stands in its head again

const GameEvents := preload("res://src/core/game_events.gd")
const GroundTouch := preload("res://src/movement/ground_touch.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkLay := preload("res://src/world/park/park_lay.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const PARKS: Array[String] = ["park_islands", "park_crown"]
# Rows that are one road, in the order they are ridden. The ride goes this way only.
const CHUTE: Array[String] = ["storm_chute_head", "storm_chute", "storm_chute_foot"]
# Every road is open so far to each side. The Crown's are wider: further out its chute's foot still slows a ball.
const OFFSETS: Array[float] = [-7.0, -3.5, 0.0, 3.5, 7.0]
const SPEEDS: Array[float] = [18.0, 40.0]
const BEFORE_M := 12.0
const AFTER_M := 12.0
# The most a ball may lose over the ground, and gain upward, in one tick. Sound joints measured up to 2.6 and 8.7;
# the old chute bank took 7 and threw it up at 16.
const MOST_LOSS_MPS := 4.0
const MOST_KICK_MPS := 10.5
# The chute as it was: its banks stood 7 to 11 m from its middle.
const OLD_SECTION := [[0, 0], [7, 0.3], [11, 3.2]]

var _t := T.new("hanging_roads_roll_test")
var _world: Node3D
var _tuning := Tuning.new()
var _worst := Vector2.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 90
	for park in PARKS:
		await _park(park)
	print("most lost in one tick %.2f m/s, most gained upward %.2f m/s" % [_worst.x, _worst.y])
	quit(_t.verdict())


# The park's ground alone: no machines, no weather, nothing but the ball and what it rolls on.
func _park(park: String) -> void:
	var table := GDScript.new()
	table.source_code = "extends RefCounted\nconst DEFS := [{\"map\": \"%s\", \"stage\": 1, \"world\": 1}]\n" % park
	@warning_ignore("return_value_discarded")
	table.reload()
	var terrain := Terrain.new(table)
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	@warning_ignore("missing_await")
	terrain.build(_world)
	terrain.use(1)
	while not terrain.is_ready(1) or not terrain.rows_ready(1):
		await physics_frame
	for i in 3:
		await physics_frame
	var rows := {}
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % park))
	for row: Dictionary in data["park_rows"]:
		var lay: Dictionary = row.get("lay", {})
		if not lay.is_empty() and lay.get("blend_m", 1.0) == 0.0 and row["verb"] != "swing":
			rows[row["id"]] = row
	@warning_ignore("return_value_discarded")
	_t.check("%s has its hanging roads" % park, rows.size() >= 3, str(rows.keys()))
	if T.plant_active("--plant-kerb") and rows.has("storm_chute"):
		_kerb(rows["storm_chute"]["lay"])
		await physics_frame
		await physics_frame
	var runs := []
	var roads := []
	if rows.has(CHUTE[0]):
		roads.append([CHUTE.filter(func(id: String) -> bool: return rows.has(id)), [1.0]])
	for id: String in rows:
		if id not in CHUTE:
			roads.append([[id], [1.0, -1.0]])
	for road: Array in roads:
		var ids: Array = road[0]
		var ways: Array = road[1]
		var line := _chain(ids.map(func(id: String) -> Array: return rows[id]["lay"]["path"]))
		for id: String in ids:
			var path: Array = rows[id]["lay"]["path"]
			for end in 2:
				var at := _along(line, _point(path[-end]))
				var name := "%s %s %s" % [park, id if ids.size() == 1 else "storm_chute", "%s of %s" % [["start", "end"][end], id.trim_prefix("storm_chute_") if id != "storm_chute" else "chute"] if ids.size() > 1 else ["start", "end"][end]]
				for way: float in ways:
					_joint(runs, line, at, way, name + ("" if ways.size() == 1 else [" backward", "", " forward"][int(way) + 1]))
	await _roll(runs)
	_world.free()


func _joint(runs: Array, line: PackedVector3Array, at: float, way: float, name: String) -> void:
	for off in OFFSETS:
		for speed in SPEEDS:
			# Past a road's end the deck may stop short of the run up: it starts where there is ground.
			var back := BEFORE_M
			while back > 0.0 and not _on_ground(_beside(line, at - way * back, off)):
				back -= 1.0
			var from := _beside(line, at - way * back, off)
			var to := _beside(line, at + way * AFTER_M, off)
			runs.append({"name": "%s at %s m, %.0f m/s" % [name, off, speed], "from": from, "to": to, "speed": speed})


# All the balls at once, each blind to the others: the most planar speed each lost in a tick, the most upward speed it
# gained in one, and where that was.
func _roll(runs: Array) -> void:
	var events := GameEvents.new()
	_world.add_child(events)
	for run: Dictionary in runs:
		var ball := PlayerBall.new()
		_world.add_child(ball)
		ball.source = Intent.Scripted.new()
		ball.setup(_tuning, events, run.from)
		ball.set_process(false)
		for other: Dictionary in runs:
			if other.has("ball"):
				var second: PlayerBall = other.ball
				ball.body().add_collision_exception_with(second.body())
		run.ball = ball
	await physics_frame
	var ticks := 0
	for run: Dictionary in runs:
		var way := Vector3(run.to.x - run.from.x, 0.0, run.to.z - run.from.z)
		run.long = way.length()
		way /= float(run.long)
		var start := _floor(run.from)
		var slope := (_floor(run.from + way).y - start.y)
		run.velocity = (way + Vector3.UP * clampf(slope, -0.3, 0.3)).normalized() * float(run.speed)
		run.merge({"start": start, "before": run.velocity, "lost": 0.0, "kick": 0.0, "where": start.round(), "worst": 0.0, "far": 0.0, "done": false})
		var ball: PlayerBall = run.ball
		ball.reset_to(start, run.velocity)
		ticks = maxi(ticks, ceili(float(run.long) / float(run.speed) * 1.3 * Engine.physics_ticks_per_second))
	for i in ticks:
		await physics_frame
		for run: Dictionary in runs:
			if run.done:
				continue
			var ball: PlayerBall = run.ball
			var now: Vector3 = ball.state.velocity
			var here: Vector3 = ball.shown_position()
			var before: Vector3 = run.before
			var loss := Vector2(before.x, before.z).length() - Vector2(now.x, now.z).length()
			var up := now.y - before.y if now.y > 0.0 else 0.0
			var share := maxf(loss / MOST_LOSS_MPS, up / MOST_KICK_MPS)
			if share > run.worst:
				run.worst = share
				run.where = here.round()
			run.lost = maxf(run.lost, loss)
			run.kick = maxf(run.kick, up)
			run.before = now
			run.far = Vector2(here.x - run.start.x, here.z - run.start.z).length()
			run.done = run.far >= run.long
	for run: Dictionary in runs:
		_worst = _worst.max(Vector2(run.lost, run.kick))
		@warning_ignore("return_value_discarded")
		_t.check(run.name, run.lost <= MOST_LOSS_MPS and run.kick <= MOST_KICK_MPS,
			"lost %.1f, up %.1f, at %s, travelled %.0f of %.0f m" % [run.lost, run.kick, run.where, run.far, run.long])
		var ball: PlayerBall = run.ball
		ball.free()


func _ray(at: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 6.0, at + Vector3.DOWN * 4.0, 1))


func _on_ground(at: Vector3) -> bool:
	return not _ray(at).is_empty()


# A ball's place on the ground under a point of the road.
func _floor(at: Vector3) -> Vector3:
	var hit := _ray(at)
	return (hit.position if not hit.is_empty() else at) + Vector3.UP * (Tuning.RADIUS + 0.02)


static func _point(p: Array) -> Vector3:
	return Vector3(p[0], p[2], p[1])


# One line out of roads that begin on one another: what the earlier one has beyond the next one's start is left off.
static func _chain(paths: Array) -> PackedVector3Array:
	var line := PackedVector3Array()
	for path: Array in paths:
		var first := _point(path[0])
		var on := _point(path[1]) - first
		while not line.is_empty() and Vector2(line[-1].x - first.x, line[-1].z - first.z).dot(Vector2(on.x, on.z)) > -0.5:
			line.remove_at(line.size() - 1)
		for p: Array in path:
			@warning_ignore("return_value_discarded")
			line.append(_point(p))
	return line


# How far along the line its place nearest to a point lies.
static func _along(line: PackedVector3Array, point: Vector3) -> float:
	var best := INF
	var found := 0.0
	var run := 0.0
	for i in line.size() - 1:
		var a := Vector2(line[i].x, line[i].z)
		var b := Vector2(line[i + 1].x, line[i + 1].z)
		var near := Geometry2D.get_closest_point_to_segment(Vector2(point.x, point.z), a, b)
		var far := near.distance_to(Vector2(point.x, point.z))
		if far < best:
			best = far
			found = run + a.distance_to(near)
		run += a.distance_to(b)
	return found


# The point so far along the line and so far to its side; the ends run on straight and level.
static func _beside(line: PackedVector3Array, at: float, off: float) -> Vector3:
	var run := 0.0
	for i in line.size() - 1:
		var step := line[i + 1] - line[i]
		var long := Vector2(step.x, step.z).length()
		if at <= run + long or i == line.size() - 2:
			var share := (at - run) / long
			var point := line[i] + step * share
			point.y = lerpf(line[i].y, line[i + 1].y, clampf(share, 0.0, 1.0))
			return point + Vector3(-step.z, 0.0, step.x) / long * off
		run += long
	return line[0]


# The plant: the chute's old banks as a body over the baked ground, wherever they stand above it.
func _kerb(lay: Dictionary) -> void:
	var old := lay.duplicate(true)
	old["section"] = OLD_SECTION
	var ready := ParkLay.prepare(old)
	var faces := PackedVector3Array()
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var at := func(x: int, z: int) -> Vector3:
		var top := ParkLay.height(ready, x, z, -1000.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 110.0, z), Vector3(x, 40.0, z), 1))
		var floor_y: float = hit.position.y if not hit.is_empty() else -1000.0
		return Vector3(x, top if top > floor_y + 0.1 else minf(floor_y, top) - 0.3, z)
	for x in range(130, 170):
		# Where the chute runs on past its head; further back the head lies over it.
		for z in range(40, 72):
			var a: Vector3 = at.call(x, z)
			var b: Vector3 = at.call(x + 1, z)
			var c: Vector3 = at.call(x + 1, z + 1)
			var d: Vector3 = at.call(x, z + 1)
			if minf(minf(a.y, b.y), minf(c.y, d.y)) > 50.0:
				faces.append_array([a, b, c, a, c, d])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.physics_material_override = GroundTouch.material()
	body.add_child(holder)
	_world.add_child(body)
