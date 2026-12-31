extends RefCounted

# Plays a park, closes the game and continues it: what every test of Continue inside a park needs.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RunStore := preload("res://src/core/run_store.gd")
const RunProgress := preload("res://src/core/run_progress.gd")
const T := preload("res://tests/support/t.gd")
const PROFILE := "profile.json"
const Util := preload("res://tools/alpha_gate/probe_util.gd")

# These may differ by what passes between two reads, or by design.
const MOVING := ["entry_position", "entry_velocity", "camera_yaw", "run_time", "hp", "wear_accum"]

# A game stands there, before anything is asked of it.
signal booted(game: Game)

var tree: SceneTree
var path := ""
var table: String = Game.LAUNCH_TABLE
# A test may play a game of its own kind.
var game_script: GDScript = Game
var game
# A test game sweeps its folder when it goes. A player's profile is still there when the game is started again.
var _profile := PackedByteArray()
var _forgotten := []


func _init(scene_tree: SceneTree, folder: String) -> void:
	tree = scene_tree
	var dir := "user://%s/" % folder
	DirAccess.make_dir_recursive_absolute(dir)
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + file)
	path = dir + "run.json"


func boot():
	game = game_script.new()
	game.test_mode = true
	game.run_store_path = path
	game.table = table
	if not _profile.is_empty():
		var dir := "user://test-%d" % OS.get_process_id()
		DirAccess.make_dir_recursive_absolute(dir)
		put_file(dir.path_join(PROFILE), _profile)
	tree.root.add_child(game)
	booted.emit(game)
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


# A new run of a player who has won nothing yet, in place of the one that stands.
func anew(stage := 1) -> void:
	close()
	_profile = PackedByteArray()
	await start(stage)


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


# What quitting now would leave on the disk. The disk itself stays as it is.
func files_after_quit() -> Dictionary:
	var before := _files()
	game.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	# What these two do as they leave the tree.
	game.progress.flush_pending_io()
	game.ctx.run_log.abandon_open_run()
	var after := _files()
	_put_files(before)
	return after


# What a crash at this moment would leave, and what closing the window would. The disk stays as it is, the profile too.
func ends_here() -> Dictionary:
	var crash := _files()
	var window := files_after_quit()
	for at in crash:
		put_file(at, crash[at])
	return {"crash": crash, "window": window}


# The same for two endings that a later Continue cannot tell apart.
static func told_apart(files: Dictionary) -> String:
	var out := {}
	for at in files:
		var doc: Dictionary = JSON.parse_string(files[at].get_string_from_utf8())
		doc.erase("seal")
		doc.erase("generation")
		out[at.get_file()] = doc
	return JSON.stringify(out, "", true, true)


func _files() -> Dictionary:
	var out := {}
	for at in [path, path + ".park", game.storage_dir.path_join(PROFILE)]:
		if FileAccess.file_exists(at):
			out[at] = FileAccess.get_file_as_bytes(at)
	return out


func _put_files(files: Dictionary) -> void:
	for at in [path, path + ".park"]:
		if files.has(at):
			put_file(at, files[at])
		elif FileAccess.file_exists(at):
			DirAccess.remove_absolute(at)


# Continues in a new game over the files that a quit left.
func again_from(files: Dictionary) -> bool:
	lay(files)
	boot()
	await frames(2)
	return game.flow.resume_run()


# Closes the game and puts these files in the place of its own.
func lay(files: Dictionary) -> void:
	var profile_at: String = game.storage_dir.path_join(PROFILE)
	close()
	_put_files(files)
	_profile = files.get(profile_at, PackedByteArray())


# Everything a save says of this moment, and where the ball stands. The profile is written too, with the totals of
# this run booked: a game does that at its own time, the same in the end whether the run was closed in between or not.
func saved_now() -> Dictionary:
	game.flow.keep_now()
	game.codex.settle_run_log("", game.run.tallies())
	game.ctx.profile.save()
	var at: Vector3 = game.player.shown_position()
	var out := {"state": game.flow.state_name(), "ball": [at.x, at.y, at.z], "yaw": game.camera.yaw}
	for file in _files():
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
		doc.erase("seal")
		# How often the file was written.
		doc.erase("generation")
		out[String(file).get_file()] = doc
	return out


# Every field that is not the same in both, by its path.
static func fields_apart(a: Variant, b: Variant, at := "") -> PackedStringArray:
	var out := PackedStringArray()
	if a is Dictionary and b is Dictionary:
		var keys: Array = a.keys()
		for key in b:
			if not a.has(key):
				keys.append(key)
		for key in keys:
			out.append_array(fields_apart(a.get(key), b.get(key), "%s/%s" % [at, key]))
	elif a is Array and b is Array and a.size() == b.size():
		for i in a.size():
			out.append_array(fields_apart(a[i], b[i], "%s/%d" % [at, i]))
	elif JSON.stringify(a) != JSON.stringify(b):
		out.append("%s: %s and %s" % [at, a, b])
	return out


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


# The orderly ways out, up to the moment before the game goes.
func leave(way: String) -> void:
	match way:
		"window":
			game.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		"pause":
			game.get_node("PauseMenu").open()
			tree.paused = false
		"title":
			game.flow.show_title()


func close() -> void:
	_profile = FileAccess.get_file_as_bytes(game.storage_dir.path_join(PROFILE))
	game.free()
	game = null
	if not _forgotten.is_empty():
		var doc: Dictionary = JSON.parse_string(_profile.get_string_from_utf8())
		var achievements: Dictionary = doc.achievements
		for id: String in _forgotten:
			var _e := achievements.erase(id)
		_profile = JSON.stringify(doc).to_utf8_buffer()
		_forgotten = []


# The profile as it stood before this was earned. Asked for before the game is closed.
func forget(achievement: String) -> void:
	_forgotten.append(achievement)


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


# Rams the piece off a hook, as a player buys.
func ram(hook) -> void:
	for i in Engine.physics_ticks_per_second:
		if hook.open and hook.hoist <= 0.0:
			break
		await roll_to(hook.global_position + Vector3(0.0, 0.0, 30.0), 1)
	Util.ram_hook(game, hook)
	await ticks(2)


# The rack on the park's road with its paid pieces down. A run that still has its gift coming takes that first.
func selling():
	var spot: Dictionary = game.ctx.terrain.map_for(game.run.stage).ring_spots.filter(func(row) -> bool: return row["kind"] == "line")[0]
	var near: Vector3 = game.ctx.terrain.drop_point(spot["at"].x, spot["at"].y, 30.0)
	await roll_to(near, 2)
	for gift in racks("gift"):
		if gift.sells_next:
			await ram(gift.hooks[0])
	for i in 2 * Engine.physics_ticks_per_second:
		if not racks("part").is_empty():
			break
		await roll_to(near, 1)
	return racks("part")[0] if not racks("part").is_empty() else null


# The racks of this kind that hang. A rack comes up once the ball is near its place.
func racks(kind: String) -> Array:
	return game.build.racks.racks.filter(func(rack) -> bool: return rack.kind == kind)


# What every rack asks and shows, by its place.
func shelves() -> Dictionary:
	var out := {}
	for rack in game.build.racks.racks:
		out[str(rack.global_position.round())] = [rack.kind, rack.purchases, rack.hooks.map(func(hook) -> Array:
			return [hook.row["kind"], hook.row["id"], hook.part == null or hook.spent, rack.price(hook.row)])]
	return out


func site(id: String, with := Callable()):
	for s in game.world.activities.sites:
		if s.id == id and not s.done and (not with.is_valid() or with.call(s)):
			return s
	return null
