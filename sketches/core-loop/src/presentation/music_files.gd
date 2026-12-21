extends RefCounted


static func resolve(path: String, sidecar_dir := "", stand_in_dir := "") -> String:
	if path == "":
		return ""
	var prefix := "res://assets/music_ace/"
	if stand_in_dir != "" and path.begins_with(prefix):
		var stand_in := ProjectSettings.globalize_path(stand_in_dir.path_join(path.trim_prefix(prefix)))
		if FileAccess.file_exists(stand_in):
			return stand_in
	var source := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(source):
		return source
	if path.begins_with(prefix):
		var base := sidecar_dir if sidecar_dir != "" else OS.get_executable_path().get_base_dir()
		var sidecar := base.path_join("music_ace").path_join(path.trim_prefix(prefix))
		if FileAccess.file_exists(sidecar):
			return sidecar
	return ""
