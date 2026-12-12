extends RefCounted


static func directory(experiment: String) -> String:
	return ProjectSettings.globalize_path("res://").path_join("../../artifacts/local/exp").path_join(experiment).simplify_path()


static func write(path: String, text: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok
