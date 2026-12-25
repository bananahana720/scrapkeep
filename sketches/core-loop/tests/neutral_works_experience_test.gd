extends SceneTree

const T := preload("res://tests/support/t.gd")
const Palette := preload("res://src/core/palette.gd")
const NeutralWorks := preload("res://src/world/neutral_works.gd")
const World := preload("res://src/world/world.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const REQUIRED_PARTS := ["CastChassis", "Bumper", "StencilPlate", "UraniumCore"]

var t := T.new("neutral_works_experience_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check_sculpted_canon_chassis()
	await _check_motion_and_pose_isolation()
	await _check_non_recursive_callbacks()
	await _check_world_fact_wiring()
	quit(t.verdict())


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, out)


func _count_areas(node: Node) -> int:
	var n := 1 if node is Area3D else 0
	for child in node.get_children():
		n += _count_areas(child)
	return n


func _has_valid_arrays(mesh: ArrayMesh) -> bool:
	if mesh.get_surface_count() <= 0:
		return false
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
		if not (verts is PackedVector3Array) or (verts as PackedVector3Array).is_empty():
			return false
	return true


func _check_sculpted_canon_chassis() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var works := NeutralWorks.new()
	host.add_child(works)
	var built := works.build(77, 1, null, {
		"spots": [Vector3(0.0, 0.0, 0.0), Vector3(30.0, 0.0, 0.0), Vector3(60.0, 0.0, 0.0)],
		"height": func(_x: float, _z: float) -> float: return 0.0,
		"cruise": 14.0,
	})
	t.eq("builds 3 sculpted haulers", built, 3)

	var primitive_meshes := 0
	var invalid_array_meshes := 0
	var brass_materials := 0
	var preserved_names_ok := true
	var canon_colors_ok := true
	for hauler in works.hauler_nodes():
		for part_name in REQUIRED_PARTS:
			var child := hauler.get_node_or_null(part_name)
			if not (child is MeshInstance3D):
				preserved_names_ok = false
		var meshes: Array[MeshInstance3D] = []
		_collect_meshes(hauler, meshes)
		for mi in meshes:
			if mi.mesh is BoxMesh or mi.mesh is CylinderMesh:
				primitive_meshes += 1
			if not (mi.mesh is ArrayMesh) or not _has_valid_arrays(mi.mesh as ArrayMesh):
				invalid_array_meshes += 1
			var mat := mi.material_override as StandardMaterial3D
			if mat != null and (mat.albedo_color.is_equal_approx(Palette.BRASS) or mat.has_meta("brass_finish")):
				brass_materials += 1
		var body_mat := (hauler.get_node("CastChassis") as MeshInstance3D).material_override as StandardMaterial3D
		var bumper_mat := (hauler.get_node("Bumper") as MeshInstance3D).material_override as StandardMaterial3D
		var plate_mat := (hauler.get_node("StencilPlate") as MeshInstance3D).material_override as StandardMaterial3D
		var core_mat := (hauler.get_node("UraniumCore") as MeshInstance3D).material_override as StandardMaterial3D
		var ok := body_mat != null and body_mat.albedo_color.is_equal_approx(Palette.STEEL_RIM) and body_mat.metallic < 0.1 \
			and bumper_mat != null and bumper_mat.albedo_color.is_equal_approx(Palette.STEEL) \
			and plate_mat != null and plate_mat.albedo_color.is_equal_approx(Palette.LEDGER_CREAM) \
			and core_mat != null and core_mat.albedo_color.is_equal_approx(Palette.ANCIENT) \
			and core_mat.emission_enabled and is_equal_approx(core_mat.emission_energy_multiplier, 1.4)
		canon_colors_ok = canon_colors_ok and ok

	t.check("preserves all 4 child node names on every WorksHauler", preserved_names_ok)
	t.eq("zero BoxMesh or CylinderMesh primitives on WorksHauler", primitive_meshes, 0)
	t.eq("every WorksHauler mesh is a valid ArrayMesh with non-empty surfaces", invalid_array_meshes, 0)
	t.eq("zero Palette.BRASS material on WorksHauler chassis", brass_materials, 0)
	t.check("chassis uses dull rim steel that shows in shade, steel, ledger cream, and ancient uranium core", canon_colors_ok)

	works.teardown()
	await process_frame
	t.eq("teardown leaves zero haulers, sensors, telegraphs, or groups",
		[works.hauler_count(), works.sensor_count(), works.active_telegraph_count(),
			_count_areas(works), get_nodes_in_group(NeutralWorks.GROUP_NAME).size()],
		[0, 0, 0, 0, 0])
	works.free()
	host.free()


func _check_motion_and_pose_isolation() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var works := NeutralWorks.new()
	host.add_child(works)
	works.build(88, 1, null, {
		"spots": [Vector3(0.0, 0.0, 0.0), Vector3(30.0, 0.0, 0.0)],
		"height": func(_x: float, _z: float) -> float: return 0.0,
		"cruise": 14.0,
	})
	var h0 := works.hauler_nodes()[0]
	var chassis0 := h0.get_node("CastChassis") as MeshInstance3D
	var sensor0 := h0.get_node("Sensor") as Area3D
	var core0 := h0.get_node("UraniumCore") as MeshInstance3D
	var core_mat0 := core0.material_override as StandardMaterial3D

	works.step(0.35, Vector3(99.0, 0.0, 99.0), Vector3.ZERO, 14.0)
	t.check("patrol applies subtle visual tilt without shifting Sensor local transform",
		not chassis0.transform.basis.is_equal_approx(Basis.IDENTITY)
		and sensor0.transform.is_equal_approx(Transform3D.IDENTITY))

	t.check("provoke transitions UraniumCore to Palette.AMBER emissive 2.0",
		works.provoke(0, "hostile_fire")
		and core_mat0.albedo_color.is_equal_approx(Palette.AMBER)
		and core_mat0.emission_enabled
		and is_equal_approx(core_mat0.emission_energy_multiplier, 2.0))

	works.step(0.80, Vector3(99.0, 0.0, 99.0), Vector3.ZERO, 14.0)
	t.check("post-discharge restores UraniumCore to Palette.ANCIENT emissive 1.4",
		works.hauler_state(0) == "patrol"
		and core_mat0.albedo_color.is_equal_approx(Palette.ANCIENT)
		and core_mat0.emission_enabled
		and is_equal_approx(core_mat0.emission_energy_multiplier, 1.4))

	var h1 := works.hauler_nodes()[1]
	var chassis1 := h1.get_node("CastChassis") as MeshInstance3D
	var core1 := h1.get_node("UraniumCore") as MeshInstance3D
	var core_mat1 := core1.material_override as StandardMaterial3D
	var base_y1 := chassis1.position.y
	works.step(0.016, works.hauler_position(1), Vector3(13.0, 0.0, 0.0), 14.0)
	t.check("harvest dims UraniumCore to unlit charcoal and tilts chassis into clocked-out rest pose",
		works.hauler_state(1) == "harvested"
		and core_mat1.albedo_color.is_equal_approx(Palette.CHARCOAL)
		and not core_mat1.emission_enabled
		and not chassis1.transform.basis.is_equal_approx(Basis.IDENTITY)
		and chassis1.position.y < base_y1)

	works.build(89, 1, null, {
		"spots": [Vector3(0.0, 0.0, 0.0)],
		"height": func(_x: float, _z: float) -> float: return 0.0,
		"cruise": 14.0,
		"no_visuals": true,
	})
	var nv_meshes: Array[MeshInstance3D] = []
	_collect_meshes(works.hauler_nodes()[0], nv_meshes)
	works.step(0.25, Vector3(99.0, 0.0, 99.0), Vector3.ZERO, 14.0)
	t.eq("no_visuals skips chassis meshes and steps cleanly", [nv_meshes.size(), works.hauler_state(0)], [0, "patrol"])

	works.teardown()
	await process_frame
	works.free()
	host.free()


func _check_non_recursive_callbacks() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var works := NeutralWorks.new()
	host.add_child(works)
	var warns: Array[Dictionary] = []
	var discharges: Array[Dictionary] = []
	var harvests: Array[Dictionary] = []
	works.build(95, 1, null, {
		"spots": [Vector3(0.0, 0.0, 0.0), Vector3(4.0, 0.0, 0.0)],
		"height": func(_x: float, _z: float) -> float: return 0.0,
		"cruise": 14.0,
		"on_warn": func(info: Dictionary):
			warns.append(info)
			works.note_world_hazard(info.get("at", Vector3.ZERO), 12.0, "launcher_charging"),
		"on_discharge": func(info: Dictionary):
			discharges.append(info)
			works.note_world_hazard(info.get("at", Vector3.ZERO), 12.0, "reactor_vented"),
		"on_harvest": func(pay: Dictionary):
			harvests.append(pay)
			works.note_world_hazard(pay.get("at", Vector3.ZERO), 12.0, "shift_over"),
	})
	t.check("provoke delivers on_warn once without recursively arming neighbor",
		works.provoke(0, "hostile_fire") and warns.size() == 1 and works.hauler_state(1) == "patrol")
	works.step(0.80, Vector3(99.0, 0.0, 99.0), Vector3.ZERO, 14.0)
	t.eq("discharge delivers on_discharge once without recursively arming neighbor",
		[discharges.size(), warns.size(), works.hauler_state(1)], [1, 1, "patrol"])
	works.step(0.016, works.hauler_position(1), Vector3(13.0, 0.0, 0.0), 14.0)
	t.eq("harvest delivers on_harvest once without recursively arming remaining haulers",
		[harvests.size(), warns.size(), works.hauler_state(0), works.hauler_state(1)], [1, 1, "patrol", "harvested"])

	works.teardown()
	await process_frame
	t.eq("zero leaks after callback teardown",
		[works.hauler_count(), works.sensor_count(), _count_areas(works), get_nodes_in_group(NeutralWorks.GROUP_NAME).size()],
		[0, 0, 0, 0])
	works.free()
	host.free()


func _check_world_fact_wiring() -> void:
	t.check("World guards shift_over, launcher_charging, and reactor_vented against hazard recursion",
		"shift_over" in World.NEUTRAL_WORKS_FACTS
		and "launcher_charging" in World.NEUTRAL_WORKS_FACTS
		and "reactor_vented" in World.NEUTRAL_WORKS_FACTS)
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	var nw: Node3D = game.world.neutral_works
	t.check("park stage hosts live NeutralWorks", nw != null and is_instance_valid(nw) and nw.hauler_count() >= NeutralWorks.MIN_COUNT)
	var facts: Array[String] = []
	game.ctx.events.world_fact.connect(func(kind: String, _at: Vector3): facts.append(kind))
	t.check("world neutral warn emits launcher_charging world_fact",
		nw.provoke(0, "hostile_fire") and "launcher_charging" in facts)
	nw.step(0.80, Vector3(999.0, 0.0, 999.0), Vector3.ZERO, 14.0)
	t.check("world neutral discharge emits reactor_vented world_fact", "reactor_vented" in facts)
	var harvest_idx := 1 if nw.hauler_count() > 1 else 0
	nw.step(0.016, nw.hauler_position(harvest_idx), Vector3(16.0, 0.0, 0.0), 14.0)
	t.check("world neutral harvest emits shift_over world_fact", "shift_over" in facts)
	t.eq("neutral world_fact emissions stay single-shot without recursion",
		[facts.count("launcher_charging"), facts.count("reactor_vented"), facts.count("shift_over")],
		[1, 1, 1])
	game.free()
	await process_frame
