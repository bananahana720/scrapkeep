extends RefCounted

# One long test told over several files, so that each stays under the runner's limit. The first file holds the test and
# names them all; every other extends it, says its own limit and nothing else. Which file runs decides the share.
const T := preload("res://tests/support/t.gd")
const TESTS := "res://tests/"


# The name a test's verdict goes by: its own file's, not that of the file it extends.
static func suite(test: Object) -> String:
	var script: Script = test.get_script()
	return script.resource_path.get_file().get_basename()


static func mine(test: Object, files: Array) -> int:
	return files.find(suite(test))


# A file that went missing takes its checks along without a word, and so does a share that no file was made for.
static func all_there(t: T, files: Array, shares := files.size()) -> void:
	var missing := files.filter(func(file: String) -> bool: return not FileAccess.file_exists(TESTS + file + ".gd"))
	var _whole := t.eq("every share has its file", [files.size(), missing], [shares, []])
