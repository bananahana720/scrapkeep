extends SceneTree
# A crew's meshes are readied once (bake_warm.gd) and every machine of the kind draws those same
# meshes. Building them again for each machine costs several milliseconds in the picture it appears.
# Shared as they are, nothing that happens to one machine may show on another.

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
const HZ := 90.0

var plant := T.plant_active("--plant-fresh-mesh")
var plant_colour := T.plant_active("--plant-shared-colour")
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
	await _beaten_beside(kind, fresh)


# One machine warns, is hit and falls. The one beside it and the one that comes after show none of it.
func _beaten_beside(kind: String, fresh: Array) -> void:
	var victim: Node3D = await _spawn(kind)
	var neighbour: Node3D = await _spawn(kind, 5.0)
	neighbour.process_mode = Node.PROCESS_MODE_DISABLED
	victim._warn(game.player.shown_position() - victim.global_position)
	for tick in ceili(victim.warn_seconds * 0.6 * HZ):
		victim._step_counter(1.0 / HZ, 1.0 / HZ)
	var warning: Node3D = victim.telegraph()
	t.check(kind + " stands in its warning", warning != null and warning.progress > 0.3)
	t.check(kind + " warning leaves the one beside it alone", _look(neighbour) == fresh)
	victim.take_damage(1.0)
	t.check(kind + " lights up when hit", victim.flash_amount() > 0.0 and not victim.is_dead())
	await process_frame
	t.check(kind + " hit leaves the one beside it alone", _look(neighbour) == fresh)
	if plant_colour:
		_stain(kind)
	victim.take_damage(1.0e6)
	t.check(kind + " falls", victim.is_dead())
	var alone := true
	for frame in 45:
		await physics_frame
		alone = alone and (frame % 15 != 0 or _look(neighbour) == fresh)
	t.check(kind + " fall leaves the one beside it alone", alone and _look(neighbour) == fresh)
	var later: Node3D = await _spawn(kind, 10.0)
	t.check(kind + " that comes after a fall looks fresh", _look(later) == fresh)
	for unit in [victim, neighbour, later]:
		if is_instance_valid(unit):
			unit.free()


# The planted fault: a colour written into the meshes every machine of the kind draws.
func _stain(kind: String) -> void:
	for source in BakeWarm.meshes(KITS[kind].call("_parts")):
		var mesh: ArrayMesh = source.get_meta("bake_safe") if source.has_meta("bake_safe") else source
		var surfaces := []
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			var colours := PackedColorArray()
			colours.resize(arrays[Mesh.ARRAY_VERTEX].size())
			colours.fill(Color.RED)
			arrays[Mesh.ARRAY_COLOR] = colours
			surfaces.append([mesh.surface_get_primitive_type(i), arrays, mesh.surface_get_blend_shape_arrays(i), mesh.surface_get_material(i)])
		mesh.clear_surfaces()
		for surface in surfaces:
			mesh.add_surface_from_arrays(surface[0], surface[1], surface[2])
			mesh.surface_set_material(mesh.get_surface_count() - 1, surface[3])


# As if no machine of the kind had stood yet.
func _forget(kind: String) -> void:
	for mesh in BakeWarm.meshes(KITS[kind].call("_parts")):
		if mesh.has_meta("bake_safe"):
			mesh.remove_meta("bake_safe")


func _spawn(kind: String, aside := 0.0) -> Node3D:
	var spot: Vector3 = game.ctx.terrain.spawn_point(1)
	var unit: Node3D = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(spot.x + 12.0, spot.z + aside, 1.2))
	unit.set_physics_process(false)
	await process_frame
	return unit


# The readied copies of the kit's meshes that this machine draws, in the order of its parts.
func _shared(kind: String, unit: Node3D) -> Array:
	var readied := []
	for mesh in BakeWarm.meshes(KITS[kind].call("_parts")):
		readied.append(mesh.get_meta("bake_safe") if mesh.has_meta("bake_safe") else mesh)
	return _views(unit).map(func(view): return _mesh_of(view)).filter(func(mesh): return mesh in readied)


func _views(unit: Node3D) -> Array:
	return unit.find_children("*", "GeometryInstance3D", true, false).filter(func(view): return _mesh_of(view) != null)


func _mesh_of(view: GeometryInstance3D) -> Mesh:
	if view is MultiMeshInstance3D:
		return view.multimesh.mesh if view.multimesh != null else null
	return view.mesh if view is MeshInstance3D else null


func _look(unit: Node3D) -> Array:
	var out := []
	for view: GeometryInstance3D in _views(unit):
		var mesh := _mesh_of(view)
		out.append([view.name if not view.name.begins_with("@") else &"", mesh.get_aabb(), _paint(view.material_override), _paint(view.material_overlay)])
		for i in mesh.get_surface_count():
			var worn: Material = view.get_active_material(i) if view is MeshInstance3D else mesh.surface_get_material(i)
			out.append([hash(mesh.surface_get_arrays(i)), _paint(worn)])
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
