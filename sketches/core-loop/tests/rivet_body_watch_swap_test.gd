extends SceneTree

# Guards RivetKit._watch_geometry() against stale/freed keys and missed additions
# when SceneTree node count is unchanged across swaps, and against same-count
# shape-owner replacement on an existing PhysicsBody3D.

const T := preload("res://tests/support/t.gd")
const RivetKit := preload("res://src/combat/rivet_kit.gd")

var _t := T.new("rivet_body_watch_swap_test")


class StubCtx extends RefCounted:
	var root: Node3D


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
	var host := Node3D.new()
	root.add_child(host)
	var kit := RivetKit.new()
	var stub := StubCtx.new()
	stub.root = host
	kit.ctx = stub
	host.add_child(kit)

	var query := AABB(Vector3(-10.0, -10.0, -10.0), Vector3(20.0, 20.0, 20.0))

	# 1. Tracked StaticBody3D freed and replaced with another at identical node count.
	var shape_a := BoxShape3D.new()
	shape_a.size = Vector3(4.0, 1.0, 4.0)
	var plate_a := _make_plate(shape_a, Vector3.ZERO)
	host.add_child(plate_a)
	var count_before := get_node_count()
	var first := kit.world_shapes_in(query, true)
	_t.check("initial scan finds plate A", first.any(func(row): return row[0] == shape_a), "found=%d" % first.size())

	plate_a.free()
	var shape_b := BoxShape3D.new()
	shape_b.size = Vector3(5.0, 1.0, 5.0)
	var plate_b := _make_plate(shape_b, Vector3.ZERO)
	host.add_child(plate_b)
	_t.eq("same-count body swap keeps tree node count identical", get_node_count(), count_before)

	var second := kit.world_shapes_in(query, true)
	_t.check("same-count body swap drops freed plate A and sees plate B",
		second.any(func(row): return row[0] == shape_b) and not second.any(func(row): return row[0] == shape_a),
		"found=%d" % second.size())

	# 2. Untracked Node3D pair freed and replaced with a brand-new StaticBody3D + CollisionShape3D (same node count).
	var filler_a := Node3D.new()
	var filler_b := Node3D.new()
	filler_a.add_child(filler_b)
	host.add_child(filler_a)
	kit.world_shapes_in(query, true)
	var count_with_filler := get_node_count()

	filler_a.free()
	var shape_c := BoxShape3D.new()
	shape_c.size = Vector3(3.0, 2.0, 3.0)
	var plate_c := _make_plate(shape_c, Vector3(2.0, 0.0, 0.0))
	host.add_child(plate_c)
	_t.eq("untracked-to-body swap keeps tree node count identical", get_node_count(), count_with_filler)

	var third := kit.world_shapes_in(query, true)
	_t.check("same-count untracked-to-body swap discovers plate C",
		third.any(func(row): return row[0] == shape_c),
		"found=%d" % third.size())

	# 3. Same-owner-count shape replacement on an existing tracked body.
	var old_owners := plate_b.get_shape_owners()
	for owner_id in old_owners:
		plate_b.remove_shape_owner(owner_id)
	var shape_d := BoxShape3D.new()
	shape_d.size = Vector3(6.0, 1.0, 6.0)
	var new_owner := plate_b.create_shape_owner(plate_b)
	plate_b.shape_owner_add_shape(new_owner, shape_d)
	var fourth := kit.world_shapes_in(query, true)
	_t.check("same-owner-count shape swap on existing body refreshes geometry",
		fourth.any(func(row): return row[0] == shape_d) and not fourth.any(func(row): return row[0] == shape_b),
		"found=%d" % fourth.size())

	# 4. Freeing RivetKit disconnects tree_exiting on surviving bodies cleanly.
	kit.free()
	_t.eq("freeing RivetKit disconnects tree_exiting from surviving bodies",
		plate_b.tree_exiting.get_connections().size(), 0)

	host.free()
	await process_frame
	quit(_t.verdict())
