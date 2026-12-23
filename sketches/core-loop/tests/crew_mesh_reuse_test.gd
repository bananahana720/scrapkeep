extends SceneTree
# A crew's meshes are readied once (bake_warm.gd) and every machine of the kind draws those same
# meshes. Building them again for each machine costs several milliseconds in the picture it appears.

const Game := preload("res://src/game.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const T := preload("res://tests/support/t.gd")
const KITS := {
	"anchor_crew": preload("res://src/combat/anchor_crew.gd"),
	"ballast_heavy": preload("res://src/combat/ballast_heavy.gd"),
	"burrower": preload("res://src/combat/burrower.gd"),
	"drill_crew": preload("res://src/combat/drill_crew.gd"),
	"gap_net": preload("res://src/combat/gap_net.gd"),
	"kite_drone": preload("res://src/combat/kite_drone.gd"),
	"lamp_swarm": preload("res://src/combat/lamp_swarm.gd"),
	"line_cutter": preload("res://src/combat/line_cutter.gd"),
	"pit_jaw": preload("res://src/combat/pit_jaw.gd"),
	"prop_crew": preload("res://src/combat/prop_crew.gd"),
}

var t := T.new("crew_mesh_reuse_test")
var plant := T.plant_active("--plant-fresh-mesh")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 7
	game.flow.press_start()
	game.flow.choose_class(0)
	for frame in 3:
		await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	for kind: String in KITS:
		await _kind(kind)
	game.queue_free()
	await process_frame
	quit(t.verdict())


func _kind(kind: String) -> void:
	_forget(kind)
	var first: Node3D = await _spawn(kind)
	var fresh := _look(first)
	if plant:
		_forget(kind)
	var second: Node3D = await _spawn(kind)
	var third: Node3D = await _spawn(kind)
	var shared := _shared(kind, first)
	t.check(kind + " wears the kit's readied meshes", not shared.is_empty(), str(shared.size()))
	t.check(kind + " draws the same meshes on every machine",
		_shared(kind, second) == shared and _shared(kind, third) == shared)
	t.check(kind + " looks the same with meshes used before", _look(second) == fresh and _look(third) == fresh)
	t.check(kind + " keeps its look when another one appears", _look(first) == fresh)
	for unit in [first, second, third]:
		unit.free()


# As if no machine of the kind had stood yet.
func _forget(kind: String) -> void:
	for mesh in BakeWarm.meshes(KITS[kind].call("_parts")):
		if mesh.has_meta("bake_safe"):
			mesh.remove_meta("bake_safe")


func _spawn(kind: String) -> Node3D:
	var spot: Vector3 = game.ctx.terrain.spawn_point(1)
	var unit: Node3D = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(spot.x + 12.0, spot.z, 1.2))
	unit.set_physics_process(false)
	await process_frame
	return unit


# The readied copies of the kit's meshes that this machine draws, in the order of its parts.
func _shared(kind: String, unit: Node3D) -> Array:
	var readied := []
	for mesh in BakeWarm.meshes(KITS[kind].call("_parts")):
		readied.append(mesh.get_meta("bake_safe") if mesh.has_meta("bake_safe") else mesh)
	return _views(unit).map(func(view: MeshInstance3D): return view.mesh).filter(func(mesh): return mesh in readied)


func _views(unit: Node3D) -> Array:
	return unit.find_children("*", "MeshInstance3D", true, false).filter(func(view): return view.mesh is ArrayMesh)


func _look(unit: Node3D) -> Array:
	var out := []
	for view: MeshInstance3D in _views(unit):
		for i in view.mesh.get_surface_count():
			out.append([hash(view.mesh.surface_get_arrays(i)), view.mesh.surface_get_format(i), _paint(view.get_active_material(i))])
		out.append([view.mesh.custom_aabb, view.mesh.get_blend_shape_count(), _paint(view.material_overlay)])
	return out


func _paint(material: Material) -> Array:
	var out := []
	while material != null:
		for property in material.get_property_list():
			if property.usage & PROPERTY_USAGE_STORAGE and property.name not in ["next_pass", "resource_name", "resource_path", "script"]:
				var value = material.get(property.name)
				out.append([property.name, value.get_instance_id() if value is Object else value])
		material = material.next_pass
	return out
