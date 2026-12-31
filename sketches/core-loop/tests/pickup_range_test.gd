extends SceneTree
# guards: src/build/scrap_field.gd _make_multimesh_node _warm_mm_node

const Field := preload("res://src/build/scrap_field.gd")
const T := preload("res://tests/support/t.gd")

# A draw range is measured to the middle of all a batch holds. One batch holds the pieces of one shape over the
# whole world, so it may have a range only if that middle is never farther from a piece than the range reaches.
# The warm-up node of a batch is made like the batch.
# Planted fault, must fail: --plant-range puts the range back on every batch and warm-up node.

var _t := T.new("pickup_range_test")


func _initialize() -> void:
	_run.call_deferred()


# The batches among `nodes` that would hide something lying `farthest` metres from their middle.
func _hiding(nodes: Array, farthest: float) -> Array:
	var out := []
	for node in nodes:
		if not node is MultiMeshInstance3D:
			continue
		if T.plant_active("--plant-range"):
			node.visibility_range_end = Field.PICKUP_VIEW_END_M
		if node.visibility_range_end > 0.0 and farthest > node.visibility_range_end:
			out.append("%s: range %.0f" % [node.multimesh.mesh.resource_name, node.visibility_range_end])
	return out


func _run() -> void:
	var field := Field.new()
	root.add_child(field)
	field.setup()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# Two places of one world, a kilometre apart.
	for z: float in [0.0, 1000.0]:
		field.drop(Vector3(0.0, 1.0, z), 40, rng)
		field.drop_cogs(Vector3(5.0, 1.0, z), 4)
	field.flush_multimeshes()
	var spots: Array = field.lying().map(func(row): return Vector3(row[1], row[2], row[3]))
	var box := AABB(spots[0], Vector3.ZERO)
	for at: Vector3 in spots:
		box = box.expand(at)
	var farthest := 0.0
	for at: Vector3 in spots:
		farthest = maxf(farthest, at.distance_to(box.get_center()))
	_t.check("what lies is spread wider than the range of one piece", farthest > Field.PICKUP_VIEW_END_M, "%.0f m" % farthest)
	var used: Array = field.find_children("*", "MultiMeshInstance3D", true, false).filter(
		func(node): return node.multimesh.visible_instance_count > 0)
	_t.check("scrap and gears are drawn in batches", used.size() >= 2, "%d batches" % used.size())
	_t.eq("no batch hides what lies far from its middle", _hiding(used, farthest), [])
	var warm := Field.extra_warm_views()
	var warm_batches := warm.filter(func(node): return node is MultiMeshInstance3D)
	_t.check("the batches have warm-up nodes", not warm_batches.is_empty(), "%d" % warm_batches.size())
	_t.eq("and no warm-up node of a batch has another range", _hiding(warm, farthest), [])
	for node in warm:
		node.free()
	field.free()
	quit(_t.verdict())
