extends SceneTree

# What a park keeps of the ground a ball rolled over, in all six parks. Many balls roll along the ways the park's graph
# leads, each lying on whatever is highest there within a few metres, a body's top or the ground. After every roll the
# place given back lies on the ground, has room, is near the ball's last place, and the ball comes back with its speed.
# Beside it runs the rule without those two questions, so both distances can be read side by side.
# A second round rolls only over spots where something solid stands on ground the park calls good.
# A body that rises over the newest place sends the ball to an older one, and with everything shut to the start.
# PLANT --plant-shut -> [the stage's start stays rare], no place has room

const Activities := preload("res://src/world/activities.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const PARKS := [["park_dam", "park_crown"], ["park_flume", "park_islands"], ["park_pit", "park_sinkhole"]]
const BALLS := 200
const LOOKS := 10
const SPEED := 16.0
const LIFT_M := 4.0
const FARTHER_M := 12.0
const BALL_MEETS := 1 | 4

var _t := T.new("park_net_kept_test")
var _rng := RandomNumberGenerator.new()
var _terrain
var _graph


func _initialize() -> void:
	_rng.seed = 24
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--parks="):
			for id in arg.trim_prefix("--parks=").split(","):
				await _park(id)
			quit(_t.verdict())
			return
	var base := OS.get_user_data_dir().path_join("net-kept-%d" % OS.get_process_id())
	var passed := Array(OS.get_cmdline_user_args())
	var jobs := PARKS.map(func(ids: Array) -> Dictionary:
		return {"script": "res://tests/park_net_kept_test.gd", "home": base.path_join(ids[0]), "args": ["--parks=" + ",".join(ids)] + passed})
	var i := 0
	for result: Dictionary in ChildRuns.run(jobs, 240.0):
		for line in String(result["log"]).split("\n"):
			if "[kept]" in line or "-> FAIL" in line or "SCRIPT ERROR" in line:
				print(line)
		_t.check("%s keep only places with room on the ground" % " and ".join(PARKS[i]), result["code"] == 0 and not result["timed_out"])
		i += 1
	ChildRuns.remove_tree(base)
	quit(_t.verdict())


func _table(id: String):
	var script := GDScript.new()
	script.source_code = "extends RefCounted\nconst DEFS := [{\"map\": \"%s\", \"stage\": 1, \"world\": 1}]\n" % id
	script.reload()
	return script


func _park(id: String) -> void:
	_terrain = Terrain.new(_table(id))
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	_terrain.build(world)
	_terrain.use(1)
	while not _terrain.is_ready(1) or not _terrain.rows_ready(1):
		await physics_frame
	_terrain.finish_scatter(1)
	for i in 4:
		await physics_frame
	_graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % id)
	var good := range(_graph.SIDE * _graph.SIDE).filter(func(n: int) -> bool: return SafeGround.good(_graph, _terrain.map().play_rect, n))
	var level := good.filter(func(n: int) -> bool: return _terrain.has_room(_at(n)))
	print("[kept] %s: %d good nodes, %d of them without room for a ball" % [id, good.size(), good.size() - level.size()])
	var some := []
	for i in BALLS:
		some.append(good[_rng.randi() % good.size()])
	_rolls(id, "anywhere", some)
	var in_something := good.filter(func(n: int) -> bool: return not _terrain.has_room(_at(n)))
	if not in_something.is_empty():
		_rolls(id, "over bodies", in_something.slice(0, BALLS))
	_risen(id, level)
	world.queue_free()
	for i in 4:
		await physics_frame


func _at(node: int) -> Vector2:
	return Vector2(_graph.px[node], _graph.pz[node])


func _rolls(id: String, name: String, nodes: Array) -> void:
	var starts := 0
	var old_starts := 0
	var bad := []
	var slow := 0
	var off := []
	var old_off := []
	var old_bad := 0
	var on_top := []
	for node: int in nodes:
		var room := (func(_place) -> bool: return false) if T.plant_active("--plant-shut") else Callable(_terrain, "has_room")
		var keeper = _keeper(Callable(_terrain, "on_ground"), room)
		var old = _keeper(func(_ball) -> bool: return true, func(_place) -> bool: return true)
		var grounded = _keeper(Callable(_terrain, "on_ground"), func(_place) -> bool: return true)
		var lay := {}
		var way := Vector2.from_angle(_rng.randf() * TAU)
		var speed := _rng.randf_range(8.0, 2.0 * SPEED)
		var last := _at(node)
		# The node itself is the third look, so the roll leads over it.
		for look in LOOKS:
			var on := _at(node) + way * speed * SafeGround.LOOK_EVERY_S * (look - 2)
			var ball := _lying(on)
			if not ball.is_finite():
				continue
			last = on
			lay[on] = ball
			for one in [keeper, old, grounded]:
				one.roll(SafeGround.LOOK_EVERY_S, ball, Vector3(way.x, 0.0, way.y) * speed, true)
		var spawn: Vector2 = _terrain.map().spawn
		if lay.has(grounded.place()) and not _terrain.on_ground(lay[grounded.place()]):
			on_top.append(grounded.place())
		if old.place() == spawn:
			old_starts += 1
		else:
			old_off.append(old.place().distance_to(last))
			old_bad += int(not _terrain.has_room(old.place()))
		if keeper.place() == spawn:
			starts += 1
			continue
		off.append(keeper.place().distance_to(last))
		if not _terrain.has_room(keeper.place()):
			bad.append(keeper.place())
		slow += int(absf(keeper.velocity().length() - maxf(speed, SafeGround.SPEED_MIN)) > 0.01)
	off.sort()
	old_off.sort()
	var middle := func(of: Array) -> float: return of[of.size() / 2] if not of.is_empty() else INF
	var late := func(of: Array) -> float: return of[of.size() * 9 / 10] if not of.is_empty() else INF
	print("[kept] %s %s: %d balls, back %.1f m off in the middle and %.1f m for the farthest tenth (%.1f and %.1f by the plain rule), start %d times (%d), no room %d (%d)"
		% [id, name, nodes.size(), middle.call(off), late.call(off), middle.call(old_off), late.call(old_off), starts, old_starts, bad.size(), old_bad])
	_t.check("%s, %s: every place given back has room" % [id, name], bad.is_empty(), str(bad.slice(0, 4)))
	_t.check("%s, %s: no place is kept from a ball on top of something" % [id, name], on_top.is_empty(), str(on_top.slice(0, 4)))
	_t.check("%s, %s: with the speed it had" % [id, name], slow == 0, str(slow))
	if name == "anywhere":
		_t.check("%s: as near as before" % id, middle.call(off) <= middle.call(old_off) + FARTHER_M, "%.1f m, %.1f m" % [middle.call(off), middle.call(old_off)])
		_t.check("%s: the stage's start stays rare" % id, starts <= old_starts + nodes.size() / 20, "%d of %d, %d before" % [starts, nodes.size(), old_starts])


# Where a ball lies there, on the highest thing up to LIFT_M over the ground.
func _lying(on: Vector2) -> Vector3:
	var from: Vector3 = _terrain.drop_point(on.x, on.y, LIFT_M)
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = BALL_MEETS
	query.transform.origin = from
	query.motion = Vector3.DOWN * LIFT_M * 1.5
	var part := root.get_world_3d().direct_space_state.cast_motion(query)[0]
	return from + query.motion * part if part < 1.0 else Vector3.INF


func _keeper(lies: Callable, room: Callable):
	return SafeGround.new(_graph, _terrain.map().play_rect, _terrain.map().spawn, _terrain.entry_heading(1), _terrain.free_run, [], lies, room)


# Bodies that rise after the ball rolled: over its newest place, then over all of them.
func _risen(id: String, level: Array) -> void:
	var shut := []
	var keeper = _keeper(func(_ball) -> bool: return true, func(place: Vector2) -> bool: return not place in shut)
	var spawn: Vector2 = _terrain.map().spawn
	for node: int in level.slice(0, 3 * SafeGround.KEPT):
		keeper.roll(SafeGround.LOOK_EVERY_S, Vector3(_graph.px[node], _graph.py[node] + Tuning.RADIUS, _graph.pz[node]), Vector3.RIGHT * SPEED, true)
	var given := []
	while keeper.place() != spawn and given.size() < 2 * SafeGround.KEPT:
		given.append(keeper.place())
		shut.append(keeper.place())
	_t.check("%s: with its newest place shut the ball goes to an older one, at last to the start" % id, given.size() == SafeGround.KEPT, str(given.size()))
	_t.check("%s: and leaves the start along the stage's own way" % id, keeper.velocity().normalized().dot(_terrain.entry_heading(1).normalized()) > 0.99)
