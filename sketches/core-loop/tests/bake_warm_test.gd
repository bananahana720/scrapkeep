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
	var acc := Accretion.new()
	acc.setup()
	holder.add_child(acc)
	acc.show_build(4.0, ["load_dividend"], [])
	var piece := acc.get_node("Part_load_dividend")
	var shape := piece.get_node(Accretion.SHAPE_NODE) as MeshInstance3D
	t.check("a rare part wears its own shape in worn paint, on a diamond foot", shape.mesh == PartShapes.own_mesh("load_dividend")
		and shape.get_active_material(0) == WornPaint.on_ball() and piece.has_node("Foot_diamond"))
	BakeWarm.reset_for_tests()
	holder.queue_free()
	events.queue_free()
	await process_frame
	quit(t.verdict())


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
	_check_charge(warmer.mount("combat_group", 10, "fx_effects"))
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
		if child is GeometryInstance3D and child.material_override is ShaderMaterial and child.material_override.shader == ParkProps.WEATHERING:
			single = single or child is MeshInstance3D
			if child is MultiMeshInstance3D:
				var mesh: Mesh = child.multimesh.mesh
				batch = batch or (mesh.resource_path.contains(".glb") and ParkProps.colour_errors(mesh, "warm prop", child).is_empty())
	t.check("stage entry submits weathering for both single and instanced props", single and batch)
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
