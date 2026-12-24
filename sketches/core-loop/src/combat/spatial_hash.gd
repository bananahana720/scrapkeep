extends RefCounted

const EnemyBase := preload("res://src/combat/enemy.gd")
const DEFAULT_CELL_SIZE := 8.0
# A shot looks this far round its line for the middles of machines. The few whose low parts reach further are kept apart.
const LINE_PAD := 6.25

var cell_size := DEFAULT_CELL_SIZE
var _inv_cell := 1.0 / DEFAULT_CELL_SIZE
var _cells := {}
var _all: Array = []
var _all_idx := {}
var _node_cell := {}
var _wide: Array[EnemyBase] = []


func _init(p_cell_size := DEFAULT_CELL_SIZE) -> void:
	cell_size = maxf(p_cell_size, 1.0)
	_inv_cell = 1.0 / cell_size


func clear() -> void:
	for node in _all:
		if is_instance_valid(node) and node is EnemyBase and (node as EnemyBase).is_tracking_movement(self):
			(node as EnemyBase).clear_spatial_cell()
	_cells.clear()
	_all.clear()
	_all_idx.clear()
	_node_cell.clear()
	_wide.clear()


func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x * _inv_cell), floori(pos.z * _inv_cell))


func rebuild(nodes: Array) -> void:
	clear()
	for enemy in nodes:
		insert(enemy)


func insert(enemy) -> void:
	if not is_instance_valid(enemy) or not enemy is Node3D:
		return
	var node := enemy as Node3D
	if not _available(node):
		return
	var id := node.get_instance_id()
	if _node_cell.has(id):
		return
	_enter_cell(node, id, cell_of(node.global_position))
	_all_idx[id] = _all.size()
	_all.append(node)
	if node is EnemyBase:
		note_reach(node)
	if not node.tree_exiting.is_connected(remove):
		node.tree_exiting.connect(remove.bind(node), CONNECT_ONE_SHOT)


# A machine tells this when its low parts or its size change.
func note_reach(machine: EnemyBase) -> void:
	if not _node_cell.has(machine.get_instance_id()):
		return
	var listed := machine in _wide
	if machine.body_reach > LINE_PAD and not listed:
		_wide.append(machine)
	elif machine.body_reach <= LINE_PAD and listed:
		_wide.erase(machine)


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
	if node is EnemyBase and (node as EnemyBase).is_tracking_movement(self):
		(node as EnemyBase).set_spatial_cell(cell.x, cell.y)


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
	if not _wide.is_empty():
		_wide.erase(enemy)
	if enemy is EnemyBase and (enemy as EnemyBase).is_tracking_movement(self):
		(enemy as EnemyBase).clear_spatial_cell()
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


func all() -> Array:
	return _all


func size() -> int:
	return _all.size()


func sync_tracked_cell(enemy: EnemyBase) -> void:
	var cell = _node_cell.get(enemy.get_instance_id())
	if cell != null:
		var c: Vector2i = cell
		enemy.set_spatial_cell(c.x, c.y)
	else:
		enemy.clear_spatial_cell()


func separation_for(pos: Vector3, radius: float, pad: float, exclude: Node3D, shoulder := Vector3.ZERO) -> Vector3:
	if radius <= 0.0 or not is_finite(radius) or not is_finite(pad) or _cells.is_empty():
		return Vector3.ZERO
	var reach := radius + maxf(0.0, pad)
	var r_sq := radius * radius
	var min_cx := floori((pos.x - reach) * _inv_cell)
	var max_cx := floori((pos.x + reach) * _inv_cell)
	var min_cz := floori((pos.z - reach) * _inv_cell)
	var max_cz := floori((pos.z + reach) * _inv_cell)
	var push := Vector3.ZERO
	var runner := exclude as EnemyBase if shoulder != Vector3.ZERO else null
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
				if runner != null and (absf(away.y) > 2.0 or (nb3 is EnemyBase and nb3.is_hitstop_frozen())):
					continue
				away.y = 0.0
				var len_sq := away.length_squared()
				# Coincident hulls and single-file rows have no natural lateral.
				# Stable spawn slots send the two shoulders to opposite sides.
				if runner != null and nb3 is EnemyBase and len_sq < r_sq and absf(away.dot(shoulder)) < 0.08:
					var bias := signi(runner.lod_slot_id() - nb3.lod_slot_id())
					push += shoulder * bias * (radius - sqrt(len_sq)) * 1.5
				if len_sq > 0.0001 and len_sq < r_sq:
					var dist := sqrt(len_sq)
					var normal := away / dist
					# A neighbour beside us calls for a sidestep. Only a
					# body in the row ahead should slow the approach.
					if runner != null and absf(away.cross(shoulder).y) < 0.75:
						normal = shoulder * normal.dot(shoulder)
					push += normal * (radius - dist) * (3.8 if runner != null else 2.5)
	return push


func _candidates(left: float, top: float, right: float, bottom: float) -> Array:
	if _all.is_empty() or not (left <= right and top <= bottom):
		return []
	var max_span := float(_all.size() + 1) * cell_size
	if not (right - left <= max_span and bottom - top <= max_span):
		return _all
	var x0 := floori(left * _inv_cell)
	var x1 := floori(right * _inv_cell)
	var z0 := floori(top * _inv_cell)
	var z1 := floori(bottom * _inv_cell)
	if (x1 - x0 + 1) * (z1 - z0 + 1) > _all.size():
		return _all
	var candidates := []
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var bucket = _cells.get(Vector2i(x, z))
			if bucket != null:
				candidates.append_array(bucket)
	return candidates


static func _available(node: Node3D, include_dead := false) -> bool:
	if node.is_queued_for_deletion():
		return false
	if include_dead:
		return true
	if node is EnemyBase:
		return not (node as EnemyBase).is_dead()
	return not node.has_method("is_dead") or not node.is_dead()


static func target_before(a: Node3D, b: Node3D) -> bool:
	var pa := a.global_position
	var pb := b.global_position
	if pa != pb:
		return pa < pb
	# Even collocated enemies have a stable scene order across allocation histories.
	return b.is_greater_than(a)


func query_radius(center: Vector3, radius: float, pad := 2.5, exclude: Object = null, include_dead := false) -> Array:
	var out: Array = []
	if not (radius >= 0.0) or _cells.is_empty():
		return out
	var r := radius + maxf(0.0, pad)
	var r2 := r * r
	var cx := center.x
	var cz := center.z
	for item in _candidates(cx - r, cz - r, cx + r, cz + r):
		if item == exclude or not is_instance_valid(item):
			continue
		var node := item as Node3D
		var p := node.global_position
		var dx := p.x - cx
		var dz := p.z - cz
		if dx * dx + dz * dz <= r2 and _available(node, include_dead):
			out.append(node)
	return out


func query_nearest_k(center: Vector3, radius: float, count: int, exclude: Array = []) -> Array[Node3D]:
	if count <= 0 or not (radius >= 0.0) or _cells.is_empty():
		return []
	# A hit within one cell width beats every candidate outside this square.
	if count == 1 and radius > cell_size and _all.size() > 9:
		var close := _candidates(center.x - cell_size, center.z - cell_size, center.x + cell_size, center.z + cell_size)
		var best := nearest_in(close, center, cell_size, 1, exclude)
		if not best.is_empty():
			return best
	return nearest_in(_candidates(center.x - radius, center.z - radius, center.x + radius, center.z + radius), center, radius, count, exclude)


static func nearest_in(candidates: Array, center: Vector3, radius: float, count: int, exclude: Array = []) -> Array[Node3D]:
	var near: Array[Node3D] = []
	if count <= 0 or not (radius >= 0.0):
		return near
	var ds: Array[float] = []
	var limit := radius * radius
	var cx := center.x
	var cy := center.y
	var cz := center.z
	for item in candidates:
		if not is_instance_valid(item):
			continue
		var node := item as Node3D
		if node == null:
			continue
		var p := node.global_position
		# Cull clear misses at vector precision. Rank close calls using the same precision as cell bounds.
		if p.distance_squared_to(center) > limit * 2.0:
			continue
		var dx := p.x - cx
		var dy := p.y - cy
		var dz := p.z - cz
		var d := dx * dx + dy * dy + dz * dz
		if not (d <= limit) or not _available(node) or node in exclude:
			continue
		if d == limit and near.size() == count and not target_before(node, near[-1]):
			continue
		if count == 1:
			if near.is_empty():
				near.append(node)
			else:
				near[0] = node
			limit = d
			continue
		var at := ds.bsearch(d, true)
		while at < ds.size() and ds[at] == d and target_before(near[at], node):
			at += 1
		if at >= count or (at < near.size() and near[at] == node):
			continue
		near.insert(at, node)
		ds.insert(at, d)
		if near.size() > count:
			near.pop_back()
			ds.pop_back()
		if near.size() == count:
			limit = ds[-1]
	return near


func query_aabb_xz(min_x: float, min_z: float, max_x: float, max_z: float, pad := 2.5, include_dead := false) -> Array:
	var out: Array = []
	if _cells.is_empty():
		return out
	var lo_x := minf(min_x, max_x) - pad
	var hi_x := maxf(min_x, max_x) + pad
	var lo_z := minf(min_z, max_z) - pad
	var hi_z := maxf(min_z, max_z) + pad
	for item in _candidates(lo_x, lo_z, hi_x, hi_z):
		if not is_instance_valid(item):
			continue
		var node := item as Node3D
		var p := node.global_position
		if p.x >= lo_x and p.x <= hi_x and p.z >= lo_z and p.z <= hi_z and _available(node, include_dead):
			out.append(node)
	return out


func query_segment(from: Vector3, to: Vector3, half_width: float, pad := 2.5, include_dead := false) -> Array:
	return query_aabb_xz(minf(from.x, to.x), minf(from.z, to.z), maxf(from.x, to.x), maxf(from.z, to.z),
		maxf(0.0, half_width) + pad, include_dead)


# Everything whose body, low parts included, may lie within half_width of the line. A point is a line of no length.
# It runs once a tick for every bolt in the air, so whoever asks passes over the dead.
func query_line(from: Vector3, to: Vector3, half_width: float) -> Array:
	var out: Array = []
	var lo_x := minf(from.x, to.x) - half_width
	var hi_x := maxf(from.x, to.x) + half_width
	var lo_z := minf(from.z, to.z) - half_width
	var hi_z := maxf(from.z, to.z) + half_width
	for machine in _wide:
		if not is_instance_valid(machine):
			continue
		var pad := machine.body_reach
		var at := machine.global_position
		if at.x >= lo_x - pad and at.x <= hi_x + pad and at.z >= lo_z - pad and at.z <= hi_z + pad and not machine.is_queued_for_deletion():
			out.append(machine)
	var far := out.size()
	lo_x -= LINE_PAD
	hi_x += LINE_PAD
	lo_z -= LINE_PAD
	hi_z += LINE_PAD
	for item in _candidates(lo_x, lo_z, hi_x, hi_z):
		if not is_instance_valid(item):
			continue
		var node: Node3D = item
		var p := node.global_position
		if p.x >= lo_x and p.x <= hi_x and p.z >= lo_z and p.z <= hi_z and not node.is_queued_for_deletion() and (far == 0 or node not in out):
			out.append(node)
	return out
