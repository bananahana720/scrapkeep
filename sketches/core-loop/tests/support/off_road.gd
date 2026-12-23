extends RefCounted

# How far a place lies off a park's roads, as a ball rolls there: metres on the baked graph from the nearest node of
# any line. A secret or a mend ward is a reason to leave the road, so each has a least distance, and a secret's face
# looks back the way a ball comes.

const ParkGraph := preload("res://src/world/park/park_graph.gd")
const FIND_M := 24.0
const WARD_M := 60.0
const FACE_LOOK_M := 16.0
## How far the ground may climb from this far in front of a find up to its foot. More than that, and it stands up in a
## wall's flank: a ball cannot get to it, or it has no floor to run at it from.
const STEP_M := 8.0
const CLIMB_M := 4.0


static func from_lines(graph) -> PackedFloat32Array:
	var lines := PackedInt32Array()
	for n in graph.node_count():
		if graph.flags(n) & ParkGraph.LINE != 0:
			lines.append(n)
	return graph.search(lines)


static func too_close(label: String, at: Vector2, least_m: float, graph, off: PackedFloat32Array) -> String:
	var d: float = off[graph.nearest(at)]
	if not is_finite(d):
		return "%s at %s has no way to it from any line" % [label, at]
	return "" if d >= least_m else "%s at %s lies %.0f m off the road (< %.0f m)" % [label, at, d, least_m]


static func turned_away(label: String, at: Vector2, face: Vector2, graph, off: PackedFloat32Array) -> String:
	var here: float = off[graph.nearest(at)]
	var front: float = off[graph.nearest(at + face.normalized() * FACE_LOOK_M)]
	return "" if front <= here else "%s at %s faces away from the road (%.0f m off in front, %.0f m where it stands)" % [label, at, front, here]


static func up_in_rock(label: String, at: Vector2, face: Vector2, ground: Callable) -> String:
	var front := at + face.normalized() * STEP_M
	var climb := float(ground.call(at.x, at.y)) - float(ground.call(front.x, front.y))
	return "" if climb <= CLIMB_M else "%s at %s stands %.1f m over the floor %d m in front of it, up in a wall" % [label, at, climb, int(STEP_M)]
