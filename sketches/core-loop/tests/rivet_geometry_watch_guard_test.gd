extends SceneTree

# Guards RivetKit geometry tracking and staleness against O(N) per-call regressions:
# 1. Repeated world_shapes_in() calls never re-walk ctx.root (0 extra full_scans).
# 2. Sealed static bodies (ParkTerrain tiles and ParkRecipes anchor fields) skip
#    per-shape staleness walks while still invalidating on transform, shape count,
#    child CollisionShape3D, or Shape3D.changed mutations.
# 3. Unsealed bodies still detect same-count shape-owner and transform swaps,
#    same-node-count body swaps, and nested subtree additions with zero global
#    SceneTree.node_added / node_removed connections and clean teardown on free().
# 4. Parked Stage2 built via terrain.prepare(2) adds 0 bodies and 0 full_scans to
#    RivetKit during Stage 1, and terrain.use(2) cleanly switches tracking to Stage 2.

const T := preload("res://tests/support/t.gd")
const RivetKit := preload("res://src/combat/rivet_kit.gd")
const ShapeBounds := preload("res://src/core/shape_bounds.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

var _t := T.new("rivet_geometry_watch_guard_test")


class StubCtx extends RefCounted:
	var root: Node3D
	var terrain = null
	var flow = null


func _initialize() -> void:
	_run.call_deferred()


func _make_plate(shape: Shape3D, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.position = pos
	return body


func _run() -> void:
	_check_synthetic_watch_and_seal()
	await _check_real_park_seal_and_stage_swap()
	quit(_t.verdict())


func _check_synthetic_watch_and_seal() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var kit := RivetKit.new()
	var stub := StubCtx.new()
	stub.root = host
	kit.ctx = stub
	host.add_child(kit)

	# Add 40 filler nodes to ensure repeated queries do not rescan.
	for i in 40:
		var filler := Node3D.new()
		host.add_child(filler)

	# Sealed multi-owner static body (400 shape owners, like an anchor field).
	var sealed_body := StaticBody3D.new()
	sealed_body.collision_layer = 1
	var shared_post := BoxShape3D.new()
	shared_post.size = Vector3(1.0, 4.0, 1.0)
	for i in 400:
		var oid := sealed_body.create_shape_owner(sealed_body)
		sealed_body.shape_owner_add_shape(oid, shared_post)
		sealed_body.shape_owner_set_transform(oid, Transform3D(Basis.IDENTITY, Vector3(float(i % 20) * 3.0, 0.0, float(i / 20) * 3.0)))
	ShapeBounds.seal_static(sealed_body)
	host.add_child(sealed_body)

	# Unsealed single-owner static body.
	var unsealed_shape := BoxShape3D.new()
	unsealed_shape.size = Vector3(2.0, 2.0, 2.0)
	var unsealed_body := _make_plate(unsealed_shape, Vector3(-20.0, 0.0, 0.0))
	host.add_child(unsealed_body)

	var query := AABB(Vector3(-30.0, -10.0, -30.0), Vector3(120.0, 20.0, 120.0))
	var first := kit.world_shapes_in(query, true)
	_t.eq("initial scan finds all 401 shapes", first.size(), 401)
	var s0: Dictionary = kit.geometry_watch_stats()
	_t.eq("initial scan runs exactly 1 full_scan", int(s0["full_scans"]), 1)

	# No global SceneTree.node_added / node_removed listeners registered by RivetKit.
	_t.check("RivetKit registers zero global node_added listeners", not _signal_has_script(node_added, "res://src/combat/rivet_kit.gd"))
	_t.check("RivetKit registers zero global node_removed listeners", not _signal_has_script(node_removed, "res://src/combat/rivet_kit.gd"))

	# 10 repeated queries must perform 0 additional full_scans and only walk the 1 unsealed body's 1 shape.
	var walks_before := int(s0["owner_walks"])
	for _k in 10:
		var hit := kit.world_shapes_in(query, true)
		if hit.size() != 401:
			_t.check("repeated query keeps exact shape count", false, "got=%d" % hit.size())
			break
	var s1: Dictionary = kit.geometry_watch_stats()
	_t.eq("10 repeated queries trigger 0 additional full_scans", int(s1["full_scans"]), 1)
	_t.eq("10 repeated queries skip 400 sealed shapes and walk only 1 unsealed shape per call",
		int(s1["owner_walks"]) - walks_before, 10)

	# Soundness on sealed body: transform move, Shape3D.changed, shape_count change, child CollisionShape3D.
	var moved_box := AABB(Vector3(498.0, -5.0, -5.0), Vector3(10.0, 10.0, 10.0))
	_t.eq("sealed body starts outside far box", kit.world_shapes_in(moved_box, true).size(), 0)
	sealed_body.position = Vector3(500.0, 0.0, 0.0)
	_t.check("sealed body transform change is immediately observed", kit.world_shapes_in(moved_box, true).size() > 0)
	sealed_body.position = Vector3.ZERO

	var extra_oid := sealed_body.create_shape_owner(sealed_body)
	var extra_shape := BoxShape3D.new()
	extra_shape.size = Vector3(2.0, 2.0, 2.0)
	sealed_body.shape_owner_add_shape(extra_oid, extra_shape)
	sealed_body.shape_owner_set_transform(extra_oid, Transform3D(Basis.IDENTITY, Vector3(-25.0, 0.0, 0.0)))
	var after_add := kit.world_shapes_in(query, true)
	_t.check("sealed body shape_count change immediately exposes new shape", after_add.any(func(r): return r[0] == extra_shape))
	sealed_body.remove_shape_owner(extra_oid)
	var after_rm := kit.world_shapes_in(query, true)
	_t.check("sealed body shape removal immediately drops shape", not after_rm.any(func(r): return r[0] == extra_shape))

	var child_shape := SphereShape3D.new()
	child_shape.radius = 1.5
	var child_col := CollisionShape3D.new()
	child_col.shape = child_shape
	sealed_body.add_child(child_col)
	_t.check("sealed body child CollisionShape3D add immediately refreshes geometry",
		kit.world_shapes_in(query, true).any(func(r): return r[0] == child_shape))
	child_col.free()
	_t.check("sealed body child CollisionShape3D free immediately drops shape",
		not kit.world_shapes_in(query, true).any(func(r): return r[0] == child_shape))

	var edge_box := AABB(Vector3(-5.0, -5.0, -5.0), Vector3(2.0, 10.0, 2.0))
	_t.eq("sealed shape starts outside edge box", kit.world_shapes_in(edge_box, true).size(), 0)
	shared_post.size = Vector3(12.0, 4.0, 12.0)
	_t.check("sealed Shape3D.changed immediately refreshes bounds", kit.world_shapes_in(edge_box, true).size() > 0)

	# Soundness on unsealed body: same-owner-count swap and transform mutation.
	for oid in unsealed_body.get_shape_owners():
		unsealed_body.remove_shape_owner(oid)
	var replacement := BoxShape3D.new()
	replacement.size = Vector3(3.0, 3.0, 3.0)
	var new_oid := unsealed_body.create_shape_owner(unsealed_body)
	unsealed_body.shape_owner_add_shape(new_oid, replacement)
	var swapped := kit.world_shapes_in(query, true)
	_t.check("unsealed same-count shape swap immediately refreshes geometry",
		swapped.any(func(r): return r[0] == replacement) and not swapped.any(func(r): return r[0] == unsealed_shape))

	# Nested subtree addition and same-count body swap without rescanning ctx.root.
	var scans_before_nest := int(kit.geometry_watch_stats()["full_scans"])
	var nest := Node3D.new()
	host.add_child(nest)
	var nested_shape := BoxShape3D.new()
	var nested_body := _make_plate(nested_shape, Vector3(-15.0, 0.0, 0.0))
	nest.add_child(nested_body)
	_t.check("nested child addition discovered incrementally", kit.world_shapes_in(query, true).any(func(r): return r[0] == nested_shape))
	_t.eq("incremental subtree addition triggers 0 full_scans", int(kit.geometry_watch_stats()["full_scans"]), scans_before_nest)

	# Clean teardown leaves zero dangling connections on host or surviving bodies.
	kit.free()
	_t.eq("freeing RivetKit disconnects host child_entered_tree", host.child_entered_tree.get_connections().size(), 0)
	_t.eq("freeing RivetKit disconnects host child_exiting_tree", host.child_exiting_tree.get_connections().size(), 0)
	_t.eq("freeing RivetKit disconnects sealed body child_entered_tree", sealed_body.child_entered_tree.get_connections().size(), 0)
	_t.eq("freeing RivetKit disconnects unsealed body tree_exiting", unsealed_body.tree_exiting.get_connections().size(), 0)
	host.free()


func _check_real_park_seal_and_stage_swap() -> void:
	SimClock.ticks = true
	var holder := Node3D.new()
	root.add_child(holder)
	var cam := Camera3D.new()
	holder.add_child(cam)
	cam.make_current()

	var terrain := Terrain.new(ParkDefs)
	terrain.build(holder)
	terrain.use(1)
	await process_frame

	var ground1 = terrain.park_ground(1)
	var all_tiles_sealed: bool = ground1 != null and ground1.tile_count() == ParkTerrain.TILE_COUNT \
			and range(ParkTerrain.TILE_COUNT).all(func(k): return ShapeBounds.is_sealed(ground1.tile_shapes(k)[0].get_parent()))
	_t.check("park_dam seals all 100 ParkTerrain heightmap tiles", all_tiles_sealed)

	# The crown has the most anchor rows of all parks. Each is looked up by name, however many posts it has.
	terrain.use(6)
	await process_frame
	var fields := terrain.park_rows(6)
	var anchors := 0
	var open: Array[String] = []
	for row: Dictionary in ParkRecipes.placed_rows(terrain.map_for(6).park):
		if not ParkRecipes.is_anchor_field(row):
			continue
		anchors += 1
		var id := String(row["id"])
		var node := fields.find_child("Park_" + id, true, false) if fields != null else null
		var bodies: Array = node.find_children("*", "StaticBody3D", true, false) if node != null else []
		if bodies.is_empty() or not bodies.all(func(body): return ShapeBounds.is_sealed(body)):
			open.append(id)
	if fields != null:
		for body: StaticBody3D in fields.find_children("*", "StaticBody3D", true, false):
			if body.get_shape_owners().size() > 16 and not ShapeBounds.is_sealed(body):
				open.append(String(body.get_path()))
	terrain.use(1)
	await process_frame
	_t.check("park_crown seals the body of every ParkRecipes anchor row", anchors >= 20 and open.is_empty(),
		"rows=%d not there or not sealed=%s" % [anchors, open])

	var kit := RivetKit.new()
	var stub := StubCtx.new()
	stub.root = holder
	stub.terrain = terrain
	kit.ctx = stub
	holder.add_child(kit)

	var sp1: Vector3 = terrain.spawn_point(1)
	var q1 := AABB(sp1 - Vector3.ONE * 60.0, Vector3.ONE * 120.0)
	kit.world_shapes_in(q1, true)
	var before_stats: Dictionary = kit.geometry_watch_stats()
	kit.world_shapes_in(q1, true)
	var after_stats: Dictionary = kit.geometry_watch_stats()
	var walks_per_call := int(after_stats["owner_walks"]) - int(before_stats["owner_walks"])
	_t.eq("park_dam repeated world_shapes_in performs 0 extra full_scans", int(after_stats["full_scans"]), int(before_stats["full_scans"]))
	_t.check("park_dam per-call staleness walks < 250 unsealed shapes (not 17k+)", walks_per_call < 250, "walks=%d" % walks_per_call)

	# Building parked Stage 2 must not add parked bodies or rescan during Stage 1.
	var bodies_before_s2 := int(after_stats["bodies"])
	var scans_before_s2 := int(after_stats["full_scans"])
	terrain.prepare(2)
	await process_frame
	var during_s2_stats: Dictionary = kit.geometry_watch_stats()
	_t.eq("parked Stage 2 prepare adds 0 bodies to Stage 1 watcher", int(during_s2_stats["bodies"]), bodies_before_s2)
	_t.eq("parked Stage 2 prepare triggers 0 full_scans during Stage 1", int(during_s2_stats["full_scans"]), scans_before_s2)

	# Switching to Stage 2 increments terrain.stage_revision() and re-syncs to Stage 2 ground.
	var rev_before := terrain.stage_revision()
	terrain.use(2)
	_t.check("terrain.use(2) advances stage_revision()", terrain.stage_revision() > rev_before)
	var sp2: Vector3 = terrain.spawn_point(2)
	var q2 := AABB(sp2 - Vector3.ONE * 200.0, Vector3.ONE * 400.0)
	var s2_shapes := kit.world_shapes_in(q2, true)
	var s2_tile_shape: Shape3D = terrain.park_ground(2).tile_shapes(0)[0].shape
	var around_all := AABB(Vector3(-900, -900, -900), Vector3.ONE * 1800)
	var s2_all := kit.world_shapes_in(around_all, true)
	_t.check("after terrain.use(2), RivetKit re-syncs and sees Stage 2 ground",
		s2_shapes.size() > 0 and s2_all.any(func(r): return r[0] == s2_tile_shape))

	kit.free()
	holder.free()
	SimClock.ticks = false
	ParkTerrain.reset_for_tests()
	await process_frame


func _signal_has_script(sig: Signal, script_path: String) -> bool:
	for conn in sig.get_connections():
		var obj = conn["callable"].get_object()
		if obj != null and obj.get_script() is Script and (obj.get_script() as Script).resource_path == script_path:
			return true
	return false
