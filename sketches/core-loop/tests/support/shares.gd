extends RefCounted

# One long test told over several files, so that each stays under the runner's limit. The first file holds the test and
# names them all; every other extends it, says its own limit and nothing else. Which file runs decides the share.
const T := preload("res://tests/support/t.gd")
const TESTS := "res://tests/"
const NAMELESS := "a share without its file"


# The name a test's verdict goes by: its own file's, not that of the file it extends.
static func suite(test: Object) -> String:
	var script: Script = test.get_script()
	if script.resource_path == "":
		_stop(test)
		return NAMELESS
	return script.resource_path.get_file().get_basename()


# Started from its text, as a shared start does, a test has no file and cannot know its share. It would play another
# file's checks or none, so it ends red here, before its first check.
static func _stop(test: Object) -> void:
	print("[a share knows its file] this test is told over several files and was started without its own; put solo in its first line: # smoke: solo -> FAIL")
	print("%s: FAIL (1 of 1 checks)" % NAMELESS)
	test.call_deferred("end_early" if test.has_method("end_early") else "quit", 1)


static func mine(test: Object, files: Array) -> int:
	return files.find(suite(test))


# A file that went missing takes its checks along without a word, and so does a share that no file was made for.
static func all_there(t: T, files: Array, shares := files.size()) -> void:
	var missing := files.filter(func(file: String) -> bool: return not FileAccess.file_exists(TESTS + file + ".gd"))
	var _whole := t.eq("every share has its file", [files.size(), missing], [shares, []])


# For a test that names what each file plays, {file: [parts]}: no part is lost, none is played twice, every file is there.
static func check_whole(t: T, shares: Dictionary, parts: Array) -> void:
	var run := []
	for file: String in shares:
		run.append_array(shares[file])
	run.sort()
	var all := parts.duplicate()
	all.sort()
	var _whole := t.eq("the files together play every part once", run, all)
	all_there(t, shares.keys())
