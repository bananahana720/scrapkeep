extends RefCounted

const DEFAULT_CELL_SIZE := 8.0

var cell_size := DEFAULT_CELL_SIZE
var _inv_cell := 1.0 / DEFAULT_CELL_SIZE
var _cells := {}
var _by_pack := {}
var _all: Array = []
var _wardens: Array = []
var _node_cell := {}
var _tick_frame := -1


func _init(p_cell_size := DEFAULT_CELL_SIZE) -> void:
	cell_size = maxf(p_cell_size, 1.0)
	_inv_cell = 1.0 / cell_size


func clear() -> void:
	_cells.clear()
	_by_pack.clear()
	_all.clear()
	_wardens.clear()
	_node_cell.clear()
	_tick_frame = -1


func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x * _inv_cell), floori(pos.z * _inv_cell))


func rebuild(nodes: Array, frame := -1) -> void:
	_cells.clear()
	_by_pack.clear()
	_all.clear()
	_wardens.clear()
	_node_cell.clear()
	_tick_frame = frame
	for enemy in nodes:
		insert(enemy)


func insert(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy) or not (enemy is Node3D):
		return
	var node := enemy as Node3D
	if node.is_queued_for_deletion():
		return
	if node.has_method("is_dead") and node.is_dead():
		return
	var id := node.get_instance_id()
	if _node_cell.has(id):
		return
	var cell := cell_of(node.global_position)
	_node_cell[id] = cell
	_all.append(node)
	if _cells.has(cell):
		(_cells[cell] as Array).append(node)
	else:
		_cells[cell] = [node]
	if node.get("kind") == "warden":
		_wardens.append(node)
	var pack := int(node.get_meta("pack_seq", -1))
	if pack >= 0:
		if _by_pack.has(pack):
			(_by_pack[pack] as Array).append(node)
		else:
			_by_pack[pack] = [node]


func remove(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var id: int = enemy.get_instance_id()
	if not _node_cell.has(id):
		return
	var cell: Vector2i = _node_cell[id]
	_node_cell.erase(id)
	var bucket: Array = _cells.get(cell, [])
	bucket.erase(enemy)
	_all.erase(enemy)
	_wardens.erase(enemy)
	if enemy.has_meta("pack_seq"):
		var pack := int(enemy.get_meta("pack_seq", -1))
		if pack >= 0 and _by_pack.has(pack):
			(_by_pack[pack] as Array).erase(enemy)


func all() -> Array:
	return _all


func wardens() -> Array:
	return _wardens


func size() -> int:
	return _all.size()


func frame_id() -> int:
	return _tick_frame


func query_radius(center: Vector3, radius: float, pad := 2.5, exclude: Object = null, include_dead := false) -> Array:
	var out: Array = []
	var reach := maxf(0.0, radius) + maxf(0.0, pad)
	var r2 := reach * reach
	var min_cx := floori((center.x - reach) * _inv_cell)
	var max_cx := floori((center.x + reach) * _inv_cell)
	var min_cz := floori((center.z - reach) * _inv_cell)
	var max_cz := floori((center.z + reach) * _inv_cell)
	for cz in range(min_cz, max_cz + 1):
		for cx in range(min_cx, max_cx + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				continue
			var bucket: Array = _cells[key]
			for enemy in bucket:
				if enemy == exclude or not is_instance_valid(enemy):
					continue
				var node := enemy as Node3D
				if node.is_queued_for_deletion():
					continue
				if not include_dead and node.has_method("is_dead") and node.is_dead():
					continue
				var p := node.global_position
				var dx := p.x - center.x
				var dz := p.z - center.z
				if dx * dx + dz * dz <= r2:
					out.append(node)
	return out


func query_aabb_xz(min_x: float, min_z: float, max_x: float, max_z: float, pad := 2.5, include_dead := false) -> Array:
	var out: Array = []
	var lo_x := minf(min_x, max_x) - pad
	var hi_x := maxf(min_x, max_x) + pad
	var lo_z := minf(min_z, max_z) - pad
	var hi_z := maxf(min_z, max_z) + pad
	var min_cx := floori(lo_x * _inv_cell)
	var max_cx := floori(hi_x * _inv_cell)
	var min_cz := floori(lo_z * _inv_cell)
	var max_cz := floori(hi_z * _inv_cell)
	for cz in range(min_cz, max_cz + 1):
		for cx in range(min_cx, max_cx + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				continue
			var bucket: Array = _cells[key]
			for enemy in bucket:
				if not is_instance_valid(enemy):
					continue
				var node := enemy as Node3D
				if node.is_queued_for_deletion():
					continue
				if not include_dead and node.has_method("is_dead") and node.is_dead():
					continue
				var p := node.global_position
				if p.x >= lo_x and p.x <= hi_x and p.z >= lo_z and p.z <= hi_z:
					out.append(node)
	return out


func query_segment(from: Vector3, to: Vector3, half_width: float, pad := 2.5, include_dead := false) -> Array:
	return query_aabb_xz(minf(from.x, to.x), minf(from.z, to.z), maxf(from.x, to.x), maxf(from.z, to.z),
		maxf(0.0, half_width) + pad, include_dead)


func query_nearest(center: Vector3, max_radius: float, exclude: Array = [], predicate := Callable()) -> Node3D:
	var best: Node3D = null
	var best_d := max_radius
	for enemy in query_radius(center, max_radius, 0.0):
		if enemy in exclude:
			continue
		if predicate.is_valid() and not bool(predicate.call(enemy)):
			continue
		var d := (enemy as Node3D).global_position.distance_to(center)
		if d <= best_d:
			best_d = d
			best = enemy as Node3D
	return best


func query_nearest_list(center: Vector3, max_radius: float, limit: int, predicate := Callable()) -> Array:
	var found := []
	for enemy in query_radius(center, max_radius, 0.0):
		if predicate.is_valid() and not bool(predicate.call(enemy)):
			continue
		var d := (enemy as Node3D).global_position.distance_to(center)
		if d <= max_radius:
			found.append([d, enemy])
	found.sort_custom(func(a, b): return a[0] < b[0])
	var out := []
	for i in mini(limit, found.size()):
		out.append(found[i][1])
	return out


func query_pack(pack_seq: int) -> Array:
	return _by_pack.get(pack_seq, [])


func query_nearby_wardens(center: Vector3, radius: float) -> Array:
	var out: Array = []
	var r2 := radius * radius
	for w in _wardens:
		if not is_instance_valid(w):
			continue
		var node := w as Node3D
		if node.is_queued_for_deletion() or (node.has_method("is_dead") and node.is_dead()):
			continue
		if node.global_position.distance_squared_to(center) <= r2:
			out.append(node)
	return out


func has_earlier_waiting(waiting_nodes: Array, mine_frame: int, mine_id: int, unit: Node) -> bool:
	var mine_serial := int(unit.lod_slot_id()) if unit != null and unit.has_method("lod_slot_id") else mine_id
	for other in waiting_nodes:
		if other == unit or not is_instance_valid(other):
			continue
		var wf := int(other.get_meta("attack_budget_wait", 0))
		var other_serial := int(other.lod_slot_id()) if other.has_method("lod_slot_id") else 0
		if wf < mine_frame or (wf == mine_frame and other_serial < mine_serial):
			return true
	return false
