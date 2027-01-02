extends SceneTree

# Rule (perf lane F): after a world 1 stage entry, bake_warm.gd readies each world 1 kit's shared
# meshes one kit a frame, so a kind's first spawn finds BakeLook.tangent_safe's copy already made
# instead of rebuilding tangents mid-fight. The copies are the ones dress uses later, and a bot run
# that builds stages whole warms nothing. Fixture: the warm node on a bare event bus; it runs under
# the headless (dummy) renderer like every test here.

const T := preload("res://tests/support/t.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const Accretion := preload("res://src/build/accretion.gd")
const PartShapes := preload("res://src/build/part_shapes.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const Beacon := preload("res://src/core/beacon.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Context := preload("res://src/core/context.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Effects := preload("res://src/combat/effects.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const ParkMachines := preload("res://src/world/park_machines.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const FloodWater := preload("res://src/world/flood_water.gd")
const ElementField := preload("res://src/build/element_field.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const ShotChips := preload("res://src/combat/shot_chips.gd")
const BlastWeight := preload("res://src/combat/blast_weight.gd")
const LiftPulse := preload("res://src/combat/actives/lift_pulse.gd")
const CuttingTorch := preload("res://src/combat/actives/cutting_torch.gd")

# The dam's and the flume's own packs and elite on a bare table: stage 3 is the flume, entered
# after the dam, so only the kinds the dam cannot send are new to it.
const TABLE := {"DEFS": [
	{"stage": 1, "world": 1, "map": "park_test", "packs": ParkDefs.PACKS_DAM, "elite": ParkDefs.ELITE_SPILLWAY},
	{"stage": 2, "world": 2, "map": "park_test", "packs": [], "elite": {}},
	{"stage": 3, "world": 1, "map": "park_test", "packs": ParkDefs.PACKS_FLUME, "elite": ParkDefs.ELITE_SPILLWAY},
]}

var t := T.new("bake_warm_test")


class LiveWarmer extends BakeWarm:
	func mount(kind: String, frame: int, id := "") -> Node3D:
		var view := _step_extra({"kind": kind, "map": "park_dam", "id": id})
		if view != null:
			_show_holder(view, true, frame)
		return view

	func draw(frame: int) -> void:
		_advance_shown(true, frame)


class FakeFxCtx extends RefCounted:
	var events: GameEvents
	var player: Node3D
	var camera: Node = null
	var root: Node3D
	var run: Object = null
	var spawner: Object = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var events := GameEvents.new()
	root.add_child(events)
	var ctx := Context.new()
	ctx.events = events
	ctx.root = holder
	ctx.stages = TABLE

	SimClock.ticks = true
	BakeWarm.hook(ctx)
	var node: Node = holder.get_node("BakeWarm")
	events.stage_entered.emit(1, false)
	t.check("a bot run that builds stages whole queues nothing", node._queue.is_empty())

	SimClock.ticks = false
	events.stage_entered.emit(2, false)
	var w2_kits: Array = BakeWarm.WORLD_KITS[2]
	var w1_only := [
		"res://src/combat/chaser.gd", "res://src/combat/hooker.gd",
		"res://src/combat/netcaster.gd", "res://src/combat/bola_thrower.gd",
	]
	var initial_w2: Array = node._queue
	# The hammer and the big site machines come on top of the world's own kits.
	var sent_w2: Array = ParkMachines.kinds(TABLE.DEFS[1], TABLE).map(BakeWarm.kit_of)
	var big: Array = sent_w2.filter(func(kit): return not w2_kits.has(kit))
	t.check("a world 2 entry queues world 2's kits and none of world 1's exclusives",
		not big.is_empty() and initial_w2.size() == w2_kits.size() + big.size() and w1_only.all(func(p): return not initial_w2.has(load(p))),
		"%d of %d and %d" % [initial_w2.size(), w2_kits.size(), big.size()])
	BakeWarm.reset_for_tests()
	node.queue_free()
	await process_frame
	node = null
	BakeWarm.hook(ctx)
	node = holder.get_node("BakeWarm")
	events.stage_entered.emit(1, false)
	var kits: Array = BakeWarm.WORLD_KITS[1]
	# What stage 1 can send: its packs' kinds and its elite's, the plated brute among them.
	var sent: Array = ParkMachines.kinds(TABLE.DEFS[0], TABLE)
	t.check("the dam's stand list is every machine that can appear there", sent.size() > 8 and sent.has("miniboss") and sent.has("plated_brute") and node._to_stand == sent, str(node._to_stand))
	# The big site machine has no kit of its own in the list.
	var queued := kits.size() + 1
	t.check("a world 1 entry queues every world 1 kit and its big machine once", node._queue.size() == queued, "%d of %d" % [node._queue.size(), queued])
	events.stage_entered.emit(1, true)
	t.check("a retry queues no kit twice", node._queue.size() == queued)
	var sizes := []
	var spawns := []
	# process_frame sees what was in the tree for the preceding draw.
	var pieces := []
	while (not node._queue.is_empty() or _spawn_warms(node) > 0) and sizes.size() < 200:
		await process_frame
		sizes.append(node._queue.size())
		spawns.append(_spawn_warms(node))
		pieces.append(_debris_pieces(node))
	t.check("the kinds stage 1 can send each stand out of sight for two drawn frames, one at a time, and leave",
		spawns.count(1) == sent.size() * 2 and spawns.max() == 1 and _spawn_warms(node) == 0, str(spawns))
	var previewed := 0
	var body_only := 0
	for i in pieces.size():
		if spawns[i] == 1 and pieces[i] == 0:
			body_only += 1
		if i > 0 and spawns[i - 1] == 1 and pieces[i - 1] == 0 and pieces[i] >= EnemyMotion.PARTS_MIN:
			previewed += 1
	t.check("each kind stands alone for its first draw", body_only == sent.size(), str(pieces))
	t.check("the next draw shows the same break-up as a live death", previewed == sent.size(), str(pieces))
	var steady := true
	for i in range(1, sizes.size()):
		steady = steady and sizes[i - 1] - sizes[i] <= 1
	t.check("one kit a frame at most, until all are warm", steady and sizes.size() >= queued and node._queue.is_empty(), "%d frames for %d kits" % [sizes.size(), kits.size()])

	var bare := []
	var counted := 0
	for kit in kits:
		var parts = kit.call("_parts")
		var found := BakeWarm.meshes(parts)
		if found.is_empty():
			bare.append(kit.resource_path.get_file())
		for mesh in found:
			counted += 1
			if mesh is ArrayMesh and not (mesh.has_meta("bake_safe") or mesh.get_meta("bake_tangents_ok", false)):
				bare.append("%s mesh" % kit.resource_path.get_file())
	t.check("every kit's shared meshes carry their tangent-safe copy", bare.is_empty() and counted > kits.size(), "%d meshes; bare %s" % [counted, bare])

	# dress on a spawn of a warmed kit draws the copy made ahead: read before dress, not made by it.
	var mesh: Mesh = BakeWarm.meshes(kits[0].call("_parts"))[0]
	var ahead = mesh.get_meta("bake_safe") if mesh.has_meta("bake_safe") else (mesh if mesh.get_meta("bake_tangents_ok", false) else null)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	holder.add_child(view)
	BakeLook.dress(view)
	t.check("dress after the warm-up draws the copy made ahead", ahead != null and view.mesh == ahead)

	# A later stage stands only what no stage before it could send: the flume adds the foreman and
	# the dispatcher, and its kits are warm already, so nothing else is queued.
	events.stage_entered.emit(3, false)
	var late: Array = node._queue.map(func(kit): return BakeWarm.kind_of(kit))
	late.sort()
	t.check("the flume's entry queues only the kinds the dam could not send", late == ["dispatcher", "foreman"] and node._to_stand.size() == 2, "%s; to stand %s" % [late, node._to_stand])
	# A game switched off stops its warm: a test that freezes the game reads a tree with nothing of
	# the warm's standing in it.
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	var idle := 0
	for i in 4:
		await process_frame
		idle += _spawn_warms(node)
	t.check("a game switched off stops the warm where it is", idle == 0 and node._queue.size() == 2 and node._to_stand.size() == 2, "%d stood, queue %d" % [idle, node._queue.size()])
	holder.process_mode = Node.PROCESS_MODE_INHERIT
	# The briefing pauses the tree a few frames into a run: the warm goes on under it.
	paused = true
	var stood := 0
	var frames := 0
	while (not node._queue.is_empty() or _spawn_warms(node) > 0) and frames < 40:
		await process_frame
		frames += 1
		stood += _spawn_warms(node)
	paused = false
	t.check("each stands its two drawn frames, under a paused tree too", stood == 4 and node._to_stand.is_empty(), "%d frames" % stood)
	events.stage_entered.emit(1, true)
	t.check("a kind stands once a session: the dam again queues nothing", node._queue.is_empty() and node._to_stand.is_empty(), str(node._to_stand))

	# On screen a rigged kit seats its GLB's own scene: those scenes are held and their meshes readied.
	var rigs: Array = BakeWarm.WORLD_RIGS[1]
	t.check("headless, no rig scene is queued (spawns copy _parts() meshes there)", node._queue.is_empty() and not BakeWarm._held.has(rigs[0]))
	EnemyMotion.headless_idle = true
	events.stage_entered.emit(1, false)
	t.check("on screen, a world 1 entry queues the rig scenes", node._queue.size() == rigs.size(), "%d of %d" % [node._queue.size(), rigs.size()])
	while not node._queue.is_empty():
		await process_frame
	var unready := []
	for path in rigs:
		var model := (load(path) as PackedScene).instantiate()
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh is ArrayMesh and not (mi.mesh.has_meta("bake_safe") or mi.mesh.get_meta("bake_tangents_ok", false)):
				unready.append("%s/%s" % [path.get_file(), mi.name])
		model.free()
	t.check("a spawn's own load of a rig scene finds its meshes readied", unready.is_empty() and BakeWarm._held.size() == rigs.size(), str(unready))

	events.stage_entered.emit(2, false)
	var w2_rigs: Array = BakeWarm.WORLD_RIGS[2]
	var vent_path := "res://assets/models/vfx/boss_shutter_vent.glb"
	var expected_w2_rigs := []
	for path in w2_rigs:
		if not BakeWarm.WORLD_RIGS[1].has(path):
			expected_w2_rigs.append(path)
	var queued_w2: Array = node._queue
	var queued_rigs: Array = queued_w2.filter(func(x): return x is String)
	var queued_kits: Array = queued_w2.filter(func(x): return x is Script)
	var expected_w2_kits: Array = BakeWarm.WORLD_KITS[2].filter(func(k): return not BakeWarm.WORLD_KITS[1].has(k))
	t.check("on screen, a world 2 entry queues un-warmed world 2 kits and rigs",
		queued_rigs == expected_w2_rigs and queued_kits.filter(func(kit): return expected_w2_kits.has(kit)) == expected_w2_kits
			and queued_kits.all(func(kit): return expected_w2_kits.has(kit) or sent_w2.has(kit)),
		"kits=%d/%d rigs=%d/%d" % [queued_kits.size(), expected_w2_kits.size(), queued_rigs.size(), expected_w2_rigs.size()])
	while not node._queue.is_empty():
		await process_frame
	var w2_unready: Array = BakeWarm.unready_kit_meshes(BakeWarm.WORLD_KITS[2])
	for path in w2_rigs:
		var model := (load(path) as PackedScene).instantiate()
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh is ArrayMesh and not (mi.mesh.has_meta("bake_safe") or mi.mesh.get_meta("bake_tangents_ok", false)):
				w2_unready.append("%s/%s" % [path.get_file(), mi.name])
		model.free()
	t.check("world 2 rigs and kits (including lamp_swarm PackedScene) are held and readied",
		w2_unready.is_empty() and BakeWarm._held.has(vent_path) and BakeWarm._held.has("res://assets/models/world_two/enemy_burrower.glb"),
		str(w2_unready))
	var splitter_script := load("res://src/combat/splitter.gd") as Script
	var linker_script := load("res://src/combat/linker.gd") as Script
	BakeWarm.warm(splitter_script)
	BakeWarm.warm(linker_script)
	t.check("warm handles scripts without static _parts() (splitter/linker) cleanly",
		BakeWarm._warm.has(splitter_script) and BakeWarm._warm.has(linker_script))
	EnemyMotion.headless_idle = false
	BakeWarm.reset_for_tests()

	await _event_enemies(ctx, node)
	t.check("the last draw disables processing", node.is_warmed() and not node.is_processing())
	await _check_covered_draw()
	await _check_stage_extras(node)
	await _check_ring_line()
	_check_shader_reuse()
	var acc := Accretion.new()
	acc.setup()
	holder.add_child(acc)
	acc.show_build(4.0, ["load_dividend"], [])
	var piece := acc.get_node("Part_load_dividend")
	var shape := piece.get_node(Accretion.SHAPE_NODE) as MeshInstance3D
	t.check("a rare part wears its own shape in worn paint, on a diamond foot", shape.mesh == PartShapes.own_mesh("load_dividend")
		and shape.get_active_material(0) == WornPaint.on_ball() and piece.has_node("Foot_diamond"))
	_check_finishes()
	BakeWarm.reset_for_tests()
	holder.queue_free()
	events.queue_free()
	await process_frame
	quit(t.verdict())


# The finishes stay from park to park: one whose props have pictures, then one whose props have none, then the first again.
func _check_finishes() -> void:
	for map_id: String in ["park_sinkhole", "park_crown", "park_sinkhole"]:
		var holder := Node3D.new()
		ParkProps.warm_finishes(holder, BoxMesh.new(), map_id)
		var pictured := 0
		var faults := []
		for view: GeometryInstance3D in holder.get_children():
			if (view.material_override as ShaderMaterial).shader == ParkProps.PICTURED:
				pictured += 1
				var mesh: Mesh = (view as MultiMeshInstance3D).multimesh.mesh if view is MultiMeshInstance3D else (view as MeshInstance3D).mesh
				faults.append_array(ParkProps.colour_errors(mesh, map_id, view))
		var plain := holder.get_child_count() - pictured
		holder.free()
		if not t.check("%s warms its plain finishes, and the pictured ones only with a mesh that has pictures" % map_id,
			plain >= 4 and (pictured > 0) == (map_id == "park_sinkhole") and faults.is_empty(), "%d plain, %d pictured, %s" % [plain, pictured, faults]):
			break


func _check_covered_draw() -> void:
	var warmer := LiveWarmer.new()
	root.add_child(warmer)
	warmer.set_process(false)
	var covered := root.disable_3d
	root.disable_3d = true
	var view := warmer.mount("threat_env", 10)
	var props := warmer.mount("stage_props", 10)
	var flood := warmer.mount("flood", 10)
	var planes := flood.find_children("*", "MeshInstance3D", true, false)
	var foam := flood.find_children("*", "GPUParticles3D", true, false)
	var powers := warmer.mount("combat_group", 10, "fx_player_1")
	var fight_marks := warmer.mount("combat_group", 10, "fx_effects")
	_check_charge(fight_marks)
	_check_actives(fight_marks)
	_check_rings(warmer.mount("combat_group", 10, "misc_word_ring"))
	var previews := foam + powers.find_children("*", "GPUParticles3D", true, false)
	var processes := previews.map(func(p): return weakref(p.process_material))
	var water: WeakRef
	for plane in planes:
		var mat = plane.material_override
		if mat is ShaderMaterial and mat.shader == FloodWater.WATER:
			water = weakref(mat)
	t.check("the first flood draws water, crest, boundary, danger ground with its edge, and both foam emitters",
		planes.size() == 5 and foam.size() == 2 and foam.all(func(p): return p.emitting))
	var single := false
	var batch := false
	for child in props.get_children():
		if child is GeometryInstance3D and child.material_override is ShaderMaterial and child.material_override.shader == ParkProps.SURFACE:
			single = single or child is MeshInstance3D
			if child is MultiMeshInstance3D:
				var mesh: Mesh = child.multimesh.mesh
				batch = batch or (mesh.resource_path.contains(".glb") and ParkProps.colour_errors(mesh, "warm prop", child).is_empty())
	t.check("stage entry submits the prop surface for both single and instanced props", single and batch)
	var bricks_holder := Node3D.new()
	root.add_child(bricks_holder)
	BakeWarm.warm_wave_shaders(bricks_holder)
	var has_brick_batch := bricks_holder.get_children().any(func(child):
		return child is MultiMeshInstance3D and child.material_override is BaseMaterial3D and (child.material_override as BaseMaterial3D).uv1_world_triplanar)
	t.check("wave warm-up draws the instanced brick rubble material", has_brick_batch)
	bricks_holder.free()
	for i in 10:
		await process_frame
	t.check("threat views wait for the warmer to release them", is_instance_valid(view))
	if is_instance_valid(view):
		warmer.draw(20)
		t.check("covered draws keep both warm views mounted", not view.is_queued_for_deletion() and not props.is_queued_for_deletion())
		root.disable_3d = false
		warmer.draw(21)
		t.check("uncovering still owes the first 3D draw", not view.is_queued_for_deletion())
		warmer.draw(22)
		t.check("the next 3D draw releases both views", view.is_queued_for_deletion() and props.is_queued_for_deletion())
	root.disable_3d = covered
	warmer.queue_free()
	await process_frame
	t.check("the first flood retains its water shader after the preview is freed",
		not is_instance_valid(flood) and water != null and water.get_ref() != null)
	t.check("foam and player process materials survive the preview nodes",
		not is_instance_valid(powers) and processes.size() == 4 and processes.all(func(ref): return ref.get_ref() != null))


# Everything a demolition charge draws from its pools stands in the warm-up, or the first charge of a fight builds it.
func _check_charge(warmed: Node3D) -> void:
	var effects := Effects.new()
	root.add_child(effects)
	effects.setup()
	var owed := _pool_looks(effects)
	var ready := _pool_looks(warmed)
	t.check("a charge draws its smoke and its flying bits from pools", owed.size() >= 3, str(owed.values()))
	var missing := owed.keys().filter(func(look): return not ready.has(look)).map(func(look): return owed[look])
	t.check("the smoke and the flying bits of a charge are drawn before the first charge", missing.is_empty(), str(missing))
	effects.free()


# The pulse's front and the torch's flame have shaders of their own, drawn before the first use.
func _check_actives(warmed: Node3D) -> void:
	var drawn: Array[Shader] = []
	for view: MeshInstance3D in warmed.find_children("*", "MeshInstance3D", true, false):
		var look := view.material_override as ShaderMaterial
		if look != null and view.mesh != null and view.mesh.get_surface_count() > 0:
			drawn.append(look.shader)
	var _front := t.check("the pulse's front is drawn in the warm-up", drawn.has(LiftPulse.FAN_SHADER))
	var _flame := t.check("the torch's flame is drawn in the warm-up", drawn.has(CuttingTorch.FLAME))


# Every ring the ball can wear has its mesh before the first of them comes in a fight.
func _check_rings(warmed: Node3D) -> void:
	var made := warmed.find_children("*", "MeshInstance3D", true, false).map(func(view): return view.mesh)
	var missing := []
	for i in Vfx.MAX_RINGS:
		var ring := Vfx.ring_view(i, Color.WHITE)
		if ring.mesh not in made:
			missing.append(i)
		ring.free()
	t.check("all %d rings round the ball are made before the first fight" % Vfx.MAX_RINGS, missing.is_empty(), "missing %s" % [missing])


# What decides how a pool is drawn: its shader, the shape of its mesh and what each piece carries.
static func _pool_looks(top: Node) -> Dictionary:
	var out := {}
	for view: MultiMeshInstance3D in top.find_children("*", "MultiMeshInstance3D", true, false):
		var many := view.multimesh
		var mat := view.material_override as ShaderMaterial
		out[[mat.shader.code.hash(), many.mesh.get_class(), many.use_colors, many.use_custom_data]] = "%s of %s" % [many.mesh.get_class(), view.get_parent().name]
	return out


func _check_stage_extras(warmer: BakeWarm) -> void:
	warmer.queue_stage_extras(0)
	var tags := warmer.extra_queue_tags()
	t.check("title idle only prepares CPU resources and model holds", tags.has("clips_cpu")
		and tags.any(func(tag): return tag.begins_with("glb_hold:"))
		and tags.all(func(tag): return tag.ends_with("_cpu") or tag.begins_with("glb_hold:")))
	for i in 120:
		await process_frame
	t.check("title work finishes before launch", warmer.is_warmed())
	warmer.queue_stage_extras(1, "reactor")
	tags = warmer.extra_queue_tags()
	t.check("the first stage still draws all shared views after title idle",
		tags.has("threat_env") and tags.has("stage_props") and tags.has("wave_holds")
		and tags.has("wave_mats") and tags.has("wave_fx")
		and tags.any(func(tag): return tag.begins_with("w50_prop:")))
	t.check("every weapon's dressed pod is drawn ahead of the park's effects",
		ActiveDefs.ROWS.keys().all(func(id: String): return tags.has("active:" + id)))
	t.check("the dam prepares shared combat views and the reactor without Brindle or swarm",
		tags.has("combat_group:enemy_status") and tags.has("combat_group:fx_horde") and tags.has("combat_group:fx_steam")
		and tags.has("combat_group:fx_effects")
		and tags.has("combat_group:misc_reactor_sheet") and not tags.has("combat_group:brindle_status")
		and not tags.has("combat_group:misc_swarm_pool") and warmer.is_processing() and not warmer.is_warmed())
	warmer.queue_stage_extras(1, "reactor", "brindle")
	tags = warmer.extra_queue_tags()
	t.check("the second reactor stage adds Brindle once", tags.count("combat_group:brindle_status") == 1
		and tags.count("combat_group:misc_reactor_sheet") == 1 and not tags.has("vent"))
	warmer.queue_stage_extras(2, "swarm")
	tags = warmer.extra_queue_tags()
	t.check("the first swarm stage adds its pool without a boss vent",
		tags.count("combat_group:misc_swarm_pool") == 1 and not tags.has("vent"))
	warmer.queue_stage_extras(2, "swarm", "waking")
	tags = warmer.extra_queue_tags()
	t.check("the Waking adds its vent without duplicating the pool or shared combat views",
		tags.count("vent") == 1 and tags.count("combat_group:misc_swarm_pool") == 1
		and tags.count("combat_group:enemy_status") == 1)


# The line where a Warden's fight begins is drawn once behind the cover of a park that shows it, with the shader and the
# vertices of the real one, and its shader outlives that draw.
func _check_ring_line() -> void:
	for case: Array in [[ParkDefs.of(4), 1], [ParkDefs.of(5), 1], [ParkDefs.of(1), 0]]:
		var asked := LiveWarmer.new()
		root.add_child(asked)
		asked.set_process(false)
		for visit in 2:
			asked.queue_row_extras(case[0], ParkDefs.world_of(case[0].stage))
		t.eq("%s makes the ring's line ready so many times" % case[0].map, asked.extra_queue_tags().count("ring_line"), case[1])
		asked.free()
	var beacon := Beacon.new()
	beacon.authored = false
	root.add_child(beacon)
	beacon.setup()
	beacon.place(Vector3.ZERO, 20.0, 45.0)
	var real: MeshInstance3D = beacon.ring_line()
	var warmer := LiveWarmer.new()
	root.add_child(warmer)
	warmer.set_process(false)
	var holder := warmer.mount("ring_line", 10)
	var early: MeshInstance3D = holder.get_child(0)
	t.check("the early line has the shader of the real one", early.material_override.shader == real.material_override.shader and early.is_visible_in_tree())
	t.eq("and its vertices", early.mesh.surface_get_format(0), real.mesh.surface_get_format(0))
	t.eq("and its kind of surface", early.mesh.surface_get_primitive_type(0), real.mesh.surface_get_primitive_type(0))
	var paint: WeakRef = weakref(early.material_override)
	warmer.free()
	beacon.free()
	await process_frame
	t.check("its material outlives the early draw", paint.get_ref() != null)


func _material_by_code(node: Node, code: String) -> ShaderMaterial:
	for child in node.get_children():
		var view := child as GeometryInstance3D
		if view != null and view.material_override is ShaderMaterial:
			var mat: ShaderMaterial = view.material_override
			if mat.shader != null and mat.shader.code == code:
				return mat
	return null


@warning_ignore_start("return_value_discarded", "unsafe_property_access", "unsafe_method_access", "unsafe_cast", "untyped_declaration", "missing_await")
# The loading picture draws the frost cone, its puff and its shards in the very paints and vertex layouts of the fight.
func _check_frost_drawn(field: ElementField, cone: ShaderMaterial, puff: ShaderMaterial) -> void:
	var drawn := {}
	var shard_drawn := false
	var live_shard: StandardMaterial3D = null
	for child in field.get_children():
		if child is MeshInstance3D and child.material_override is StandardMaterial3D and child.mesh.get_faces() == ElementField.build_rime_crystal_mesh().get_faces():
			live_shard = child.material_override
	for view: MeshInstance3D in ElementField.extra_warm_views_part(0):
		var paint := view.material_override
		if paint is ShaderMaterial:
			drawn[(paint as ShaderMaterial).shader] = (view.mesh as ArrayMesh).surface_get_format(0) if view.mesh is ArrayMesh else 0
		elif paint == live_shard:
			shard_drawn = true
		view.free()
	t.check("the loading picture draws the frost cone's own shader, with its layout",
		cone != null and drawn.get(cone.shader, -1) == _format_under(field, cone))
	t.check("the loading picture draws the puff's own shader, with its layout",
		puff != null and drawn.get(puff.shader, -1) == _format_under(field, puff))
	t.check("the loading picture draws the ice shard's own paint", shard_drawn, "live shard found: %s" % (live_shard != null))


func _format_under(node: Node, paint: Material) -> int:
	for child in node.get_children():
		if child is MeshInstance3D and child.material_override == paint and child.mesh is ArrayMesh:
			return (child.mesh as ArrayMesh).surface_get_format(0)
	return -2


# PLANT --plant-shader-copy -> [ElementField warm and live materials share one shader across preview free], [PlayerFx warm rim and live aura/rim/flash share cached shaders], [ShotChips warm and live pools share one preloaded shader], [BlastWeight warm and live pools share one preloaded shader]
func _check_shader_reuse() -> void:
	var copy_plant := T.plant_active("--plant-shader-copy")

	# ElementField: warm bolt/wave views and live fight materials share Shader objects & RIDs even after preview views free.
	ElementField.reset_for_tests()
	var ef_bolt_views := ElementField.extra_warm_views_part(1)
	var ef_wave_views := ElementField.extra_warm_views_part(2)
	var warm_bolt_mat := (ef_bolt_views[0] as MeshInstance3D).material_override as ShaderMaterial
	var warm_wave_mat := (ef_wave_views[0] as MeshInstance3D).material_override as ShaderMaterial
	var warm_bolt_ref: WeakRef = weakref(warm_bolt_mat.shader)
	var warm_wave_ref: WeakRef = weakref(warm_wave_mat.shader)
	var warm_bolt_rid := warm_bolt_mat.shader.get_rid()
	var warm_wave_rid := warm_wave_mat.shader.get_rid()
	for v in ef_bolt_views:
		v.free()
	for v in ef_wave_views:
		v.free()
	var ef_a := ElementField.new()
	var ef_b := ElementField.new()
	root.add_child(ef_a)
	root.add_child(ef_b)
	for ef in [ef_a, ef_b]:
		ef.setup(null)
		ef.register_material("water", func(_p: Vector3) -> Dictionary: return {"surface_y": 0.0})
		ef.puff(Vector3.ZERO)
		ef.zap_line(Vector3.ZERO, Vector3(0.0, 0.0, 5.0))
		ef.flash_ring(Vector3.ZERO, 3.0, Color.WHITE, "arc")
		ef.frost_patch(Vector3(0.0, 0.0, 10.0), 3.0)
		ef.detonate_crossed_slabs(Vector3(0.0, 0.0, 5.0), Vector3(0.0, 0.0, 15.0), Vector3.FORWARD, Vector3(100.0, 0.0, 100.0), 1.0)
	var bolt_a := _material_by_code(ef_a, ElementField.BOLT_SHADER)
	var bolt_b := _material_by_code(ef_b, ElementField.BOLT_SHADER)
	var wave_a := _material_by_code(ef_a, ElementField.WAVE_SHADER)
	var wave_b := _material_by_code(ef_b, ElementField.WAVE_SHADER)
	var puff_a := _material_by_code(ef_a, ElementField.PUFF_SHADER)
	var puff_b := _material_by_code(ef_b, ElementField.PUFF_SHADER)
	var cone_a := _material_by_code(ef_a, ElementField.CONE_SHADER)
	var cone_b := _material_by_code(ef_b, ElementField.CONE_SHADER)
	if copy_plant and bolt_a != null:
		var copied_bolt := Shader.new()
		copied_bolt.code = ElementField.BOLT_SHADER
		bolt_a.shader = copied_bolt
	var ef_ok: bool = (
		bolt_a != null and bolt_b != null and wave_a != null and wave_b != null
		and puff_a != null and puff_b != null and cone_a != null and cone_b != null
		and warm_bolt_ref.get_ref() == bolt_a.shader
		and warm_wave_ref.get_ref() == wave_a.shader
		and warm_bolt_rid.is_valid() and bolt_a.shader.get_rid() == warm_bolt_rid
		and warm_wave_rid.is_valid() and wave_a.shader.get_rid() == warm_wave_rid
		and bolt_a != bolt_b and bolt_a.shader == bolt_b.shader
		and wave_a != wave_b and wave_a.shader == wave_b.shader
		and puff_a != puff_b and puff_a.shader == puff_b.shader
		and cone_a != cone_b and cone_a.shader == cone_b.shader
	)
	t.check("ElementField warm and live materials share one shader across preview free", ef_ok)
	_check_frost_drawn(ef_a, cone_a, puff_a)
	var ef_bolt_before_reset: Shader = bolt_a.shader if bolt_a != null else null
	ef_a.free()
	ef_b.free()
	ElementField.reset_for_tests()
	var ef_after_reset := ElementField.extra_warm_views_part(1)
	var ef_bolt_after_reset := ((ef_after_reset[0] as MeshInstance3D).material_override as ShaderMaterial).shader
	for v in ef_after_reset:
		v.free()
	t.check("ElementField.reset_for_tests clears cached fx shaders",
		ef_bolt_before_reset != null and ef_bolt_after_reset != ef_bolt_before_reset)
	ElementField.reset_for_tests()

	# PlayerFx: warm OverdriveRim survives preview free and live aura/rim/rivet-fire share cached shaders across builds.
	PlayerFx.reset_for_tests()
	var pfx_warm := PlayerFx.warm_views_part(1)
	var warm_rim_mat: ShaderMaterial = null
	for v in pfx_warm:
		if v is MeshInstance3D and v.material_override is ShaderMaterial:
			warm_rim_mat = v.material_override as ShaderMaterial
	var warm_rim_ref: WeakRef = weakref(warm_rim_mat.shader)
	var warm_rim_rid := warm_rim_mat.shader.get_rid()
	var warm_rim_code := warm_rim_mat.shader.code
	for v in pfx_warm:
		v.free()
	var pfx_events := GameEvents.new()
	var pfx_player := Node3D.new()
	var pfx_holder_a := Node3D.new()
	var pfx_holder_b := Node3D.new()
	root.add_child(pfx_events)
	root.add_child(pfx_player)
	root.add_child(pfx_holder_a)
	root.add_child(pfx_holder_b)
	var pfx_ctx_a := FakeFxCtx.new()
	pfx_ctx_a.events = pfx_events
	pfx_ctx_a.player = pfx_player
	pfx_ctx_a.root = pfx_holder_a
	var pfx_ctx_b := FakeFxCtx.new()
	pfx_ctx_b.events = pfx_events
	pfx_ctx_b.player = pfx_player
	pfx_ctx_b.root = pfx_holder_b
	var pfx_a := PlayerFx.new()
	var pfx_b := PlayerFx.new()
	root.add_child(pfx_a)
	root.add_child(pfx_b)
	pfx_a.setup(pfx_ctx_a)
	pfx_b.setup(pfx_ctx_b)
	pfx_a.set_process(false)
	pfx_b.set_process(false)
	var aura_mat_a := (pfx_a.root.get_node("MightAura") as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0) as ShaderMaterial
	var aura_mat_b := (pfx_b.root.get_node("MightAura") as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0) as ShaderMaterial
	var rim_mat_a := (pfx_a.root.get_node("OverdriveRim") as MeshInstance3D).material_override as ShaderMaterial
	var rim_mat_b := (pfx_b.root.get_node("OverdriveRim") as MeshInstance3D).material_override as ShaderMaterial
	var flash_mat_a := (pfx_a.root.get_node("MuzzleFlashes") as MultiMeshInstance3D).material_override as ShaderMaterial
	var flash_mat_b := (pfx_b.root.get_node("MuzzleFlashes") as MultiMeshInstance3D).material_override as ShaderMaterial
	if copy_plant:
		var copied_rim := Shader.new()
		copied_rim.code = warm_rim_code
		rim_mat_a.shader = copied_rim
	var pfx_ok: bool = (
		warm_rim_ref.get_ref() == rim_mat_a.shader
		and warm_rim_rid.is_valid() and rim_mat_a.shader.get_rid() == warm_rim_rid
		and rim_mat_a != rim_mat_b and rim_mat_a.shader == rim_mat_b.shader
		and aura_mat_a != aura_mat_b and aura_mat_a.shader == aura_mat_b.shader
		and aura_mat_a.shader.get_rid() == aura_mat_b.shader.get_rid()
		and flash_mat_a != flash_mat_b and flash_mat_a.shader == flash_mat_b.shader
		and flash_mat_a.shader.get_rid() == flash_mat_b.shader.get_rid()
	)
	t.check("PlayerFx warm rim and live aura/rim/flash share cached shaders", pfx_ok)
	var pfx_rim_before_reset: Shader = rim_mat_b.shader
	pfx_a.free()
	pfx_b.free()
	pfx_holder_a.free()
	pfx_holder_b.free()
	pfx_player.free()
	pfx_events.free()
	PlayerFx.reset_for_tests()
	var pfx_after_reset := PlayerFx.warm_views_part(1)
	var pfx_rim_after_reset: Shader = null
	for v in pfx_after_reset:
		if v is MeshInstance3D and v.material_override is ShaderMaterial:
			pfx_rim_after_reset = (v.material_override as ShaderMaterial).shader
		v.free()
	t.check("PlayerFx.reset_for_tests clears cached shaders",
		pfx_rim_after_reset != null and pfx_rim_after_reset != pfx_rim_before_reset)
	PlayerFx.reset_for_tests()

	# ShotChips: warm_views and live hard/soft pools all share 1 preloaded Shader RID.
	var sc_tmp := ShotChips.new()
	var sc_warm := sc_tmp.warm_views()
	sc_tmp.free()
	var sc_live := ShotChips.new()
	root.add_child(sc_live)
	sc_live.build()
	var sc_rids := {}
	var sc_mats: Array[ShaderMaterial] = []
	for v in sc_warm:
		sc_mats.append(v.material_override as ShaderMaterial)
	for child in sc_live.get_children():
		sc_mats.append(child.material_override as ShaderMaterial)
	if copy_plant:
		var copied_sc := Shader.new()
		copied_sc.code = ShotChips.SHADER.code
		sc_mats[0].shader = copied_sc
	for mat in sc_mats:
		if mat != null and mat.shader != null and mat.shader.get_rid().is_valid():
			sc_rids[mat.shader.get_rid().get_id()] = mat.shader
	var sc_ok := (
		sc_mats.size() == 4
		and sc_rids.size() == 1
		and sc_mats.all(func(m: ShaderMaterial) -> bool: return m.shader == ShotChips.SHADER)
		and sc_mats[0] != sc_mats[2] and sc_mats[2] != sc_mats[3]
	)
	t.check("ShotChips warm and live pools share one preloaded shader", sc_ok, "%d unique RIDs across %d materials" % [sc_rids.size(), sc_mats.size()])
	for v in sc_warm:
		v.free()
	sc_live.free()

	# BlastWeight: warm_views and live puff/scorch pools all share 1 preloaded Shader RID.
	var bw_tmp := BlastWeight.new()
	var bw_warm := bw_tmp.warm_views()
	bw_tmp.free()
	var bw_live := BlastWeight.new()
	root.add_child(bw_live)
	bw_live.build()
	var bw_rids := {}
	var bw_mats: Array[ShaderMaterial] = []
	for v in bw_warm:
		bw_mats.append(v.material_override as ShaderMaterial)
	for child in bw_live.get_children():
		bw_mats.append(child.material_override as ShaderMaterial)
	if copy_plant:
		var copied_bw := Shader.new()
		copied_bw.code = BlastWeight.SHADER.code
		bw_mats[0].shader = copied_bw
	for mat in bw_mats:
		if mat != null and mat.shader != null and mat.shader.get_rid().is_valid():
			bw_rids[mat.shader.get_rid().get_id()] = mat.shader
	var bw_ok := (
		bw_mats.size() == 4
		and bw_rids.size() == 1
		and bw_mats.all(func(m: ShaderMaterial) -> bool: return m.shader == BlastWeight.SHADER)
		and bw_mats[0] != bw_mats[2] and bw_mats[2] != bw_mats[3]
	)
	t.check("BlastWeight warm and live pools share one preloaded shader", bw_ok, "%d unique RIDs across %d materials" % [bw_rids.size(), bw_mats.size()])
	for v in bw_warm:
		v.free()
	bw_live.free()
@warning_ignore_restore("return_value_discarded", "unsafe_property_access", "unsafe_method_access", "unsafe_cast", "untyped_declaration", "missing_await")


func _event_enemies(ctx: Context, warmer: BakeWarm) -> void:
	ctx.stages = ParkDefs
	ctx.terrain = Terrain.new(ParkDefs)
	var drawn := {}
	var seen := {}
	for stage in range(1, ParkDefs.COUNT + 1):
		var expected := ParkMachines.kinds(ParkDefs.of(stage), ParkDefs)
		for event in ctx.terrain.map_for(stage).park.event_rows:
			if event.effect.has("miniboss") and event.effect.miniboss not in expected:
				expected.append(event.effect.miniboss)
		ctx.events.stage_entered.emit(stage, false)
		for frame in 200:
			await process_frame
			for view in warmer.find_children("*", "Node3D", true, false):
				if not view.has_meta("spawn_warm") or view.get_child_count() == 0:
					continue
				var body := view.get_child(0)
				var id := body.get_instance_id()
				if not body is CharacterBody3D or seen.has(id):
					continue
				seen[id] = true
				var kind := String(view.get_meta("kind"))
				drawn[kind] = drawn.get(kind, 0) + 1
			if warmer.is_warmed():
				break
		var ready := not expected.is_empty() and warmer.is_warmed()
		for kind in expected:
			ready = ready and drawn.get(kind, 0) == 1
		t.check("stage %d prepares its roster and event enemies once before the event" % stage,
			ready, "%s needed from %s" % [expected, drawn.keys()])
	ctx.terrain = null


# The pieces of the break-up (EnemyMotion.scatter) in the warm spawn standing under the node now.
func _debris_pieces(node: Node) -> int:
	for child in node.get_children():
		if child.has_meta("spawn_warm") and not child.is_queued_for_deletion():
			for part in child.get_children():
				if part.get_script() == EnemyMotion:
					return part.get_child_count()
	return 0


# The warm spawns standing under the node now (spawn_warm_test checks what they draw).
func _spawn_warms(node: Node) -> int:
	return node.get_children().filter(func(child): return child.has_meta("spawn_warm") and not child.is_queued_for_deletion()).size()
