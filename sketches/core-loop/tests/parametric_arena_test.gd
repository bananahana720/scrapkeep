extends SceneTree

# guards: src/world/parametric/parametric_arena.gd solve
# guards: src/world/parametric/parametric_element.gd measure_local_bounds
# guards: src/world/parametric/parametric_greebler.gd rebuild_arena_greebles

## Headless integration test for the ParametricArena two-pass solver,
## raycast ground-snapping, SpringArm camera height caps, named snap sockets,
## visual-only batched micro-greebling, determinism, and violation reporting.

const T := preload("res://tests/support/t.gd")
const ARENA_SCENE := preload("res://src/dev/scrapyard_ambush_arena.tscn")
const Greebler := preload("res://src/world/parametric/parametric_greebler.gd")
const ArenaScript := preload("res://src/world/parametric/parametric_arena.gd")
const ElementScript := preload("res://src/world/parametric/parametric_element.gd")

const TEST_SEEDS: Array[int] = [
	270927, 104729, 88412, 42, 1337, 5150, 9001, 314159, 777777, 999999
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("parametric_arena_test")
	if t.refused:
		return

	var arena: ParametricArena = ARENA_SCENE.instantiate() as ParametricArena
	arena.auto_solve_on_ready = false
	root.add_child(arena)
	await physics_frame
	await physics_frame

	# 1. Multi-seed radial validation on vertical slice scene.
	for s_val: int in TEST_SEEDS:
		arena.arena_seed = s_val
		arena.use_box_bounds = false
		var report: Dictionary = arena.solve()
		var r_viols: Array = report.get("violations", [])
		_chk(t, "radial seed %d passes all constraints" % s_val, bool(report.get("passed", false)), JSON.stringify(r_viols))
		_chk(t, "radial seed %d has zero violations" % s_val, r_viols.is_empty())
		_chk(t, "radial seed %d honors min_dash_corridor" % s_val, float(report.get("min_measured_corridor", 0.0)) >= arena.min_dash_corridor - 0.02)
		_chk(t, "radial seed %d honors max_interior_height" % s_val, float(report.get("max_measured_interior_height", 0.0)) <= arena.max_interior_height + 0.015)

	# 2. Box-bounds mode check.
	arena.use_box_bounds = true
	arena.arena_bounds = Vector2(58.0, 58.0)
	arena.arena_seed = 270927
	var box_report: Dictionary = arena.solve()
	_chk(t, "box-bounds mode passes constraints", bool(box_report.get("passed", false)), JSON.stringify(box_report.get("violations", [])))
	arena.use_box_bounds = false

	# 3. Determinism & seed diversity (including idempotent height-cap rescaling).
	arena.arena_seed = 270927
	var r_a: Dictionary = arena.solve()
	var xfs_a: Dictionary = _capture_transforms(arena)
	arena.arena_seed = 104729
	var _r_b: Dictionary = arena.solve()
	var xfs_b: Dictionary = _capture_transforms(arena)
	arena.arena_seed = 270927
	var _r_c: Dictionary = arena.solve()
	var xfs_c: Dictionary = _capture_transforms(arena)

	var max_drift: float = 0.0
	var max_diff_between_seeds: float = 0.0
	for k: Variant in xfs_a.keys():
		var ta: Transform3D = xfs_a[k]
		var tb: Transform3D = xfs_b[k]
		var tc: Transform3D = xfs_c[k]
		max_drift = maxf(max_drift, ta.origin.distance_to(tc.origin))
		max_diff_between_seeds = maxf(max_diff_between_seeds, ta.origin.distance_to(tb.origin))
	_chk(t, "solver is deterministic across repeated seed solves", max_drift < 0.0001, "drift=%.6f" % max_drift)
	_chk(t, "different seeds produce distinct layouts", max_diff_between_seeds > 1.0, "delta=%.3f" % max_diff_between_seeds)

	# 4. Raycast ground-snapping on CenterRaisedPad (y = 0.28 m) vs floor (y = 0.0 m).
	var core: ParametricElement = arena.get_node("SalvageCrusherCore") as ParametricElement
	var core_bot_y: float = core.world_visual_aabb().position.y
	_chk(t, "core raycast-snaps onto raised pad y=0.28", absf(core_bot_y - (0.28 - core.sink_margin)) < 0.02, "got %.3f" % core_bot_y)

	var bunker: ParametricElement = arena.get_node("CoverSlagBunker") as ParametricElement
	var bunker_bot_y: float = bunker.world_visual_aabb().position.y
	_chk(t, "cover raycast-snaps onto arena floor y=0.0", absf(bunker_bot_y - (0.0 - bunker.sink_margin)) < 0.02, "got %.3f" % bunker_bot_y)

	# 5. SpringArm camera height cap on tall interior cover while center focal remains full height.
	var caisson: ParametricElement = arena.get_node("CoverTallCaisson") as ParametricElement
	var caisson_h: float = caisson.world_visual_aabb().size.y
	_chk(t, "tall interior cover capped <= max_interior_height", caisson_h <= arena.max_interior_height + 0.01, "got %.3f / cap %.2f" % [caisson_h, arena.max_interior_height])
	_chk(t, "CENTER_FOCAL crusher keeps landmark height", core.world_visual_aabb().size.y > 4.8, "got %.3f" % core.world_visual_aabb().size.y)

	# 6. Named snap socket attachment check.
	var chute: ParametricElement = arena.get_node("CrusherIntakeChute") as ParametricElement
	var expected_sock: Transform3D = core.socket_world_transform("Socket_NorthSpur")
	_chk(t, "chute snaps cleanly to Socket_NorthSpur", chute.global_position.distance_to(expected_sock.origin) < 0.01)

	# 7. Micro-greebling draw-call budget, instance count, and physics isolation.
	_chk(t, "greebles batched in <= 3 draw calls", int(r_a.get("greeble_draw_calls", 99)) <= 3, "got %s" % str(r_a.get("greeble_draw_calls", 99)))
	_chk(t, "greebles scatter >= 100 MultiMesh instances", int(r_a.get("greeble_instance_count", 0)) >= 100, "got %s" % str(r_a.get("greeble_instance_count", 0)))
	var batch_root: Node = arena.get_node_or_null(NodePath(Greebler.BATCH_ROOT_NAME))
	_chk(t, "ArenaGreebleBatches node exists", batch_root != null)
	if batch_root != null:
		var physics_hits: int = 0
		for desc: Node in batch_root.find_children("*", "", true, false):
			if desc is CollisionObject3D or desc is CollisionShape3D:
				physics_hits += 1
		_chk(t, "greeble batch contains zero physics nodes", physics_hits == 0)

	# 8. Dedicated elevated terrain raycast + FLOOR_PLANE fallback testbed.
	var test_arena: ParametricArena = ParametricArena.new()
	test_arena.auto_solve_on_ready = false
	test_arena.floor_y = 0.0
	test_arena.position = Vector3(250.0, 0.0, 0.0)
	var pad_body: StaticBody3D = StaticBody3D.new()
	pad_body.collision_layer = 1
	pad_body.collision_mask = 0
	var pad_shape: CollisionShape3D = CollisionShape3D.new()
	var box_s: BoxShape3D = BoxShape3D.new()
	box_s.size = Vector3(12.0, 0.5, 12.0)
	pad_shape.shape = box_s
	pad_shape.position = Vector3(0.0, 1.5, 0.0)
	pad_body.add_child(pad_shape)
	test_arena.add_child(pad_body)

	var test_elem: ParametricElement = ParametricElement.new()
	test_elem.role = ParametricElement.Role.CENTER_FOCAL
	test_elem.ground_snap = ParametricElement.GroundSnap.RAYCAST_OR_FLOOR
	test_elem.sink_margin = 0.02
	var test_mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(2.0, 2.0, 2.0)
	test_mi.mesh = bm
	test_mi.position = Vector3(0.0, 1.0, 0.0)
	test_elem.add_child(test_mi)
	test_arena.add_child(test_elem)

	root.add_child(test_arena)
	await physics_frame
	await physics_frame
	var _tr1: Dictionary = test_arena.solve()
	_chk(t, "raycast snap hits elevated platform top 1.75 - 0.02", absf(test_elem.world_visual_aabb().position.y - 1.73) < 0.02, "got %.3f" % test_elem.world_visual_aabb().position.y)

	test_elem.ground_snap = ParametricElement.GroundSnap.FLOOR_PLANE
	var _tr2: Dictionary = test_arena.solve()
	_chk(t, "FLOOR_PLANE snap ignores raised platform", absf(test_elem.world_visual_aabb().position.y - (-0.02)) < 0.02, "got %.3f" % test_elem.world_visual_aabb().position.y)
	root.remove_child(test_arena)
	test_arena.free()

	# 9. Negative violation detection proofs.
	arena.arena_seed = 270927
	var _clean: Dictionary = arena.solve()
	var cover_a: ParametricElement = arena.get_node("CoverSlagBunker") as ParametricElement
	var cover_b: ParametricElement = arena.get_node("CoverShearWedge") as ParametricElement
	var cover_c: ParametricElement = arena.get_node("CoverBallastBlock") as ParametricElement
	var cover_d: ParametricElement = arena.get_node("CoverTurbineSkid") as ParametricElement
	cover_b.global_position = cover_a.global_position + Vector3(0.5, 2.5, 0.0)
	cover_b.scale = Vector3(1.0, 2.2, 1.0)
	var sum_ac: float = cover_a.effective_clearance_radius() + cover_c.effective_clearance_radius()
	cover_c.global_position = cover_a.global_position + Vector3(sum_ac + 0.5, 0.0, 0.0)
	cover_d.global_position = Vector3(arena.arena_radius + 4.0, 0.0, 0.0)
	var bad_report: Dictionary = arena.validate_layout()
	_chk(t, "perturbed arena fails validate_layout()", not bool(bad_report.get("passed", true)))
	var codes: Array[String] = []
	var bad_viols: Array = bad_report.get("violations", [])
	for v: Variant in bad_viols:
		var vdict: Dictionary = v
		codes.append(String(vdict.get("code", "")))
	_chk(t, "detects CLEARANCE_OVERLAP", codes.has("CLEARANCE_OVERLAP"), str(codes))
	_chk(t, "detects GROUND_SNAP_VIOLATION", codes.has("GROUND_SNAP_VIOLATION"), str(codes))
	_chk(t, "detects CAMERA_HEIGHT_CAP_VIOLATION", codes.has("CAMERA_HEIGHT_CAP_VIOLATION"), str(codes))
	_chk(t, "detects DASH_CORRIDOR_VIOLATION", codes.has("DASH_CORRIDOR_VIOLATION"), str(codes))
	_chk(t, "detects OUT_OF_BOUNDS", codes.has("OUT_OF_BOUNDS"), str(codes))

	# 10. Script attachment & default auto_solve_on_ready behavior.
	_chk(t, "arena uses parametric_arena.gd script", arena.get_script() == ArenaScript)
	_chk(t, "core uses parametric_element.gd script", core.get_script() == ElementScript)

	root.remove_child(arena)
	arena.free()

	var auto_arena: ParametricArena = ARENA_SCENE.instantiate() as ParametricArena
	auto_arena.position = Vector3(-250.0, 0.0, 0.0)
	root.add_child(auto_arena)
	await physics_frame
	await physics_frame
	await physics_frame
	var auto_core: ParametricElement = auto_arena.get_node("SalvageCrusherCore") as ParametricElement
	var auto_core_y: float = auto_core.world_visual_aabb().position.y
	_chk(t, "auto_solve_on_ready builds greeble batch", auto_arena.get_node_or_null(NodePath(Greebler.BATCH_ROOT_NAME)) != null)
	_chk(t, "auto_solve_on_ready produces valid layout", bool(auto_arena.validate_layout().get("passed", false)))
	_chk(t, "auto_solve_on_ready raycast-snaps core onto raised pad", absf(auto_core_y - (0.28 - auto_core.sink_margin)) < 0.02, "got %.3f" % auto_core_y)
	root.remove_child(auto_arena)
	auto_arena.free()

	quit(t.verdict())


func _chk(t: T, label: String, ok: bool, detail: String = "") -> void:
	var _kept: bool = t.check(label, ok, detail)


func _capture_transforms(arena: ParametricArena) -> Dictionary:
	var out: Dictionary = {}
	for elem: ParametricElement in arena.collect_elements():
		out[String(elem.name)] = elem.global_transform
	return out
