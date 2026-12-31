extends SceneTree

# One start of the engine for scripts/ready.mjs. It does what it is asked for in this order:
#   --scripts=LIST   every script named in LIST compiles; nothing else is done when one does not. When the tables of the
#                    game are among them, each still has the fingerprint that is written down for it
#   --files=LIST     every scene and resource file named in LIST loads and is whole
#   --fight=10       that many seconds of fight in the first park
#   --stages=2,3     these parks of the run stand with the player in them
#   --screens        the game's own screens open
# The game is started once for all of it. Nothing is preloaded here: what this script holds would be read before the rest.

const GAME := "res://tests/support/ready_game.gd"
const FIGHT := "res://tests/support/ready_fight.gd"
const SCENES := "res://tests/support/ready_scenes.gd"
const TABLES := "res://src/core/content_registry.gd"

var held: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("READY begins")
	var asked := _list("--scripts=")
	if not _compile(asked) or (TABLES in asked and not _fingerprints()):
		print("READY end, 1 failed")
		quit(1)
		return
	var ready = load(GAME).new(self)
	var scenes = load(SCENES).new(ready) if _asked("--files=") or _asked("--stages=") or _asked("--screens") else null
	if _asked("--files="):
		await scenes.files(_list("--files="))
		print("READY done: files")
	if _asked("--fight=") or _asked("--stages=") or _asked("--screens"):
		if await ready.boot(_asked("--fight=")):
			print("READY done: start")
			await _play(ready, scenes)
	await ready.end()


func _play(ready, scenes) -> void:
	if _asked("--screens"):
		await scenes.screens()
		print("READY done: screens")
	ready.start_run()
	if _asked("--fight=") and await ready.enter(1):
		print("READY done: first park")
		await load(FIGHT).new(ready).play(int(_value("--fight=")))
		print("READY done: fight")
	if _asked("--stages="):
		await scenes.stages(_value("--stages=").split(",", false))
		print("READY done: parks")


# The engine lets go of what it read of a script as soon as nobody needs it, and reads it again for the next one that
# asks. Under one script that names them all, each is read once. A script that fails there says nothing, so every one is
# then asked for by itself, which costs nothing for those that stand.
func _compile(paths: PackedStringArray) -> bool:
	if paths.size() > 1:
		var all := GDScript.new()
		var lines := PackedStringArray()
		for i in paths.size():
			lines.append("const S%d = preload(\"%s\")" % [i, paths[i]])
		all.source_code = "\n".join(lines) + "\n"
		all.reload()
		held.append(all)
	var failed := 0
	for path in paths:
		var script = ResourceLoader.load(path)
		if script == null or not script is GDScript or not (script.can_instantiate() or script.is_abstract()):
			failed += 1
			print("READY FAIL %s does not compile" % path)
		held.append(script)
	print("READY compiled %d of %d" % [paths.size() - failed, paths.size()])
	print("READY done: scripts")
	return failed == 0


func _fingerprints() -> bool:
	var tables: GDScript = load(TABLES)
	var rows: Dictionary = tables.call("snapshot")
	var written: Dictionary = tables.get("GOLDEN_HASHES")
	var old := 0
	for title: String in rows:
		var now: String = tables.call("digest", rows[title])
		if now != written.get(title, ""):
			old += 1
			print("READY FAIL the rows of %s changed: when that is meant, its fingerprint in GOLDEN_HASHES of src/core/content_registry.gd is now %s" % [title, now])
	print("READY done: tables")
	return old == 0


func _asked(flag: String) -> bool:
	for word in OS.get_cmdline_user_args():
		if word.begins_with(flag):
			return true
	return false


func _value(flag: String) -> String:
	for word in OS.get_cmdline_user_args():
		if word.begins_with(flag):
			return word.trim_prefix(flag)
	return ""


func _list(flag: String) -> PackedStringArray:
	var file := _value(flag)
	return FileAccess.get_file_as_string(file).split("\n", false) if file != "" else PackedStringArray()
