extends SceneTree

# Lasting grounding guard for hand-placed and batched scenery pieces on the Pit (stage 3)
# and the Sinkhole (stage 4). Every arch, cut face, rubble/strut/shell/timber piece, swing frame,
# lamp post, and rail base must sit on or in the ground at its feet with <= 0.5 m of air below.
# A heap of rubble has a flat underside, so it lies in the ground over its whole footprint.
# Includes a planted fault using the old floating arch near the Pit adit (-385, 185).

const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Bake := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const SwingGantry := preload("res://src/presentation/swing_gantry.gd")
const MineTrack := preload("res://src/world/mine_track.gd")

const MAX_AIR_M := 0.5
const ARCH_FOOT_XS: Array[float] = [-16.19, -11.5, -6.80, 6.78, 11.5, 16.23]
const ARCH_FOOT_ZS: Array[float] = [-3.85, 0.0, 3.85]
const ARCH_FOOT_BOTTOM_Y := -1.0

# What each has a step of its own for: two of a park's in one step would be a long frame.
const STEP_EACH := {
	"park_pit": ["OldWorksCommandCables", "PitSwingGantries", "PitHill3Trace", "PitSeepStreak", "PitRadioClue", "PitAditTracks", "PitAditLamp"],
	"park_sinkhole": ["LampPosts", "LampStringWire"],
}

var _t := T.new("dig_scenery_grounding_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for stage in [3, 4]:
		await _check_stage(stage)
	quit(_t.verdict())


func _wears_scan(material: Material) -> bool:
	var look := material as StandardMaterial3D
	return look != null and look.albedo_texture != null and look.normal_enabled


func _flat_surfaces(mesh: Mesh) -> int:
	var flat := 0
	for i in mesh.get_surface_count():
		if (mesh.surface_get_material(i) as BaseMaterial3D).albedo_texture == null:
			flat += 1
	return flat


func _check_stage(stage: int) -> void:
	var map_id := String(ParkDefs.of(stage).map)
	var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
	var bake := Bake.load_bake("res://assets/park/" + map_id)
	_t.check("%s map and bake load" % map_id, map.ok and bake.errors.is_empty(), str(bake.errors))
	if not map.ok or not bake.errors.is_empty():
		return
	var under := PackedFloat32Array()
	under.resize(bake.holes.size())
	var index := 0
	var cell: int = bake.holes.find(1)
	while cell >= 0:
		under[cell] = bake.under[index]
		index += 1
		cell = bake.holes.find(1, cell + 1)
	var ground := Terrain.park_ground_callable(bake.ground, bake.holes, under)
	var stage_root := Node3D.new()
	stage_root.name = "Stage_%d" % stage
	root.add_child(stage_root)
	var sites := ParkSites.new(map, ground, stage)
	var ground_h := func(x: float, z: float) -> float:
		return sites.height(Vector2(x, z))
	var scenery := DigScenery.build_park(stage_root, map, ground, stage)
	await process_frame

	var checked := 0
	var heaps := 0
	var bad: Array[String] = []

	for mmi: MultiMeshInstance3D in scenery.find_children("*", "MultiMeshInstance3D", true, false):
		var nm := String(mmi.name)
		if nm.begins_with("moab_arch_"):
			for xf: Transform3D in _placements(mmi):
				checked += 1
				var air := _arch_max_air(xf, ground_h)
				if air > MAX_AIR_M:
					bad.append("%s@%s air=%.2fm" % [nm, _xz(xf.origin), air])
		elif nm.begins_with("old_workings_"):
			for xf: Transform3D in _placements(mmi):
				checked += 1
				var air := _box_foot_max_air(xf, mmi.multimesh.mesh.get_aabb(), ground_h, true)
				if air > MAX_AIR_M:
					bad.append("%s@%s air=%.2fm" % [nm, _xz(xf.origin), air])
		elif nm.begins_with("w2_block_") or nm.begins_with("w2_scree_"):
			var heap := mmi.multimesh.mesh.get_aabb()
			for xf: Transform3D in _placements(mmi):
				checked += 1
				heaps += 1
				var air := DigScenery.rubble_air(xf, heap, sites.height)
				if air > 0.0:
					bad.append("%s@%s air=%.2fm" % [nm, _xz(xf.origin), air])
		elif nm.begins_with("ml_"):
			var kit_aabb := mmi.multimesh.mesh.get_aabb()
			for xf: Transform3D in _placements(mmi):
				checked += 1
				var air := _box_foot_max_air(xf, kit_aabb, ground_h, false)
				if air > MAX_AIR_M:
					bad.append("%s@%s air=%.2fm" % [nm, _xz(xf.origin), air])
		elif nm.begins_with("cut_face_") or nm.begins_with("copper_vein_face_") or nm.begins_with("rubble_cluster_") \
				or nm.begins_with("strut_") or nm.begins_with("shell_"):
			var mesh_aabb := mmi.multimesh.mesh.get_aabb()
			for xf: Transform3D in _placements(mmi):
				checked += 1
				var air := _box_foot_max_air(xf, mesh_aabb, ground_h, nm.begins_with("cut_face_") or nm.begins_with("copper_vein_face_"))
				if air > MAX_AIR_M:
					bad.append("%s@%s air=%.2fm" % [nm, _xz(xf.origin), air])
		elif nm == "PitLipPosts":
			var base_aabb := mmi.multimesh.mesh.get_aabb()
			for xf: Transform3D in _placements(mmi):
				checked += 1
				var wy := xf.origin.y + base_aabb.position.y * xf.basis.y.length()
				var air := wy - float(ground_h.call(xf.origin.x, xf.origin.z))
				if air > MAX_AIR_M:
					bad.append("%s@%s air=%.2fm" % [nm, _xz(xf.origin), air])
		elif nm == "LampPosts":
			for xf: Transform3D in _placements(mmi):
				checked += 1
				# Pole height is 4.6 m centred at local y = 0.
				var air := (xf.origin.y - 2.3) - float(ground_h.call(xf.origin.x, xf.origin.z))
				if air > MAX_AIR_M:
					bad.append("%s@%s air=%.2fm" % [nm, _xz(xf.origin), air])
		elif nm == "dig_lamp_stilt":
			for xf: Transform3D in _placements(mmi):
				checked += 1
				var rise := xf.basis.y.length()
				var foot := xf.origin - Vector3.UP * rise
				var air := foot.y - float(ground_h.call(foot.x, foot.z))
				if air > MAX_AIR_M:
					bad.append("%s@%s air=%.2fm" % [nm, _xz(foot), air])

	var walls := scenery.get_node_or_null("BasaltColumnWalls")
	if walls != null:
		var specs := DigScenery.malpais_basalt_specs()
		for i in specs.size():
			checked += 1
			var spec: Dictionary = specs[i]
			var at: Vector2 = spec["at"]
			var s := float(spec["scale"])
			var xf := DigScenery.basalt_column_transform(spec, float(ground_h.call(at.x, at.y)))
			var bot := xf.origin.y - 1.6 * s
			var worst := -INF
			for off: Vector2 in [Vector2(-3.0, 0), Vector2(3.0, 0), Vector2(0, -1.5), Vector2(0, 1.5)]:
				var pt: Vector2 = at + off * s
				worst = maxf(worst, bot - float(ground_h.call(pt.x, pt.y)))
			if worst > MAX_AIR_M:
				bad.append("BasaltColumnWalls@%s air=%.2fm" % [_xz(xf.origin), worst])

	# A free stand reaches at least 0.4 m into the floor, all round, a cliff piece all along its front.
	var stands := scenery.get_node_or_null("BasaltCliffs")
	if stands != null:
		for i in stands.get_child_count():
			var stand := stands.get_child(i) as Node3D
			var feet := [Vector3(-10, -0.4, 1.5), Vector3(-5, -0.4, 4.5), Vector3(0, -0.4, 5), Vector3(5, -0.4, 4.5), Vector3(10, -0.4, 1.5)]
			if String(stand.name).contains("basalt_stand"):
				feet = [Vector3(-10, -0.4, 0), Vector3(10, -0.4, 0), Vector3(-5, -0.4, 5.5), Vector3(5, -0.4, 5.5), Vector3(-5, -0.4, -5.5), Vector3(5, -0.4, -5.5)]
			checked += 1
			var worst := -INF
			for off: Vector3 in feet:
				var foot := stand.transform * (off * float(DigScenery.BASALT_CLIFFS[i].scale))
				worst = maxf(worst, foot.y - float(ground_h.call(foot.x, foot.z)))
			if worst > MAX_AIR_M:
				bad.append("BasaltCliffs/%s@%s air=%.2fm" % [stand.name, _xz(stand.position), worst])

	var gantries := scenery.get_node_or_null("PitSwingGantries")
	if gantries != null:
		for g: Node3D in gantries.get_children():
			for side: float in [-11.5, 11.5]:
				checked += 1
				var foot := g.transform * Vector3(side, -0.5, 0.0)
				var air := foot.y - float(ground_h.call(foot.x, foot.z))
				if air > MAX_AIR_M:
					bad.append("PitSwingGantries/%s@%s air=%.2fm" % [g.name, _xz(foot), air])

		var frames: Array[Mesh] = []
		for g: Node in gantries.get_children():
			frames.append((g.get_node("Timber") as MeshInstance3D).mesh)
		_t.check("%s swing frames share one mesh of scanned timber and iron" % map_id,
			frames.size() == 3 and frames.count(frames[0]) == 3 and _flat_surfaces(frames[0]) == 0)
		# Planted fault: a post in one flat colour.
		var flat := BoxMesh.new()
		flat.material = StandardMaterial3D.new()
		_t.check("a post in one flat colour is caught", _flat_surfaces(flat) == 1)

	var adit_lamp := scenery.find_child("PitAditLamp", true, false) as Node3D
	if adit_lamp != null:
		checked += 1
		var air := adit_lamp.position.y - float(ground_h.call(adit_lamp.position.x, adit_lamp.position.z))
		if air > MAX_AIR_M:
			bad.append("PitAditLamp@%s air=%.2fm" % [_xz(adit_lamp.position), air])

	var adit_tracks := scenery.find_child("PitAditTracks", true, false)
	if adit_tracks != null:
		var rails: Array = adit_tracks.get_node("Rails").get_meta("placements")
		var sleepers: Array = adit_tracks.get_node("Sleepers").get_meta("placements")
		_t.check("%s the adit's track has its rails and sleepers" % map_id, rails.size() >= 14 and sleepers.size() > 25, "%d, %d" % [rails.size(), sleepers.size()])
		for xf: Transform3D in rails + sleepers:
			checked += 1
			# A sleeper is 0.18 m thick round its middle, a rail stands on its foot.
			var air := xf.origin.y - (0.09 if xf in sleepers else 0.0) - float(ground_h.call(xf.origin.x, xf.origin.z))
			if air > MAX_AIR_M:
				bad.append("PitAditTracks@%s air=%.2fm" % [_xz(xf.origin), air])

	# What the ball rolls over or past close by wears a scan, not one flat colour.
	for part: String in ["Rails", "Sleepers", "LampPosts"]:
		var from: Node = adit_tracks if part != "LampPosts" else scenery
		var view := from.find_child(part, true, false) as MultiMeshInstance3D if from != null else null
		if view != null:
			_t.check("%s %s wear a scan" % [map_id, part], _wears_scan(view.material_override))
	_t.check("a part in one flat colour is caught", not _wears_scan(StandardMaterial3D.new()))

	var carts := scenery.find_children("CartRails*", "Node3D", true, false)
	for cart: Node3D in carts:
		checked += 1
		var air := cart.position.y - float(ground_h.call(cart.position.x, cart.position.z))
		if air > MAX_AIR_M:
			bad.append("CartRails@%s air=%.2fm" % [_xz(cart.position), air])

	_t.check("%s checks >= 15 grounded scenery pieces" % map_id, checked >= 15, "checked=%d" % checked)
	_t.check("%s every hand-placed piece stands on or in ground (<= %.1fm air)" % [map_id, MAX_AIR_M],
		bad.is_empty(), "%d floating of %d: %s" % [bad.size(), checked, str(bad.slice(0, 6))])

	_t.check("%s still has rubble round its walls" % map_id, heaps >= 10, "%d heaps" % heaps)

	if map_id == "park_pit":
		# Planted fault: a heap 5.3 m wide standing level on a slope of 23 degrees, and one half over a lip.
		var heap := AABB(Vector3(-2.64, -0.55, -1.94), Vector3(5.28, 1.3, 3.94))
		_t.check("planted: a heap level on a steep slope hangs", DigScenery.rubble_air(Transform3D.IDENTITY, heap,
			func(at: Vector2) -> float: return at.x * tan(deg_to_rad(23.0))) > 0.0, "")
		_t.check("planted: a heap half over a lip hangs", DigScenery.rubble_air(Transform3D.IDENTITY, heap,
			func(at: Vector2) -> float: return 0.0 if at.y < 1.0 else -20.0) > 15.0, "")
		_t.check("planted: the same heap on level ground lies in it", DigScenery.rubble_air(Transform3D.IDENTITY, heap,
			func(_at: Vector2) -> float: return 0.0) < 0.0, "")
		# Planted fault: old floating arch near the adit (-385, 185) using old min(hc, hl, hr) seating.
		var old_at := Vector2(-385.0, 185.0)
		var old_yaw := deg_to_rad(108.0)
		var old_s := 2.10
		var right := Vector2(cos(old_yaw), -sin(old_yaw))
		var old_y := minf(sites.height(old_at), minf(sites.height(old_at - right * 12.0 * old_s), sites.height(old_at + right * 12.0 * old_s))) - 2.2 * old_s
		var old_xf := Transform3D(Basis(Vector3.UP, old_yaw).scaled(Vector3.ONE * old_s), Vector3(old_at.x, old_y, old_at.y))
		var planted_air := _arch_max_air(old_xf, ground_h)
		_t.check("planted: old Pit adit arch (-385, 185) fails grounding check (> %.1fm air)" % MAX_AIR_M,
			planted_air > MAX_AIR_M, "planted_air=%.2fm" % planted_air)

	await _check_steps(map_id, map, ground, stage, scenery)
	stage_root.free()


func _check_steps(map_id: String, map: ParkMap, ground: Callable, stage: int, whole: Node3D) -> void:
	var stage_root := Node3D.new()
	root.add_child(stage_root)
	# One step a frame, as in a park that is built while another is played.
	var scenery := DigScenery.build_ahead(stage_root, map, ground, stage, null)
	var step_of := {}
	var step := 0
	while scenery.has_node("ParkBuild") and step < 5000:
		await process_frame
		step += 1
		for piece: String in STEP_EACH[map_id]:
			if not step_of.has(piece) and scenery.find_child(piece, true, false) != null:
				step_of[piece] = step
	_t.check("%s is finished step by step" % map_id, not scenery.has_node("ParkBuild"), "%d frames" % step)
	_t.check("%s builds each of its long pieces" % map_id, step_of.size() == STEP_EACH[map_id].size(), str(step_of))
	_t.check("%s builds no two of them in one step" % map_id, _all_apart(step_of), str(step_of))
	_t.check("planted: two pieces in one step are found", not _all_apart({"a": 3, "b": 3, "c": 4}))
	_t.check("%s built in steps has as many nodes as built at once" % map_id, _count(scenery) == _count(whole), "%d vs %d" % [_count(scenery), _count(whole)])
	stage_root.free()

	var asked: Array[String] = SwingGantry.files()
	asked.append_array(MineTrack.files())
	var worn: Array[String] = []
	for material: StandardMaterial3D in SwingGantry.warm_materials():
		for picture: Texture2D in [material.albedo_texture, material.normal_texture, material.roughness_texture]:
			if picture != null:
				worn.append(picture.resource_path)
	_t.check("every picture the frames wear is asked for before their step", worn.size() >= 6 and worn.all(func(path: String) -> bool: return path in asked),
		str(worn.filter(func(path: String) -> bool: return not path in asked)))
	_t.check("every picture asked for is there", asked.all(func(path: String) -> bool: return ResourceLoader.exists(path)), str(asked))


static func _all_apart(step_of: Dictionary) -> bool:
	var steps := {}
	for step: int in step_of.values():
		steps[step] = true
	return steps.size() == step_of.size()


static func _count(scenery: Node) -> int:
	# Without what the lake holds: its shore comes from a thread, some frames after the lake.
	var lake := scenery.get_node_or_null("StillLake")
	return scenery.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return lake == null or not lake.is_ancestor_of(node)).size()


static func _placements(mmi: MultiMeshInstance3D) -> Array:
	if mmi.has_meta("placements"):
		return mmi.get_meta("placements")
	var out: Array[Transform3D] = []
	if mmi.multimesh != null:
		for i in mmi.multimesh.instance_count:
			out.append(mmi.multimesh.get_instance_transform(i))
	return out


static func _arch_max_air(xf: Transform3D, ground: Callable) -> float:
	var worst := -INF
	for lx in ARCH_FOOT_XS:
		for lz in ARCH_FOOT_ZS:
			var pt := xf * Vector3(lx, ARCH_FOOT_BOTTOM_Y, lz)
			worst = maxf(worst, pt.y - float(ground.call(pt.x, pt.z)))
	return worst


static func _box_foot_max_air(xf: Transform3D, aabb: AABB, ground: Callable, wide_face: bool) -> float:
	var worst := -INF
	var xs: Array = [aabb.position.x, aabb.get_center().x, aabb.end.x] if wide_face else [aabb.get_center().x]
	var zs: Array = [aabb.get_center().z]
	for lx: float in xs:
		for lz: float in zs:
			var pt := xf * Vector3(lx, aabb.position.y, lz)
			worst = maxf(worst, pt.y - float(ground.call(pt.x, pt.z)))
	return worst


static func _xz(v: Vector3) -> String:
	return "(%d,%d)" % [int(round(v.x)), int(round(v.z))]
