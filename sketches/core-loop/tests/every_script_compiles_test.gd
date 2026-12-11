extends SceneTree

const T := preload("res://tests/support/t.gd")

const CHILD := "res://tests/support/every_script_compiles_child.gd"
const ROOTS: Array[String] = ["res://src", "res://tools", "res://tests"]
const MAX_WORKERS := 4
const PASSED := "every_script_compiles_child: PASS"
const FAILED := "every_script_compiles_child: FAIL"
const FAIL_TAIL := " -> FAIL"
const CLEAN := "extends RefCounted\n\nconst Groups := preload(\"res://src/core/groups.gd\")\n\n\nfunc group() -> String:\n\treturn Groups.FLOURISH_AVOID\n"
const MISSING_NAME := "extends RefCounted\n\nconst Groups := preload(\"res://src/core/groups.gd\")\n\n\nfunc group() -> String:\n\treturn Groups.NOT_DECLARED\n"
const SYNTAX_ERROR := "extends RefCounted\n\n\nfunc broken(:\n\treturn 1\n"

var _t := T.new("every_script_compiles_test")


func _initialize() -> void:
	var workers := _worker_count()
	var mixed := _scratch("mixed", {"clean.gd": CLEAN, "missing_name.gd": MISSING_NAME, "syntax_error.gd": SYNTAX_ERROR})
	var clean_dir := _scratch("clean", {"clean.gd": CLEAN})
	var empty := _scratch("empty", {})
	var absent := empty.path_join("absent")
	var tree_jobs: Array = []
	for i in workers:
		var args: Array = ["--shard=%d/%d" % [i + 1, workers]] if workers > 1 else []
		args.append_array(ROOTS)
		tree_jobs.append(args)
	var scratch_jobs: Array = [
		[mixed],
		[clean_dir],
		[],
		[empty],
		[absent],
	]
	var runs := _run_jobs(tree_jobs, scratch_jobs)
	_check_tree_runs(runs["tree"])
	_check_scratch_runs(mixed, runs["scratch"][0], runs["scratch"][1])
	_check_reads_nothing_runs(empty, absent, runs["scratch"].slice(2))
	quit(_t.verdict())


func _worker_count() -> int:
	var raw := OS.get_environment("SCRAPKEEP_COMPILE_WORKERS").strip_edges()
	if raw.is_valid_int():
		return clampi(int(raw), 1, MAX_WORKERS)
	var lanes := 1
	var lanes_raw := OS.get_environment("SCRAPKEEP_TEST_LANES").strip_edges()
	var smoke_jobs_raw := OS.get_environment("SMOKE_JOBS").strip_edges()
	if lanes_raw.is_valid_int():
		lanes = maxi(1, int(lanes_raw))
	elif smoke_jobs_raw.is_valid_int():
		lanes = maxi(1, int(smoke_jobs_raw))
	var share := int(floor(float(OS.get_processor_count()) / float(lanes)))
	return clampi(share, 1, MAX_WORKERS)


func _run_jobs(tree_jobs: Array, scratch_jobs: Array) -> Dictionary:
	var tree_out: Array = []
	tree_out.resize(tree_jobs.size())
	var scratch_out: Array = []
	scratch_out.resize(scratch_jobs.size())
	if tree_jobs.size() <= 1:
		for i in tree_jobs.size():
			tree_out[i] = _run(tree_jobs[i])
		for i in scratch_jobs.size():
			scratch_out[i] = _run(scratch_jobs[i])
		return {"tree": tree_out, "scratch": scratch_out}
	var tasks: Array[int] = []
	for i in tree_jobs.size():
		var job_args: Array = tree_jobs[i]
		tasks.append(WorkerThreadPool.add_task(func() -> void: tree_out[i] = _run(job_args)))
	tasks.append(WorkerThreadPool.add_task(func() -> void:
		for i in scratch_jobs.size():
			scratch_out[i] = _run(scratch_jobs[i])
	))
	for id in tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	return {"tree": tree_out, "scratch": scratch_out}


func _check_tree_runs(runs: Array) -> void:
	var ok := not runs.is_empty()
	var bad_detail := ""
	var total_read := 0
	for run in runs:
		for row in run.fails:
			_t.check(row[0], false, row[1])
		total_read += _scripts_read(run.text)
		if run.code != 0 or not run.text.contains(PASSED):
			ok = false
			if bad_detail == "":
				bad_detail = "exit %d %s" % [run.code, run.text.right(400).replace("\n", " | ")]
	ok = ok and total_read > 0
	_t.check("every script under src, tools and tests compiles", ok,
			"exit 0 (%d scripts across %d shards)" % [total_read, runs.size()] if ok else bad_detail)


func _check_scratch_runs(mixed: String, run: Dictionary, clean: Dictionary) -> void:
	var missing := mixed.path_join("missing_name.gd")
	var syntax := mixed.path_join("syntax_error.gd")
	_t.eq("the check names exactly the two scratch scripts that do not compile", run.fails.map(func(row): return row[0]), [missing, syntax])
	_t.check("a name a preloaded script does not declare is named with its line",
			_detail(run, missing).begins_with(missing + ":7: ") and _detail(run, missing).contains("Cannot find member \"NOT_DECLARED\""), _detail(run, missing))
	_t.check("the syntax error is named with its line",
			_detail(run, syntax).begins_with(syntax + ":4: Parse Error"), _detail(run, syntax))
	_t.check("the scratch run read all three scripts and failed",
			run.code == 1 and run.text.contains("[scripts read] 3 -> PASS") and run.text.contains(FAILED), "exit %d" % run.code)
	_t.check("a folder of one clean script passes",
			clean.code == 0 and clean.fails.is_empty() and clean.text.contains(PASSED), "exit %d %s" % [clean.code, clean.fails])


func _check_reads_nothing_runs(empty: String, absent: String, runs: Array) -> void:
	var labels := [
		"source scan has roots",
		"source scan finds scripts under " + empty,
		"source scan opens " + absent,
	]
	for i in labels.size():
		var run: Dictionary = runs[i]
		_t.check("the check fails when it reads nothing: " + labels[i],
				run.code == 1 and run.fails.any(func(row): return row[0] == labels[i]) and run.text.contains(FAILED),
				"exit %d %s" % [run.code, run.fails])


static func _scripts_read(text: String) -> int:
	for line in text.split("\n"):
		if line.begins_with("[scripts read] ") and line.ends_with(" -> PASS"):
			var raw := line.trim_prefix("[scripts read] ").trim_suffix(" -> PASS").strip_edges()
			if raw.is_valid_int():
				return int(raw)
	return 0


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
