extends SceneTree
# smoke: solo timeout=300s

# A start with a developer's flag, or with one nobody has listed, never plays on the player's own save
# (src/core/save_folder.gd). The player's own ways to start do: no flag, and the installed launcher's.
#   words     the rule by itself, for single flags and for every flag of the launcher, read from its script;
#   launched  the real game started on a folder with a save in it: --dev and an unknown flag leave each of its files as
#             it was, byte for byte, and write beside it. Planted: --real-save and the launcher's start do change it.
# Evidence limit: the launched games stand on the title until they quit; no run is played.

const SaveFolder := preload("res://src/core/save_folder.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")

const LAUNCHER := "res://../../scripts/sketch-appimage.mjs"
const FRAMES := 900
const WALL_S := 270.0
const PROFILE := '{"version": 1, "planted": true}'
const SETTINGS := '{"volumes": {"music": 0.31}}'

var _t := T.new("save_folder_test")


func _initialize() -> void:
	_words()
	_launched()
	quit(_t.verdict())


func _words() -> void:
	for flag in ["--dev", "--sandbox", "--a-flag-nobody-listed", "--dev-replay", "--tune=x:1", "--heat=off", "--start-mass=900",
		"--profile=sitting", "--table=beyond", "--agent-play=/tmp/x", "--experimental-depth", "--script", "-x"]:
		_t.eq("%s keeps off the real save" % flag, SaveFolder.odd_flag(PackedStringArray(["--no-intro", flag])), flag)
		_t.eq("%s with --real-save plays on it" % flag, SaveFolder.odd_flag(PackedStringArray([flag, SaveFolder.REAL])), "")
	_t.eq("a start with no flag plays on the real save", SaveFolder.odd_flag(PackedStringArray()), "")
	_t.eq("so does the start scene's own path", SaveFolder.odd_flag(PackedStringArray(["res://main.tscn"])), "")
	_t.eq("so does npm run play", SaveFolder.odd_flag(PackedStringArray(["--music=ace", "--telemetry", "--telemetry-dir=/x", "--telemetry-build=abc"])), "")
	var launcher := _launcher_flags()
	_t.check("the launcher's flags are read from its script", launcher.size() >= 4, str(launcher))
	_t.eq("so does the installed launcher", SaveFolder.odd_flag(launcher), "")


func _launcher_flags() -> PackedStringArray:
	var out := PackedStringArray()
	var source := FileAccess.get_file_as_string(ProjectSettings.globalize_path(LAUNCHER))
	var list := source.get_slice("export const SITTING_LOOP_FLAGS = [", 1).get_slice("]", 0)
	for word in list.split("\"", false):
		if word.begins_with("--"):
			out.append(word)
	return out


func _launched() -> void:
	var base := ProjectSettings.globalize_path("user://").path_join("save-folder-%d" % OS.get_process_id())
	var games := []
	for row in [["dev", ["--dev"]], ["unlisted", ["--a-flag-nobody-listed"]], ["launcher", Array(_launcher_flags())], ["asked", ["--dev", SaveFolder.REAL]]]:
		games.append(_start(base.path_join(row[0]), row[1]).merged({"name": row[0]}))
	var began := Time.get_ticks_msec()
	while games.any(func(game: Dictionary) -> bool: return OS.is_process_running(game["pid"])) and Time.get_ticks_msec() - began < WALL_S * 1000.0:
		OS.delay_msec(250)
	for game in games:
		var name: String = game["name"]
		if OS.is_process_running(game["pid"]):
			OS.kill(game["pid"])
		_t.eq("%s: the game started and quit by itself" % name, OS.get_process_exit_code(game["pid"]), 0)
		var after := _files(game["save"])
		var beside: String = String(game["save"]).path_join(SaveFolder.DIR.trim_prefix("user://"))
		if name in ["dev", "unlisted"]:
			_t.eq("%s: the player's save is as it was" % name, after, game["before"])
			_t.check("%s: the game wrote its own save beside it" % name, FileAccess.file_exists(beside.path_join("profile.json")), beside)
			_t.eq("%s: which starts with the player's settings" % name, FileAccess.get_file_as_string(beside.path_join("settings.json")), SETTINGS)
		else:
			_t.check("%s: the player's save is played on" % name, after != game["before"], str(after.keys()))
			_t.check("%s: and no folder stands beside it" % name, not DirAccess.dir_exists_absolute(beside), beside)
	ChildRuns.remove_tree(base)


func _start(home: String, flags: Array) -> Dictionary:
	var save := home.path_join("data/godot/app_userdata/core-loop")
	if OS.get_name() == "macOS":
		save = home.path_join("data/Library/Application Support/godot/app_userdata/core-loop")
	for dir in [save, home.path_join("config"), home.path_join("cache")]:
		DirAccess.make_dir_recursive_absolute(dir)
	for file in [["profile.json", PROFILE], ["settings.json", SETTINGS]]:
		var out := FileAccess.open(save.path_join(file[0]), FileAccess.WRITE)
		out.store_string(file[1])
		out.close()
	var args: Array = ChildRuns.home_env(home) + [OS.get_executable_path(), "--headless", "--quit-after", str(FRAMES),
		"--log-file", home.path_join("run.log"), "--path", ProjectSettings.globalize_path("res://"), "--"] + flags
	return {"save": save, "before": _files(save), "pid": OS.create_process("env", PackedStringArray(args))}


# The files of the save itself; the folders beside them (logs, caches, a developer's save) are not part of it.
func _files(folder: String) -> Dictionary:
	var out := {}
	for file in DirAccess.get_files_at(folder):
		out[file] = FileAccess.get_file_as_bytes(folder.path_join(file)).hex_encode()
	return out
