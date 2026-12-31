extends RefCounted

# Where a net can set a ball down: nodes of the park's graph on a deck above the open sky that lead on to the landmark,
# with open and level ground all round. Each place also knows the point a ball should roll toward from there, and which
# deck it is on.

const ParkGraph := preload("res://src/world/park/park_graph.gd")

const ROOM_M := 12.0
const LEVEL_M := 2.0
# Every second node each way is enough to choose from.
const EVERY := 2
const ROAD_HOPS := 6

var at := PackedVector3Array()
var onward := PackedVector2Array()
var deck := PackedInt32Array()
# For each deck, how many decks after the start it comes.
var step := PackedInt32Array()
# Where the way goes on from the landmark's own deck.
var gate := Vector2.INF
# The landmark's own deck, and the last one the park's road crosses before it.
var landmark_deck := -1
var deck_before := -1
# The nodes on roads that hang between two decks. Such a road belongs to neither, or the two would count as one.
var _hung := {}


func _init(graph, above: float, landmark: Vector2, way_out: Vector2, roads: Array = []) -> void:
	gate = way_out
	if graph == null:
		return
	_hang(graph, roads)
	var on := _decks(graph, above)
	var last: int = graph.zone_of(ParkGraph.lattice_index(landmark.x, landmark.y))
	var least := INF
	for z in range(0, ParkGraph.SIDE, EVERY):
		for x in range(0, ParkGraph.SIDE, EVERY):
			var node: int = z * ParkGraph.SIDE + x
			if graph.node_flags[node] & ParkGraph.OPEN and graph.py[node] > above and on[node] >= 0 and is_finite(graph.d_land[node]) and _roomy(graph, node):
				var on_last: bool = last >= 0 and graph.zone_of(node) == last
				if on_last or not _is_rim(graph, node, last):
					at.append(graph.position(node))
					deck.append(on[node])
					onward.append(gate if on_last else _road(graph, node))
					if on_last:
						landmark_deck = on[node]
					elif graph.d_land[node] < least:
						least = graph.d_land[node]
						deck_before = on[node]


# Whether the way of the park has already gone past the other deck when it gets to the one a ball comes from. The landmark's
# comes after every other, also after those as many decks from the start.
func is_back(from: int, other: int) -> bool:
	return step[other] < step[from] or from == landmark_deck and other != from


# The deck of the place next to a point.
func deck_at(point: Vector3) -> int:
	var best := -1
	var near := INF
	for i in at.size():
		var off := at[i].distance_squared_to(point)
		if off < near:
			near = off
			best = deck[i]
	return best


func _hang(graph: RefCounted, roads: Array) -> void:
	for road: Dictionary in roads:
		var path: Array = road["path"]
		for i in path.size() - 1:
			var a := Vector2(path[i][0], path[i][1])
			var b := Vector2(path[i + 1][0], path[i + 1][1])
			for node: int in graph.disc_nodes((a + b) * 0.5, a.distance_to(b) * 0.5 + road["half_m"]):
				var here := Vector2(graph.px[node], graph.pz[node])
				if here.distance_to(Geometry2D.get_closest_point_to_segment(here, a, b)) <= road["half_m"]:
					_hung[node] = true


# Numbers the decks from the start on, and gives the deck of each node or -1. A deck is all the ground above the open sky
# that hangs together. From one deck the search goes on over rides, glides and drops to the ones that come next.
func _decks(graph, above: float) -> PackedInt32Array:
	var on := PackedInt32Array()
	on.resize(graph.px.size())
	on.fill(-1)
	var seen := PackedByteArray()
	seen.resize(on.size())
	var open := PackedInt32Array([graph.spawn_node])
	var hops := 0
	while not open.is_empty():
		var next := PackedInt32Array()
		for first in open:
			if on[first] < 0:
				step.append(hops)
				next.append_array(_flood(graph, above, first, on))
		open = _beyond(graph, above, next, on, seen)
		hops += 1
	return on


# Gives a whole deck its number, and returns its nodes.
func _flood(graph, above: float, first: int, on: PackedInt32Array) -> PackedInt32Array:
	var number := step.size() - 1
	var nodes := PackedInt32Array([first])
	on[first] = number
	var k := 0
	while k < nodes.size():
		var node := nodes[k]
		k += 1
		for e in range(graph.off[node], graph.off[node + 1]):
			if graph.ride[e] < 0 and on[graph.to[e]] < 0 and _is_deck(graph, above, graph.to[e]):
				on[graph.to[e]] = number
				nodes.append(graph.to[e])
		for e in range(graph.roff[node], graph.roff[node + 1]):
			if on[graph.rto[e]] < 0 and _is_deck(graph, above, graph.rto[e]) and _rolls(graph, graph.rto[e], node):
				on[graph.rto[e]] = number
				nodes.append(graph.rto[e])
	return nodes


# The first nodes of other decks that can be reached from these without crossing a further deck.
func _beyond(graph, above: float, from: PackedInt32Array, on: PackedInt32Array, seen: PackedByteArray) -> PackedInt32Array:
	var out := PackedInt32Array()
	var nodes := from.duplicate()
	var k := 0
	while k < nodes.size():
		var node := nodes[k]
		k += 1
		for e in range(graph.off[node], graph.off[node + 1]):
			var to: int = graph.to[e]
			if on[to] >= 0 or seen[to]:
				continue
			seen[to] = 1
			(out if _is_deck(graph, above, to) else nodes).append(to)
	return out


func _is_deck(graph, above: float, node: int) -> bool:
	return not _hung.has(node) and node < ParkGraph.SIDE * ParkGraph.SIDE and graph.node_flags[node] & ParkGraph.OPEN != 0 and graph.py[node] > above


static func _rolls(graph, from: int, to: int) -> bool:
	for e in range(graph.off[from], graph.off[from + 1]):
		if graph.to[e] == to and graph.ride[e] < 0:
			return true
	return false


func _roomy(graph, node: int) -> bool:
	for near in graph.disc_nodes(Vector2(graph.px[node], graph.pz[node]), ROOM_M):
		if _hung.has(near) or graph.node_flags[near] & ParkGraph.OPEN == 0 or absf(graph.py[near] - graph.py[node]) > LEVEL_M:
			return false
	return true


# Ground beside the landmark's deck that rolls straight onto it. The deck itself is the better place.
static func _is_rim(graph, from: int, last: int) -> bool:
	if last < 0:
		return false
	var node := from
	for hop in ROAD_HOPS:
		var next := node
		var rolls := false
		for e in range(graph.off[node], graph.off[node + 1]):
			if graph.d_land[graph.to[e]] < graph.d_land[next]:
				next = graph.to[e]
				rolls = graph.ride[e] < 0
		if not rolls:
			return false
		if graph.zone_of(next) == last:
			return true
		node = next
	return false


static func _road(graph, from: int) -> Vector2:
	var node := from
	for hop in ROAD_HOPS:
		var next := node
		for e in range(graph.off[node], graph.off[node + 1]):
			if graph.d_land[graph.to[e]] < graph.d_land[next]:
				next = graph.to[e]
		node = next
	return Vector2(graph.px[node], graph.pz[node])
