# old map: only the default; the target file names the park it plays
extends "res://tools/gpu_baseline.gd"
# Keeps the time of every script in every step and picture, so that a slow one can be named.
#   -- FOLDER/target.json      as tools/gpu_baseline.gd, and there:
#   "split": true              needed for the times by script (adds a little to each)
#   "band": true               a drawn run plays its music like a game with a sound device, also under --audio-driver Dummy

class Tail:
	extends Node
	# Runs after every other script, in a step and in a picture.
	var bench

	func _physics_process(_delta: float) -> void:
		bench.steps_end = Time.get_ticks_usec()
		bench.steps_us += bench.steps_end - bench.step_begun
		bench.close_step()

	func _process(_delta: float) -> void:
		bench.scripts_end = Time.get_ticks_usec()
		bench.scripts_us = bench.scripts_end - bench.scripts_begun
		bench.pic_books.append(bench.now_book)
		bench.now_book = {}


class Split:
	extends Node
	# Calls every script in the order of the engine and keeps the time of each.
	var step := true
	var nodes: Array = []
	var stale := true
	var spent := {}
	var calls := {}
	var on := false
	var bench

	func _ready() -> void:
		get_tree().node_added.connect(func(_n): stale = true)

	func _priority(node: Node) -> int:
		return node.process_physics_priority if step else node.process_priority

	func _runs(node: Node) -> bool:
		return node.is_physics_processing() if step else node.is_processing()

	func _halt(node: Node) -> void:
		if step:
			node.set_physics_process(false)
		else:
			node.set_process(false)

	func _collect(node: Node, into: Array) -> void:
		if node != self and not node is Tail and node.get_script() != null and node.has_method("_physics_process" if step else "_process"):
			into.append(node)
		for child in node.get_children(true):
			_collect(child, into)

	func run(delta: float) -> void:
		if not on:
			return
		if stale:
			stale = false
			var found: Array = []
			_collect(get_tree().root, found)
			var order := {}
			for i in found.size():
				order[found[i]] = i
			found.sort_custom(func(a, b): return order[a] < order[b] if _priority(a) == _priority(b) else _priority(a) < _priority(b))
			nodes = found
		for node in nodes:
			if not is_instance_valid(node) or not node.is_inside_tree():
				continue
			if _runs(node):
				node.set_meta("split_runs_%s" % step, true)
				_halt(node)
			if not node.get_meta("split_runs_%s" % step, false) or not node.can_process():
				continue
			var script: String = node.get_script().resource_path
			var from := Time.get_ticks_usec()
			if step:
				node.set_physics_process(true)
				from = Time.get_ticks_usec()
				node._physics_process(delta)
			else:
				node.set_process(true)
				from = Time.get_ticks_usec()
				node._process(delta)
			var us := Time.get_ticks_usec() - from
			if is_instance_valid(node):
				node.set_meta("split_runs_%s" % step, _runs(node))
				if _runs(node):
					_halt(node)
			spent[script] = int(spent.get(script, 0)) + us
			if on:
				var now: Dictionary = bench.now_book
				now[script] = int(now.get(script, 0)) + us
			calls[script] = int(calls.get(script, 0)) + 1

	func _physics_process(delta: float) -> void:
		if step:
			run(delta)

	func _process(delta: float) -> void:
		if not step:
			run(delta)


var steps_us := 0
var now_book := {}
var step_books: Array = []
var pic_books: Array = []
var music := {}
var seen_struck := 0
var seen_fallen := 0
var seen_added := 0
var steps_end := 0
var step_begun := 0
var engine_us := 0
var in_step := false
var scripts_us := 0
var scripts_begun := 0
var scripts_end := 0
var pre_draw := 0
var added := 0
var removed := 0
var splits: Array = []
var books: Array = []


func _setup() -> void:
	var tail := Tail.new()
	tail.bench = self
	tail.process_mode = Node.PROCESS_MODE_ALWAYS
	tail.process_physics_priority = 1000000
	tail.process_priority = 1000000
	root.add_child(tail)
	if spec.get("split", false):
		for step: bool in [true, false]:
			var split := Split.new()
			split.step = step
			split.bench = self
			split.process_mode = Node.PROCESS_MODE_ALWAYS
			split.process_physics_priority = -1000000
			split.process_priority = -1000000
			root.add_child(split)
			splits.append(split)
			books.append({"us": split.spent, "calls": split.calls})
	RenderingServer.frame_pre_draw.connect(func(): pre_draw = Time.get_ticks_usec())
	node_added.connect(func(_n): added += 1)
	node_removed.connect(func(_n): removed += 1)
	await super()


# Which music the run really played, read a second into the fight and every second after.
func _note_music() -> void:
	var sound = game.audio()
	music = {"driver": AudioServer.get_driver_name(), "live": sound.live_output, "band_on_disk": sound.ace_verified(),
		"band_on_its_players": sound.ace != null and sound.ace.native_mode, "synth_silent": sound.engine.band_muted}


func close_step() -> void:
	if step_books.size() % 90 == 89:
		_note_music()
	step_books.append({"us": steps_end - step_begun, "tick": Engine.get_physics_frames(), "by": now_book, "struck": struck - seen_struck,
		"fallen": fallen - seen_fallen, "added": added - seen_added, "enemies": get_node_count_in_group("enemy"), "pic": frames.size()})
	seen_struck = struck
	seen_fallen = fallen
	seen_added = added
	now_book = {}


func _begin_combat_sample() -> void:
	super()
	step_books.clear()
	pic_books.clear()
	now_book = {}
	for split in splits:
		split.on = true
	if DisplayServer.get_name() == "headless":
		first = Time.get_ticks_usec()
		last = first
		process_frame.connect(func(): _row.call_deferred())
	else:
		first = Time.get_ticks_usec()


func _physics_process(delta: float) -> bool:
	var now := Time.get_ticks_usec()
	if in_step:
		engine_us += now - steps_end
	in_step = true
	step_begun = now
	return super(delta)


func _process(_delta: float) -> bool:
	if spec.get("band", false) and game != null and game.audio() != null and not game.audio().live_output:
		game.audio().live_output = true
	var now := Time.get_ticks_usec()
	if in_step:
		engine_us += now - steps_end
	in_step = false
	scripts_begun = now
	return false


func _row() -> void:
	var now := Time.get_ticks_usec()
	frames.append({"frametime_ms": (now - last) / 1000.0, "physics_ms": physics_usec / 1000.0, "physics_ticks": physics_ticks,
		"machines": get_node_count_in_group("enemy"), "bolts": game.combat.live_projectiles(), "fallen": fallen, "struck": struck})
	last = now
	physics_usec = 0
	physics_ticks = 0
	_more()


func _more() -> void:
	frames[-1].merge({"step_scripts_ms": steps_us / 1000.0, "step_engine_ms": engine_us / 1000.0, "process_ms": scripts_us / 1000.0,
		"sync_ms": (pre_draw - scripts_end) / 1000.0, "draw_ms": (Time.get_ticks_usec() - pre_draw) / 1000.0,
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), "memory": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"nodes_added": added, "nodes_removed": removed,
		"pipelines": int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))})
	steps_us = 0
	engine_us = 0
	added = 0
	removed = 0


func _sample() -> void:
	for slot in slots:
		if not is_instance_valid(slot.node):
			slot.node = null
	var had := frames.size()
	super()
	if frames.size() > had:
		_more()
	elif frames.is_empty():
		steps_us = 0
		engine_us = 0
		added = 0
		removed = 0


func _finalize() -> void:
	if frames.is_empty():
		return
	var parts := {}
	for i in books.size():
		parts[["step", "picture"][i]] = books[i]
	var file := FileAccess.open(output.get_base_dir().path_join("rows.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"music": music, "rows": frames, "split": parts, "steps": step_books, "pics": pic_books, "workload": {"shots": shots, "peak_bolts": peak_bolts, "fallen": fallen, "struck": struck}}))
	file.close()
