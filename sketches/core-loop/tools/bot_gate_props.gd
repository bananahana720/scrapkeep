extends RefCounted

const GATE_PROBE := 9.0
const GATE_TURN := 30.0
const GATE_MARGIN := 4.0
const GATE_DETOUR_SECONDS := 6.0

var game
var _count: Callable
var _gate_detour := Vector3.ZERO
var _gate_detour_left := 0.0


func _init(game_ref, count: Callable) -> void:
	game = game_ref
	_count = count


func round_props(ball: Vector3, target: Vector3, delta: float, island_gates: bool) -> Vector3:
	_gate_detour_left -= delta
	if _gate_detour_left > 0.0 and _flat(ball, _gate_detour) > 3.0:
		return _gate_detour
	var line := target - ball
	line.y = 0.0
	if line.length() < 1.0:
		return target
	var reach := minf(line.length(), GATE_PROBE)
	line = line.normalized()
	var hit := _gate_probe(ball, line, reach)
	if hit.is_empty():
		return target
	var walls := _prop_footprint(hit["collider"])
	if island_gates and walls.has_point(Vector2(ball.x, ball.z)):
		_gate_detour = ball - line * (walls.size.length() * 0.5 + GATE_MARGIN)
		_gate_detour_left = GATE_DETOUR_SECONDS
		_count.call("gate_backouts")
		return _gate_detour
	var box := walls.grow(GATE_MARGIN)
	var best_cost := INF
	var best := Vector3.ZERO
	if box.has_area():
		for corner in [box.position, box.position + Vector2(box.size.x, 0.0), box.position + Vector2(0.0, box.size.y), box.end]:
			var at := Vector3(corner.x, ball.y, corner.y)
			var way := at - ball
			way.y = 0.0
			if way.length() < 1.0 or not _gate_probe(ball, way.normalized(), way.length()).is_empty():
				continue
			var cost := way.length() + _flat(at, target)
			if cost < best_cost:
				best_cost = cost
				best = at
	if best_cost < INF:
		_gate_detour = best
		_gate_detour_left = GATE_DETOUR_SECONDS
		_count.call("gate_detours")
		return best
	for step in range(1, 7):
		for side in [1.0, -1.0]:
			var heading := line.rotated(Vector3.UP, deg_to_rad(GATE_TURN * step * side))
			if _gate_probe(ball, heading, GATE_PROBE).is_empty():
				_gate_detour = ball + heading * GATE_PROBE
				_gate_detour_left = 1.0
				_count.call("gate_detours")
				return _gate_detour
	return target


func cancel_detour() -> void:
	_gate_detour_left = 0.0


func _gate_probe(from: Vector3, heading: Vector3, length: float) -> Dictionary:
	var origin := from + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(origin, origin + heading * length)
	var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var node := hit["collider"] as Node
	if "/Ground" in str(node.get_path()):
		return {}
	return hit


func _body_shapes(body: Node) -> Array:
	var out: Array = []
	var body_3d := body as CollisionObject3D
	if body_3d == null:
		return out
	for owner_id in body_3d.get_shape_owners():
		var at := body_3d.global_transform * body_3d.shape_owner_get_transform(owner_id)
		for i in body_3d.shape_owner_get_shape_count(owner_id):
			out.append({"shape": body_3d.shape_owner_get_shape(owner_id, i), "global_transform": at})
	return out


func _prop_footprint(body: Node) -> Rect2:
	var owner_node: Node = body.get_parent()
	var shapes: Array = []
	if owner_node != null and owner_node.get_child_count() <= 12:
		for child in owner_node.get_children():
			if child is CollisionObject3D:
				shapes.append_array(_body_shapes(child))
	if shapes.is_empty():
		shapes = _body_shapes(body)
	var box := Rect2()
	var first := true
	for cs in shapes:
		var bs := cs.shape as BoxShape3D
		if bs == null:
			continue
		for sx in [-0.5, 0.5]:
			for sz in [-0.5, 0.5]:
				var corner: Vector3 = cs.global_transform * Vector3(bs.size.x * sx, 0.0, bs.size.z * sz)
				if first:
					box = Rect2(Vector2(corner.x, corner.z), Vector2.ZERO)
					first = false
				else:
					box = box.expand(Vector2(corner.x, corner.z))
	return box


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
