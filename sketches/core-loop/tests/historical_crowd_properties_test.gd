extends SceneTree

const Chaser := preload("res://src/combat/chaser.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const T := preload("res://tests/support/t.gd")


class DeadDummy extends Node3D:
	var dead := false

	func is_dead() -> bool:
		return dead


var _t := T.new("historical_crowd_properties_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_encounter_orders()
	for cell in [1.0, 8.0, 15.0]:
		_cross_cells(cell)
		await _nearest(cell)
	_deterministic_ties_and_parity()
	_negative_radius_and_boundaries()
	_sparse_area_avoids_all_scan()
	_rebuild_signal_connections()
	quit(_t.verdict())


func _chaser(arena: Node3D) -> Chaser:
	var chaser := Chaser.new()
	arena.add_child(chaser)
	chaser.setup(null, null, arena, Callable(), 1.0)
	return chaser


func _encounter_orders() -> void:
	var arenas: Array[Node3D] = [Node3D.new(), Node3D.new()]
	var pools: Array[HordePool] = [HordePool.new(), HordePool.new()]
	for i in 2:
		root.add_child(arenas[i])
		pools[i].setup(arenas[i])
	var first := ""
	var cases := 0
	for order in 16:
		for reset in [-1, 0, 1]:
			pools[0].clear()
			pools[1].clear()
			var expected := [0, 0]
			for step in 6:
				if step == 2 and reset >= 0:
					pools[reset].clear()
					expected[reset] = 0
				var arena: int = ((order >> step) & 1) if step < 4 else step - 4
				var unit := _chaser(arenas[arena])
				expected[arena] += 1
				if unit.lod_slot_id() != expected[arena] and first.is_empty():
					first = "order=%d reset=%d step=%d arena=%d expected=%d got=%d" % [order, reset, step, arena, expected[arena], unit.lod_slot_id()]
				unit.free()
			cases += 1
	for i in 2:
		pools[i].detach()
		arenas[i].free()
	_t.check("Every spawn interleaving and reset keeps both schedules local", cases == 48 and first.is_empty(), "%d orders %s" % [cases, first])


func _cross_cells(width: float) -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var pool := HordePool.new()
	pool.setup(arena)
	var grid := SpatialHash.new(width)
	var unit := _chaser(arena)
	grid.insert(unit)
	unit.track_movement(grid)
	for i in 12:
		var far := Node3D.new()
		arena.add_child(far)
		far.position = Vector3(2000.0 + i, 0.0, -900.0)
		grid.insert(far)
	var first := ""
	var cases := 0
	for x in [-2, -1, 0, 1, 2]:
		for z in [-2, -1, 0, 1, 2]:
			for epsilon in [-0.125, 0.0, 0.125]:
				var target := Vector3(x * width + epsilon, 0.0, z * width - epsilon)
				var old := target + Vector3(3.0 * width, 0.0, -5.0 * width)
				for point in [old, target, old, target]:
					unit.global_position = point
				var radius_hits := grid.query_radius(target, 0.125, 0.0)
				var sweep_hits := grid.query_segment(target - Vector3.RIGHT * 0.125, target + Vector3.RIGHT * 0.125, 0.125, 0.0)
				var ok := radius_hits == [unit] and sweep_hits == [unit] and grid.size() == 13
				ok = ok and grid.query_radius(old, 0.125, 0.0).is_empty()
				if not ok and first.is_empty():
					first = "from=%s to=%s radius=%d sweep=%d size=%d" % [old, target, radius_hits.size(), sweep_hits.size(), grid.size()]
				cases += 1
	unit.track_movement(null)
	pool.detach()
	arena.free()
	_t.check("Movement crosses signed cell boundaries immediately at width %s" % width, cases == 75 and first.is_empty() and grid.size() == 0, "%d crossings %s" % [cases, first])


func _nearest(width: float) -> void:
	var grid := SpatialHash.new(width)
	var units: Array[Node3D] = []
	for pos in [Vector3(0, 6, 0), Vector3(-4, 0, 0), Vector3(0, 0, 5), Vector3(0, 0, 3), Vector3(9, 0, 0), Vector3(0, 0, -12)]:
		var node := Node3D.new()
		root.add_child(node)
		node.position = pos
		units.append(node)
		grid.insert(node)
		grid.insert(node)
	var first := ""
	var cases := 0
	for omitted in [-1, 0, 3, 5]:
		var exclude := [] if omitted < 0 else [units[omitted]]
		for reach in [0.0, 2.875, 3.0, 4.0, 5.0, 6.0, 9.0, 12.0, 100.0]:
			for count in [0, 1, 2, 5, 9]:
				var expected := []
				for index in [3, 1, 2, 0, 4, 5]:
					if expected.size() < count and index != omitted and units[index].position.length() <= reach:
						expected.append(units[index])
				var actual := grid.query_nearest_k(Vector3.ZERO, reach, count, exclude)
				if actual != expected and first.is_empty():
					first = "omit=%s radius=%s count=%s expected=%s actual=%s" % [omitted, reach, count, expected, actual]
				cases += 1
	_t.check("Nearest targets use inclusive 3D distance at width %s" % width, first.is_empty() and cases == 180 and grid.size() == 6, "%d queries %s" % [cases, first])
	_t.check("Ground rings include the airborne target", grid.query_radius(Vector3.ZERO, 0.0, 0.0) == [units[0]])
	units[3].queue_free()
	_t.check("A retiring target leaves before the next frame", grid.query_nearest_k(Vector3.ZERO, 12.0, 1) == [units[1]])
	await process_frame
	for unit in units:
		if is_instance_valid(unit):
			unit.free()
	_t.eq("Every freed target leaves the index", grid.size(), 0)


static func _sibling_before(a: Node3D, b: Node3D) -> bool:
	return a.get_index() < b.get_index()


static func _sibling_sorted(nodes: Array) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for item in nodes:
		out.append(item as Node3D)
	out.sort_custom(_sibling_before)
	return out


static func _rank_before(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	if a[1] != b[1]:
		return a[1] < b[1]
	return a[2] < b[2]


static func _ref_nearest(nodes: Array, center: Vector3, reach: float, count: int, exclude: Array) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if count <= 0 or not (reach >= 0.0):
		return out
	var limit := reach * reach
	var ranked: Array = []
	for item in nodes:
		var node := item as Node3D
		if node in exclude or node.is_queued_for_deletion():
			continue
		var p := node.global_position
		var dx := p.x - center.x
		var dy := p.y - center.y
		var dz := p.z - center.z
		var d := dx * dx + dy * dy + dz * dz
		if d <= limit:
			ranked.append([d, p, node.get_index(), node])
	ranked.sort_custom(_rank_before)
	for i in mini(count, ranked.size()):
		out.append(ranked[i][3] as Node3D)
	return out


static func _ref_radius_xz(nodes: Array, center: Vector3, reach: float, exclude: Object = null) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not (reach >= 0.0):
		return out
	var r2 := reach * reach
	for item in nodes:
		var node := item as Node3D
		if node == exclude or node.is_queued_for_deletion():
			continue
		var p := node.global_position
		var dx := p.x - center.x
		var dz := p.z - center.z
		if dx * dx + dz * dz <= r2:
			out.append(node)
	out.sort_custom(_sibling_before)
	return out


func _deterministic_ties_and_parity() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var positions := [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 0.0),
		Vector3(3.0, 0.0, 0.0),
		Vector3(3.0, 0.0, 0.0),
		Vector3(-3.0, 0.0, 0.0),
		Vector3(0.0, 3.0, 0.0),
		Vector3(5.0, 0.0, 0.0),
		Vector3(-5.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 5.0),
		Vector3(0.0, 0.0, -5.0),
		Vector3(0.0, 5.0, 0.0),
		Vector3(3.0, 0.0, 4.0),
		Vector3(3.0, 0.0, 4.0),
		Vector3(0.0, 6.0, 0.0),
	]
	var core: Array[Node3D] = []
	for pos in positions:
		var node := Node3D.new()
		arena.add_child(node)
		node.position = pos
		core.append(node)
	# Reverse one collocated pair in the tree without changing allocation or insertion order.
	arena.move_child(core[1], 0)
	var decoys: Array[Node3D] = []
	for i in 160:
		var far := Node3D.new()
		arena.add_child(far)
		far.position = Vector3(2000.0 + float(i) * 16.0, 0.0, -2000.0)
		decoys.append(far)
	var rev := core.duplicate()
	rev.reverse()
	var mixed: Array = []
	for i in range(core.size() - 1, -1, -2):
		mixed.append(core[i])
	for i in range(0, core.size(), 2):
		mixed.append(core[i])
	var dup_flat: Array = []
	dup_flat.append_array(core)
	dup_flat.append_array(rev)
	var orders := [core, rev, mixed]
	var flat_orders := [core, rev, mixed, dup_flat]
	var reaches := [0.0, 3.0, 5.0, 6.0, 50.0]
	var counts := [0, 1, 2, 5, 7, 14]
	var excludes := [[], [core[0]], [core[0], core[1], core[4], core[2]]]
	var first := ""
	var indexed_cases := 0
	var radius_cases := 0
	var extra := Node3D.new()
	arena.add_child(extra)
	extra.position = Vector3(2500.0, 0.0, -2500.0)
	var grids: Array[SpatialHash] = []
	for width in [1.0, 4.0, 8.0, 15.0]:
		for with_decoys in [false, true]:
			for order_idx in orders.size():
				var grid := SpatialHash.new(width)
				grids.append(grid)
				if order_idx == 2:
					grid.insert(extra)
				if with_decoys:
					for far in decoys:
						grid.insert(far)
				for node in orders[order_idx]:
					grid.insert(node)
				if order_idx == 2:
					# Scramble _all via swap-remove and bucket tail via relocate-and-return.
					grid.remove(extra)
					var saved_pos := core[6].position
					core[6].position = Vector3(500.0, 0.0, 500.0)
					grid.relocate(core[6])
					core[6].position = saved_pos
					grid.relocate(core[6])
				for reach in reaches:
					var expected_xz := _ref_radius_xz(core, Vector3.ZERO, reach)
					var actual_xz := _sibling_sorted(grid.query_radius(Vector3.ZERO, reach, 0.0))
					if actual_xz != expected_xz and first.is_empty():
						first = "radius_xz w=%s decoys=%s ord=%d r=%s want=%s got=%s" % [width, with_decoys, order_idx, reach, expected_xz, actual_xz]
					radius_cases += 1
					for exclude in excludes:
						var ref_all := _ref_nearest(core, Vector3.ZERO, reach, 20, exclude)
						var one := grid.query_nearest_k(Vector3.ZERO, reach, 1, exclude)
						if one != ref_all.slice(0, 1) and first.is_empty():
							first = "k1 w=%s decoys=%s ord=%d r=%s want=%s got=%s" % [width, with_decoys, order_idx, reach, ref_all.slice(0, 1), one]
						for count in counts:
							var got := grid.query_nearest_k(Vector3.ZERO, reach, count, exclude)
							var want := ref_all.slice(0, count)
							if (got != want or (count >= 1 and got.slice(0, 1) != one)) and first.is_empty():
								first = "k=%d w=%s decoys=%s ord=%d r=%s want=%s got=%s one=%s" % [count, width, with_decoys, order_idx, reach, want, got, one]
							indexed_cases += 1
	var flat_first := ""
	var flat_cases := 0
	for flat_idx in flat_orders.size():
		for reach in reaches:
			for exclude in excludes:
				var ref_all := _ref_nearest(core, Vector3.ZERO, reach, 20, exclude)
				for count in counts:
					var got := SpatialHash.nearest_in(flat_orders[flat_idx], Vector3.ZERO, reach, count, exclude)
					var want := ref_all.slice(0, count)
					if got != want and flat_first.is_empty():
						flat_first = "flat=%d r=%s k=%d want=%s got=%s" % [flat_idx, reach, count, want, got]
					flat_cases += 1
	var stale := Node3D.new()
	stale.free()
	var cleaned := SpatialHash.nearest_in([null, stale, core[0]], Vector3.ZERO, 1.0, 2, [])
	# Non-dyadic cell-boundary parity between indexed and flat queries.
	var edge := Node3D.new()
	arena.add_child(edge)
	edge.position = Vector3(8.0, 0.0, 0.0)
	var edge_center := Vector3(-0.3, 0.0, 0.0)
	var edge_ok := true
	var flat_edge := SpatialHash.nearest_in([edge], edge_center, 8.3, 1, [])
	for width in [1.0, 8.0, 15.0]:
		var edge_grid := SpatialHash.new(width)
		grids.append(edge_grid)
		for far in decoys:
			edge_grid.insert(far)
		edge_grid.insert(edge)
		if edge_grid.query_nearest_k(edge_center, 8.3, 1) != flat_edge:
			edge_ok = false
		if _sibling_sorted(edge_grid.query_radius(edge_center, 8.3, 0.0)) != _ref_radius_xz([edge], edge_center, 8.3):
			edge_ok = false
	# Off-origin signed center with symmetric ties and collocated bodies.
	var offset_center := Vector3(-7.5, 2.25, 4.5)
	var offset_nodes: Array[Node3D] = []
	for delta in [Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 0.0), Vector3(0.0, 0.0, 3.0), Vector3(0.0, 0.0, -3.0), Vector3(0.0, 3.0, 0.0), Vector3(0.0, 3.0, 0.0)]:
		var n := Node3D.new()
		arena.add_child(n)
		n.position = offset_center + delta
		offset_nodes.append(n)
	var offset_rev := offset_nodes.duplicate()
	offset_rev.reverse()
	var offset_ref := _ref_nearest(offset_nodes, offset_center, 3.0, 6, [])
	var offset_ok := SpatialHash.nearest_in(offset_rev, offset_center, 3.0, 6, []) == offset_ref
	for width in [1.0, 8.0, 15.0]:
		var og_fwd := SpatialHash.new(width)
		var og_rev := SpatialHash.new(width)
		grids.append(og_fwd)
		grids.append(og_rev)
		for far in decoys:
			og_fwd.insert(far)
			og_rev.insert(far)
		for n in offset_nodes:
			og_fwd.insert(n)
		for n in offset_rev:
			og_rev.insert(n)
		offset_ok = offset_ok and og_fwd.query_nearest_k(offset_center, 3.0, 1) == offset_ref.slice(0, 1)
		offset_ok = offset_ok and og_rev.query_nearest_k(offset_center, 3.0, 1) == offset_ref.slice(0, 1)
		offset_ok = offset_ok and og_fwd.query_nearest_k(offset_center, 3.0, 6) == offset_ref
		offset_ok = offset_ok and og_rev.query_nearest_k(offset_center, 3.0, 6) == offset_ref
	_t.check(
		"Tied, collocated, and 3D-vs-XZ queries stay deterministic across widths, orders, and _all vs bucket scans",
		first.is_empty() and indexed_cases == 2160 and radius_cases == 120,
		"%d nearest / %d radius %s" % [indexed_cases, radius_cases, first],
	)
	_t.check(
		"Flat nearest_in matches indexed order across permutations, duplicates, and invalid entries",
		flat_first.is_empty() and flat_cases == 360 and cleaned == [core[0]],
		"%d flat %s" % [flat_cases, flat_first],
	)
	_t.check("Non-dyadic cell boundaries keep indexed and flat parity", edge_ok)
	_t.check("Signed off-origin ties and collocated bodies match across widths and orders", offset_ok)
	arena.free()
	var all_empty := true
	for grid in grids:
		if grid.size() != 0:
			all_empty = false
	_t.check("Freeing tied test arena clears every spatial index", all_empty)


func _negative_radius_and_boundaries() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var nodes: Array[Node3D] = []
	for pos in [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(5, 0, 0), Vector3(0, 50, 5), Vector3(20, 0, 0), Vector3(100, 0, 0)]:
		var node := Node3D.new()
		arena.add_child(node)
		node.position = pos
		nodes.append(node)
	var dead_actor := DeadDummy.new()
	arena.add_child(dead_actor)
	dead_actor.position = Vector3(0.5, 0.0, 0.0)
	var neg_first := ""
	var neg_cases := 0
	var box_ok := true
	var inf_ok := true
	var dead_ok := true
	var grids: Array[SpatialHash] = []
	var inf_ref := _ref_nearest(nodes, Vector3.ZERO, INF, 6, [])
	for width in [1.0, 8.0, 15.0]:
		var grid := SpatialHash.new(width)
		grids.append(grid)
		for node in nodes:
			grid.insert(node)
		for bad_r in [-0.001, -1.0, -5.0, -50.0, -500.0, -INF, NAN]:
			var ok := grid.query_nearest_k(Vector3.ZERO, bad_r, 1).is_empty()
			ok = ok and grid.query_nearest_k(Vector3.ZERO, bad_r, 6).is_empty()
			ok = ok and SpatialHash.nearest_in(nodes, Vector3.ZERO, bad_r, 1, []).is_empty()
			ok = ok and SpatialHash.nearest_in(nodes, Vector3.ZERO, bad_r, 6, []).is_empty()
			ok = ok and grid.query_radius(Vector3.ZERO, bad_r, 0.0).is_empty()
			ok = ok and grid.query_radius(Vector3.ZERO, bad_r, 2.5).is_empty()
			ok = ok and grid.separation_for(Vector3.ZERO, bad_r, 0.4, null) == Vector3.ZERO
			if not ok and neg_first.is_empty():
				neg_first = "w=%s r=%s" % [width, bad_r]
			neg_cases += 1
		if grid.query_nearest_k(Vector3.ZERO, INF, 6) != inf_ref or SpatialHash.nearest_in(nodes, Vector3.ZERO, INF, 6, []) != inf_ref:
			inf_ok = false
		var want_box := _sibling_sorted([nodes[0], nodes[1], nodes[2], nodes[3]])
		var got_box := _sibling_sorted(grid.query_aabb_xz(0.0, 0.0, 5.0, 5.0, 0.0))
		var inv_box := grid.query_aabb_xz(0.0, 0.0, 2.0, 2.0, -5.0)
		var seg_hits := _sibling_sorted(grid.query_segment(Vector3.ZERO, Vector3(5.0, 0.0, 5.0), 0.0, 0.0))
		if got_box != want_box or not inv_box.is_empty() or seg_hits != want_box:
			box_ok = false
		dead_actor.dead = true
		grid.insert(dead_actor)
		if grid.size() != 6:
			dead_ok = false
		dead_actor.dead = false
		grid.insert(dead_actor)
		if grid.size() != 7 or not grid.separation_for(Vector3.ZERO, 2.0, 0.4, nodes[0]).is_equal_approx(Vector3(-6.25, 0.0, 0.0)):
			dead_ok = false
		dead_actor.dead = true
		if grid.query_nearest_k(Vector3.ZERO, 2.0, 6).has(dead_actor):
			dead_ok = false
		if SpatialHash.nearest_in([nodes[1], dead_actor], Vector3.ZERO, 2.0, 2, []) != [nodes[1]]:
			dead_ok = false
		if grid.query_radius(Vector3.ZERO, 2.0, 0.0, null, false).has(dead_actor):
			dead_ok = false
		if not grid.query_radius(Vector3.ZERO, 2.0, 0.0, null, true).has(dead_actor):
			dead_ok = false
		if grid.query_aabb_xz(-1.0, -1.0, 1.0, 1.0, 0.0, false).has(dead_actor):
			dead_ok = false
		if not grid.query_aabb_xz(-1.0, -1.0, 1.0, 1.0, 0.0, true).has(dead_actor):
			dead_ok = false
		if not grid.separation_for(Vector3.ZERO, 2.0, 0.4, nodes[0]).is_equal_approx(Vector3(-2.5, 0.0, 0.0)):
			dead_ok = false
		grid.remove(dead_actor)
	_t.check("Negative and NaN radii match zero targets across all radius queries", neg_first.is_empty() and neg_cases == 21, "%d cases %s" % [neg_cases, neg_first])
	_t.check("Infinite radius queries match indexed and flat parity without overflow", inf_ok)
	_t.check("XZ AABB and segment broadphase keep exact inclusive edges and empty inverted boxes", box_ok)
	_t.check("Dead actors are excluded by default, opt-in for broadphase, and skipped by separation", dead_ok)
	arena.free()
	var all_empty := true
	for grid in grids:
		if grid.size() != 0:
			all_empty = false
	_t.check("Freeing boundary test arena clears every spatial index", all_empty)


func _sparse_area_avoids_all_scan() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var first := ""
	for width in [1.0, 8.0, 15.0]:
		var grid := SpatialHash.new(width)
		var group: Array[Node3D] = []
		for i in 150:
			var far := Node3D.new()
			arena.add_child(far)
			far.position = Vector3(1000.0 + float(i) * width, 0.0, 1000.0)
			grid.insert(far)
			group.append(far)
		var probe := Node3D.new()
		arena.add_child(probe)
		probe.position = Vector3(1000.0, 0.0, 1000.0)
		grid.insert(probe)
		group.append(probe)
		# Move without relocate: a cell-bucket lookup near origin never sees a node still bucketed at x=1000.
		probe.position = Vector3.ZERO
		var missed_nearest := grid.query_nearest_k(Vector3.ZERO, 1.0, 1).is_empty()
		var missed_radius := grid.query_radius(Vector3.ZERO, 1.0, 0.0).is_empty()
		var missed_aabb := grid.query_aabb_xz(-1.0, -1.0, 1.0, 1.0, 0.0).is_empty()
		grid.relocate(probe)
		var found_nearest := grid.query_nearest_k(Vector3.ZERO, 1.0, 1) == [probe]
		var found_radius := grid.query_radius(Vector3.ZERO, 1.0, 0.0) == [probe]
		var found_aabb := grid.query_aabb_xz(-1.0, -1.0, 1.0, 1.0, 0.0) == [probe]
		for node in group:
			node.free()
		var ok := missed_nearest and missed_radius and missed_aabb and found_nearest and found_radius and found_aabb and grid.size() == 0
		if not ok and first.is_empty():
			first = "w=%s miss=%s/%s/%s found=%s/%s/%s size=%d" % [
				width, missed_nearest, missed_radius, missed_aabb, found_nearest, found_radius, found_aabb, grid.size(),
			]
	arena.free()
	_t.check("Sparse local queries inspect cell buckets rather than scanning all nodes", first.is_empty(), first)


func _rebuild_signal_connections() -> void:
	var node := Node3D.new()
	var cleared := Node3D.new()
	root.add_child(node)
	root.add_child(cleared)
	var grid := SpatialHash.new(8.0)
	var baseline := node.tree_exiting.get_connections().size()
	grid.insert(node)
	var after_insert := node.tree_exiting.get_connections().size()
	for _step in 5:
		grid.rebuild([node])
	var after_rebuild := node.tree_exiting.get_connections().size()
	grid.remove(node)
	grid.insert(node)
	var after_reinsert := node.tree_exiting.get_connections().size()
	var detected := node.tree_exiting.is_connected(grid.remove)
	var detected_bound := node.tree_exiting.is_connected(grid.remove.bind(node))
	_t.check(
		"Rebuilding and reinserting keeps one exit hook per actor",
		after_insert == baseline + 1 and after_rebuild == baseline + 1 and after_reinsert == baseline + 1,
		"base=%d insert=%d rebuild=%d reinsert=%d is_connected=%s is_connected_bound=%s" % [
			baseline, after_insert, after_rebuild, after_reinsert, detected, detected_bound,
		],
	)
	node.free()
	_t.eq("Freeing a rebuilt actor leaves the index", grid.size(), 0)
	grid.insert(cleared)
	grid.clear()
	cleared.free()
	_t.eq("Freeing an actor after clear stays empty", grid.size(), 0)
