extends SceneTree

# Rule (perf lane F): after a world 1 stage entry, bake_warm.gd readies each world 1 kit's shared
# meshes one kit a frame, so a kind's first spawn finds BakeLook.tangent_safe's copy already made
# instead of rebuilding tangents mid-fight. The copies are the ones dress uses later, and a bot run
# that builds stages whole warms nothing. Fixture: the warm node on a bare event bus; it runs under
# the headless (dummy) renderer like every test here.

const T := preload("res://tests/support/t.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Context := preload("res://src/core/context.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")

# The dam's and the flume's own packs and elite on a bare table: stage 3 is the flume, entered
# after the dam, so only the kinds the dam cannot send are new to it.
const TABLE := {"DEFS": [
	{"stage": 1, "world": 1, "map": "park_test", "packs": ParkDefs.PACKS_DAM, "elite": ParkDefs.ELITE_SPILLWAY},
	{"stage": 2, "world": 2, "map": "park_test", "packs": [], "elite": {}},
	{"stage": 3, "world": 1, "map": "park_test", "packs": ParkDefs.PACKS_FLUME, "elite": ParkDefs.ELITE_SPILLWAY},
]}

var t := T.new("bake_warm_test")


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
	t.check("a world 2 entry queues world 2's kits and none of world 1's exclusives",
		initial_w2.size() == w2_kits.size() and w1_only.all(func(p): return not initial_w2.has(load(p))),
		"%d of %d" % [initial_w2.size(), w2_kits.size()])
	BakeWarm.reset_for_tests()
	node.queue_free()
	await process_frame
	node = null
	BakeWarm.hook(ctx)
	node = holder.get_node("BakeWarm")
	events.stage_entered.emit(1, false)
	var kits: Array = BakeWarm.WORLD_KITS[1]
	# What stage 1 can send: its packs' kinds and its elite's, the plated brute among them.
	var sent: Array = Director.kinds_sent(TABLE.DEFS[0], TABLE)
	t.check("the dam's stand list is its packs and its elite", sent.size() == 8 and sent.has("plated_brute") and node._to_stand == sent, str(node._to_stand))
	t.check("a world 1 entry queues every world 1 kit once", node._queue.size() == kits.size(), "%d of %d" % [node._queue.size(), kits.size()])
	events.stage_entered.emit(1, true)
	t.check("a retry queues no kit twice", node._queue.size() == kits.size())
	var sizes := []
	var spawns := []
	# What each drawn frame held: process_frame comes before any node's _process, so the tree read
	# here is the one the frame before was drawn with. -1 with no warm spawn standing, else the
	# debris boxes in it.
	var boxes := []
	var pieces := []
	while (not node._queue.is_empty() or _spawn_warms(node) > 0) and sizes.size() < 200:
		await process_frame
		sizes.append(node._queue.size())
		spawns.append(_spawn_warms(node))
		boxes.append(_debris_boxes(node))
		pieces.append(_debris_pieces(node))
	t.check("the kinds stage 1 can send each stand out of sight for two drawn frames, one at a time, and leave",
		spawns.count(1) == sent.size() * 2 and spawns.max() == 1 and _spawn_warms(node) == 0, str(spawns))
	# The renderer only learns of a node that is in the tree when a frame is drawn, so the debris
	# boxes death_warm adds must be there for one: each kind's first frame is its body alone, its
	# second has the boxes. Freed in the call that added them, they were never drawn (the dam's
	# first deaths on the 4080, 10 November 2026).
	var bodies := 0
	var twinned := 0
	for i in boxes.size():
		if boxes[i] == 0 and i + 1 < boxes.size() and boxes[i + 1] > 0:
			bodies += 1
		if boxes[i] > 0:
			twinned += 1
	var expected_twinned := sent.size() - (1 if EnemyModelKit.single_pass_outline_enabled and sent.has("chaser") else 0)
	t.check("each kind's debris boxes stand through a drawn frame, the frame after its body alone",
		bodies == expected_twinned and twinned == expected_twinned, "%s (expected_twinned=%d)" % [boxes, expected_twinned])
	var thrown := true
	var scattered := 0
	for i in boxes.size():
		if pieces[i] >= EnemyMotion.PARTS_MIN:
			scattered += 1
		if boxes[i] > 0 and pieces[i] < EnemyMotion.PARTS_MIN:
			thrown = false
	t.check("with them stands the body's break-up, built as a death builds it", thrown and scattered == sent.size(), str(pieces))
	var steady := true
	for i in range(1, sizes.size()):
		steady = steady and sizes[i - 1] - sizes[i] <= 1
	t.check("one kit a frame at most, until all are warm", steady and sizes.size() >= kits.size() and node._queue.is_empty(), "%d frames for %d kits" % [sizes.size(), kits.size()])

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
	# the warm's standing in it (dress_material_test counted the debris boxes, 10 November 2026).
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
		queued_rigs == expected_w2_rigs and queued_kits == expected_w2_kits,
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

	holder.queue_free()
	events.queue_free()
	await process_frame
	quit(t.verdict())


# The debris boxes (death_warm's) in the warm spawn standing under the node now, -1 with none standing.
func _debris_boxes(node: Node) -> int:
	for child in node.get_children():
		if child.has_meta("spawn_warm") and not child.is_queued_for_deletion():
			return child.get_children().filter(func(view): return view is MeshInstance3D and view.mesh is BoxMesh and view.get_parent() == child).size()
	return -1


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
