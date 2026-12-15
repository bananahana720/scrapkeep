extends SceneTree

# Micro-benchmark for global SceneTree.node_added / node_removed listener cost per added node.
# Replays the exact 2,670-node composition observed on Stage 1 entry (baseline_probe.tsv)
# inside a live Game tree, reports connected global listeners, and measures add/free cost.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")

const BATCHES := 5
const STAGE1_NODES := 2670


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var want_rivet := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--pilot=rivet":
			want_rivet = true
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	if want_rivet:
		var rivet_def: Resource = ClassDef.by_id("runner_gunner")
		game.run.class_def = rivet_def
		game.player.fit_class(rivet_def)
		game.events.stage_entered.emit(1, false)
	for _i in 8:
		await physics_frame
	await process_frame

	var added_conns := _describe_conns(node_added)
	var removed_conns := _describe_conns(node_removed)
	print("PILOT=%s" % (game.player.class_def.id if game.player.class_def != null else "unknown"))
	print("GLOBAL_NODE_ADDED_COUNT=%d" % added_conns.size())
	for c in added_conns:
		print("  node_added: %s" % c)
	print("GLOBAL_NODE_REMOVED_COUNT=%d" % removed_conns.size())
	for c in removed_conns:
		print("  node_removed: %s" % c)

	var add_ms: Array[float] = []
	var free_ms: Array[float] = []
	for b in BATCHES:
		var batch := _build_stage1_batch()
		var host := Node3D.new()
		host.name = "ProbeBatch_%d" % b
		game.add_child(host)
		var t0 := Time.get_ticks_usec()
		for n in batch:
			host.add_child(n)
		var t1 := Time.get_ticks_usec()
		add_ms.append(float(t1 - t0) / 1000.0)
		var t2 := Time.get_ticks_usec()
		host.free()
		var t3 := Time.get_ticks_usec()
		free_ms.append(float(t3 - t2) / 1000.0)
		await process_frame

	add_ms.sort()
	free_ms.sort()
	var med_add := add_ms[add_ms.size() / 2]
	var med_free := free_ms[free_ms.size() / 2]
	print("ADD_2670_MS median=%.3f range=[%.3f..%.3f] us_per_node=%.3f" % [
		med_add, add_ms[0], add_ms[-1], med_add * 1000.0 / float(STAGE1_NODES)])
	print("FREE_2670_MS median=%.3f range=[%.3f..%.3f] us_per_node=%.3f" % [
		med_free, free_ms[0], free_ms[-1], med_free * 1000.0 / float(STAGE1_NODES)])

	game.free()
	await process_frame
	quit(0)


func _build_stage1_batch() -> Array[Node]:
	var nodes: Array[Node] = []
	nodes.resize(STAGE1_NODES)
	var idx := 0
	for _i in 1030:
		nodes[idx] = MeshInstance3D.new()
		idx += 1
	for _i in 673:
		nodes[idx] = Node3D.new()
		idx += 1
	for _i in 89:
		nodes[idx] = CollisionShape3D.new()
		idx += 1
	for _i in 77:
		nodes[idx] = MultiMeshInstance3D.new()
		idx += 1
	for _i in 64:
		nodes[idx] = StaticBody3D.new()
		idx += 1
	for _i in 64:
		nodes[idx] = Node2D.new()
		idx += 1
	while idx < STAGE1_NODES:
		nodes[idx] = Node.new()
		idx += 1
	return nodes


func _describe_conns(sig: Signal) -> Array[String]:
	var out: Array[String] = []
	for conn in sig.get_connections():
		var cb: Callable = conn["callable"]
		var obj = cb.get_object()
		var who := "<null>"
		if obj != null:
			var sc = obj.get_script()
			who = (sc as Script).resource_path if sc is Script else obj.get_class()
		out.append("%s::%s" % [who, cb.get_method()])
	out.sort()
	return out
