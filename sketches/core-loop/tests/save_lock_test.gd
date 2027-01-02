extends SceneTree

# Starts the engine on a small project that carries the game's own native library and the game's save folder name, with
# a stand-in for the player's home. A tool's start there must end with 78 and leave the stand-in empty: no save, no
# script's file and no logs/godot.log, which the engine opens before any script runs.
# The same project packed, as a player has it, starts in every shell on a computer that never ran the source. Where the
# source ran once, the packed game keeps the lock.
# --plant-no-lock leaves the library out of the small project, and every refused start there must turn red.

@warning_ignore_start("return_value_discarded")

const T := preload("res://tests/support/t.gd")
const REFUSED := 78
const NATIVE := "native/horde_stepper"
const OWN := "artifacts/local/own"

var _t := T.new("save_lock_test")
var _box := OS.get_user_data_dir().path_join("save_lock")
var _checkout := _box.path_join("checkout")
var _project := _checkout.path_join("sketches/core-loop")
var _stand_in := _box.path_join("stand-in")
var _mark := _stand_in + ".workshop"
var _mac := OS.get_name() == "macOS"


func _initialize() -> void:
	_build()
	var probe := ["--headless", "--path", ".", "-s", "res://probe.gd"]
	_refused("a script", probe)
	_refused("a script, checked only", ["--headless", "--path", ".", "--check-only", "-s", "res://probe.gd"])
	_refused("a drawn script", ["--path", ".", "--script", "res://probe.gd"])
	_refused("the bot", ["--path", ".", "--", "--self-play"])
	_refused("the bot without --", ["--path", ".", "--self-play-seed=1"])
	_refused("dev", ["--path", ".", "--", "--dev"])
	_refused("an agent's shell", ["--path", "."], {"CLAUDECODE": "1"})
	_refused("an import", ["--headless", "--path", ".", "--editor", "--import"])
	if _mac:
		_refused("an own XDG_DATA_HOME alone, which macOS does not read,", probe, {"XDG_DATA_HOME": _checkout.path_join(OWN)})
	else:
		_refused("a relative XDG_DATA_HOME", probe, {"XDG_DATA_HOME": OWN})
		_refused("an empty XDG_DATA_HOME", probe, {"XDG_DATA_HOME": ""})
		_refused("an own HOME beside the real folder in XDG_DATA_HOME", probe,
			{"HOME": _checkout.path_join(OWN), "XDG_DATA_HOME": _stand_in.path_join(".local/share")})
		_refused("the real folder by name", probe, {"XDG_DATA_HOME": _stand_in + "/../stand-in//.local/share"})
	_refused("a home folder by its shape, without a stand-in named,", probe,
		{"HOME": ("/Users" if _mac else "/home").path_join("someone"), "SCRAPKEEP_ALSO_REAL_SAVES": ""})
	_refused("the game itself", ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--check-only",
		"-s", "res://tests/save_lock_test.gd"])

	var own := _checkout.path_join(OWN)
	var ran := _start(probe, {"HOME": own} if _mac else {"XDG_DATA_HOME": own})
	_t.check("an own folder passes (exit %d, %s)" % [ran.code, ran.left], ran.code == 0 and ran.left.is_empty())
	_t.check("and the script writes there", FileAccess.file_exists(_saves(own if _mac else "", own).path_join("init.txt")))

	ran = _start(["--path", "."])
	_t.check("a player's start passes and saves (exit %d, %s)" % [ran.code, ran.left], ran.code == 0 and "main.txt" in ran.left)
	_t.check("a player's start keeps its log", "logs/godot.log" in ran.left)

	_packed()

	_write(_checkout.path_join(".git"), "gitdir: elsewhere\n")
	_refused("a plain start from a linked worktree", ["--path", "."])
	_clear(_box)
	quit(_t.verdict())


# What an export has: the pack and the library beside it, and no project folder.
func _packed() -> void:
	var game := _box.path_join("game")
	var pack := game.path_join("game.pck")
	DirAccess.make_dir_recursive_absolute(game)
	var made := _start(["--headless", "--path", ".", "--export-pack", "All", pack], {"HOME": _checkout.path_join(OWN), "XDG_DATA_HOME": _checkout.path_join(OWN)})
	_t.check("the small project is packed (exit %d)" % made.code, FileAccess.file_exists(pack))
	var library := NATIVE + "/bin"
	for file in DirAccess.get_files_at(_project.path_join(library)):
		DirAccess.make_dir_recursive_absolute(game.path_join(library))
		DirAccess.copy_absolute(_project.path_join(library).path_join(file), game.path_join(library).path_join(file))
	_t.check("a start from the source leaves its mark", FileAccess.file_exists(_mark))
	var starts := [["in an agent's shell", [], {"CLAUDECODE": "1"}], ["without sound", ["--audio-driver", "Dummy"], {}]]
	for start: Array in starts:
		_refused("the packed game %s, where the source ran," % start[0], ["--main-pack", pack] + start[1], start[2], game)
	var played := _start(["--main-pack", pack], {}, game)
	_t.check("the owner's own start of the packed game, where the source ran, plays on the real saves (exit %d, %s)" % [played.code, played.left],
		played.code == 0 and "main.txt" in played.left)
	_refused("a robot in the packed game, where the source ran,", ["--main-pack", pack, "--", "--self-play"], {}, game)
	_refused("the packed game without a window, where the source ran,", ["--headless", "--main-pack", pack], {}, game)
	DirAccess.remove_absolute(_mark)
	for start: Array in starts:
		var ran := _start(["--main-pack", pack] + start[1], start[2], game)
		_t.check("a player's packed game %s starts and saves (exit %d, %s)" % [start[0], ran.code, ran.left], ran.code == 0 and "main.txt" in ran.left)
	_t.check("and leaves no mark", not FileAccess.file_exists(_mark))


func _refused(what: String, args: Array, env := {}, from := _project) -> void:
	var ran := _start(args, env, from)
	_t.check("%s ends with %d (got %d)" % [what, REFUSED, ran.code], ran.code == REFUSED)
	var left := _files(_stand_in)
	_t.check("%s leaves the stand-in empty %s" % [what, left], left.is_empty())
	_t.check("%s says why" % what, "would use the player's real saves" in ran.text)


func _start(args: Array, env := {}, from := _project) -> Dictionary:
	_clear(_stand_in)
	DirAccess.make_dir_recursive_absolute(_stand_in)
	var words := ["-C", from]
	for gone in ["CLAUDECODE", "AI_AGENT", "CODEX_THREAD_ID", "CODEX_SANDBOX", "ANTIGRAVITY_AGENT", "GEMINI_CLI", "XDG_DATA_HOME"]:
		words.append_array(["-u", gone])
	words.append("SCRAPKEEP_ALSO_REAL_SAVES=" + _stand_in)
	if not env.has("HOME"):
		words.append("HOME=" + _stand_in)
	for key: String in env:
		words.append("%s=%s" % [key, env[key]])
	var out := []
	var code := OS.execute("env", PackedStringArray(words + [OS.get_executable_path()] + args), out, true)
	return {"code": code, "text": out[0], "left": _files(_saves(_stand_in, _stand_in.path_join(".local/share")))}


func _saves(home: String, data: String) -> String:
	return (home.path_join("Library/Application Support") if _mac else data).path_join("godot/app_userdata/core-loop")


func _build() -> void:
	_clear(_box)
	var library := "libhorde_stepper.%s" % ("macos.template_release.universal.dylib" if _mac else "linux.template_release.x86_64.so")
	DirAccess.make_dir_recursive_absolute(_project.path_join(NATIVE + "/bin"))
	for file in ["horde_stepper.gdextension", "save_lock.cpp", "bin/" + library] if not T.plant_active("--plant-no-lock") else []:
		DirAccess.copy_absolute(ProjectSettings.globalize_path("res://".path_join(NATIVE).path_join(file)),
			_project.path_join(NATIVE).path_join(file))
	if not T.plant_active("--plant-no-lock"):
		_write(_project.path_join(".godot/extension_list.cfg"), "res://%s/horde_stepper.gdextension\n" % NATIVE)
	_write(_project.path_join("project.godot"), "\n".join(["config_version=5", "[application]", 'config/name="Scrapkeep"',
		"config/use_custom_user_dir=true", 'config/custom_user_dir_name="godot/app_userdata/core-loop"',
		'run/main_scene="res://main.tscn"', "[audio]", 'driver/driver="Dummy"', "[display]",
		'display_server/driver.linuxbsd="headless"', 'display_server/driver.macos="headless"', ""]))
	_write(_project.path_join("export_presets.cfg"), "\n".join(["[preset.0]", 'name="All"', 'platform="Linux"', 'export_filter="all_resources"',
		'export_path=""', "[preset.0.options]", "texture_format/s3tc_bptc=true", ""]))
	_write(_project.path_join("main.tscn"), "\n".join(["[gd_scene load_steps=2 format=3]",
		'[ext_resource type="Script" path="res://main.gd" id="1"]', '[node name="Main" type="Node"]',
		'script = ExtResource("1")', ""]))
	var save := '\tFileAccess.open("user://%s", FileAccess.WRITE).store_line("x")\n'
	_write(_project.path_join("main.gd"), "extends Node\nfunc _ready() -> void:\n\tget_tree().quit()\n" + save % "main.txt")
	_write(_project.path_join("probe.gd"), "extends SceneTree\nfunc _init() -> void:\n\tquit()\n" + save % "init.txt")


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


func _files(folder: String, under := "") -> PackedStringArray:
	var found := PackedStringArray()
	if not DirAccess.dir_exists_absolute(folder):
		return found
	var here := DirAccess.open(folder)
	here.include_hidden = true
	for file in here.get_files():
		found.append(under + file)
	for dir in here.get_directories():
		found.append_array(_files(folder.path_join(dir), under + dir + "/"))
	return found


func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	var under := DirAccess.open(folder)
	under.include_hidden = true
	for file in under.get_files():
		under.remove(file)
	for dir in under.get_directories():
		_clear(folder.path_join(dir))
	DirAccess.remove_absolute(folder)
