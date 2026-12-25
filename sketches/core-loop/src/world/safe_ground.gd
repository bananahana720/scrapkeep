extends RefCounted

# Where a ball that fell out of a park goes back to: ground it stood on itself. While the ball rolls, the last good place
# is kept: where it stood while the park's graph was open there, led on to the landmark and had open nodes and no drop all
# round, and from where it was still rolling half a second later. On a road between rock and a drop, where no such ground
# is, it is the named place (BackPlaces) the ball rolled past.
# A few such places are kept. The ball goes to the one nearest to where it was lost of those where a ball has room now,
# for things rise in a park. When a machine stands on every one of them, only what is not a machine counts.
# The ball comes back to that very spot with the speed it had when it left the ground, heading along its road, from a named
# place along the way its row gives. Where a wall or a rock stands in that line it heads the way it rolled there.
# Before the first good place that is the stage's start.
# A ball that creeps or bounces over the ground keeps none of these. When none is near, the good ground next to it that a
# way leads to is kept, however slow it is.
# A Warden's fight can open at the end of a long flight or a ride high over the ground. Then the good ground nearest to
# where it opens is kept, at a few spots, for something may stand on one.
# A ball that stands or rolls STRAYED_S on ground outside the play area that no way leads back from is lost too, and so
# is one that is so long under the park's ground.

const ParkGraph := preload("res://src/world/park/park_graph.gd")

const LOOK_EVERY_S := 0.5
const KEPT := 8
# How far apart the places kept lie at least, all but the newest. So a ball that turns on one spot does not fill them.
const APART_M := 7.0
const ROOM_M := 16.0
# A ball further than this above or below a node does not stand on it.
const LEVEL_M := 3.0
const ROAD_HOPS := 3
const SPEED_MIN := 14.0
const ROLLING := 6.0
const STRAYED_S := 5.0
const AIR_SHARE := 0.3
# How far from where a fight opens its ground may lie, at how many spots it is remembered, and how far apart those lie.
const FIGHT_M := 48.0
const FIGHT_SPOTS := 3
const FIGHT_APART_M := 16.0
# How far from a named place, and how far above or below it, a ball still rolls past it.
const PAST_M := 28.0
const PAST_LEVEL_M := 8.0

var _graph
var _start := Vector2.ZERO
var _start_way := Vector3.FORWARD
var _free := Callable()
var _lies := Callable()
var _room := Callable()
# The newest last. `way` is how the ball rolled there, `named_way` what a named place gives, zero at any other.
var _kept: Array[Dictionary] = []
# A good place it has not yet rolled on from.
var _next := {}
var _named := []
var _inside := Rect2()
var _speed := 0.0
var _look_left := 0.0
var _beyond_s := 0.0


# `free` takes a place and a way, and says whether a ball can roll off along it. `named` are the park's BackPlaces.
# `lies` takes a ball and says whether it lies on the ground that a place's x and z lead back to, not on something above.
# `room` takes a place and whether machines count too, and says whether a ball fits there now.
func _init(graph, inside: Rect2, start: Vector2, start_way: Vector3, free: Callable, named := [], lies := _always, room := _always) -> void:
	_graph = graph
	_inside = inside
	_start = start
	_free = free
	_lies = lies
	_room = room
	_start_way = Vector3(start_way.x, 0.0, start_way.z).normalized()
	_named = named.filter(func(row: Dictionary) -> bool:
		return good_by_rock(graph, inside, row["at"]))


# `under` says that the ball is under the park's ground, on whatever holds it there.
func roll(delta: float, ball: Vector3, velocity: Vector3, on_floor: bool, under := false) -> void:
	_look_left -= delta
	if under:
		_beyond_s += delta
		return
	if not on_floor:
		return
	_beyond_s = _beyond_s + delta if beyond(_graph, _inside, ball) else 0.0
	_speed = Vector2(velocity.x, velocity.z).length()
	if _look_left > 0.0:
		return
	_look_left = LOOK_EVERY_S
	var rolling := _speed >= ROLLING
	if not _next.is_empty() and rolling:
		_next["way"] = Vector3(ball.x - _next["at"].x, 0.0, ball.z - _next["at"].y).normalized()
		_keep(_next)
	_next = {}
	if not _near_kept(ball) and _lies.call(ball):
		_keep_beside(ball, velocity)
	var here := ParkGraph.lattice_index(ball.x, ball.z)
	if not rolling or absf(_graph.py[here] - ball.y) > LEVEL_M:
		return
	if good(_graph, _inside, here) and _lies.call(ball):
		_next = {"node": here, "at": Vector2(ball.x, ball.z), "named_way": Vector3.ZERO}
		return
	var row := _past(ball)
	if not row.is_empty():
		_next = {"node": ParkGraph.lattice_index(row["at"].x, row["at"].y), "at": row["at"],
			"named_way": Vector3(row["way"].x, 0.0, row["way"].y).normalized()}


# The newest is always kept. The one before it stays only if it lies apart from the older ones, else the older one near it
# counts as rolled over again. One that the ball only came by makes way for one beside it that the ball rolled on from.
func _keep(place: Dictionary) -> void:
	if not _kept.is_empty() and _kept.back().has("came_by") and _kept.back()["at"].distance_to(place["at"]) < APART_M:
		_kept.pop_back()
	if not _kept.is_empty():
		var before: Dictionary = _kept.pop_back()
		for i in _kept.size():
			if _kept[i]["at"].distance_to(before["at"]) < APART_M:
				before = _kept.pop_at(i)
				break
		_kept.append(before)
	_kept.append(place)
	if _kept.size() > KEPT:
		_kept.pop_front()


func _near_kept(ball: Vector3) -> bool:
	var here := Vector2(ball.x, ball.z)
	return _kept.any(func(place: Dictionary) -> bool: return place["at"].distance_to(here) <= PAST_M)


# The first good ground along the ways that lead on from here, no further off than a named place may lie.
func _keep_beside(ball: Vector3, velocity: Vector3) -> void:
	var here := Vector2(ball.x, ball.z)
	var ways: Array[int] = [ParkGraph.lattice_index(ball.x, ball.z)]
	var next := 0
	while next < ways.size():
		var node := ways[next]
		next += 1
		if absf(_graph.py[node] - ball.y) > PAST_LEVEL_M:
			continue
		if _is_top(node) and good(_graph, _inside, node):
			_keep_node(node, Vector3(velocity.x, 0.0, velocity.z))
			return
		for e in range(_graph.off[node], _graph.off[node + 1]):
			var to: int = _graph.to[e]
			if _graph.ride[e] < 0 and not ways.has(to) and Vector2(_graph.px[to], _graph.pz[to]).distance_to(here) <= PAST_M:
				ways.append(to)


# A Warden's fight opens with the ball here, on the ground or in the air. The nearest spot is kept as the newest.
func fight_opened(ball: Vector3) -> void:
	if _near_kept(ball):
		return
	var here := Vector2(ball.x, ball.z)
	var away := func(node: int) -> float: return Vector2(_graph.px[node], _graph.pz[node]).distance_squared_to(here)
	var near := Array(_graph.disc_nodes(here, FIGHT_M)).filter(func(node: int) -> bool: return _is_top(node) and good(_graph, _inside, node))
	near.sort_custom(func(a: int, b: int) -> bool: return away.call(a) < away.call(b))
	var spots := []
	for node: int in near:
		if spots.size() < FIGHT_SPOTS and spots.all(func(spot: int) -> bool:
				return Vector2(_graph.px[spot] - _graph.px[node], _graph.pz[spot] - _graph.pz[node]).length() >= FIGHT_APART_M):
			spots.push_front(node)
	for node: int in spots:
		_keep_node(node, Vector3(_graph.px[node] - ball.x, 0.0, _graph.pz[node] - ball.z))


# Whether a ball set down there lies on this node, not on a deck over it.
func _is_top(node: int) -> bool:
	return ParkGraph.lattice_index(_graph.px[node], _graph.pz[node]) == node


func _keep_node(node: int, way: Vector3) -> void:
	_keep({"node": node, "at": Vector2(_graph.px[node], _graph.pz[node]), "named_way": Vector3.ZERO, "came_by": true,
		"way": way.normalized() if way.length_squared() > 1.0 else _start_way})


# The places kept, the newest first.
func places() -> Array:
	var out := _kept.map(func(place: Dictionary) -> Vector2: return place["at"])
	out.reverse()
	return out


static func _always(_what, _machines := false) -> bool:
	return true


# The nearest place kept that has room, empty when there is none. Without a `lost` it is the newest.
func _back(lost: Vector2) -> Dictionary:
	var from := _kept.duplicate()
	from.reverse()
	if lost.is_finite():
		from.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["at"].distance_squared_to(lost) < b["at"].distance_squared_to(lost))
	for machines: bool in [true, false]:
		for place: Dictionary in from:
			if _room.call(place["at"], machines):
				return place
	return {}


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
	return true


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


func place(lost := Vector2.INF) -> Vector2:
	return _back(lost).get("at", _start)


func velocity(lost := Vector2.INF) -> Vector3:
	return _heading(_back(lost)) * maxf(_speed, SPEED_MIN)


func _heading(back: Dictionary) -> Vector3:
	if back.is_empty():
		return _start_way
	if back["named_way"] != Vector3.ZERO:
		return back["named_way"]
	for hops in [ROAD_HOPS, 1]:
		var way := _road(back["node"], hops)
		if way != Vector3.ZERO and _free.call(back["at"], way):
			return way
	return back["way"]


# The way a road leaves a node, a few nodes on so that it does not follow the grid's own corners.
func _road(from: int, hops: int) -> Vector3:
	var node := from
	for hop in hops:
		var next := -1
		var best: float = _graph.d_land[node]
		for e in range(_graph.off[node], _graph.off[node + 1]):
			# At a deck's lip only a flight leads on, and that is the way to face there.
			if (hop == 0 or _graph.ride[e] < 0) and _graph.d_land[_graph.to[e]] < best:
				best = _graph.d_land[_graph.to[e]]
				next = _graph.to[e]
		if next < 0:
			break
		node = next
	var way := Vector3(_graph.px[node] - _graph.px[from], 0.0, _graph.pz[node] - _graph.pz[from])
	return way.normalized() if way.length_squared() > 1.0 else Vector3.ZERO
