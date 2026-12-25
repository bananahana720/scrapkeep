# smoke: solo timeout=1500s fixed-fps=90
extends SceneTree

# A ball that rolls slowly is never fetched. The player's own ball rolls at 4 m/s in the whole game: down each park's
# road from its start towards the landmark, through every water tube from mouth to way out, and four ways through every
# cave, where it also lies still. No step of it is under the park's ground, and the game sets it down nowhere.
# `-- --stage=4` asks one park. Where the road is a flight or a step too high for a slow ball, the test sets it on.
# PLANT --plant-low -> [is never fetched], each ride starts four metres under the ground

const Activities := preload("res://src/world/activities.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const WholePark := preload("res://tests/support/whole_park.gd")

const STAGES := 6
const SLOW := 4.0
const CARRIED_M := 2.0
# The Warden's fight opens near the landmark, and is not asked here.
const SHORT_OF_M := 120.0
const STUCK_S := 4.0
const STILL_S := 7.0
const CAVE_M := 32.0

var _t := T.new("park_net_slow_test")
var _game
var _player
var _terrain
var _set_on := 0
var _fetched := []
var _under_s := 0.0
var _longest := 0.0
var _under_at := Vector3.ZERO
var _last := Vector3.INF


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
	if stage > 0:
		await _park(stage)
		quit(_t.verdict())
		return
	var jobs := range(1, STAGES + 1).map(func(each: int) -> Dictionary:
		return {"script": "res://tests/park_net_slow_test.gd", "args": ["--stage=%d" % each] + Array(OS.get_cmdline_user_args())})
	for result: Dictionary in ChildRuns.run(jobs, 1400.0, 3):
		stage += 1
		for line in String(result["log"]).split("\n"):
			if "[slow]" in line or "-> FAIL" in line or "SCRIPT ERROR" in line:
				print(line)
		_t.check("stage %d: a slow ball is never fetched" % stage, result["code"] == 0 and not result["timed_out"])
	quit(_t.verdict())


func _park(stage: int) -> void:
	var whole := WholePark.new(self, "park_net_slow_%d" % stage)
	if not _t.check("stage %d stands" % stage, await whole.enter(stage)):
		whole.close()
		return
	_game = whole.game
	_terrain = whole.terrain
	_player = _game.player
	_player.source = Intent.Scripted.new()
	var id := String(_terrain.map().park["map"])
	# The caves come first: a roof falls in once the park's clock has run a few minutes.
	for row: Dictionary in _terrain.map().park["park_rows"]:
		if row.get("hole", false):
			await _cave(id, row)
	await _road(id)
	for spec: Dictionary in _terrain.map().contraptions:
		if spec["kind"] == WaterTube.KIND:
			await _tube(id, spec)
	whole.close()
	for i in 4:
		await physics_frame


func _road(id: String) -> void:
	var graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % id)
	var spawn: Vector2 = _terrain.map().spawn
	var node := ParkGraph.lattice_index(spawn.x, spawn.y)
	var steps := 0
	_begin(_on(graph, node))
	while graph.d_land[node] > SHORT_OF_M:
		var next := -1
		var flight := false
		for e in range(graph.off[node], graph.off[node + 1]):
			if graph.d_land[graph.to[e]] < (graph.d_land[node] if next < 0 else graph.d_land[next]):
				next = graph.to[e]
				flight = graph.ride[e] >= 0
		if next < 0:
			break
		steps += 1
		if flight or not await _roll_to(_on(graph, next)):
			_place(_on(graph, next))
		node = next
	_end("%s: the road, %d steps, %.0f m left" % [id, steps, graph.d_land[node]], steps > 20 and _set_on * 3 < steps, "set on %d times" % _set_on)


func _tube(id: String, spec: Dictionary) -> void:
	var course := WaterTube.Course.new(spec)
	var hz := Engine.physics_ticks_per_second
	var s: float = -course.mouth_m
	_begin(_bed(course, s))
	var stuck := 0.0
	var inside := 0
	while s < course.total - 1.0:
		var ball: Vector3 = _player.ball_position()
		var on := _bed(course, minf(s + 2.0, course.total))
		_player.body().linear_velocity = (on - ball).normalized() * SLOW
		await _step()
		inside += int(course.contains(_player.ball_position()))
		var ahead := s
		while ahead < course.total and _bed(course, ahead).distance_to(_player.ball_position()) > _bed(course, ahead + 0.25).distance_to(_player.ball_position()):
			ahead += 0.25
		stuck = 0.0 if ahead > s else stuck + 1.0 / hz
		s = ahead
		if stuck > STUCK_S:
			s = minf(s + 3.0, course.total)
			stuck = 0.0
			_place(_bed(course, s))
	_end("%s: %s, %.0f m" % [id, spec["id"], course.total + course.mouth_m], inside > STILL_S * hz, "inside for %.0f s, set on %d times" % [float(inside) / hz, _set_on])


# The lowest place of the bore, with a ball on it.
func _bed(course, s: float) -> Vector3:
	var low: Vector3 = Array(course.ring(s)).reduce(func(least: Vector3, at: Vector3) -> Vector3: return at if at.y < least.y else least)
	return low + Vector3.UP * (Tuning.RADIUS + 0.05)


func _cave(id: String, row: Dictionary) -> void:
	var middle := Vector3(row["at"][0], 0.0, row["at"][-1])
	var roof := _hit(Vector3(middle.x, _terrain.floor_height(middle.x, middle.z) + 20.0, middle.z))
	var floor_at := _hit(roof + Vector3.DOWN * 0.5)
	# A roof that falls in later has no room under it before, and is ridden on top.
	var falls: bool = _terrain.map().park["event_rows"].any(func(event: Dictionary) -> bool: return event["kind"] == "cave_in" and event["site"] == row["id"])
	if falls and roof.is_finite() and not floor_at.is_finite():
		floor_at = roof
	elif not (roof.is_finite() and floor_at.is_finite() and roof.y - floor_at.y > 3.0):
		_t.check("%s: the cave %s has a roof and a floor" % [id, row["id"]], false, "%s, %s" % [roof, floor_at])
		return
	var from := floor_at + Vector3.UP * (Tuning.RADIUS + 0.05)
	_begin(from)
	for tick in roundi(STILL_S * Engine.physics_ticks_per_second):
		_player.body().linear_velocity = Vector3(0.0, _player.body().linear_velocity.y, 0.0)
		await _step()
	var longest := 0.0
	for k in 4:
		_place(from)
		var way := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 4.0) * SLOW
		for tick in roundi(CAVE_M / SLOW * Engine.physics_ticks_per_second):
			_player.body().linear_velocity = Vector3(way.x, _player.body().linear_velocity.y, way.z)
			await _step()
		longest = maxf(longest, _flat(_player.ball_position(), from))
	_end("%s: the cave %s, four ways" % [id, row["id"]], longest > 10.0, "farthest %.0f m, roof %.1f m over the floor" % [longest, roof.y - floor_at.y])


func _hit(from: Vector3) -> Vector3:
	return root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 80.0, 1)).get("position", Vector3.INF)


func _on(graph, node: int) -> Vector3:
	return Vector3(graph.px[node], graph.py[node] + Tuning.RADIUS + 0.1, graph.pz[node])


# Whether the ball got there by itself.
func _roll_to(to: Vector3) -> bool:
	var left := (_flat(_player.ball_position(), to) / SLOW) + STUCK_S
	while left > 0.0:
		var ball: Vector3 = _player.ball_position()
		if _flat(ball, to) < 1.5:
			return absf(ball.y - to.y) < 6.0
		var way := Vector3(to.x - ball.x, 0.0, to.z - ball.z).normalized() * SLOW
		_player.body().linear_velocity = Vector3(way.x, _player.body().linear_velocity.y, way.z)
		await _step()
		left -= 1.0 / Engine.physics_ticks_per_second
	return false


func _step() -> void:
	if _game.run.hp > 0.0:
		_game.run.hp = _game.run.max_hp
	await physics_frame
	var here: Vector3 = _player.ball_position()
	if _last.is_finite() and here.distance_to(_last) > CARRIED_M:
		_fetched.append("%s to %s" % [_last.snappedf(0.1), here.snappedf(0.1)])
	_last = here
	_under_s = _under_s + 1.0 / Engine.physics_ticks_per_second if _terrain.under_ground(here) else 0.0
	if _under_s > _longest:
		_longest = _under_s
		_under_at = here


func _place(at: Vector3) -> void:
	_player.reset_to(at)
	_last = Vector3.INF
	_set_on += 1


func _begin(at: Vector3) -> void:
	_place(at + Vector3.DOWN * 4.0 if T.plant_active("--plant-low") else at)
	_set_on = 0
	_fetched.clear()
	_under_s = 0.0
	_longest = 0.0


func _end(where: String, rolled: bool, how: String) -> void:
	print("[slow] %s: %s, fetched %d times %s, longest under the ground %.2f s at %s" % [where, how, _fetched.size(), _fetched.slice(0, 3), _longest, _under_at.snappedf(0.1)])
	_t.check("%s: the slow ball rolled it" % where, rolled, how)
	_t.check("%s: a slow ball is never fetched" % where, _fetched.is_empty(), str(_fetched.slice(0, 3)))
	_t.check("%s: and is never under the ground" % where, _longest == 0.0, "%.2f s" % _longest)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
