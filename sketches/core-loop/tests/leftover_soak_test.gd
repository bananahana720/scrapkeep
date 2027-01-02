# smoke: bots fixed-fps=60 timeout=1800s
extends SceneTree

# Several short runs through every park and arena in one process. After each run the game goes
# back to the title and everything alive is counted: objects, nodes, resources, the nodes of each
# script, the signals held on the game's own nodes, the entries in their lists and in every static
# list of src. The first runs may fill caches. A number that still rises after them is a leftover.
#
#   -- --runs=5 --frames=15 --crowd=30
#
# PLANT --plant-leftover -> [nodes stop rising after 2 runs]
# PLANT --plant-loose -> [orphans stop rising after 2 runs]
const Game := preload("res://src/game.gd")
const InPieces := preload("res://src/core/in_pieces.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")

const WARM_RUNS := 2
const SRC := "res://src"
const DEEP := 3
const SCENERY_TICKS := 1800
const PLANT_LEFTOVER_NODES := 64
const CROWD_KINDS := ["chaser", "chaser", "lobber", "hooker", "plated_brute"]

var t := T.new("leftover_soak_test")
var game
var runs := 5
var frames := 15
var crowd := 30
var _statics := {}
var _census: Array[Dictionary] = []
var _planted: Array[Node] = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--runs="):
			runs = int(arg.trim_prefix("--runs="))
		elif arg.begins_with("--frames="):
			frames = int(arg.trim_prefix("--frames="))
		elif arg.begins_with("--crowd="):
			crowd = int(arg.trim_prefix("--crowd="))
	_run.call_deferred()


func _step(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	_read_static_names(SRC)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	var game_obj: Object = game
	var run_obj: Object = game_obj.get("run")
	run_obj.set("run_seed_override", 1)
	game.player.source = Intent.Scripted.new()
	await _step(10)
	for i in runs:
		await _play(i)
		game.flow.show_title()
		await _step(90)
		await _scenery_stands()
		if T.plant_active("--plant-leftover"):
			for _n: int in PLANT_LEFTOVER_NODES:
				game.add_child(Node.new())
		if T.plant_active("--plant-loose"):
			_planted.append(Node.new())
		_census.append(_count())
		var now: Dictionary = _census.back()
		print("run %d: objects %d nodes %d resources %d orphans %d" % [i + 1, now["objects"], now["nodes"], now["resources"], now["orphans"]])
	_compare()
	for node in _planted:
		node.free()
	quit(t.verdict())


# The title's scenery and deferred reapers finish a little with every frame drawn. Counted halfway, it is another number after every run.
func _scenery_stands() -> void:
	var waited := 0
	var stable_nodes := -1
	while waited < SCENERY_TICKS:
		if _scenery_settled():
			var now_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			if now_nodes == stable_nodes:
				break
			stable_nodes = now_nodes
		else:
			stable_nodes = -1
		await _step(10)
		waited += 10
	t.check("the title's scenery stands before anything is counted", _scenery_settled(), "after %d ticks" % waited)


func _scenery_settled() -> bool:
	var root_node: Node = game
	if InPieces.is_open() or StageReaper.any_reaping(root_node) or _has_pending_tree_work(root):
		return false
	var pres: Object = root_node.get("presentation")
	var world_node: Object = root_node.get("world")
	var ctx_obj: Object = root_node.get("ctx")
	var park_props_node: Node = pres.get("park_props") if pres != null else null
	if is_instance_valid(park_props_node):
		for child: Node in park_props_node.get_children():
			if child.name.begins_with("Freed"):
				return false
	var builders: Array[Node] = [
		pres.get("set_dressing") if pres != null else null,
		park_props_node,
		pres.get("work_machines") if pres != null else null,
		world_node.get("neutral_works") if world_node != null else null,
		world_node.get("activities") if world_node != null else null,
		world_node.get("interact") if world_node != null else null,
		world_node.get("rescue") if world_node != null else null,
		ctx_obj.get("destructibles") if ctx_obj != null else null,
	]
	for builder: Node in builders:
		if is_instance_valid(builder) and builder.has_method("is_built") and not bool(builder.call("is_built")):
			return false
	return true


func _has_pending_tree_work(start: Node) -> bool:
	var stack: Array[Node] = [start]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is StageReaper.Runner or node is Terrain.Reaper:
			return true
		if node.can_process() and _node_is_building(node):
			return true
		for child: Node in node.get_children(true):
			stack.append(child)
	return false


func _node_is_building(node: Node) -> bool:
	if node.name == &"ParkBuild":
		return true
	var script_obj: Script = node.get_script()
	if script_obj == null:
		return false
	var path := script_obj.resource_path
	if path.ends_with("/rubble.gd") or path.ends_with("/cliff_skin.gd") or path.ends_with("/park_terrain.gd"):
		return not bool(node.call("is_ready"))
	if path.ends_with("/flora.gd"):
		return not bool(node.call("is_done"))
	if path.ends_with("/far_land.gd"):
		return bool(node.call("is_pending"))
	if path.ends_with("/embers_scenery.gd") or path.ends_with("/contraptions.gd"):
		return not bool(node.call("is_built"))
	return false


func _play(_i: int) -> void:
	seed(1)
	var game_obj: Object = game
	var ctx_obj: Object = game_obj.get("ctx")
	var rng: RandomNumberGenerator = ctx_obj.get("rng") if ctx_obj != null else null
	if rng != null:
		rng.seed = 1
	game.flow.press_start()
	# The same pilot each time, so the runs can be laid beside each other.
	game.flow.choose_class(0)
	await _step(2)
	for stage in range(1, int(game.ctx.stages.COUNT) + 1):
		if stage > 1:
			game.flow.enter_stage(stage, Vector3.FORWARD * 14.0, false)
		await _in_park(stage)
		if game.ctx.stages.is_world_last(stage):
			await _in_arena(game.ctx.stages.world_of(stage))


func _in_park(stage: int) -> void:
	game.run.set_max_hp(99999.0)
	game.run.hp = game.run.max_hp
	var source = game.player.source
	source.hold = {"move": Vector2(0.0, 1.0), "fire_held": true}
	await _step(frames)
	_crowd_in()
	await _step(20)
	for enemy in get_nodes_in_group("enemy"):
		if is_instance_valid(enemy) and enemy.has_method("is_dead") and not enemy.is_dead():
			game.ctx.spawner.strike(enemy, "ram", 400.0)
	await _step(10)
	_crowd_in()
	await _step(frames)
	source.hold = {}
	if stage == 1:
		game.flow.retry_stage()
		await _step(10)


# Enough machines that the dead ones are kept and sent in again.
func _crowd_in() -> void:
	var ball: Vector3 = game.player.shown_position()
	for i in crowd:
		var way := Vector2.from_angle(i * 2.4) * (18.0 + i * 0.6)
		game.ctx.spawner.spawn_enemy(CROWD_KINDS[i % CROWD_KINDS.size()], game.ctx.terrain.drop_point(ball.x + way.x, ball.z + way.y, 2.0))


func _in_arena(world: int) -> void:
	Harness.enter_world(game, world)
	await _step(frames)


# ---- counting ----

func _read_static_names(dir: String) -> void:
	var line := RegEx.create_from_string("(?m)^static var (\\w+)")
	for sub in DirAccess.get_directories_at(dir):
		_read_static_names(dir.path_join(sub))
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".gd"):
			continue
		var path := dir.path_join(file)
		var names := PackedStringArray()
		for found in line.search_all(FileAccess.get_file_as_string(path)):
			names.append(found.get_string(1))
		if not names.is_empty():
			_statics[path] = names


func _entries(value: Variant, deep := DEEP) -> int:
	if value is Dictionary:
		var n: int = value.size()
		if deep > 0:
			for key in value:
				n += _entries(value[key], deep - 1)
		return n
	if value is Array:
		var n: int = value.size()
		if deep > 0:
			for one in value:
				n += _entries(one, deep - 1)
		return n
	return value.size() if typeof(value) >= TYPE_PACKED_BYTE_ARRAY and typeof(value) < TYPE_MAX else 0


func _count() -> Dictionary:
	var parts := {}
	for path in _statics:
		if not ResourceLoader.has_cached(path):
			continue
		var script: Script = load(path)
		for name in _statics[path]:
			var n := _entries(script.get(name))
			if n > 0:
				parts["static %s %s" % [path.trim_prefix(SRC + "/"), name]] = n
	_count_nodes(game, parts)
	for thing in ["run", "ctx", "tuning", "events"]:
		_count_object(game.get(thing), thing, parts)
	return {
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"parts": parts,
	}


func _script_of(thing: Object) -> String:
	var script: Script = thing.get_script()
	return script.resource_path.trim_prefix(SRC + "/") if script != null and script.resource_path != "" else ("inner" if script != null else "")


func _count_nodes(node: Node, parts: Dictionary) -> void:
	var own := _script_of(node)
	var up := node
	var owner_script := own
	while owner_script == "" and up.get_parent() != null:
		up = up.get_parent()
		owner_script = _script_of(up)
	var kind := "node %s%s" % [owner_script, "" if own != "" else " > " + node.get_class()]
	parts[kind] = int(parts.get(kind, 0)) + 1
	if own != "":
		_count_object(node, own, parts)
	for child in node.get_children(true):
		_count_nodes(child, parts)


func _count_object(thing: Object, own: String, parts: Dictionary) -> void:
	for signal_row in thing.get_signal_list():
		var n: int = thing.get_signal_connection_list(signal_row["name"]).size()
		if n > 0:
			var key := "signal %s %s" % [own, signal_row["name"]]
			parts[key] = int(parts.get(key, 0)) + n
	for row in thing.get_property_list():
		if row["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and row["type"] in [TYPE_NIL, TYPE_DICTIONARY, TYPE_ARRAY] or row["type"] >= TYPE_PACKED_BYTE_ARRAY and row["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var n := _entries(thing.get(row["name"]))
			if n > 0:
				var key := "list %s %s" % [own, row["name"]]
				parts[key] = int(parts.get(key, 0)) + n


func _compare() -> void:
	var names := {}
	for row in _census:
		for key in row["parts"]:
			names[key] = true
	var rising: Array = []
	for key in names:
		var line: Array = _census.map(func(row): return int(row["parts"].get(key, 0)))
		if _rises(line):
			rising.append([line[-1] - line[WARM_RUNS - 1], key, line])
	rising.sort_custom(func(a, b): return a[0] > b[0])
	for row in rising:
		print("RISES %s: %s" % [row[1], row[2]])
	for key in ["objects", "nodes", "resources", "orphans"]:
		var line: Array = _census.map(func(row): return row[key])
		t.check("%s stop rising after %d runs" % [key, WARM_RUNS], not _rises(line), str(line))


# More at the end of every run than at the end of the one before, once the caches are full.
func _rises(line: Array) -> bool:
	if line.size() <= WARM_RUNS:
		return false
	for i in range(WARM_RUNS, line.size()):
		if line[i] <= line[i - 1]:
			return false
	return true
