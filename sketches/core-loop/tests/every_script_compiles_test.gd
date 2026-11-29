extends SceneTree

const T := preload("res://tests/support/t.gd")

const CHILD := "res://tests/support/every_script_compiles_child.gd"
const ROOTS: Array[String] = ["res://src", "res://tools", "res://tests"]
const PASSED := "every_script_compiles_child: PASS"
const FAILED := "every_script_compiles_child: FAIL"
const FAIL_TAIL := " -> FAIL"
const CLEAN := "extends RefCounted\n\nconst Groups := preload(\"res://src/core/groups.gd\")\n\n\nfunc group() -> String:\n\treturn Groups.FLOURISH_AVOID\n"
const MISSING_NAME := "extends RefCounted\n\nconst Groups := preload(\"res://src/core/groups.gd\")\n\n\nfunc group() -> String:\n\treturn Groups.NOT_DECLARED\n"
const SYNTAX_ERROR := "extends RefCounted\n\n\nfunc broken(:\n\treturn 1\n"

var _t := T.new("every_script_compiles_test")


func _initialize() -> void:
	_check_tree()
	_check_scratch()
	_check_reads_nothing()
	quit(_t.verdict())


func _check_tree() -> void:
	var run := _run(ROOTS)
	for row in run.fails:
		_t.check(row[0], false, row[1])
	var ok: bool = run.code == 0 and run.text.contains(PASSED)
	_t.check("every script under src, tools and tests compiles", ok,
			"exit %d" % run.code if ok else "exit %d %s" % [run.code, run.text.right(400).replace("\n", " | ")])


func _check_scratch() -> void:
	var mixed := _scratch("mixed", {"clean.gd": CLEAN, "missing_name.gd": MISSING_NAME, "syntax_error.gd": SYNTAX_ERROR})
	var run := _run([mixed])
	var missing := mixed.path_join("missing_name.gd")
	var syntax := mixed.path_join("syntax_error.gd")
	_t.eq("the check names exactly the two scratch scripts that do not compile", run.fails.map(func(row): return row[0]), [missing, syntax])
	_t.check("a name a preloaded script does not declare is named with its line",
			_detail(run, missing).begins_with(missing + ":7: ") and _detail(run, missing).contains("Cannot find member \"NOT_DECLARED\""), _detail(run, missing))
	_t.check("the syntax error is named with its line",
			_detail(run, syntax).begins_with(syntax + ":4: Parse Error"), _detail(run, syntax))
	_t.check("the scratch run read all three scripts and failed",
			run.code == 1 and run.text.contains("[scripts read] 3 -> PASS") and run.text.contains(FAILED), "exit %d" % run.code)
	var clean := _run([_scratch("clean", {"clean.gd": CLEAN})])
	_t.check("a folder of one clean script passes",
			clean.code == 0 and clean.fails.is_empty() and clean.text.contains(PASSED), "exit %d %s" % [clean.code, clean.fails])


func _check_reads_nothing() -> void:
	var empty := _scratch("empty", {})
	var absent := empty.path_join("absent")
	for case in [
		[[], "source scan has roots"],
		[[empty], "source scan finds scripts under " + empty],
		[[absent], "source scan opens " + absent],
	]:
		var run := _run(case[0])
		_t.check("the check fails when it reads nothing: " + case[1],
				run.code == 1 and run.fails.any(func(row): return row[0] == case[1]) and run.text.contains(FAILED),
				"exit %d %s" % [run.code, run.fails])


func _scratch(name: String, files: Dictionary) -> String:
	var dir := ProjectSettings.globalize_path("user://test-%d/every_script_compiles/%s" % [OS.get_process_id(), name])
	var made := DirAccess.make_dir_recursive_absolute(dir)
	_t.check("scratch folder %s is made" % name, made == OK, "error %d" % made)
	for file in files:
		var out := FileAccess.open(dir.path_join(file), FileAccess.WRITE)
		_t.check("scratch script %s is written" % file, out != null, "error %d" % FileAccess.get_open_error())
		if out != null:
			out.store_string(files[file])
			out.close()
	return dir


func _run(roots: Array) -> Dictionary:
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", CHILD, "--"]
	args.append_array(roots)
	var out := []
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	var text := "\n".join(out)
	var fails := []
	for line in text.split("\n"):
		var cut := line.find("] ")
		if line.begins_with("[") and line.ends_with(FAIL_TAIL) and cut > 0:
			fails.append([line.substr(1, cut - 1), line.substr(cut + 2, line.length() - cut - 2 - FAIL_TAIL.length())])
	return {"code": code, "text": text, "fails": fails}


func _detail(run: Dictionary, path: String) -> String:
	for row in run.fails:
		if row[0] == path:
			return row[1]
	return ""
