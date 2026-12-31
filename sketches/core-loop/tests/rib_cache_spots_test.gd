extends SceneTree

const Activities := preload("res://src/world/activities.gd")
const Director := preload("res://src/world/director.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const SideEnds := preload("res://src/world/side_ends.gd")
const T := preload("res://tests/support/t.gd")

# Rib cache spots on the Spillway parks (director.rib_spots on the shipped graphs), 40 draws each:
# (a) every draw holds RIB_CACHES distinct spots;
# (b) each spot is a dead end a player hunting the park rolls into: at most RIB_DETOUR_MAX_M (or the park's rib_detour_m) over
#     the drop-in to landmark path and RIB_LANDMARK_CLEAR_M or more short of the landmark;
# (c) no spot stands on a line or a grind line's deck, and on the flume none lands within NOTCH_CLEAR_M of
#     the drum lip notch (#481);
# (d) the same seed draws the same spots, and each park has SPOTS_MIN of them or more across draws, so a second run
#     looks for its caches elsewhere. The closed-off rooms alone give the Dam three and the Flume one (the control); the
#     ends of the side ways (side_ends.gd) give the rest;
# (e) the later worlds' parks still draw RIB_CACHES distinct spots;
# (f) a ball rolls to every side end from a main line, in all six parks.

const EXPECTED_CHECKS := 18
const DRAWS := 40
const COUNT := 3
const NOTCH := Vector2(271, 488)
const NOTCH_CLEAR_M := 60.0
const SPOTS_MIN := {"park_dam": 6, "park_flume": 8}
const OTHER_PARKS := ["park_pit", "park_sinkhole", "park_islands", "park_crown"]
const PARKS := {"park_dam": Vector2(128, -450), "park_flume": Vector2(-460, -650)}

var _t := T.new("rib_cache_spots_test")


func _initialize() -> void:
	for map_id in PARKS:
		_park(map_id, PARKS[map_id])
	_other_parks()
	_t.eq("expected check count", _t.checks + 1, EXPECTED_CHECKS)
	quit(_t.verdict())


func _park(map_id: String, spawn: Vector2) -> void:
	var graph: ParkGraph = Activities.shared_graph("res://assets/park/%s/graph.bin" % map_id)
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
	var grind: Dictionary = Director.grind_rows(park)
	var direct: float = graph.d_landmark(spawn)
	var detour_max: float = Director.rib_detour_max(park)
	var sized := true
	var fair := true
	var worst := 0.0
	var near_notch := false
	var decked := false
	var spots := {}
	for seed in DRAWS:
		var out: Array[Vector3] = Director.rib_spots(graph, spawn, COUNT, seed, grind, detour_max)
		var keys := {}
		for p in out:
			keys[p] = true
			spots[Vector2(p.x, p.z)] = true
			var node: int = graph.nearest(Vector2(p.x, p.z))
			var land: float = graph.d_landmark_node(node)
			var detour: float = graph.d_spawn_node(node) + land - direct
			worst = maxf(worst, detour)
			if detour > detour_max or land < Director.RIB_LANDMARK_CLEAR_M:
				fair = false
			if _on_deck(graph, p, grind):
				decked = true
			if Vector2(p.x, p.z).distance_to(NOTCH) < NOTCH_CLEAR_M:
				near_notch = true
		if out.size() != COUNT or keys.size() != COUNT:
			sized = false
	_t.check("%s: %d distinct spots a draw" % [map_id, COUNT], sized)
	_t.check("%s: every spot within the detour and clear of the landmark" % map_id, fair, "worst detour %.0f m" % worst)
	_t.check("%s: no spot on a line or grind deck" % map_id, not decked)
	_t.check("%s: same seed, same spots" % map_id, Director.rib_spots(graph, spawn, COUNT, 7, grind, detour_max) == Director.rib_spots(graph, spawn, COUNT, 7, grind, detour_max))
	_t.check("%s: at least %d spots across draws" % [map_id, SPOTS_MIN[map_id]], spots.size() >= SPOTS_MIN[map_id], "%d spots" % spots.size())
	var rooms := {}
	for anchor: Dictionary in graph.anchors():
		if anchor["viable"] and not anchor["on_route"]:
			rooms[graph.zone_of(graph.zone_door_nodes(int(anchor["zone"]))[0])] = true
	_t.check("%s control: closed-off rooms alone are too few" % map_id, rooms.size() < SPOTS_MIN[map_id], "%d rooms" % rooms.size())
	if map_id == "park_flume":
		_t.check("park_flume: no spot by the drum lip notch", not near_notch)
		# Control: no spot of the Flume lies on a grind line or on any row at all, so the rule is asked by itself.
		var on_row := -1
		for node: int in graph.node_count():
			if graph.node_row(node) != "" and not "line" in graph.flag_names(node):
				on_row = node
				break
		_t.check("park_flume control: a grind line's deck is off the ground, the same row without the grind is not",
			on_row >= 0 and Director.off_ground(graph, on_row, {graph.node_row(on_row): true}) and not Director.off_ground(graph, on_row, {}), str(on_row))


# Every later world's park still gets its full set of caches from the same rule.
func _other_parks() -> void:
	var short := []
	for map_id in OTHER_PARKS:
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
		var graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % map_id)
		var spawn := Vector2(float(park.spawn.at[0]), float(park.spawn.at[1]))
		for seed in 8:
			var out: Array[Vector3] = Director.rib_spots(graph, spawn, COUNT, seed, Director.grind_rows(park))
			var keys := {}
			for p in out:
				keys[p] = true
			if keys.size() != COUNT:
				short.append("%s seed %d: %d" % [map_id, seed, keys.size()])
	_t.check("later parks: %d distinct spots a draw" % COUNT, short.is_empty(), ", ".join(short))
	_rolled_to()


# (f) a ball rolls to every side end from a main line: none lies where only a ride leads.
func _rolled_to() -> void:
	var ridden := PackedStringArray()
	var beyond := 0
	for map_id: String in PARKS.keys() + OTHER_PARKS:
		var graph: ParkGraph = Activities.shared_graph("res://assets/park/%s/graph.bin" % map_id)
		var seen := {}
		var next: Array[int] = []
		for node in graph.node_count():
			if graph.flags(node) & ParkGraph.LINE != 0:
				seen[node] = true
				next.append(node)
		while not next.is_empty():
			var at: int = next.pop_back()
			for edge in range(graph.off[at], graph.off[at + 1]):
				if graph.ride[edge] < 0 and not seen.has(graph.to[edge]):
					seen[graph.to[edge]] = true
					next.append(graph.to[edge])
		for node in SideEnds.of(graph):
			if not seen.has(node):
				var _more := ridden.append("%s %s" % [map_id, graph.position(node)])
		for node in ParkGraph.SIDE * ParkGraph.SIDE:
			beyond += 1 if graph.flags(node) & ParkGraph.DOOR_OK != 0 and not seen.has(node) else 0
	var _rolls := _t.check("a ball rolls to every side end", ridden.is_empty(), ", ".join(ridden))
	var _some := _t.check("control: some open ground is reached by a ride alone", beyond > 0, "%d nodes" % beyond)


# The graph node standing exactly at a drawn spot: a line or grind deck node there means the cache
# hangs over the ground the ball rolls on.
func _on_deck(graph, p: Vector3, grind: Dictionary) -> bool:
	for node in graph.node_count():
		if graph.position(node).is_equal_approx(p) and Director.off_ground(graph, node, grind):
			return true
	return false
