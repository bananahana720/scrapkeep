extends RefCounted

# Plays a park, closes the game and continues it: what every test of Continue inside a park needs.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RunStore := preload("res://src/core/run_store.gd")

# These may differ by what passes between two reads, or by design.
const MOVING := ["entry_position", "entry_velocity", "camera_yaw", "run_time", "hp"]

var tree: SceneTree
var path := ""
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
	game.table = Game.LAUNCH_TABLE
	tree.root.add_child(game)
	game.player.source = Intent.Scripted.new()
	return game


func start(stage := 1, pilot := 1) -> void:
	boot()
	await frames(2)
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
	boot()
	await frames(2)
	return game.flow.resume_run()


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


func site(id: String, with := Callable()):
	for s in game.world.activities.sites:
		if s.id == id and not s.done and (not with.is_valid() or with.call(s)):
			return s
	return null
