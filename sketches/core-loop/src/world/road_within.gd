extends RefCounted

# Whether the road between two places of a park is at most this long. Any road short enough will do, so it looks towards
# the goal first and drops every way that can no longer make it. That costs a small part of the graph's own search.

const ParkGraph := preload("res://src/world/park/park_graph.gd")
const SHELF_M := 1.0


static func holds(graph: ParkGraph, from: Vector2, goal_at: Vector2, most: float) -> bool:
	var source := graph.nearest(from)
	var goal := graph.nearest(goal_at)
	var end := Vector2(graph.px[goal], graph.pz[goal])
	var gone := {source: 0.0}
	# What is still to be looked at, on shelves by the least its whole road can be: way so far and straight line on.
	var shelves: Array[PackedInt32Array] = []
	@warning_ignore("return_value_discarded")
	shelves.resize(int(most / SHELF_M) + 1)
	var straight := Vector2(graph.px[source], graph.pz[source]).distance_to(end)
	if straight > most:
		return false
	var shelf := int(straight / SHELF_M)
	@warning_ignore("return_value_discarded")
	shelves[shelf].append(source)
	while shelf < shelves.size():
		if shelves[shelf].is_empty():
			shelf += 1
			continue
		var node := shelves[shelf][-1]
		shelves[shelf].remove_at(shelves[shelf].size() - 1)
		if node == goal:
			return true
		var here: float = gone[node]
		for edge in range(graph.off[node], graph.off[node + 1]):
			var next := graph.to[edge]
			var way := here + graph.length[edge]
			var known: float = gone.get(next, INF)
			var whole := way + Vector2(graph.px[next], graph.pz[next]).distance_to(end)
			if way >= known or whole > most:
				continue
			gone[next] = way
			var on := int(whole / SHELF_M)
			@warning_ignore("return_value_discarded")
			shelves[on].append(next)
			shelf = mini(shelf, on)
	return false
