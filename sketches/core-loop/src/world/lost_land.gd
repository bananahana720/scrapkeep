extends RefCounted

# Wide land inside a park that no way leads back from, behind a ridge for instance. A ball that stands or rolls slowly
# there for LOST_S is lost, and is set back like one that fell out of the park (safe_ground.gd says where to).
# Only a ball counts that the player has let go of or that gets nowhere, and none in a fight, on a ride or at an event:
# any of these starts the time again.

const ParkGraph := preload("res://src/world/park/park_graph.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const LOST_S := 5.0
# The smallest such land in a park has 136 places, the largest that is no trap has 60.
const PLACES := 100
const PURPOSE_MPS := 14.0
# A ball further than this above or below a place does not stand on it.
const LEVEL_M := 3.0

var _graph
var _here_s := 0.0
# Whether a place is part of such land, for each place asked about so far.
var _known := {}


# `graph` is null in a park that has none, and no ball is lost there.
func _init(graph) -> void:
	_graph = graph


# `held` takes the ball's place and says whether the player steers, aims or looks about, or a fight, a ride or an event has
# them there.
func roll(delta: float, ball: Vector3, velocity: Vector3, on_floor: bool, held: Callable) -> void:
	if _graph == null or not on_floor:
		return
	var slow := Vector2(velocity.x, velocity.z).length() < PURPOSE_MPS
	_here_s = _here_s + delta if slow and _on(ball) and not held.call(ball) else 0.0


# From 0, where the ball is not lost, to 1, where it is.
func share() -> float:
	return minf(_here_s / LOST_S, 1.0)


func came_back() -> void:
	_here_s = 0.0


func _on(ball: Vector3) -> bool:
	var here := ParkGraph.lattice_index(ball.x, ball.z)
	if not _known.has(here):
		_known[here] = is_part(_graph, here)
	return _known[here] and absf(_graph.py[here] - ball.y) <= LEVEL_M + Tuning.RADIUS


static func is_part(graph, node: int) -> bool:
	if is_finite(graph.d_land[node]) or graph.node_flags[node] & ParkGraph.OPEN == 0:
		return false
	var seen := {node: true}
	var next := [node]
	while not next.is_empty() and seen.size() < PLACES:
		var at: int = next.pop_back()
		for e in range(graph.off[at], graph.off[at + 1]):
			var to: int = graph.to[e]
			if not seen.has(to) and graph.node_flags[to] & ParkGraph.OPEN != 0:
				seen[to] = true
				next.append(to)
	return seen.size() >= PLACES
