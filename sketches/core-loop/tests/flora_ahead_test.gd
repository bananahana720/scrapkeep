extends SceneTree

# The plants of a park built ahead come over many pictures, not in one of them, and are the same plants.
# Whoever enters the park before they all stand gets the rest at once.

const NearPlants := preload("res://src/world/near_plants.gd")
const T := preload("res://tests/support/t.gd")
const Flora := preload("res://src/world/flora.gd")
const Rows := preload("res://src/world/flora_rows.gd")

const STANDS := 1200

var _t: T = T.new("flora_ahead_test")


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_cast")
func _run() -> void:
	var land := Node3D.new()
	root.add_child(land)
	var stands := _stands()
	var ground := func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, sin(x * 0.05) + lift, z)

	var whole := Flora.build(land, stands, ground)
	_t.check("a park that is looked at has its plants at once", whole.is_done() and whole.get_child_count() > 0)

	var ahead := Flora.build(land, stands, ground, -INF, true)
	_t.eq("a park built ahead starts without any", ahead.get_child_count(), 0)
	await process_frame
	await process_frame
	_t.check("two pictures later they do not all stand", not ahead.is_done())
	for _i: int in 450:
		if ahead.is_done():
			break
		await process_frame
	_t.check("they all come by themselves", ahead.is_done())
	_t.check("and are the same plants", _drawn(ahead) == _drawn(whole), "%d of %d" % [ahead.get_child_count(), whole.get_child_count()])

	var entered := Flora.build(land, stands, ground, -INF, true)
	await process_frame
	entered.finish()
	_t.check("whoever enters early has them all", entered.is_done() and _drawn(entered) == _drawn(whole))

	var left := Flora.build(land, stands, ground, -INF, true)
	await process_frame
	left.free()
	await process_frame
	_t.check("a park that goes meanwhile leaves nothing to do", land.get_child_count() == 3)
	land.free()
	await process_frame
	quit(_t.verdict())


func _stands() -> Array:
	var kinds: Array = Rows.SPECIES.keys().filter(func(kind: String) -> bool: return float(Rows.SPECIES[kind].litter) > 0.0)
	var out: Array = []
	for i: int in STANDS:
		out.append([kinds[i % kinds.size()], fmod(i * 37.0, 400.0) - 200.0, fmod(i * 53.0, 380.0) - 190.0, float(i * 41 % 360), 0.8 + (i % 5) * 0.1])
	return out


func _drawn(plants: Node3D) -> Array[String]:
	var out: Array[String] = []
	for child: Node in plants.get_children():
		if child is NearPlants:
			out.append("%s %d" % [child.name, hash((child as NearPlants).plants())])
		elif child is MultiMeshInstance3D:
			var many := child as MultiMeshInstance3D
			out.append("%s %d %s" % [many.name, hash(many.multimesh.buffer), many.visibility_range_end])
		elif child is MeshInstance3D:
			var one := child as MeshInstance3D
			out.append("%s %d" % [one.name, hash(one.mesh.surface_get_arrays(0))])
	return out
