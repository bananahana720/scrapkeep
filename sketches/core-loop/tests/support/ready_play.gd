extends SceneTree

# One start of the engine for scripts/ready.mjs. It does what it is asked for in this order:
#   --compile=LIST   every script named in LIST compiles; nothing else is done when one does not
#   --files=LIST     every scene and resource file named in LIST loads and is whole
#   --fight=10       that many seconds of fight in the first park
#   --stages=2,3     these parks of the run stand with the player in them
#   --screens        the game's own screens open
# The game is started once for all of it. Nothing is preloaded here: what this script holds would be read before the rest.

const GAME := "res://tests/support/ready_game.gd"
const FIGHT := "res://tests/support/ready_fight.gd"
const SCENES := "res://tests/support/ready_scenes.gd"

var held: Array = []
var began := Time.get_ticks_msec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("READY begins")
	if not _compile(_list("--compile=")):
		print("READY end, 1 failed")
		quit(1)
		return
	var ready = load(GAME).new(self)
	var scenes = load(SCENES).new(ready) if _asked("--files=") or _asked("--stages=") or _asked("--screens") else null
	if _asked("--files="):
		scenes.files(_list("--files="))
		_took("files")
	if _asked("--fight=") or _asked("--stages=") or _asked("--screens"):
		if await ready.boot():
			_took("start")
			await _play(ready, scenes)
	await ready.end()


func _play(ready, scenes) -> void:
	if _asked("--screens"):
		await scenes.screens()
		_took("screens")
	ready.start_run()
	if _asked("--fight=") and await ready.enter(1):
		_took("first park")
		await load(FIGHT).new(ready).play(int(_value("--fight=")))
		_took("fight")
	if _asked("--stages="):
		await scenes.stages(_value("--stages=").split(",", false))
		_took("parks")


# The engine lets go of what it read of a script as soon as nobody needs it, and reads it again for the next one that
# asks. Under one script that names them all, each is read once. A script that fails there says nothing, so every one is
# then asked for by itself, which costs nothing for those that stand.
func _compile(paths: PackedStringArray) -> bool:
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
			print("READY FAIL res://%s compiles" % path.trim_prefix("res://"))
		held.append(script)
	print("READY compiled %d of %d" % [paths.size() - failed, paths.size()])
	_took("scripts")
	return failed == 0


func _took(what: String) -> void:
	print("READY took %d ms: %s" % [Time.get_ticks_msec() - began, what])
	began = Time.get_ticks_msec()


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
