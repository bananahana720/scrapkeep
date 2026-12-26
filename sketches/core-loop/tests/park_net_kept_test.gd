extends SceneTree

# What a park keeps of the ground a ball rolled over, in all six parks, each with everything the game builds there. Many balls roll along the ways the park's graph
# leads, each lying on whatever is highest there within a few metres, a body's top or the ground. After every roll the
# place given back lies on the ground, has room, is near the ball's last place, and the ball comes back with its speed.
# Beside it runs the rule without those two questions, so both distances can be read side by side.
# A second round rolls only over spots where something solid stands on ground the park calls good.
# A body that rises over the newest place sends the ball to an older one, and with everything shut to the start.
# In the Flume a leaf of the drum's gate that has swung up over a place takes its room, and a leaf lying flat or a machine
# there does not.
# In the Pit the hoist's skips and ramps are hollow and open below. No place under one has room, with the skip up, down and
# between, and beside them there is room.
# A third round rolls against the road, at 200 places in each park, and the ball is lost beside it. It comes back turned by
# no more than a right angle from the way it rolled, with its speed, and no deep drop lies in its line.
# PLANT --plant-shut -> [the stage's start stays rare]: no place has room
# PLANT --plant-road-only -> [turned by a right angle at most]: the road's own way, whichever way the ball rolled

const BackPlaces := preload("res://src/world/back_places.gd")
const Activities := preload("res://src/world/activities.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const FlumeGate := preload("res://src/combat/flume_gate.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const HoistRig := preload("res://src/combat/pit_hoist_rig.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Warden := preload("res://src/combat/warden.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const WholePark := preload("res://tests/support/whole_park.gd")

const PARKS := [["park_dam", "park_crown"], ["park_flume", "park_islands"], ["park_pit", "park_sinkhole"]]
const BALLS := 200
const LOOKS := 10
const SPEED := 16.0
const SLOW_M := 3.0
const SLOW_STEPS := 24
const LIFT_M := 4.0
const FARTHER_M := 12.0
const BALL_MEETS := 1 | 4
const MACHINES := 4
# Two places that lie under a skip.
const HOISTS := {"park_pit": [Vector2(12.53, 216.14), Vector2(-12.98, 216.29)]}
const BESIDE_M := 45.0
# The middle of a drum with a gate, and a place on the floor its leaves sweep.
const GATES := {"park_flume": {"drum": Vector2(230.0, 480.0), "place": Vector2(264.0, 488.7)}}

# Nodes of the road a ball rolls over against it.
const AGAINST := 8
const TURNED_DEG := 90.1

var _t := T.new("park_net_kept_test")
var _rng := RandomNumberGenerator.new()
var _terrain
var _stage := 0
var _graph


func _initialize() -> void:
	_rng.seed = 24
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("--rate="))
	print("[kept] physics at %d a second" % Engine.physics_ticks_per_second)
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


func _park(id: String) -> void:
	var whole := WholePark.new(self, "park_net_kept_%s" % id)
	_stage = WholePark.stage_of(id)
	if not _t.check("%s stands with everything the game puts there" % id, await whole.enter(_stage)):
		whole.close()
		return
	_terrain = whole.terrain
	var world: Node3D = _terrain.geometry_root(_stage)
	var added := whole.added()
	print("[kept] %s: solid beside the terrain %s" % [id, added])
	for spec: Dictionary in _terrain.map().contraptions:
		if spec["kind"] == WaterTube.KIND:
			_t.check("%s: %s stands" % [id, spec["id"]], get_nodes_in_group(WaterTube.GROUP).any(func(tube: Node) -> bool: return tube.name == spec["id"]))
	_graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % id)
	var good := range(_graph.SIDE * _graph.SIDE).filter(func(n: int) -> bool: return SafeGround.good(_graph, _terrain.map().play_rect, n))
	var level := good.filter(func(n: int) -> bool: return _terrain.has_room(_at(n)))
	_touched(id, good)
	var some := []
	for i in BALLS:
		some.append(good[_rng.randi() % good.size()])
	_rolls(id, "anywhere", some)
	var in_something := good.filter(func(n: int) -> bool: return not _terrain.has_room(_at(n)))
	if not in_something.is_empty():
		_rolls(id, "over bodies", in_something.slice(0, BALLS))
	_risen(id, level)
	_spread(id, level)
	_nearest(id, level)
	_against(id, good)
	_never_under(id)
	_t.check("%s: asked for room, the park looked" % id, WholePark.asked(_terrain) > 0, "%d times" % WholePark.asked(_terrain))
	if HOISTS.has(id):
		await _under_skips(id, whole.game.flow.warden)
	if GATES.has(id):
		await _leaf(id, world)
	whole.close()
	for i in 4:
		await physics_frame


# A ball lost anywhere comes back to the nearest place kept, and to the nearest but one when something stands on that.
func _nearest(id: String, level: Array) -> void:
	var wrong := []
	for i in BALLS:
		var shut := []
		var keeper = _keeper(func(_ball) -> bool: return true, func(place, _machines) -> bool: return place not in shut, AnyWay)
		for at: Vector2 in _line_from(level[_rng.randi() % level.size()]):
			keeper.roll(SafeGround.LOOK_EVERY_S, Vector3(at.x, _graph.py[ParkGraph.lattice_index(at.x, at.y)] + 1.0, at.y), Vector3.RIGHT * 20.0, true)
		var lost := _at(level[_rng.randi() % level.size()])
		var kept: Array = keeper.places()
		kept.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(lost) < b.distance_to(lost))
		for k in mini(2, kept.size()):
			if absf(keeper.place(lost).distance_to(lost) - kept[k].distance_to(lost)) > 0.01:
				wrong.append("%s for a ball lost at %s, not %s" % [keeper.place(lost), lost, kept[k]])
			shut.append(kept[k])
	_t.check("%s: a lost ball comes back to the nearest place kept that has room" % id, wrong.is_empty(), str(wrong.slice(0, 3)))


# Asks only which place is near and has room, not which way a ball heads there.
class AnyWay extends SafeGround:
	func _onward(_at: Vector2, ways: Array, _far: float) -> Vector3:
		return ways[0]


# The road's own way, as if the ball had none.
class RoadOnly extends SafeGround:
	func _onward(at: Vector2, ways: Array, far: float) -> Vector3:
		_way = Vector3.ZERO
		return super(at, ways, far)


func _against(id: String, good: Array) -> void:
	var made: GDScript = RoadOnly if T.plant_active("--plant-road-only") else SafeGround
	var turns := []
	var away := []
	var wrong := []
	var slow := 0
	var starts := 0
	var falls := []
	while turns.size() < BALLS:
		var road: Array = _road_from(good[_rng.randi() % good.size()])
		if road.size() < 4:
			continue
		road.reverse()
		var keeper = made.new(_graph, _terrain.map().play_rect, _terrain.map().spawn, _terrain.entry_heading(_stage), _terrain.free_run,
			BackPlaces.of(id), _terrain.on_ground, _terrain.has_room)
		var speed := _rng.randf_range(8.0, 40.0)
		var way := Vector3.ZERO
		for i in range(1, road.size()):
			var step := _at(road[i]) - _at(road[i - 1])
			way = Vector3(step.x, 0.0, step.y).normalized()
			keeper.roll(SafeGround.LOOK_EVERY_S, _graph.position(road[i]) + Vector3.UP * Tuning.RADIUS, way * speed, true)
		var side := way.cross(Vector3.UP) * _rng.randf_range(-60.0, 60.0)
		var lost := _at(road[-1]) + Vector2(side.x, side.z)
		var at: Vector2 = keeper.place(lost)
		var back: Vector3 = keeper.velocity(lost)
		var turn := rad_to_deg(way.angle_to(back.normalized()))
		turns.append(turn)
		away.append(at.distance_to(_at(road[-1])))
		starts += int(at == _terrain.map().spawn)
		slow += int(absf(back.length() - maxf(speed, SafeGround.SPEED_MIN)) > 0.01)
		if turn > TURNED_DEG:
			wrong.append("%.0f degrees at %s" % [turn, at])
		var drop := _drop_ahead(at, back.normalized())
		if drop > SafeGround.ROOM_M:
			falls.append("%.0f m at %s" % [drop, at])
	turns.sort()
	away.sort()
	print("[kept] %s against the road: %d balls, turned %.0f degrees in the middle, %.0f for the farthest tenth, %.0f at most, %d by less than 1; back %.1f m off in the middle, %.1f m for the farthest tenth; start %d times; a drop ahead %d"
		% [id, turns.size(), turns[turns.size() / 2], turns[turns.size() * 9 / 10], turns[-1], turns.filter(func(turn: float) -> bool: return turn < 1.0).size(),
			away[away.size() / 2], away[away.size() * 9 / 10], starts, falls.size()])
	_t.check("%s: a ball lost while it rolls against the road is turned by a right angle at most" % id, wrong.is_empty(), "%d of %d, %s" % [wrong.size(), turns.size(), wrong.slice(0, 4)])
	_t.check("%s: and comes back with the speed it had" % id, slow == 0, str(slow))
	_t.check("%s: and heads for no drop" % id, falls.is_empty(), "%d of %d, %s" % [falls.size(), turns.size(), falls.slice(0, 4)])


# The nodes a road leads over from here towards the landmark, on the ground.
func _road_from(node: int) -> Array:
	var out := [node]
	while out.size() < AGAINST:
		var next := -1
		var best: float = _graph.d_land[out[-1]]
		for e in range(_graph.off[out[-1]], _graph.off[out[-1] + 1]):
			var to: int = _graph.to[e]
			if _graph.ride[e] < 0 and _graph.node_flags[to] & ParkGraph.OPEN and _graph.d_land[to] < best:
				best = _graph.d_land[to]
				next = to
		if next < 0:
			break
		out.append(next)
	return out


# How far the ground falls below a place within the first metres of a way.
func _drop_ahead(at: Vector2, way: Vector3) -> float:
	var deep := 0.0
	for step in int(SafeGround.AHEAD_M / 2.0):
		deep = maxf(deep, _terrain.height(at.x, at.y) - _terrain.height(at.x + way.x * step * 2.0, at.y + way.z * step * 2.0))
	return deep


# Up to twelve good places in a row, 8 m apart, from a node on.
func _line_from(node: int) -> Array:
	var out := []
	for k in 12:
		var at := _at(node) + Vector2(k * 8.0, 0.0)
		if SafeGround.good(_graph, _terrain.map().play_rect, ParkGraph.lattice_index(at.x, at.y)):
			out.append(at)
	return out


# What the park leads a ball over is never under its ground: every open node, and the bed of every water tube.
func _never_under(id: String) -> void:
	var under := []
	var asked := 0
	for node in _graph.SIDE * _graph.SIDE:
		if _graph.node_flags[node] & ParkGraph.OPEN == 0 or not is_finite(_graph.d_land[node]):
			continue
		asked += 1
		var ball := Vector3(_graph.px[node], _graph.py[node] + Tuning.RADIUS, _graph.pz[node])
		if _terrain.under_ground(ball):
			under.append(ball)
	for spec: Dictionary in _terrain.map().contraptions:
		if spec["kind"] != WaterTube.KIND:
			continue
		var course := WaterTube.Course.new(spec)
		for s in WaterTube.Course.stations(-course.mouth_m, course.total):
			asked += 1
			var bed: Vector3 = Array(course.ring(s)).reduce(func(low: Vector3, at: Vector3) -> Vector3: return at if at.y < low.y else low)
			if _terrain.under_ground(bed + Vector3.UP * Tuning.RADIUS):
				under.append("%s at %.0f m: %s" % [spec["id"], s, bed])
	print("[kept] %s: %d places a park leads over, %d under its ground %s" % [id, asked, under.size(), under.slice(0, 6)])
	_t.check("%s: nothing the park leads a ball over is under its ground" % id, asked > 100 and under.is_empty(), "%d of %d" % [under.size(), asked])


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
		var room := (func(_place, _machines) -> bool: return false) if T.plant_active("--plant-shut") else Callable(_terrain, "has_room")
		var keeper = _keeper(Callable(_terrain, "on_ground"), room)
		var old = _keeper(func(_ball) -> bool: return true, func(_place, _machines) -> bool: return true)
		var grounded = _keeper(Callable(_terrain, "on_ground"), func(_place, _machines) -> bool: return true)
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


func _keeper(lies: Callable, room: Callable, made: GDScript = SafeGround):
	return made.new(_graph, _terrain.map().play_rect, _terrain.map().spawn, _terrain.entry_heading(_stage), _terrain.free_run, [], lies, room)


# Bodies that rise after the ball rolled: over its newest place, then over all of them.
func _risen(id: String, level: Array) -> void:
	var shut := []
	var manned := []
	var keeper = _keeper(func(_ball) -> bool: return true, func(place: Vector2, machines: bool) -> bool: return not place in shut and not (machines and place in manned), AnyWay)
	var spawn: Vector2 = _terrain.map().spawn
	var apart := []
	for node: int in level:
		if apart.size() < 3 * SafeGround.KEPT and apart.all(func(other: int) -> bool: return _at(other).distance_to(_at(node)) >= SafeGround.APART_M):
			apart.append(node)
	for node: int in apart:
		keeper.roll(SafeGround.LOOK_EVERY_S, Vector3(_graph.px[node], _graph.py[node] + Tuning.RADIUS, _graph.pz[node]), Vector3.RIGHT * SPEED, true)
	var newest: Array = keeper.places()
	manned.append_array(newest.slice(0, 3))
	_t.eq("%s: past machines the ball goes to the newest place free of them" % id, keeper.place(), newest[3])
	manned.append_array(newest)
	_t.eq("%s: with a machine on every place it goes to the newest" % id, keeper.place(), newest[0])
	var given := []
	while keeper.place() != spawn and given.size() < 2 * SafeGround.KEPT:
		given.append(keeper.place())
		shut.append(keeper.place())
	_t.check("%s: with its newest place shut the ball goes to an older one, at last to the start" % id, given.size() == SafeGround.KEPT, str(given.size()))
	_t.check("%s: and leaves the start along the stage's own way" % id, keeper.velocity().normalized().dot(_terrain.entry_heading(_stage).normalized()) > 0.99)


# What took the room at the places that have none. The ground is not among it.
func _touched(id: String, good: Array) -> void:
	var by_ground := 0
	var none := 0
	var names := {}
	for node: int in good:
		var hits := _touching(_terrain.drop_point(_graph.px[node], _graph.pz[node]))
		var bodies := hits.filter(func(name: String) -> bool: return not name.begins_with("Tile"))
		by_ground += int(not hits.is_empty() and bodies.is_empty())
		if _terrain.has_room(_at(node)):
			continue
		none += 1
		for name: String in bodies if not bodies.is_empty() else ["inside of something hollow"]:
			names[name] = names.get(name, 0) + 1
	var most := names.keys()
	most.sort_custom(func(a: String, b: String) -> bool: return names[a] > names[b])
	print("[kept] %s: %d good nodes, %d without room by a body, %d more touch only the ground; most by %s"
		% [id, good.size(), none, by_ground, most.slice(0, 8).map(func(name: String) -> String: return "%s %d" % [name, names[name]])])
	_t.check("%s: a place that only the ground touches has room" % id, not good.any(func(node: int) -> bool:
		var hits := _touching(_terrain.drop_point(_graph.px[node], _graph.pz[node]))
		return not hits.is_empty() and hits.all(func(name: String) -> bool: return name.begins_with("Tile")) and _covered(node) == false and not _terrain.has_room(_at(node))))


func _covered(node: int) -> bool:
	var from: Vector3 = _terrain.drop_point(_graph.px[node], _graph.pz[node])
	return not root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 12.0, 1)).is_empty()


# What a ball there touches, each body once, by the name of the thing it belongs to.
func _touching(at: Vector3) -> Array:
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	query.transform.origin = at
	var out := []
	for hit: Dictionary in root.get_world_3d().direct_space_state.intersect_shape(query, 16):
		var body: Node = hit["collider"]
		var name := String(body.name) if String(body.name).begins_with("Tile") else "%s/%s" % [body.get_parent().get_parent().name, body.get_parent().name]
		if not name in out:
			out.append(name)
	return out


# A slow ball, and one that turns on a spot: the places kept reach far enough back.
func _spread(id: String, good: Array) -> void:
	var line := []
	var spot := []
	for node: int in good:
		if line.is_empty():
			for k in 8:
				var way := Vector2.from_angle(k * TAU / 8.0)
				var along := range(SLOW_STEPS).map(func(step: int) -> Vector2: return _at(node) + way * SLOW_M * step)
				if along.all(_is_good):
					line = along
					break
		if spot.is_empty():
			var round := range(SLOW_STEPS).map(func(step: int) -> Vector2: return _at(node) + Vector2.from_angle(step * 0.9) * 4.0)
			if round.all(_is_good):
				spot = round
		if not line.is_empty() and not spot.is_empty():
			break
	if not _t.check("%s: has room for a slow roll and a turn on the spot" % id, not line.is_empty() and not spot.is_empty()):
		return
	var kept: Array = _rolled(line).places()
	_t.check("%s: a slow ball's places reach 40 m back" % id, kept.size() == SafeGround.KEPT and kept[0].distance_to(kept[-1]) >= 40.0, str(kept))
	var before := Vector2.INF
	for node: int in good:
		if _at(node).distance_to(spot[0]) > 100.0:
			before = _at(node)
			break
	kept = _rolled([before] + spot).places()
	_t.check("%s: a ball turning on one spot keeps the place it came from" % id, before in kept, str(kept))


func _is_good(on: Vector2) -> bool:
	return SafeGround.good(_graph, _terrain.map().play_rect, _graph.lattice_index(on.x, on.y))


func _rolled(over: Array):
	var keeper = _keeper(func(_ball) -> bool: return true, func(_place, _machines) -> bool: return true)
	for on: Vector2 in over:
		var y: float = _graph.py[_graph.lattice_index(on.x, on.y)]
		keeper.roll(SafeGround.LOOK_EVERY_S, Vector3(on.x, y, on.y), Vector3.RIGHT * SPEED, true)
	return keeper


func _leaf(id: String, world: Node3D) -> void:
	var drum: Vector2 = GATES[id]["drum"]
	var place: Vector2 = GATES[id]["place"]
	var gate := FlumeGate.new()
	world.add_child(gate)
	gate.global_position = _terrain.drop_point(drum.x, drum.y, 0.0)
	await physics_frame
	_t.check("%s: %s has room while the leaves lie flat" % [id, place], _terrain.has_room(place))
	var ticks := 0
	while not gate.shut() and ticks < 10 * Engine.physics_ticks_per_second:
		gate.step(1.0 / Engine.physics_ticks_per_second, Vector3(-60.0, 0.0, 0.0), Vector3.ZERO, true)
		await physics_frame
		ticks += 1
	for i in 2:
		await physics_frame
	_t.check("%s: and none while a leaf stands over it" % id, gate.shut() and not _terrain.has_room(place))
	gate.free()
	var machine := AnimatableBody3D.new()
	machine.collision_layer = MACHINES
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3.ONE * 6.0
	machine.add_child(shape)
	world.add_child(machine)
	machine.global_position = _terrain.drop_point(place.x, place.y)
	for i in 2:
		await physics_frame
	_t.check("%s: a machine there takes no room away" % id, _terrain.has_room(place))


# The game's own hoist, held still. A second one beside it would leave the first one's skips up.
func _under_skips(id: String, warden: Node) -> void:
	var spec: Dictionary = _terrain.map().warden_spec()
	var at := Vector3(spec["anchor"][0], spec["anchor"][1] + Hoist.LEVEL - Warden.HALF_HEIGHT, spec["anchor"][2])
	warden.process_mode = Node.PROCESS_MODE_DISABLED
	var rig: HoistRig = warden.mount_driver.pit.rig
	var hoist: Hoist = warden.mount_driver.pit.hoist
	_t.check("%s: the hoist stands where its row says" % id, rig.bearings.size() == spec["skips"].size() and rig.global_position.distance_to(at) < 1.0, "%s, %s" % [rig.global_position, at])
	for share: float in [0.0, 0.5, 1.0]:
		hoist.drops.fill(Hoist.SKIP_DROP * share)
		rig.pose()
		for i in 3:
			await physics_frame
		for place: Vector2 in HOISTS[id]:
			print("[kept] %s: %s, skip %.0f %% down, touches %s" % [id, place, share * 100.0, _touching(_terrain.drop_point(place.x, place.y))])
			# All the way down, the iron can lie lower than a ball there, which then is outside of it. Where the skip's rim
			# stands up, the ball still touches it.
			var over: bool = rig.surface(place.x, place.y) < _terrain.height(place.x, place.y) + 0.8
			_t.eq("%s: %s has room with the skip %d %% down only over the iron" % [id, place, roundi(share * 100.0)], _terrain.has_room(place), over)
			if share < 1.0:
				_t.check("%s: %s lies under the iron with the skip %d %% down" % [id, place, roundi(share * 100.0)], not over)
		var under := 0
		var let := []
		for i in rig.bearings.size():
			var out: Vector3 = rig.bearings[i]
			var side := out.cross(Vector3.UP)
			for r in range(int(HoistRig.LIP), int(HoistRig.FOOT)):
				for off in range(-14, 15):
					var spot := at + out * r + side * off
					var ground: float = _terrain.height(spot.x, spot.z)
					# Under the iron: a ball on the ground there lies wholly below the plate.
					if rig.surface(spot.x, spot.z) < ground + 3.0:
						continue
					under += 1
					if _terrain.has_room(Vector2(spot.x, spot.z)):
						let.append(Vector2(spot.x, spot.z))
		_t.check("%s: no place under the iron has room with the skip %d %% down" % [id, roundi(share * 100.0)], under > 100 and let.is_empty(), "%d places, %s" % [under, str(let.slice(0, 6))])
		var beside := at - rig.bearings[0] * BESIDE_M
		_t.check("%s: across the shaft there is room" % id, _terrain.has_room(Vector2(beside.x, beside.z)))
