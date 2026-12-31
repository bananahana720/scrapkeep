extends RefCounted

# Where a side way of a park ends: open, level ground a ball can roll to, further from the main lines than all such ground
# within APART_M of it. Read from the park's route graph, so a park has as many of these as its ground gives.

const ParkGraph := preload("res://src/world/park/park_graph.gd")

const AWAY_M := 48.0
const APART_M := 48.0
const LEVEL_M := 4.0
const CLEAR := ParkGraph.LINE | ParkGraph.WARDEN | ParkGraph.GUARDED | ParkGraph.UNDER | ParkGraph.DECK
const KEPT := &"side_ends"


## The nodes, the furthest first. The first call for a graph takes 100 ms or more, so a park being made ready calls it on
## its worker (activities.gd prepare_data) and the graph keeps the answer.
static func of(graph: ParkGraph) -> PackedInt32Array:
	if graph.has_meta(KEPT):
		return graph.get_meta(KEPT)
	var ends := _find(graph)
	graph.set_meta(KEPT, ends)
	return ends


static func known(graph: ParkGraph) -> bool:
	return graph.has_meta(KEPT)


## Two readings of one park: what the worker found on its own graph goes to the one play asks.
static func hand_over(from: ParkGraph, to: ParkGraph) -> void:
	if known(from) and not known(to):
		to.set_meta(KEPT, from.get_meta(KEPT))


static func _find(graph: ParkGraph) -> PackedInt32Array:
	var lines := PackedInt32Array()
	for node in graph.node_count():
		if graph.flags(node) & ParkGraph.LINE != 0:
			var _more := lines.append(node)
	var away := _rolled(graph, lines)
	var could: Array[int] = []
	for node in ParkGraph.SIDE * ParkGraph.SIDE:
		if graph.flags(node) & ParkGraph.DOOR_OK != 0 and graph.flags(node) & CLEAR == 0 \
				and is_finite(away[node]) and away[node] >= AWAY_M and _level(graph, node):
			could.append(node)
	could.sort_custom(func(a: int, b: int) -> bool: return away[a] > away[b] or away[a] == away[b] and a < b)
	var ends := PackedInt32Array()
	var beaten := {}
	for node in could:
		if not beaten.has(node):
			var _more := ends.append(node)
		# Whatever lies near ground further out is on the way there, not an end of its own.
		var at := graph.position(node)
		for near in graph.disc_nodes(Vector2(at.x, at.z), APART_M):
			beaten[near] = true
	return ends


# How far a ball rolls from the nearest of these nodes. Ground only a ride leads to is out of reach.
static func _rolled(graph: ParkGraph, from: PackedInt32Array) -> PackedFloat32Array:
	var ground := ParkGraph.new()
	ground.px = graph.px
	ground.off = graph.off
	ground.to = graph.to
	ground.length = graph.length.duplicate()
	for edge in graph.edge_count():
		if graph.ride[edge] >= 0:
			ground.length[edge] = INF
	return ground.search(from)


# No flank and no wall: the ground one step of the graph away is about as high.
static func _level(graph: ParkGraph, node: int) -> bool:
	var at := graph.position(node)
	for step: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var beside := graph.position(ParkGraph.lattice_index(at.x + step.x * ParkGraph.STEP_M, at.z + step.y * ParkGraph.STEP_M))
		if absf(beside.y - at.y) > LEVEL_M:
			return false
	return true
