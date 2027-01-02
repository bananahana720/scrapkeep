extends SceneTree
# smoke: solo fixed-fps=90 timeout=300s
# guards: src/world/track_bells.gd hang stand_leg

# A rolling ball loses no speed to posts or kerbs: along way_bell through the bell gates, and over the edges between the
# yards mouth_water, mouth_hoist and mouth_wind and their siding roads.
# PLANT --plant-post -> [way_bell at 0 m, 18 m/s]: one post stands in the road again

const GameEvents := preload("res://src/core/game_events.gd")
const GreatRows := preload("res://src/world/great_rows.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkLand := preload("res://src/world/park/park_land.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Terrain := preload("res://src/world/terrain.gd")
const TrackBells := preload("res://src/world/track_bells.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const PARK := "park_track"
const OFFSETS: Array[float] = [-8.0, -6.0, -3.0, 0.0, 3.0, 6.0, 8.0]
const SPEEDS: Array[float] = [18.0, 40.0]
const BEFORE_M := 12.0
const AFTER_M := 12.0
# The gates on way_bell, by their place in the bell rows.
const FIRST_GATE := 0
const LAST_GATE := 4
# The most a ball may lose over the ground, and gain upward, in one tick, as in hanging_roads_roll_test.gd.
const MOST_LOSS_MPS := 4.0
const MOST_KICK_MPS := 10.5
# From a yard's middle, at x, z, to each side: [from, to] over the ground, rolled there and back.
const CROSSINGS := {
	"mouth_water": [
		[Vector2(-445, -46), Vector2(-405, -46)],
		[Vector2(-445, -40), Vector2(-405, -40)],
		[Vector2(-445, -34), Vector2(-405, -34)],
	],
	"mouth_hoist": [
		[Vector2(442, -146), Vector2(405, -146)],
		[Vector2(455, -116), Vector2(405, -116)],
		[Vector2(424, -140), Vector2(424, -80)],
	],
}
# The third yard is left toward the arch of its siding.
const ARCH_YARD := "mouth_wind"
const ARCH_SIDING := "wind"
const OUT_M := 30.0
const PLANT_ON_M := 6.0

var _t := T.new("siding_yards_roll_test")
var _world: Node3D
var _terrain: Terrain
var _tuning := Tuning.new()
var _worst := Vector2.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 90
	await _build()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % PARK))
	var runs := []
	_gates(runs, data)
	_yards(runs, data)
	await physics_frame
	await physics_frame
	await _roll(runs)
	_world.free()
	print("most lost in one tick %.2f m/s, most gained upward %.2f m/s" % [_worst.x, _worst.y])
	quit(_t.verdict())


# The park's ground and the bell gates: no machines, no weather.
func _build() -> void:
	var table := GDScript.new()
	table.source_code = "extends RefCounted\nconst DEFS := [{\"map\": \"%s\", \"stage\": 1, \"world\": 1}]\n" % PARK
	@warning_ignore("return_value_discarded")
	table.reload()
	_terrain = Terrain.new(table)
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	@warning_ignore("missing_await")
	_terrain.build(_world)
	_terrain.use(1)
	while not _terrain.is_ready(1) or not _terrain.rows_ready(1):
		await physics_frame
	for i in 3:
		await physics_frame
	var bells := TrackBells.new()
	_world.add_child(bells)
	# Nothing here rings them: only their solids are wanted.
	bells.set_physics_process(false)
	bells.hang(null, GreatRows.of(PARK).bells, _terrain.height)


func _gates(runs: Array, data: Dictionary) -> void:
	var line := PackedVector3Array()
	for row: Dictionary in data["land_rows"]:
		if row.get("id", "") == "way_bell":
			for p: Array in row["points"]:
				@warning_ignore("return_value_discarded")
				line.append(_point(p))
	@warning_ignore("return_value_discarded")
	_t.check("way_bell is a road", line.size() >= 2, str(line))
	var rows: Array = GreatRows.of(PARK).bells
	var first := _along(line, _bell(rows[FIRST_GATE]))
	var last := _along(line, _bell(rows[LAST_GATE]))
	var way := signf(last - first)
	for off in OFFSETS:
		for speed in SPEEDS:
			runs.append({"name": "way_bell at %.0f m, %.0f m/s" % [off, speed], "speed": speed,
				"from": _beside(line, first - way * BEFORE_M, off), "to": _beside(line, last + way * AFTER_M, off)})
	if T.plant_active("--plant-post"):
		_post(_beside(line, first + way * PLANT_ON_M, 0.0))


func _yards(runs: Array, data: Dictionary) -> void:
	var pads := {}
	for row: Dictionary in data["land_rows"]:
		if row["op"] == "pad":
			pads[row["id"]] = Vector3(row["at"][0], row["y"], row["at"][1])
	for yard: String in CROSSINGS:
		for pair: Array in CROSSINGS[yard]:
			var from: Vector2 = pair[0]
			var to: Vector2 = pair[1]
			_both(runs, yard, Vector3(from.x, pads[yard].y, from.y), Vector3(to.x, pads[yard].y, to.y))
	var wall_m := 0.0
	for siding: Dictionary in GreatRows.of(PARK).ball.sidings:
		if siding.id == ARCH_SIDING:
			wall_m = siding.wall_m
	var road := PackedVector3Array()
	for p: Array in ParkLand.way(data, "siding_" + ARCH_SIDING):
		@warning_ignore("return_value_discarded")
		road.append(_point(p))
	var middle: Vector3 = pads[ARCH_YARD]
	var toward := _beside(road, wall_m, 0.0) - middle
	_both(runs, ARCH_YARD, middle, middle + Vector3(toward.x, 0.0, toward.z).normalized() * OUT_M)


func _both(runs: Array, yard: String, a: Vector3, b: Vector3) -> void:
	for pair: Array in [[a, b], [b, a]]:
		var from: Vector3 = pair[0]
		var to: Vector3 = pair[1]
		for speed in SPEEDS:
			runs.append({"name": "%s from %.0f,%.0f to %.0f,%.0f, %.0f m/s" % [yard, from.x, from.z, to.x, to.z, speed],
				"from": from, "to": to, "speed": speed})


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


# A ball's place on the ground at x, z.
func _floor(at: Vector3) -> Vector3:
	return Vector3(at.x, _terrain.height(at.x, at.z) + Tuning.RADIUS + 0.02, at.z)


func _bell(row: Dictionary) -> Vector3:
	return Vector3(row.at[0], 0.0, row.at[1])


static func _point(p: Array) -> Vector3:
	return Vector3(p[0], p[2], p[1])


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


# The plant: a post as thick as a gate's leg in the middle of the road.
func _post(at: Vector3) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = 0.6
	shape.height = 6.0
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.add_child(holder)
	_world.add_child(body)
	body.position = Vector3(at.x, _terrain.height(at.x, at.z) + 2.0, at.z)
