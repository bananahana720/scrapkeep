extends SceneTree

# godot --headless --path . --script res://tools/ship_shaders.gd -- DIR
# Adds the shader texts tools/unshipped_shaders.gd left in DIR to the materials the export reads.

const Collector := preload("res://tools/code_materials.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var collector := Collector.new()
	root.add_child(collector)
	for file in DirAccess.get_files_at(folder):
		collector.take_text(FileAccess.get_file_as_string(folder.path_join(file)))
	collector.save()
	quit()
