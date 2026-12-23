extends RefCounted

# Plays a park, closes the game and continues it: what every test of Continue inside a park needs.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RunStore := preload("res://src/core/run_store.gd")
const RunProgress := preload("res://src/core/run_progress.gd")
const T := preload("res://tests/support/t.gd")

# These may differ by what passes between two reads, or by design.
const MOVING := ["entry_position", "entry_velocity", "camera_yaw", "run_time", "hp", "wear_accum"]

var tree: SceneTree
var path := ""
var table: String = Game.LAUNCH_TABLE
var game


func _init(scene_tree: SceneTree, folder: String) -> void:
	tree = scene_tree
	var dir := "user://%s/" % folder
	DirAccess.make_dir_recursive_absolute(dir)
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + file)
	path = dir + "run.json"


func boot():
	game = Game.new()
	game.test_mode = true
	game.run_store_path = path
	game.table = table
	tree.root.add_child(game)
	game.player.source = Intent.Scripted.new()
	return game


# `draw` fixes what the run draws, such as the jobs a yard asks for.
func start(stage := 1, pilot := 1, draw: Variant = null) -> void:
	boot()
	await frames(2)
	game.run.run_seed_override = draw
	game.flow.press_start()
	game.flow.choose_class(pilot)
	await frames(3)
	if stage != 1:
		game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await built()


func built() -> void:
	for owner in [game.world.activities, game.world.rescue, game.world.interact]:
		owner.finish_build()
	await ticks(3)


func frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func ticks(n: int) -> void:
	for i in n:
		await tree.physics_frame


# Closes the game without a word, as a crash does, and continues in a new one.
func again() -> bool:
	close()
	_plant()
	boot()
	await frames(2)
	return game.flow.resume_run()


# Faults a test must notice, asked for on the command line: the file is lost, or a part of it is.
func _plant() -> void:
	if T.plant_active("--plant-lost-file"):
		DirAccess.remove_absolute(path + ".park")
	for part in ["taken", "kept"]:
		if T.plant_active("--plant-lost-%s" % part):
			change_progress(func(doc): doc.given[part] = {})


func change_progress(change: Callable) -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path + ".park"))
	change.call(doc)
	doc.erase("seal")
	put_file(path + ".park", RunProgress.sealed(doc).to_utf8_buffer())


func put_file(at: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(at, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


# Continues, writes again before the park stands, and continues once more: nothing may get lost in between.
func again_at_once() -> bool:
	if not await again():
		return false
	game.flow.keep_now()
	return await again()


func close() -> void:
	game.free()
	game = null


# Everything the run holds, as the file would hold it.
func held() -> Dictionary:
	var doc: Dictionary = JSON.parse_string(JSON.stringify(game.run.to_now_doc(game.player.tree), "", true, true))
	for key in MOVING:
		doc.run.erase(key)
	doc.run.run_tallies.erase("time")
	doc.park.erase("stage_time")
	var rack = game.build.active_rack()
	doc.run["held_tool"] = rack.now().id if rack != null else ""
	return doc


static func difference(before: Dictionary, after: Dictionary) -> String:
	var out := PackedStringArray()
	for group in ["run", "park"]:
		for key in before[group].keys() + after[group].keys():
			var was: Variant = before[group].get(key)
			var now: Variant = after[group].get(key)
			if JSON.stringify(was, "", true) != JSON.stringify(now, "", true):
				var line := "%s: %s became %s" % [key, was, now]
				if not line in out:
					out.append(line)
	return "; ".join(out)


# Puts the ball there and lets the park look at it.
func roll_to(at: Vector3, for_ticks := 4) -> void:
	game.player.reset_to(at)
	await ticks(for_ticks)


# Rolls the ball through a ring, as a player buys.
func through(fab: Dictionary) -> void:
	await roll_to(fab.at - fab.facing * 2.0 + Vector3.UP, 2)
	await roll_to(fab.at + fab.facing * 2.0 + Vector3.UP, 2)


func rings(kind: String) -> Array:
	return game.build.fabricators.records().filter(func(fab): return fab.kind == kind)


# What every ring asks and shows, by its place.
func shelves() -> Dictionary:
	var out := {}
	for fab in game.build.fabricators.records():
		out[str(fab.at.round())] = [fab.kind, fab.purchases, fab.closed, fab.part_id, game.build.fabricators.price_of(fab)]
	return out


func site(id: String, with := Callable()):
	for s in game.world.activities.sites:
		if s.id == id and not s.done and (not with.is_valid() or with.call(s)):
			return s
	return null
