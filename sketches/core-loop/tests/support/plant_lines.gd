extends RefCounted

const T := preload("res://tests/support/t.gd")


# Takes a line out of the game, or puts a wrong one in, for each planted fault the command asks for. `plants` holds
# flag: [script, line, line instead]. Call it before anything of that script is made.
static func lay(plants: Dictionary) -> void:
	for flag: String in plants:
		if T.plant_active(flag):
			var row: Array = plants[flag]
			var script: GDScript = load(row[0])
			var line: String = row[1]
			assert(script.source_code.contains(line), "the planted line is gone")
			script.source_code = script.source_code.replace(line, row[2])
			@warning_ignore("return_value_discarded")
			script.reload()
