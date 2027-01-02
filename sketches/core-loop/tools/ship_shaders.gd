extends SceneTree

# godot --headless --path . --script res://tools/ship_shaders.gd [-- DIR]
# Brings the materials the export reads up to date with the code, which needs no play, and adds the shader texts tools/unshipped_shaders.gd left in DIR.

const Collector := preload("res://tools/code_materials.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var collector := Collector.new()
	root.add_child(collector)
	collector.bring_up_to_date()
	for folder in OS.get_cmdline_user_args():
		for file in DirAccess.get_files_at(folder):
			collector.take_text(FileAccess.get_file_as_string(folder.path_join(file)))
	collector.save()
	quit()
