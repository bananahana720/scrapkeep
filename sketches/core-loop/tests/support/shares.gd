extends RefCounted
# A test too long for one run is cut into files. The first file holds the test and SHARES: which file runs which parts.
# Every other file only extends it. The first file checks that no part is lost, none runs twice, and every file is there.

const T := preload("res://tests/support/t.gd")


# The name of the file that runs.
static func file_of(test: Object) -> String:
	var script: Script = test.get_script()
	return script.resource_path.get_file().get_basename()


static func check_whole(t: T, shares: Dictionary, parts: Array) -> void:
	var run := []
	var gone := []
	for file: String in shares:
		var share: Array = shares[file]
		run.append_array(share)
		if not ResourceLoader.exists("res://tests/%s.gd" % file):
			gone.append(file)
	run.sort()
	var all := parts.duplicate()
	all.sort()
	var _whole := t.check("the files together run every part once", run == all, "run %s of %s" % [run, all])
	var _there := t.check("every file with a share is there", gone.is_empty(), str(gone))
