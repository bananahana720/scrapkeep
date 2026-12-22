extends RefCounted

# Where a net can set a ball down: nodes of the park's graph on a deck above the open sky that lead on to the landmark,
# with open and level ground all round. Each place also knows the point a ball should roll toward from there.

const ParkGraph := preload("res://src/world/park/park_graph.gd")

const ROOM_M := 12.0
const LEVEL_M := 2.0
# Every second node each way is enough to choose from.
const EVERY := 2
const ROAD_HOPS := 6

var at := PackedVector3Array()
var onward := PackedVector2Array()
# Where the way goes on from the landmark's own deck.
var gate := Vector2.INF


func _init(graph, above: float, landmark: Vector2, way_out: Vector2) -> void:
	gate = way_out
	if graph == null:
		return
	var last: int = graph.zone_of(ParkGraph.lattice_index(landmark.x, landmark.y))
	for z in range(0, ParkGraph.SIDE, EVERY):
		for x in range(0, ParkGraph.SIDE, EVERY):
			var node: int = z * ParkGraph.SIDE + x
			if graph.node_flags[node] & ParkGraph.OPEN and graph.py[node] > above and is_finite(graph.d_land[node]) and _roomy(graph, node):
				at.append(graph.position(node))
				onward.append(_road(graph, node, last))


static func _roomy(graph, node: int) -> bool:
	for near in graph.disc_nodes(Vector2(graph.px[node], graph.pz[node]), ROOM_M):
		if graph.node_flags[near] & ParkGraph.OPEN == 0 or absf(graph.py[near] - graph.py[node]) > LEVEL_M:
			return false
	return true


# From the landmark's deck the way goes on to the gate, and so it does from a rim that rolls straight onto that deck.
func _road(graph, from: int, last: int) -> Vector2:
	var node := from
	var rolls := last >= 0
	for hop in ROAD_HOPS:
		if rolls and graph.zone_of(node) == last:
			return gate
		var next := node
		var ride := -1
		for e in range(graph.off[node], graph.off[node + 1]):
			if graph.d_land[graph.to[e]] < graph.d_land[next]:
				next = graph.to[e]
				ride = graph.ride[e]
		rolls = rolls and ride < 0
		node = next
	return Vector2(graph.px[node], graph.pz[node])
