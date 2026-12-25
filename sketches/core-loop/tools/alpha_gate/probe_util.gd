extends RefCounted

const SimClock := preload("res://src/core/sim_clock.gd")

const PRIMITIVE_CLASSES := {
	"BoxMesh": true,
	"CylinderMesh": true,
	"SphereMesh": true,
	"PrismMesh": true,
	"CapsuleMesh": true,
}

const SKIP_SUBTREE_NAMES := {
	"Telegraph": true,
	"Telegraphs": true,
	"VFX": true,
	"InductionVanes": true,
	"WorldPrompt": true,
	"BrindlePlate": true,
	"AffixAura": true,
	"ShapeCarrier": true,
	"Badge": true,
	"ShadowBlob": true,
	"ShadowDisc": true,
	"SiteMarkers": true,
	"FluidVisuals": true,
	"Weather": true,
}


static func step_frames(tree: SceneTree, physics_ticks := 2, process_ticks := 1) -> void:
	for _i in process_ticks:
		await tree.process_frame
	for _i in physics_ticks:
		await tree.physics_frame
	await tree.process_frame


static func step_physics(tree: SceneTree, count := 1) -> void:
	for _i in count:
		await tree.physics_frame


static func plant_has(plant: String, fault_id: String) -> bool:
	if plant == "":
		return false
	for token in plant.split(",", false):
		if token.strip_edges() == fault_id:
			return true
	return false


static func boot_default_game(tree: SceneTree, seed_val := 40317) -> Node:
	SimClock.ticks = true
	var game_script := load("res://src/game.gd") as Script
	var game = game_script.new()
	game.test_mode = true
	game.table = game.LAUNCH_TABLE
	game.bot_driven = false
	tree.root.add_child(game)
	await step_frames(tree, 2, 3)
	if game.get("run") != null:
		game.run.run_seed_override = seed_val
	if game.get("screens") != null:
		game.screens.prologue_enabled = false
	return game


static func enter_play(tree: SceneTree, game: Node, class_index := 0) -> void:
	game.flow.press_start()
	await step_frames(tree, 1, 2)
	game.flow.choose_class(class_index)
	await step_frames(tree, 3, 2)


static func finish_scenery_builds(stage_root: Node) -> void:
	if not is_instance_valid(stage_root):
		return
	for scenery_name in ["SpillwayScenery", "DigScenery", "HighdraftScenery"]:
		var step_node := stage_root.get_node_or_null("%s/ParkBuild" % scenery_name)
		if is_instance_valid(step_node) and step_node.has_method("finish"):
			step_node.finish()


static func wait_stage_ready(tree: SceneTree, game: Node, stage: int, max_frames := 120, finish_props := true) -> void:
	var terrain = game.ctx.terrain
	for _i in max_frames:
		var rows_ok: bool = terrain.rows_ready(stage) if terrain.has_method("rows_ready") else true
		if rows_ok:
			break
		await tree.process_frame
	if finish_props:
		var stage_root: Node = terrain.geometry_root(stage) if terrain.has_method("geometry_root") else null
		finish_scenery_builds(stage_root)
		var pres = game.get("presentation")
		var park_props = pres.get("park_props") if pres != null else null
		if is_instance_valid(park_props):
			if park_props.has_method("finish") and (not park_props.has_method("is_built") or not bool(park_props.is_built())):
				park_props.finish()
	await step_frames(tree, 3, 2)


static func mesh_primitive_class(mesh: Mesh) -> String:
	if mesh == null:
		return ""
	var cls := mesh.get_class()
	return cls if PRIMITIVE_CLASSES.has(cls) else ""


static func is_particle_or_fx(node: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if cur is GPUParticles3D or cur is CPUParticles3D:
			return true
		var n := String(cur.name)
		if SKIP_SUBTREE_NAMES.has(n):
			return true
		if n.begins_with("Telegraph") or n.begins_with("Flash") or n.begins_with("Spark") or n.begins_with("Shockwave") or n.begins_with("WorldPrompt"):
			return true
		if cur.has_meta("alpha_gate_fx") and bool(cur.get_meta("alpha_gate_fx")):
			return true
		cur = cur.get_parent()
	return false


static func world_aabb_of_xform(xf: Transform3D, local: AABB) -> AABB:
	if local.size.length_squared() <= 1e-8:
		return AABB()
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for i in 8:
		var pt := xf * local.get_endpoint(i)
		lo = Vector3(minf(lo.x, pt.x), minf(lo.y, pt.y), minf(lo.z, pt.z))
		hi = Vector3(maxf(hi.x, pt.x), maxf(hi.y, pt.y), maxf(hi.z, pt.z))
	return AABB(lo, hi - lo)


static func world_aabb_of_mesh(mi: MeshInstance3D) -> AABB:
	if mi == null or not is_instance_valid(mi) or mi.mesh == null:
		return AABB()
	return world_aabb_of_xform(mi.global_transform, mi.mesh.get_aabb())


static func combined_world_aabb(root_node: Node) -> Dictionary:
	var found := false
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var count := 0
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D and not (cur as Node3D).visible:
			continue
		if cur is MeshInstance3D and not is_particle_or_fx(cur):
			var mi := cur as MeshInstance3D
			if mi.mesh != null and mi.is_visible_in_tree():
				var box := world_aabb_of_mesh(mi)
				if box.size.length_squared() > 1e-8:
					lo = Vector3(minf(lo.x, box.position.x), minf(lo.y, box.position.y), minf(lo.z, box.position.z))
					hi = Vector3(maxf(hi.x, box.end.x), maxf(hi.y, box.end.y), maxf(hi.z, box.end.z))
					found = true
					count += 1
		for child in cur.get_children():
			stack.append(child)
	return {"valid": found, "aabb": AABB(lo, hi - lo) if found else AABB(), "mesh_count": count}


static func aabb_min_gap(a: AABB, b: AABB) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dy := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	var dz := maxf(0.0, maxf(a.position.z - b.end.z, b.position.z - a.end.z))
	return sqrt(dx * dx + dy * dy + dz * dz)


static func collect_collision_rids(root_node: Node) -> Array[RID]:
	var rids: Array[RID] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionObject3D:
			rids.append((cur as CollisionObject3D).get_rid())
		for child in cur.get_children():
			stack.append(child)
	return rids


static func relative_path_str(node: Node, root_node: Node) -> String:
	if node == root_node:
		return String(node.name)
	if root_node != null and root_node.is_ancestor_of(node):
		return str(root_node.get_path_to(node))
	return String(node.name)


static func round_f(v: float, places := 3) -> float:
	if not is_finite(v):
		return 0.0
	var scale := pow(10.0, float(places))
	return round(v * scale) / scale


static func vec3_arr(v: Vector3) -> Array:
	return [round_f(v.x), round_f(v.y), round_f(v.z)]


# A selling rack in front of the ball, with the stock it would hang there now.
static func hang_rack(game: Node, stage := 1):
	var racks = game.build.racks
	racks.clear()
	var at: Vector3 = game.player.shown_position() + Vector3(0.0, 0.0, 40.0)
	var rack = racks.hang_shop(game.ctx.terrain.drop_point(at.x, at.z, 0.0), Vector3.BACK, stage)
	racks.step(at + Vector3.UP * 60.0, Vector3.ZERO, 0.0)
	return rack


# The ball's way through one hook in a single step, as the rack sees it. What has a price is bought with the use key on the way.
static func ram_hook(game: Node, hook, speed := 24.0) -> void:
	var racks = game.build.racks
	var way: Vector3 = -hook.get_parent().global_basis.z
	# The time in which a second press buys nothing goes by high above everything.
	racks.step(hook.at() + Vector3.UP * 400.0, Vector3.ZERO, racks.BUY_AGAIN_S)
	racks.step(hook.at() - way * 8.0, way * speed, 0.0)
	racks.step(hook.at(), way * speed, 0.0)
	# No frame is drawn in between, so no sign can show the piece: here the reach alone decides.
	for dear in [true, false]:
		racks.sell_by_sign(dear, Callable())
	if hook.open and racks.in_reach():
		racks.buy()
	racks.sell_by_sign(true, game.build.gates.tells_beside)
	racks.sell_by_sign(false, game.hud.rack_name.shows)
	racks.step(hook.at() + way * 8.0, way * speed, 0.0)
