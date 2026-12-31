extends SceneTree
# guards: src/world/scatter.gd chunk_batches
# guards: src/core/flow.gd _read_boss_ahead
# guards: src/presentation/ambient_life.gd _poll_scene_loads

const T := preload("res://tests/support/t.gd")

# The background door keeps an ask until everyone who asked has taken or dropped it, and a failed one
# is tried again when somebody asks. So a poll that sorts a load by how it ended must release the
# failed one too: an asker that only forgets the path leaves itself counted, and the file held for good.

func _initialize() -> void:
	var t := T.new("background_loads_failed_test")
	var polls := []
	var forgetful := []
	var files := Array(DirAccess.open("res://src").get_directories()).map(func(dir): return "res://src/" + dir)
	while not files.is_empty():
		var dir: String = files.pop_back()
		files.append_array(Array(DirAccess.get_directories_at(dir)).map(func(sub): return dir + "/" + sub))
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".gd") or file == "background_loads.gd":
				continue
			for body in _functions(FileAccess.get_file_as_string(dir + "/" + file)):
				if not "BackgroundLoads.status(" in body or not ("THREAD_LOAD_LOADED" in body or "THREAD_LOAD_FAILED" in body):
					continue
				var poll: String = str(file) + ": " + str(body).get_slice("\n", 0).strip_edges()
				polls.append(poll)
				if not "BackgroundLoads.drop(" in body:
					forgetful.append(poll)
	t.check("the polls are found", polls.size() >= 10, str(polls.size()))
	t.eq("every poll that sorts a load by how it ended releases a failed one", forgetful, [])
	quit(t.verdict())


# Each function's text, from its header to the next one, at any depth.
func _functions(source: String) -> Array:
	var out := []
	var body := ""
	for line in source.split("\n"):
		var head := line.strip_edges()
		if head.begins_with("func ") or head.begins_with("static func "):
			out.append(body)
			body = ""
		body += line + "\n"
	out.append(body)
	return out
