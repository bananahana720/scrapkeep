extends RefCounted

# Runs a test script in a game of its own whose sound device has another mix rate. The rate is fixed when the engine starts,
# so the game starts in a folder that links to this project and has its own project file.

# Returns {"code", "said", "gone"}: the exit code, what the game printed, and whether the folder is gone again.
static func run(rate: int, script: String, args := []) -> Dictionary:
	var here := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var there := ProjectSettings.globalize_path("user://low_rate_%d_%d" % [rate, OS.get_process_id()])
	DirAccess.make_dir_recursive_absolute(there)
	var dir := DirAccess.open(there)
	var project := FileAccess.open(there + "/project.godot", FileAccess.WRITE)
	project.store_string(FileAccess.get_file_as_string(here + "/project.godot") + "\n[audio]\n\ndriver/mix_rate=%d\n" % rate)
	project.close()
	var links := []
	var from := DirAccess.open(here)
	from.include_hidden = true
	for name in Array(from.get_directories()) + Array(from.get_files()):
		if name != "project.godot" and dir.create_link(here.path_join(name), there.path_join(name)) == OK:
			links.append(name)
	var out := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--path", there, "-s", script, "--"] + args, out, true)
	for name: String in links + ["project.godot"]:
		dir.remove(name)
	return {"code": code, "said": String(out[0]) if not out.is_empty() else "", "gone": DirAccess.remove_absolute(there) == OK}
