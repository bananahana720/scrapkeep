# smoke: solo timeout=900s fixed-fps=90
extends SceneTree

# A ball that was lost never comes back into a marked blow while the park remembers a place without one. In the running game,
# in all six parks at 90 physics steps a second and in the Pit at 60 and 120 too: a ball rolls along the road, falls
# deep below the floor, and the net sets it back.
#   - with a mark on the place it would take, it comes back to another one, clear of the mark;
#   - with a mark on every place, it comes back to the one whose blow lands last.
# `-- --stage=3 --rate=60` asks one park at one rate.
# PLANT --plant-unmarked -> [comes back clear of the mark]: the mark is not one the game counts as a danger
# PLANT --plant-hurried -> [comes back where the blow lands last]: that blow comes first after all

const Activities := preload("res://src/world/activities.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")
const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const WholePark := preload("res://tests/support/whole_park.gd")

const JOBS := [[1, 90], [2, 90], [3, 90], [4, 90], [5, 90], [6, 90], [3, 60], [3, 120]]
const RIDES := 4
const SPEED := 18.0
const RIDE_S := 5.0
const FALLEN_M := 14.5
const FALL := 25.0
const BACK_S := 1.0
const MARK_M := 3.0
# The first blow lands after this long, each other one this much later.
const FIRST_S := 1.0
const LATER_S := 0.5

var _t := T.new("park_net_marks_test")
var _hz := 90
var _game
var _player
var _terrain
var _graph
var _backs := 0
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
		if arg.begins_with("--rate="):
			_hz = int(arg.trim_prefix("--rate="))
	if stage > 0:
		Engine.physics_ticks_per_second = _hz
		await _park(stage)
		quit(_t.verdict())
		return
	var jobs := JOBS.map(func(job: Array) -> Dictionary:
		return {"script": "res://tests/park_net_marks_test.gd", "fps": job[1], "args": ["--stage=%d" % job[0], "--rate=%d" % job[1]] + Array(OS.get_cmdline_user_args())})
	var i := 0
	for result: Dictionary in ChildRuns.run(jobs, 400.0, 3):
		for line in String(result["log"]).split("\n"):
			if "[marks]" in line or "-> FAIL" in line or "SCRIPT ERROR" in line:
				print(line)
		_t.check("stage %d at %d Hz: a lost ball comes back out of harm" % JOBS[i], result["code"] == 0 and not result["timed_out"] and not "SCRIPT ERROR" in result["log"])
		i += 1
	quit(_t.verdict())


func _park(stage: int) -> void:
	var whole := WholePark.new(self, "park_net_marks_%d_%d" % [stage, _hz])
	if not _t.check("stage %d stands" % stage, await whole.enter(stage)):
		whole.close()
		return
	_game = whole.game
	_player = _game.player
	_terrain = whole.terrain
	_rng.seed = 7
	_graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % _terrain.map().park["map"])
	_game.flow.fall.back.connect(func(_shown: bool) -> void: _backs += 1)
	var good := range(_graph.SIDE * _graph.SIDE).filter(func(node: int) -> bool: return SafeGround.good(_graph, _terrain.map().play_rect, node))
	var name := "stage %d, %d Hz: a lost ball" % [stage, _hz]
	var hit := []
	var early := []
	var asked := 0
	var rides := 0
	while asked < RIDES and rides < 3 * RIDES:
		rides += 1
		await _ride(good[_rng.randi() % good.size()])
		var places := _roomy()
		if places.size() < 2:
			continue
		asked += 1
		var from: Vector3 = _player.ball_position()
		var marks := [_mark(_nearest(places, from), FIRST_S, not T.plant_active("--plant-unmarked"))]
		var at := await _lose(from)
		var gap: float = marks[0].gap_to(at)
		print("[marks] %s: %d places, back %.0f m off, %.1f m from the mark" % [name, places.size(), at.distance_to(from), gap])
		if _backs != 1 or gap < _game.world.HARM_CLEAR_M:
			hit.append("%d times back, %.1f m from the mark at %s" % [_backs, gap, at])
		marks.pop_back().free()
		await _ride(good[_rng.randi() % good.size()])
		places = _roomy()
		if places.is_empty():
			continue
		from = _player.ball_position()
		# The farther off, the sooner the blow, but for the farthest of all.
		places.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(Vector2(from.x, from.z)) > b.distance_to(Vector2(from.x, from.z)))
		var last: Vector2 = places.pop_front()
		for place: Vector2 in places:
			marks.append(_mark(place, FIRST_S + LATER_S * marks.size(), true))
		marks.append(_mark(last, FIRST_S * 0.5 if T.plant_active("--plant-hurried") else FIRST_S + LATER_S * marks.size(), true))
		at = await _lose(from)
		if _backs != 1 or Vector2(at.x, at.z).distance_to(last) > MARK_M:
			early.append("%d times back at %s, the last blow at %s" % [_backs, at, last])
		for mark: Node in marks:
			mark.free()
	_t.eq("stage %d: rides that left the net a choice" % stage, asked, RIDES)
	_t.check(name + " comes back clear of the mark", hit.is_empty(), str(hit))
	_t.check(name + " comes back where the blow lands last, with a mark on every place", early.is_empty(), str(early))
	whole.close()
	for i in 4:
		await physics_frame


func _roomy() -> Array:
	return _terrain.kept_places().filter(func(place: Vector2) -> bool: return _terrain.has_room(place, true))


static func _nearest(places: Array, ball: Vector3) -> Vector2:
	return places.reduce(func(a: Vector2, b: Vector2) -> Vector2: return a if a.distance_to(Vector2(ball.x, ball.z)) <= b.distance_to(Vector2(ball.x, ball.z)) else b)


func _mark(place: Vector2, seconds: float, counts: bool) -> Node3D:
	var ring: Node3D = Telegraph.ring(_game.world, _terrain, Threat.Type.INSTANT, _terrain.drop_point(place.x, place.y, 0.0), MARK_M)
	ring.warn_seconds = seconds
	ring.set_progress(0.0)
	if counts:
		ring.add_to_group(Threat.GROUP)
	else:
		ring.remove_from_group(Threat.GROUP)
	return ring


# Where the net sets the ball down.
func _lose(from: Vector3) -> Vector3:
	_backs = 0
	_player.body().teleport(Vector3(from.x, _terrain.floor_height(from.x, from.z) - FALLEN_M, from.z), Vector3.DOWN * FALL)
	for i in roundi(BACK_S * _hz):
		await physics_frame
		if _backs > 0:
			break
	return _player.ball_position()


# Along the road to the landmark from here.
func _ride(from: int) -> void:
	var goal := from
	_player.reset_to(_terrain.drop_point(_graph.px[from], _graph.pz[from], 1.1))
	for i in roundi(RIDE_S * _hz):
		var ball: Vector3 = _player.ball_position()
		while Vector2(_graph.px[goal] - ball.x, _graph.pz[goal] - ball.z).length() < 8.0:
			var next := -1
			var best: float = _graph.d_land[goal]
			for e in range(_graph.off[goal], _graph.off[goal + 1]):
				var to: int = _graph.to[e]
				if _graph.ride[e] < 0 and _graph.node_flags[to] & ParkGraph.OPEN and _graph.d_land[to] < best:
					best = _graph.d_land[to]
					next = to
			if next < 0:
				break
			goal = next
		var way := Vector3(_graph.px[goal] - ball.x, 0.0, _graph.pz[goal] - ball.z).normalized()
		_player.body().linear_velocity = Vector3(way.x * SPEED, _player.body().linear_velocity.y, way.z * SPEED)
		await physics_frame
