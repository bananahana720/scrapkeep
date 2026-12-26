extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const Secrets := preload("res://src/core/secrets.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")
const CrewSign := preload("res://src/world/crew_sign.gd")
const IconShapes := preload("res://src/core/icon_shapes.gd")
const RailSigns := preload("res://src/world/rail_signs.gd")
const Scenery := preload("res://src/presentation/spillway_scenery.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")
const T := preload("res://tests/support/t.gd")

# Every rail of the six parks a player gets: it lies on what the player sees there, and a sprinting Rivet who rolls
# along it is taken, from both ends, and carried on without a jolt. Cables hang and have a test of their own.
# No secret's stone stands on a rail, before its ends or on the last stretch of the road to it, cables too: a player must
# see the rail and get to it. --plant-stone puts one there. A find that Secrets has moved stands in two files until the
# next bake: --plant-moved gives them different places. A rail that is seen too late has a sign beside the road: free to be
# seen two seconds before, at 30 m/s, and never in the way. --plant-sign puts it on the road.
# No tree stands before it: --plant-tree grows one there.
# A wooden one is lit on the face toward the road only, or its next face shows as white dashes: --plant-turned.
# Every crew sign shows a picture of its own: --plant-picture asks for one that does not exist. --park=N looks at one park only.

const RAILS := {1: ["canal_lips", "crest_rail", "pipeline_bridge"], 2: ["wasteway_rails"], 3: ["conveyor_gallery"],
	4: ["bore_rails", "haulage_rails"], 5: [], 6: []}
const SPEED := 14.0
const STEP_M := 2.0
const LOOK_M := 8.0
const RIDE_M := 6.0
const RUN_UP_M := 30.0
const ROAD_M := 90.0
const SEEN_M := 60.0
# A little before that the player looks for it, and no tree may be in the way then either.
const FIRST_M := 85.0
const EYE_M := 3.0
# Half a ball's breadth and a little.
const CLEAR_M := 2.0
# How far out of its spot the stone is built, along its face (activities.gd).
const OUT_M := 6.0

var _t := T.new("rails_in_reach_test")
var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id("runner_gunner")
	_game.run.class_def = def
	_game.player.fit_class(def)
	_moved_finds_agree()
	for stage: int in RAILS:
		if _asked() in [0, stage]:
			await _park(stage)
	quit(_t.verdict())


func _asked() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--park="):
			return int(arg.get_slice("=", 1))
	return 0


func _park(stage: int) -> void:
	if stage > 1:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 60:
		await physics_frame
	var kit = _game.combat.get_node("RivetKit")
	var rails: Array = kit.map_rails().filter(func(r): return r["kind"] != "zip")
	var ids := rails.map(func(r): return r["id"])
	ids.sort()
	_t.eq("park %d has its rails" % stage, ids, RAILS[stage])
	var map_id := String(_game.ctx.terrain.map().park["map"])
	var graph = ParkGraph.read("res://assets/park/%s/graph.bin" % map_id)
	var before: PackedInt32Array = graph.search_prev(graph.nearest(_game.ctx.terrain.spawn_point(stage))).prev
	_stones_are_clear(stage, map_id, kit.map_rails(), graph, before)
	_signs_have_pictures(stage)
	_signs_are_seen(stage, map_id, kit.map_rails(), graph, before)
	for rail in rails:
		_lies_there(stage, rail)
		await _ride(stage, kit, rail, rail["from"], rail["to"])
		await _ride(stage, kit, rail, rail["to"], rail["from"])


# Until the bake ParkDefs holds the old places, after it the new ones. Any other place means somebody changed only one file.
func _moved_finds_agree() -> void:
	for id: String in Secrets.MOVED_FINDS:
		var moved: Dictionary = Secrets.MOVED_FINDS[id]
		var held: Array = Secrets.WORLD_FINDS[id]["spots"].duplicate(true)
		if T.plant_active("--plant-moved"):
			held[0]["at"][0] += 8
		_t.check("%s has its old or its new places in ParkDefs" % id, held == moved["was"] or held == moved["spots"], str(held))


func _stones_are_clear(stage: int, map_id: String, rails: Array, graph, before: PackedInt32Array) -> void:
	var spots := []
	for rows: Dictionary in [Secrets.all_finds(), Secrets.all_rooms()]:
		for id: String in rows:
			var row: Dictionary = rows[id]
			if row["map"] == map_id and row.has("housing"):
				for spot: Dictionary in row.get("spots", [row]):
					spots.append([id, row["housing"], spot["at"], spot.get("face", [0, 1])])
	if T.plant_active("--plant-stone") and not rails.is_empty():
		spots.append(["planted", "w2_column_nook", [rails[0]["from"].x, rails[0]["from"].z], [0, 1]])
	for spot: Array in spots:
		var basis := Basis(Vector3.UP, atan2(float(spot[3][0]), float(spot[3][1])))
		var at := Vector3(float(spot[2][0]), 0.0, float(spot[2][1])) + basis.z * OUT_M
		var met := rails.filter(func(rail: Dictionary) -> bool:
			return _way_to(rail, graph, before).any(func(p: Vector2) -> bool:
				return not SecretFronts.solid_clear_of_point(at, basis, spot[1], p, CLEAR_M)))
		_t.eq("park %d: %s at %s stands clear of the rails and the roads to them" % [stage, spot[0], spot[2]], met.map(func(rail): return rail["id"]), [])


# A sign whose picture has no name in the list shows a plain disc.
func _signs_have_pictures(stage: int) -> void:
	var shapes := {}
	for sign: Node in root.find_children("*", "Node3D", true, false):
		if sign.get_script() == CrewSign:
			shapes[String(sign.shape)] = true
	if T.plant_active("--plant-picture"):
		shapes["rails"] = true
	var blank := shapes.keys().filter(func(shape: String) -> bool: return not IconShapes.SHAPES.has(shape))
	_t.check("park %d: each of the %d pictures on its signs is drawn" % [stage, shapes.size()], not shapes.is_empty() and blank.is_empty(), str(blank))


func _signs_are_seen(stage: int, map_id: String, rails: Array, graph, before: PackedInt32Array) -> void:
	var rows: Array = RailSigns.ROWS.get(map_id, [])
	var signs: Array = _game.world.contraptions[stage].rail_signs.signs
	_t.eq("park %d has its rail signs" % stage, signs.size(), rows.size())
	var map = _game.ctx.terrain.map()
	var trees := []
	if _game.ctx.stages.world_of(stage) == 1:
		trees = Scenery.park_trees(ParkSites.new(map, _game.ctx.terrain.ground_callable(stage), stage), map)
	for i in rows.size():
		var rail: Dictionary = rails.filter(func(r): return r["id"] == rows[i]["rail"])[0]
		var foot: Vector3 = signs[i].global_position
		if T.plant_active("--plant-sign"):
			foot = rail["from"]
		var near := INF
		for p in _way_to(rail, graph, before):
			near = minf(near, p.distance_to(Vector2(foot.x, foot.z)))
		_t.check("park %d: the sign of %s stands beside the road, not on it" % [stage, rail["id"]], near >= CLEAR_M, "%.1f m" % near)
		var road := _road(rail["from"], graph, before)
		var eye := _eye(road, SEEN_M)
		if T.plant_active("--plant-tree"):
			trees.append({"foot": eye.lerp(foot, 0.7), "size": 1.0})
		if _game.ctx.stages.world_of(stage) == 2:
			var lit: Vector3 = signs[i].lit_way() * (-1.0 if T.plant_active("--plant-turned") else 1.0)
			var turn := rad_to_deg(lit.angle_to(((eye - foot) * Vector3(1, 0, 1)).normalized()))
			_t.check("park %d: the wooden sign of %s is lit on one face only, toward the road" % [stage, rail["id"]], lit != Vector3.ZERO and turn < 35.0, "%.0f degrees" % turn)
		for away: float in [FIRST_M, SEEN_M]:
			var gap := _tree_gap(trees, _eye(road, away), foot)
			_t.check("park %d: no tree stands before the sign of %s from %.0f m down the road" % [stage, rail["id"], away], gap > 0.0, "%.1f m" % gap)
		var ray := PhysicsRayQueryParameters3D.create(eye, foot + Vector3.UP * RailSigns.CENTRE_M, 1)
		var hit: Dictionary = _game.get_world_3d().direct_space_state.intersect_ray(ray)
		_t.check("park %d: nothing hides the sign of %s from %.0f m down the road" % [stage, rail["id"], SEEN_M], hit.is_empty(), String(hit["collider"].name) if not hit.is_empty() else "")


# Where the player's eye is, this far down the road from its end.
func _eye(road: PackedVector3Array, left: float) -> Vector3:
	var at := 1
	while at < road.size() - 1 and road[at].distance_to(road[at - 1]) < left:
		left -= road[at].distance_to(road[at - 1])
		at += 1
	return road[at - 1].move_toward(road[at], left) + Vector3.UP * EYE_M


# How far the nearest crown keeps from the lines between the eye and the board's middle and sides; less than nothing is in the way.
func _tree_gap(trees: Array, eye: Vector3, foot: Vector3) -> float:
	var out := INF
	var middle := foot + Vector3.UP * RailSigns.CENTRE_M
	var side := (middle - eye).cross(Vector3.UP).normalized() * RailSigns.WIDTH_M * 0.65
	for tree: Dictionary in trees:
		var reach: Vector2 = Scenery.tree_reach(tree["size"])
		var stem := Vector2(tree["foot"].x, tree["foot"].z)
		for aim: Vector3 in [middle - side, middle, middle + side]:
			for i in 41:
				var on := eye.lerp(aim, i / 40.0)
				if on.y < tree["foot"].y + reach.y:
					out = minf(out, Vector2(on.x, on.z).distance_to(stem) - reach.x)
	return out


# The shortest road from the park's start, backwards from `goal`.
func _road(goal: Vector3, graph, before: PackedInt32Array) -> PackedVector3Array:
	var out := PackedVector3Array([goal])
	var node: int = graph.nearest(goal)
	while node != -1:
		out.append(graph.position(node))
		node = before[node]
	return out


# Places on the ground a ball passes on its way to a rail and, where the rail lies on the ground, along it.
func _way_to(rail: Dictionary, graph, before: PackedInt32Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var from: Vector3 = rail["from"]
	var to: Vector3 = rail["to"]
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
	var length := from.distance_to(to)
	var goal := from
	if rail["kind"] != "zip":
		goal = from - way * RUN_UP_M
		for i in int((length + RUN_UP_M * 2.0) / STEP_M) + 1:
			var p := goal + way * i * STEP_M
			out.append(Vector2(p.x, p.z))
	var road := _road(goal, graph, before)
	var walked := 0.0
	for i in range(1, road.size()):
		if walked >= ROAD_M:
			break
		walked += road[i - 1].distance_to(road[i])
		for k in 4:
			var p := road[i - 1].lerp(road[i], k / 4.0)
			out.append(Vector2(p.x, p.z))
	return out


# From above, the first solid thing along the whole rail is the rail.
func _lies_there(stage: int, rail: Dictionary) -> void:
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var from: Vector3 = rail["from"]
	var to: Vector3 = rail["to"]
	var count := ceili(from.distance_to(to) / STEP_M)
	var highest := -INF
	var lowest := INF
	for i in count + 1:
		var at := from.lerp(to, float(i) / count)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * LOOK_M, at + Vector3.DOWN * LOOK_M, 1))
		var above: float = at.y - hit["position"].y if not hit.is_empty() else INF
		highest = maxf(highest, above)
		lowest = minf(lowest, above)
	_t.check("park %d: %s lies on what is there" % [stage, rail["id"]], lowest >= -0.5 and highest <= 2.0,
		"%.2f to %.2f m above it, %.0f m long" % [lowest, highest, from.distance_to(to)])


func _ride(stage: int, kit, rail: Dictionary, from: Vector3, to: Vector3) -> void:
	var player = _game.player
	var way := (to - from).normalized()
	var flat := Vector3(way.x, 0.0, way.z).normalized()
	player.fit_class(ClassDef.by_id("runner_gunner"))
	_source.press = {}
	_source.hold = {}
	for i in 60:
		player.reset_to(from + way * 1.5 + Vector3.UP * 1.05)
		await physics_frame
	player.reset_to(from + way * 1.5 + Vector3.UP * 1.05, way * SPEED)
	_source.press = {"shift_pressed": true}
	_source.hold = {"shift_held": true}
	var taken := false
	var bend := 0.0
	var slowest := INF
	var far := 0.0
	for i in 45:
		await physics_frame
		_source.press = {}
		taken = taken or (not kit.rail_ride.is_empty() and kit.rail_ride["hit"]["id"] == rail["id"])
		if taken and far < minf(RIDE_M, from.distance_to(to) - 4.0):
			bend = maxf(bend, rad_to_deg(flat.angle_to(player.planar_velocity())))
			slowest = minf(slowest, player.planar_velocity().length())
		far = maxf(far, (player.ball_position() - from).dot(way))
	var label := "park %d: %s from %s" % [stage, rail["id"], "its start" if from == rail["from"] else "its end"]
	_t.check(label + " takes a sprinting ball", taken, "%.1f m on" % far)
	_t.check(label + " carries it straight on", far >= minf(RIDE_M, from.distance_to(to) - 4.0) and bend <= 5.0 and slowest >= SPEED * 0.9,
		"%.1f m, bend %.1f, slowest %.1f" % [far, bend, slowest])
