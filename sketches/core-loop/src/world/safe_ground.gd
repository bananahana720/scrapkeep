extends RefCounted

# Where a ball that fell out of a park goes back to: ground it stood on itself. While the ball rolls, the last good place
# is kept: where it stood while the park's graph was open there, led on to the landmark inside the play area and had open
# nodes and no drop all round, and from where it was still rolling half a second later. On a road between rock and a drop,
# where no such ground is, it is the named place (BackPlaces) the ball rolled past.
# The ball comes back to that very spot with the speed it had when it left the ground, heading along its road, from a named
# place along the way its row gives. Where a wall or a rock stands in that line it heads the way it rolled there.
# Before the first good place that is the stage's start.
# A ball that stands or rolls STRAYED_S on ground outside the play area that no way leads back from is lost too.

const ParkGraph := preload("res://src/world/park/park_graph.gd")

const LOOK_EVERY_S := 0.5
const ROOM_M := 16.0
# A ball further than this above or below a node does not stand on it.
const LEVEL_M := 3.0
const ROAD_HOPS := 3
const SPEED_MIN := 14.0
const ROLLING := 6.0
const STRAYED_S := 5.0
const AIR_SHARE := 0.3
# How far from a named place, and how far above or below it, a ball still rolls past it.
const PAST_M := 28.0
const PAST_LEVEL_M := 8.0
# How many places are kept, and how far apart.
const KEPT := 6
const APART_M := 12.0

var _graph
var _start := Vector2.ZERO
var _start_way := Vector3.FORWARD
var _free := Callable()
var _node := -1
var _at := Vector2.ZERO
var _way := Vector3.FORWARD
# A good place it has not yet rolled on from.
var _next := -1
var _next_at := Vector2.ZERO
var _kept: Array[Dictionary] = []
# The way a named place gives, zero at any other.
var _named_way := Vector3.ZERO
var _next_way := Vector3.ZERO
var _named := []
var _inside := Rect2()
var _speed := 0.0
var _look_left := 0.0
var _beyond_s := 0.0


# `free` takes a place and a way, and says whether a ball can roll off along it. `named` are the park's BackPlaces.
func _init(graph, inside: Rect2, start: Vector2, start_way: Vector3, free: Callable, named := []) -> void:
	_graph = graph
	_inside = inside
	_start = start
	_free = free
	_start_way = Vector3(start_way.x, 0.0, start_way.z).normalized()
	_named = named.filter(func(row: Dictionary) -> bool:
		return good_by_rock(graph, inside, row["at"]))


func roll(delta: float, ball: Vector3, velocity: Vector3, on_floor: bool) -> void:
	_look_left -= delta
	if not on_floor:
		return
	_beyond_s = _beyond_s + delta if beyond(_graph, _inside, ball) else 0.0
	_speed = Vector2(velocity.x, velocity.z).length()
	if _look_left > 0.0:
		return
	_look_left = LOOK_EVERY_S
	var rolling := _speed >= ROLLING
	if _next >= 0 and rolling:
		_node = _next
		_at = _next_at
		_way = Vector3(ball.x - _at.x, 0.0, ball.z - _at.y).normalized()
		_named_way = _next_way
		_keep()
	_next = -1
	_next_way = Vector3.ZERO
	var here := ParkGraph.lattice_index(ball.x, ball.z)
	if not rolling or absf(_graph.py[here] - ball.y) > LEVEL_M:
		return
	if good(_graph, _inside, here):
		_next = here
		_next_at = Vector2(ball.x, ball.z)
		return
	var row := _past(ball)
	if not row.is_empty():
		_next_at = row["at"]
		_next = ParkGraph.lattice_index(_next_at.x, _next_at.y)
		_next_way = Vector3(row["way"].x, 0.0, row["way"].y).normalized()


# The nearest named place the ball rolls past, empty when there is none.
func _past(ball: Vector3) -> Dictionary:
	var best := PAST_M
	var found := {}
	for row: Dictionary in _named:
		var away: float = row["at"].distance_to(Vector2(ball.x, ball.z))
		if away <= best and absf(_graph.py[ParkGraph.lattice_index(row["at"].x, row["at"].y)] - ball.y) <= PAST_LEVEL_M:
			best = away
			found = row
	return found


static func good(graph, inside: Rect2, node: int) -> bool:
	return _sound(graph, inside, node, Vector2(graph.px[node], graph.pz[node]), false)


# A named place may have rock beside it. All else is asked of it as of any other.
static func good_by_rock(graph, inside: Rect2, at: Vector2) -> bool:
	return _sound(graph, inside, ParkGraph.lattice_index(at.x, at.y), at, true)


static func _sound(graph, inside: Rect2, node: int, at: Vector2, by_rock: bool) -> bool:
	if not is_finite(graph.d_land[node]) or graph.node_flags[node] & ParkGraph.OPEN == 0:
		return false
	if not inside.grow(-ROOM_M).has_point(at):
		return false
	for near in graph.disc_nodes(at, ROOM_M):
		if not by_rock and graph.node_flags[near] & ParkGraph.OPEN == 0 or graph.py[node] - graph.py[near] > ROOM_M:
			return false
	return _home_inside(graph, inside, node)


# Whether the way from here to the landmark stays in the play area. Ground whose only way home leads along the edge of the
# map lies behind the park, and a ball that comes back there rolls off the map again.
static func _home_inside(graph: ParkGraph, inside: Rect2, from: int) -> bool:
	var node := from
	while node >= 0:
		if not inside.has_point(Vector2(graph.px[node], graph.pz[node])):
			return false
		node = _nearer(graph, node, true)
	return true


# The neighbour nearest to the landmark, -1 when none is nearer. `flights` takes the ways a ball only flies too.
static func _nearer(graph: ParkGraph, node: int, flights: bool) -> int:
	var next := -1
	var best: float = graph.d_land[node]
	for e in range(graph.off[node], graph.off[node + 1]):
		if (flights or graph.ride[e] < 0) and graph.d_land[graph.to[e]] < best:
			best = graph.d_land[graph.to[e]]
			next = graph.to[e]
	return next


static func beyond(graph, inside: Rect2, ball: Vector3) -> bool:
	return not inside.has_point(Vector2(ball.x, ball.z)) and not is_finite(graph.d_land[ParkGraph.lattice_index(ball.x, ball.z)])


func strayed() -> bool:
	return _beyond_s >= STRAYED_S


# How lost a ball is, 0 where a way leads back and 1 when it has strayed. In the air outside a park no net hangs under it
# is AIR_SHARE.
func astray(ball: Vector3, netted: bool) -> float:
	return maxf(0.0 if netted else AIR_SHARE, _beyond_s / STRAYED_S) if beyond(_graph, _inside, ball) else 0.0


func came_back() -> void:
	_beyond_s = 0.0


# The places before the last one, for a ball whose last one lies in a danger now.
func _keep() -> void:
	var now := {"node": _node, "at": _at, "way": _way, "named_way": _named_way}
	if _kept.size() > 1 and _at.distance_to(_kept[-2].at) < APART_M:
		_kept[-1] = now
		return
	_kept.append(now)
	if _kept.size() > KEPT:
		_kept.pop_front()


# Takes the last place that `harms(at)` does not name. Where it names them all the last one stays.
func settle(harms: Callable) -> void:
	for i in range(_kept.size() - 1, -1, -1):
		var row: Dictionary = _kept[i]
		if harms.call(row.at):
			continue
		_node = row.node
		_at = row.at
		_way = row.way
		_named_way = row.named_way
		_kept = _kept.slice(0, i + 1)
		return


func place() -> Vector2:
	return _start if _node < 0 else _at


func velocity() -> Vector3:
	return _heading() * maxf(_speed, SPEED_MIN)


func _heading() -> Vector3:
	if _node < 0:
		return _start_way
	if _named_way != Vector3.ZERO:
		return _named_way
	for hops in [ROAD_HOPS, 1]:
		var way := _road(_node, hops)
		if way != Vector3.ZERO and _free.call(_at, way):
			return way
	return _way


# The way a road leaves a node, a few nodes on so that it does not follow the grid's own corners.
func _road(from: int, hops: int) -> Vector3:
	var node := from
	for hop in hops:
		# At a deck's lip only a flight leads on, and that is the way to face there.
		var next := _nearer(_graph, node, hop == 0)
		if next < 0:
			break
		node = next
	var way := Vector3(_graph.px[node] - _graph.px[from], 0.0, _graph.pz[node] - _graph.pz[from])
	return way.normalized() if way.length_squared() > 1.0 else Vector3.ZERO
