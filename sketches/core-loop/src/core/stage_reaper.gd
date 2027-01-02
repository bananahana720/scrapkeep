extends RefCounted

const PictureLayers := preload("res://src/core/picture_layers.gd")

const HOLDER_NAME := "FreedStageContent"
const DEFAULT_BUDGET_USEC := 1200
const BUDGET_FRAME_META := "_stage_reap_frame"
const BUDGET_SPENT_META := "_stage_reap_spent"


class Runner extends Node:
	var budget_usec := DEFAULT_BUDGET_USEC
	var skip_frame := -1
	var orphans: Array[Node] = []

	static func _clear_mesh_overrides(node: Node) -> void:
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			mi.material_override = null
			for s in mi.get_surface_override_material_count():
				mi.set_surface_override_material(s, null)

	func _process(_delta: float) -> void:
		if orphans.is_empty():
			set_process(false)
			queue_free()
			return
		var frame_id := Engine.get_process_frames()
		if frame_id <= skip_frame:
			return
		var tree := get_tree()
		var spent := 0
		if tree != null:
			if int(tree.get_meta(BUDGET_FRAME_META, -1)) == frame_id:
				spent = int(tree.get_meta(BUDGET_SPENT_META, 0))
			else:
				tree.set_meta(BUDGET_FRAME_META, frame_id)
				tree.set_meta(BUDGET_SPENT_META, 0)
		if spent >= budget_usec:
			return
		var started := Time.get_ticks_usec()
		var deadline := started + (budget_usec - spent)
		while not orphans.is_empty() and Time.get_ticks_usec() < deadline:
			# Untyped: a typed variable cannot take a node that somebody else has freed.
			var top = orphans.back()
			if not is_instance_valid(top):
				orphans.pop_back()
				continue
			var node: Node = top
			while node.get_child_count() > 0:
				node = node.get_child(node.get_child_count() - 1)
			if node == top:
				orphans.pop_back()
			else:
				var p := node.get_parent()
				if p != null:
					p.remove_child(node)
			_clear_mesh_overrides(node)
			node.free()
		if tree != null:
			tree.set_meta(BUDGET_SPENT_META, spent + (Time.get_ticks_usec() - started))
		if orphans.is_empty():
			set_process(false)
			queue_free()

	func flush_all() -> void:
		while not orphans.is_empty():
			var node = orphans.pop_back()
			if is_instance_valid(node):
				for child in node.find_children("*", "MeshInstance3D", true, false):
					_clear_mesh_overrides(child)
				_clear_mesh_overrides(node)
				node.free()

	func _exit_tree() -> void:
		flush_all()


# Runs `leave`, which hides `root` or takes it out of the tree, so that every lamp lets go of all its meshes.
# quirk: Godot 4.7 cannot take a mesh on no layer off the lamps that lit it, and reports "indexing did not unpair
# geometries from light" when such a lamp goes. So those meshes are on a layer again for as long as `leave` takes.
static func let_go_of_lamps(root: Node, leave: Callable) -> void:
	var views := root.find_children("*", "GeometryInstance3D", true, false)
	views.append(root)
	var bare := views.filter(func(view: Node) -> bool: return view is GeometryInstance3D and view.layers == 0)
	for view: GeometryInstance3D in bare:
		PictureLayers.put(view, 1)
	leave.call()
	for view: GeometryInstance3D in bare:
		PictureLayers.put(view, 0)


static func take(host: Node, nodes: Array, budget_usec := DEFAULT_BUDGET_USEC) -> void:
	var live: Array[Node] = []
	for item in nodes:
		if item is Node and is_instance_valid(item) and not (item as Node).is_queued_for_deletion():
			live.append(item as Node)
	if live.is_empty():
		return
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		for node in live:
			node.queue_free()
		return
	var runner := _ensure_runner(host, budget_usec)
	for node in live:
		if node == runner:
			continue
		var parent := node.get_parent()
		if parent != null:
			let_go_of_lamps(node, parent.remove_child.bind(node))
		runner.orphans.append(node)


static func any_reaping(root: Node) -> bool:
	if root == null or not is_instance_valid(root):
		return false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Runner and not n.is_queued_for_deletion() and not (n as Runner).orphans.is_empty():
			return true
		for child in n.get_children():
			stack.append(child)
	return false


static func flush(host: Node) -> void:
	if host == null or not is_instance_valid(host):
		return
	var runner := host.get_node_or_null(HOLDER_NAME) as Runner
	if runner != null and is_instance_valid(runner):
		runner.flush_all()
		if runner.get_parent() == host:
			host.remove_child(runner)
		runner.free()


static func _ensure_runner(host: Node, budget_usec: int) -> Runner:
	var runner := host.get_node_or_null(HOLDER_NAME) as Runner
	if runner == null or runner.is_queued_for_deletion():
		if runner != null:
			runner.name = "FreedStageContentDone"
		runner = Runner.new()
		runner.name = HOLDER_NAME
		runner.process_mode = Node.PROCESS_MODE_ALWAYS
		host.add_child(runner)
	runner.budget_usec = maxi(runner.budget_usec, budget_usec)
	runner.skip_frame = Engine.get_process_frames() + 1
	runner.set_process(true)
	return runner
