extends RefCounted

const EnemyBase := preload("res://src/combat/enemy.gd")
const DEFAULT_CELL_SIZE := 8.0

var cell_size := DEFAULT_CELL_SIZE
var _inv_cell := 1.0 / DEFAULT_CELL_SIZE
var _cells := {}
var _by_pack := {}
var _all: Array = []
var _all_idx := {}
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
	_all_idx.clear()
	_wardens.clear()
	_node_cell.clear()
	_tick_frame = -1


func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x * _inv_cell), floori(pos.z * _inv_cell))


func rebuild(nodes: Array, frame := -1) -> void:
	_cells.clear()
	_by_pack.clear()
	_all.clear()
	_all_idx.clear()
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
	var eb := node as EnemyBase
	var is_dead: bool = eb.is_dead() if eb != null else (node.has_method("is_dead") and bool(node.is_dead()))
	if is_dead:
		return
	var id := node.get_instance_id()
	if _node_cell.has(id):
		return
	_enter_cell(node, id, cell_of(node.global_position))
	_all_idx[id] = _all.size()
	_all.append(node)
	var kind_val := eb.kind if eb != null else String(node.get("kind"))
	if kind_val == "warden":
		_wardens.append(node)
	var pack := int(node.get_meta("pack_seq", -1)) if node.has_meta("pack_seq") else -1
	if pack >= 0:
		if _by_pack.has(pack):
			(_by_pack[pack] as Array).append(node)
		else:
			_by_pack[pack] = [node]


func relocate(node: Node3D) -> void:
	var id := node.get_instance_id()
	var before = _node_cell.get(id)
	if before == null:
		return
	var next := cell_of(node.global_position)
	if next == before:
		return
	_leave_cell(node, before)
	_enter_cell(node, id, next)


func _enter_cell(node: Node3D, id: int, cell: Vector2i) -> void:
	_node_cell[id] = cell
	if _cells.has(cell):
		(_cells[cell] as Array).append(node)
	else:
		_cells[cell] = [node]


func _leave_cell(node: Node3D, cell: Vector2i) -> void:
	var bucket: Array = _cells[cell]
	bucket.erase(node)
	if bucket.is_empty():
		_cells.erase(cell)


func remove(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var id: int = enemy.get_instance_id()
	if not _node_cell.has(id):
		return
	var cell: Vector2i = _node_cell[id]
	_node_cell.erase(id)
	_leave_cell(enemy, cell)
	if _all_idx.has(id):
		var idx: int = _all_idx[id]
		_all_idx.erase(id)
		var last_idx := _all.size() - 1
		if idx < last_idx:
			var moved = _all[last_idx]
			_all[idx] = moved
			if is_instance_valid(moved):
				_all_idx[(moved as Object).get_instance_id()] = idx
		_all.resize(last_idx)
	if not _wardens.is_empty():
		var eb := enemy as EnemyBase
		if (eb != null and eb.kind == "warden") or (eb == null and enemy.get("kind") == "warden"):
			_wardens.erase(enemy)
	if enemy.has_meta("pack_seq"):
		var pack := int(enemy.get_meta("pack_seq", -1))
		if pack >= 0 and _by_pack.has(pack):
			var bp: Array = _by_pack[pack]
			var pi := bp.find(enemy)
			if pi >= 0:
				var p_last := bp.size() - 1
				if pi < p_last:
					bp[pi] = bp[p_last]
				bp.resize(p_last)


func all() -> Array:
	return _all


func wardens() -> Array:
	return _wardens


func size() -> int:
	return _all.size()


func frame_id() -> int:
	return _tick_frame


func separation_for(pos: Vector3, radius: float, pad: float, exclude: Node3D) -> Vector3:
	if _cells.is_empty():
		return Vector3.ZERO
	var reach := radius + pad
	var r_sq := radius * radius
	var min_cx := floori((pos.x - reach) * _inv_cell)
	var max_cx := floori((pos.x + reach) * _inv_cell)
	var min_cz := floori((pos.z - reach) * _inv_cell)
	var max_cz := floori((pos.z + reach) * _inv_cell)
	var push := Vector3.ZERO
	for cx in range(min_cx, max_cx + 1):
		for cz in range(min_cz, max_cz + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				continue
			var bucket: Array = _cells[key]
			for nb in bucket:
				if nb == exclude or not is_instance_valid(nb):
					continue
				var nb3 := nb as Node3D
				if nb3 is EnemyBase:
					if (nb3 as EnemyBase).is_dead():
						continue
				elif nb3.has_method("is_dead") and nb3.is_dead():
					continue
				var away := pos - nb3.global_position
				away.y = 0.0
				var len_sq := away.length_squared()
				if len_sq > 0.0001 and len_sq < r_sq:
					var dist := sqrt(len_sq)
					push += (away / dist) * (radius - dist) * 2.5
	return push


func query_radius(center: Vector3, radius: float, pad := 2.5, exclude: Object = null, include_dead := false) -> Array:
	var out: Array = []
	var reach := maxf(0.0, radius) + maxf(0.0, pad)
	var r2 := reach * reach
	var min_cx := floori((center.x - reach) * _inv_cell)
	var max_cx := floori((center.x + reach) * _inv_cell)
	var min_cz := floori((center.z - reach) * _inv_cell)
	var max_cz := floori((center.z + reach) * _inv_cell)
	var cell_count := (max_cx - min_cx + 1) * (max_cz - min_cz + 1)
	if cell_count > _all.size():
		for enemy in _all:
			if enemy == exclude or not is_instance_valid(enemy):
				continue
			var node := enemy as Node3D
			if node.is_queued_for_deletion():
				continue
			var eb := node as EnemyBase
			if not include_dead:
				if eb != null:
					if eb.is_dead():
						continue
				elif node.has_method("is_dead") and node.is_dead():
					continue
			var p := node.global_position
			var dx := p.x - center.x
			var dz := p.z - center.z
			if dx * dx + dz * dz <= r2:
				out.append(node)
		return out
	for cz in range(min_cz, max_cz + 1):
		for cx in range(min_cx, max_cx + 1):
			var bucket = _cells.get(Vector2i(cx, cz))
			if bucket == null:
				continue
			for enemy in (bucket as Array):
				if enemy == exclude or not is_instance_valid(enemy):
					continue
				var node := enemy as Node3D
				if node.is_queued_for_deletion():
					continue
				var eb := node as EnemyBase
				if not include_dead:
					if eb != null:
						if eb.is_dead():
							continue
					elif node.has_method("is_dead") and node.is_dead():
						continue
				var p := node.global_position
				var dx := p.x - center.x
				var dz := p.z - center.z
				if dx * dx + dz * dz <= r2:
					out.append(node)
	return out


func query_nearest_k(center: Vector3, radius: float, count: int) -> Array[Node3D]:
	if count <= 0 or _cells.is_empty():
		return []
	var r2 := radius * radius
	var min_cx := floori((center.x - radius) * _inv_cell)
	var max_cx := floori((center.x + radius) * _inv_cell)
	var min_cz := floori((center.z - radius) * _inv_cell)
	var max_cz := floori((center.z + radius) * _inv_cell)
	var cell_count := (max_cx - min_cx + 1) * (max_cz - min_cz + 1)
	if count == 1:
		var best: Node3D = null
		var best_d2 := r2
		if cell_count > _all.size():
			for enemy in _all:
				if not is_instance_valid(enemy):
					continue
				var node := enemy as Node3D
				if node.is_queued_for_deletion():
					continue
				var eb := node as EnemyBase
				if eb != null:
					if eb.is_dead():
						continue
				elif node.has_method("is_dead") and node.is_dead():
					continue
				var d2 := node.global_position.distance_squared_to(center)
				if d2 <= best_d2:
					best_d2 = d2
					best = node
		else:
			for cz in range(min_cz, max_cz + 1):
				for cx in range(min_cx, max_cx + 1):
					var bucket = _cells.get(Vector2i(cx, cz))
					if bucket == null:
						continue
					for enemy in (bucket as Array):
						if not is_instance_valid(enemy):
							continue
						var node := enemy as Node3D
						if node.is_queued_for_deletion():
							continue
						var eb := node as EnemyBase
						if eb != null:
							if eb.is_dead():
								continue
						elif node.has_method("is_dead") and node.is_dead():
							continue
						var d2 := node.global_position.distance_squared_to(center)
						if d2 <= best_d2:
							best_d2 = d2
							best = node
		var out_one: Array[Node3D] = []
		if best != null:
			out_one.append(best)
		return out_one
	var near: Array[Node3D] = []
	var near_d2: Array[float] = []
	if cell_count > _all.size():
		for enemy in _all:
			if not is_instance_valid(enemy):
				continue
			var node := enemy as Node3D
			if node.is_queued_for_deletion():
				continue
			var eb := node as EnemyBase
			if eb != null:
				if eb.is_dead():
					continue
			elif node.has_method("is_dead") and node.is_dead():
				continue
			var d2 := node.global_position.distance_squared_to(center)
			if d2 <= r2:
				var n := near.size()
				if n < count:
					near.append(node)
					near_d2.append(d2)
					var k := n
					while k > 0 and near_d2[k - 1] > d2:
						near_d2[k] = near_d2[k - 1]
						near[k] = near[k - 1]
						k -= 1
					near_d2[k] = d2
					near[k] = node
				elif d2 < near_d2[count - 1]:
					var k := count - 1
					while k > 0 and near_d2[k - 1] > d2:
						near_d2[k] = near_d2[k - 1]
						near[k] = near[k - 1]
						k -= 1
					near_d2[k] = d2
					near[k] = node
	else:
		for cz in range(min_cz, max_cz + 1):
			for cx in range(min_cx, max_cx + 1):
				var bucket = _cells.get(Vector2i(cx, cz))
				if bucket == null:
					continue
				for enemy in (bucket as Array):
					if not is_instance_valid(enemy):
						continue
					var node := enemy as Node3D
					if node.is_queued_for_deletion():
						continue
					var eb := node as EnemyBase
					if eb != null:
						if eb.is_dead():
							continue
					elif node.has_method("is_dead") and node.is_dead():
						continue
					var d2 := node.global_position.distance_squared_to(center)
					if d2 <= r2:
						var n := near.size()
						if n < count:
							near.append(node)
							near_d2.append(d2)
							var k := n
							while k > 0 and near_d2[k - 1] > d2:
								near_d2[k] = near_d2[k - 1]
								near[k] = near[k - 1]
								k -= 1
							near_d2[k] = d2
							near[k] = node
						elif d2 < near_d2[count - 1]:
							var k := count - 1
							while k > 0 and near_d2[k - 1] > d2:
								near_d2[k] = near_d2[k - 1]
								near[k] = near[k - 1]
								k -= 1
							near_d2[k] = d2
							near[k] = node
	return near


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
	var cell_count := (max_cx - min_cx + 1) * (max_cz - min_cz + 1)
	if cell_count > _all.size():
		for enemy in _all:
			if not is_instance_valid(enemy):
				continue
			var node := enemy as Node3D
			if node.is_queued_for_deletion():
				continue
			if not include_dead:
				var eb := node as EnemyBase
				if eb != null:
					if eb.is_dead():
						continue
				elif node.has_method("is_dead") and node.is_dead():
					continue
			var p := node.global_position
			if p.x >= lo_x and p.x <= hi_x and p.z >= lo_z and p.z <= hi_z:
				out.append(node)
		return out
	for cz in range(min_cz, max_cz + 1):
		for cx in range(min_cx, max_cx + 1):
			var bucket = _cells.get(Vector2i(cx, cz))
			if bucket == null:
				continue
			for enemy in (bucket as Array):
				if not is_instance_valid(enemy):
					continue
				var node := enemy as Node3D
				if node.is_queued_for_deletion():
					continue
				if not include_dead:
					var eb := node as EnemyBase
					if eb != null:
						if eb.is_dead():
							continue
					elif node.has_method("is_dead") and node.is_dead():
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
		var eb := node as EnemyBase
		if node.is_queued_for_deletion():
			continue
		if eb != null:
			if eb.is_dead():
				continue
		elif node.has_method("is_dead") and node.is_dead():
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
