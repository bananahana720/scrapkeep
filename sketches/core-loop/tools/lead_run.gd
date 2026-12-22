extends SceneTree

# godot --headless --path sketches/core-loop --script res://tools/lead_run.gd
# Prints lead_table.gd's lines.


func _initialize() -> void:
	load("res://tools/lead_table.gd").report()
	quit()
