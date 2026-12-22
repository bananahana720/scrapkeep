extends SceneTree

## Loads each script named in a list file and reports how far it came.
## Run it through `npm run sketch:load`, which reads the errors Godot prints.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var budget_ms := int(args[1]) * 1000
	var started := Time.get_ticks_msec()
	var done := 0
	# Held, so a script several others use is compiled once.
	var held: Array[Resource] = []
	for path in FileAccess.get_file_as_string(args[0]).split("\n", false):
		if Time.get_ticks_msec() - started > budget_ms:
			break
		held.append(ResourceLoader.load(path))
		done += 1
		print("LOADED %d" % done)
	quit(0)
