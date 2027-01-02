extends SceneTree

# godot --headless --path . --script res://tools/ship_shaders.gd -- --out=FILE
# Writes the whole list of materials an export ships finished shaders for. Every export does this for itself.
# godot --headless --path . --script res://tools/ship_shaders.gd -- DIR
# Adds the shader texts tools/unshipped_shaders.gd left in DIR to the materials that only play shows.

const Collector := preload("res://tools/code_materials.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var at := OS.get_cmdline_user_args()[0]
	var collector := Collector.new()
	root.add_child(collector)
	if at.begins_with("--out="):
		quit(0 if collector.save_whole(at.trim_prefix("--out=")) == OK else 1)
		return
	for file in DirAccess.get_files_at(at):
		collector.take_text(FileAccess.get_file_as_string(at.path_join(file)))
	collector.save()
	quit()
