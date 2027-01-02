extends SceneTree
# smoke: solo timeout=300s
@warning_ignore_start("return_value_discarded")

# A start with a developer's flag, or with one nobody has listed, never plays on the player's own save
# (src/core/save_folder.gd). The player's own ways to start do: no flag, and an older installed launcher's.
#   words     the rule by itself, for single flags and for every flag of that launcher;
#   launched  the real game started on a folder with a save in it: --dev and an unknown flag leave each of its files as
#             it was, byte for byte, and write beside it. Planted: the launcher's start does change it.
# Evidence limit: the launched games stand on the title until they quit; no run is played.

const SaveFolder := preload("res://src/core/save_folder.gd")
const RunTelemetry := preload("res://src/dev/run_telemetry.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")

# What the menu entry of an older AppImage passes; a newer one passes nothing.
const LAUNCHER := ["--heat=on", "--overtime=on", "--marked-hull=on", "--carry-core=on"]
const FRAMES := 900
const PROFILE := '{"version": 1, "planted": true}'
const SETTINGS := '{"volumes": {"music": 0.31}}'

var _t := T.new("save_folder_test")


func _initialize() -> void:
	_words()
	_launched()
	quit(_t.verdict())


func _words() -> void:
	for flag: String in ["--dev", "--sandbox", "--a-flag-nobody-listed", "--dev-replay", "--tune=x:1", "--heat=off", "--start-mass=900",
		"--profile=sitting", "--table=beyond", "--script", "-x"]:
		_t.eq("%s keeps off the real save" % flag, SaveFolder.odd_flag(PackedStringArray(["--no-intro", flag])), flag)
		_t.eq("%s with --real-save plays on it" % flag, SaveFolder.odd_flag(PackedStringArray([flag, SaveFolder.REAL])), "")
	_t.eq("a start with no flag plays on the real save", SaveFolder.odd_flag(PackedStringArray()), "")
	_t.eq("so does the start scene's own path", SaveFolder.odd_flag(PackedStringArray(["res://main.tscn"])), "")
	_t.eq("so does npm run play", SaveFolder.odd_flag(PackedStringArray(["--music=ace", "--telemetry", RunTelemetry.DIR_FLAG + "/x", RunTelemetry.BUILD_FLAG + "abc"])), "")
	_t.eq("so does an older installed launcher", SaveFolder.odd_flag(PackedStringArray(LAUNCHER)), "")


func _launched() -> void:
	var base := ProjectSettings.globalize_path("user://").path_join("save-folder-%d" % OS.get_process_id())
	var games := []
	for row: Array in [["dev", ["--dev"]], ["unlisted", ["--a-flag-nobody-listed"]], ["launcher", LAUNCHER]]:
		games.append(_start(base.path_join(row[0]), row[1]).merged({"name": row[0]}))
	for game: Dictionary in games:
		var name: String = game["name"]
		var run: Thread = game["run"]
		_t.eq("%s: the game started and quit by itself" % name, run.wait_to_finish(), 0)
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
	for dir: String in [save, home.path_join("config"), home.path_join("cache")]:
		DirAccess.make_dir_recursive_absolute(dir)
	for file: Array in [["profile.json", PROFILE], ["settings.json", SETTINGS]]:
		var out := FileAccess.open(save.path_join(file[0]), FileAccess.WRITE)
		out.store_string(file[1])
		out.close()
	var args: Array = ChildRuns.home_env(home) + [OS.get_executable_path(), "--headless", "--quit-after", str(FRAMES),
		"--log-file", home.path_join("run.log"), "--path", ProjectSettings.globalize_path("res://"), "--"] + flags
	var before := _files(save)
	var run := Thread.new()
	run.start(OS.execute.bind("env", PackedStringArray(args)))
	return {"save": save, "before": before, "run": run}


# The files of the save itself; the folders beside them (logs, caches, a developer's save) are not part of it.
func _files(folder: String) -> Dictionary:
	var out := {}
	for file in DirAccess.get_files_at(folder):
		out[file] = FileAccess.get_file_as_bytes(folder.path_join(file)).hex_encode()
	return out
