extends RefCounted

const TeardownNoise := preload("res://tests/support/teardown_noise.gd")
const CHILD_MEMORY_B := 1024 * 1024 * 1024
const UNKNOWN_MEMORY_CHILDREN := 8
const STALL_MS := 10000


# Other work shares the machine, so one test's children take at most half of the memory that is
# free when it starts, however many its caller asks for. A child game holds up to about 750 MB.
static func memory_ceiling(available_b: int) -> int:
	return UNKNOWN_MEMORY_CHILDREN if available_b <= 0 else maxi(2, available_b / 2 / CHILD_MEMORY_B)


# OS.get_memory_info() adds free swap to "available", so Linux reads the kernel's own figure.
static func free_memory_b() -> int:
	var file := FileAccess.open("/proc/meminfo", FileAccess.READ)
	while file != null and not file.eof_reached():
		var line := file.get_line()
		if line.begins_with("MemAvailable:"):
			return int(line.get_slice(":", 1).strip_edges().get_slice(" ", 0)) * 1024
	var info := OS.get_memory_info()
	return mini(int(info.get("available", -1)), int(info.get("physical", -1)))


static func at_once(asked: int) -> int:
	return clampi(asked, 1, memory_ceiling(free_memory_b()))


# A clock regression can elapse wall time without advancing the caller's scene tree.
static func elapse_wall(msec: int) -> void:
	OS.delay_msec(msec)


# Runs headless child scripts side by side, each at a fixed 90 fps (the physics rate, so
# the same ticks as real time, but not held to the clock) and logging to its own file.
# Returns one {code, log, timed_out, seconds} per job, in order. A job is {script, args}, and `fps` if not 90.
# With parallel > 0, at most that many children run at once, each starting as one ends, and
# timeout_s runs from each child's own start; at 0 every child starts together. memory_ceiling
# lowers both. A child past timeout_s is stopped once it has also used timeout_s of processor time or
# has used none for STALL_MS, so a child that only waits its turn on a busy machine is left to finish.
static func run(jobs: Array, timeout_s: float, parallel := 0) -> Array:
	var project := ProjectSettings.globalize_path("res://")
	var dir := OS.get_user_data_dir().path_join("tree-children-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	var running := []
	var limit := at_once(jobs.size() if parallel <= 0 else parallel)
	var next := 0
	while next < jobs.size() or running.any(func(r): return r["live"]):
		for r in running.filter(func(r): return r["live"]):
			# A child that never started (pid -1) must not reach waitpid(-1) or kill(-1).
			r["timed_out"] = r["pid"] > 0 and OS.is_process_running(r["pid"])
			if not r["timed_out"]:
				r["live"] = false
			elif _over_limit(r, timeout_s):
				OS.kill(r["pid"])
				r["live"] = false
			if not r["live"]:
				r["seconds"] = (Time.get_ticks_msec() - r["start"]) / 1000.0
		while next < jobs.size() and running.filter(func(r): return r["live"]).size() < limit:
			var run_job: Dictionary = jobs[next].duplicate()
			if String(run_job.get("home", "")) == "" and not bool(run_job.get("inherit_home", false)):
				run_job["home"] = dir.path_join("home-%d" % next)
			running.append(_start(run_job, dir.path_join("child-%d.log" % next), project))
			next += 1
		OS.delay_msec(200)
	var out := []
	for r in running:
		var timed_out: bool = r["timed_out"]
		out.append({"code": -1 if timed_out or r["pid"] <= 0 else OS.get_process_exit_code(r["pid"]),
			"log": FileAccess.get_file_as_string(r["log"]), "timed_out": timed_out, "seconds": r.get("seconds", 0.0)})
	remove_tree(dir)
	return out


static func _over_limit(r: Dictionary, timeout_s: float) -> bool:
	var now := Time.get_ticks_msec()
	var used := cpu_seconds(r["pid"])
	if used < 0.0:
		return now - r["start"] >= timeout_s * 1000.0
	if used > r.get("cpu", -1.0):
		r["cpu"] = used
		r["cpu_at"] = now
	return now - r["start"] >= timeout_s * 1000.0 and (used >= timeout_s or now - r["cpu_at"] >= STALL_MS)


# User plus system time of a live process, or -1 where the machine has no /proc (macOS).
static func cpu_seconds(pid: int) -> float:
	var file := FileAccess.open("/proc/%d/stat" % pid, FileAccess.READ)
	if file == null:
		return -1.0
	var line := file.get_line()
	var fields := line.substr(line.rfind(")") + 2).split(" ")
	return (int(fields[11]) + int(fields[12])) / 100.0 if fields.size() > 12 else -1.0


static func _is_link(path: String) -> bool:
	var clean := path.rstrip("/")
	if clean == "" or clean == "/":
		return false
	var da := DirAccess.open(clean.get_base_dir())
	return da != null and da.is_link(clean.get_file())


static func remove_tree(path: String) -> void:
	var root_dir := OS.get_user_data_dir().simplify_path().rstrip("/")
	var root_prefix := root_dir + "/"
	var norm := path.simplify_path().rstrip("/")
	if path == "" or norm == "" or path.contains("..") or norm.contains("..") or not norm.begins_with(root_prefix):
		return
	var cur := root_dir
	for seg in norm.trim_prefix(root_prefix).split("/", false):
		cur = cur.path_join(seg)
		if _is_link(cur):
			if cur == norm:
				DirAccess.remove_absolute(norm)
			return
	if not DirAccess.dir_exists_absolute(norm):
		return
	var da := DirAccess.open(norm)
	for sub in DirAccess.get_directories_at(norm):
		var sub_path := norm.path_join(sub)
		if da != null and da.is_link(sub):
			DirAccess.remove_absolute(sub_path)
		else:
			remove_tree(sub_path)
	for file in DirAccess.get_files_at(norm):
		DirAccess.remove_absolute(norm.path_join(file))
	DirAccess.remove_absolute(norm)


static func ensure_home_dirs(home: String) -> void:
	for dir in ["data", "config", "cache"]:
		DirAccess.make_dir_recursive_absolute(home.path_join(dir))


static func home_env(home: String) -> Array:
	var env := ["XDG_DATA_HOME=" + home.path_join("data"), "XDG_CONFIG_HOME=" + home.path_join("config"),
		"XDG_CACHE_HOME=" + home.path_join("cache")]
	if OS.get_name() == "macOS":
		env.append("HOME=" + home.path_join("data"))
	return env


static func home_env_dict(home: String) -> Dictionary:
	var env := {
		"XDG_DATA_HOME": home.path_join("data"),
		"XDG_CONFIG_HOME": home.path_join("config"),
		"XDG_CACHE_HOME": home.path_join("cache"),
	}
	if OS.get_name() == "macOS":
		env["HOME"] = home.path_join("data")
	return env


# The folder inside a child's data folder that holds one folder per project (the child's user://).
static func userdata_root(data: String) -> String:
	return data.path_join("Library/Application Support/godot/app_userdata" if OS.get_name() == "macOS" else "godot/app_userdata")


# Launches the game itself (the main scene, no --script) once a job, at most `parallel` at a time, each
# with its own XDG data, config and cache under `base` and its own log, as a player's install has. A job
# is {name, args}; args follow "--" (the game's launch flags). Returns one {code, timed_out, seconds,
# text, data} per job, in order: text is the child's log and data its XDG data folder, left in place
# for the caller to read saves from. timeout_s runs from each child's own start; budget_s (when over 0)
# is the wall all the children share from the first start, so a late child's hang is still killed
# inside the caller's own limit: at the budget every live child is killed and none left is started
# (both read as timed_out).
static func run_launched(jobs: Array, base: String, timeout_s: float, parallel: int, budget_s := 0.0) -> Array:
	var project := ProjectSettings.globalize_path("res://")
	var began := Time.get_ticks_msec()
	var runs := []
	for job in jobs:
		var home := base.path_join(String(job["name"]))
		for dir in ["data", "config", "cache"]:
			DirAccess.make_dir_recursive_absolute(home.path_join(dir))
		runs.append({"args": job.get("args", []), "home": home, "log": home.path_join("run.log"), "pid": 0, "start": 0, "live": false,
			"done": false, "timed_out": false, "seconds": 0.0})
	var next := 0
	var limit := at_once(parallel)
	while runs.any(func(r): return not r["done"]):
		for r in runs.filter(func(r): return r["live"]):
			var running: bool = OS.is_process_running(r["pid"])
			r["seconds"] = (Time.get_ticks_msec() - int(r["start"])) / 1000.0
			if running and r["seconds"] < timeout_s and not _spent(began, budget_s):
				continue
			if running:
				OS.kill(r["pid"])
				r["timed_out"] = true
			r["live"] = false
			r["done"] = true
		while next < runs.size() and runs.filter(func(r): return r["live"]).size() < limit:
			var r: Dictionary = runs[next]
			next += 1
			if _spent(began, budget_s):
				r["timed_out"] = true
				r["done"] = true
				continue
			var home: String = r["home"]
			var args: Array = home_env(home) + [OS.get_executable_path(), "--headless", "--fixed-fps", "90",
				"--log-file", r["log"], "--path", project, "--"] + r["args"]
			r["pid"] = OS.create_process("env", PackedStringArray(args))
			r["start"] = Time.get_ticks_msec()
			# A child that never started (pid -1) must not reach waitpid(-1) or kill(-1).
			r["live"] = r["pid"] > 0
			r["done"] = r["pid"] <= 0
		OS.delay_msec(250)
	var out := []
	for r in runs:
		out.append({"code": -1 if r["timed_out"] or r["pid"] <= 0 else OS.get_process_exit_code(r["pid"]), "timed_out": r["timed_out"],
			"seconds": r["seconds"], "text": FileAccess.get_file_as_string(r["log"]), "data": String(r["home"]).path_join("data")})
	return out


# run_launched, then one second go, inside the same wall budget, for each job whose first result
# settled.call(result) calls false and for which again.call(job) gives a job ({name, args}; null
# for a job that gets no second go). settled is the caller's rule for a result that stands as it
# is, good or bad: only the endings the caller names as play (not a fault) earn a second go.
# Returns {"first": the results in job order, "again": {job index: its second result}}. A second
# go started with the budget spent reads as timed_out.
static func run_launched_twice(jobs: Array, base: String, timeout_s: float, parallel: int, budget_s: float, settled: Callable, again: Callable) -> Dictionary:
	var began := Time.get_ticks_msec()
	var out := {"first": run_launched(jobs, base, timeout_s, parallel, budget_s), "again": {}}
	var redo := []
	var at := []
	for i in jobs.size():
		var job = null if settled.call(out["first"][i]) else again.call(jobs[i])
		if job != null:
			redo.append(job)
			at.append(i)
	if redo.is_empty():
		return out
	# What is left of the budget; never 0, which run_launched reads as no wall at all.
	var left := maxf(1.0, budget_s - (Time.get_ticks_msec() - began) / 1000.0)
	var second := run_launched(redo, base, timeout_s, parallel, left)
	for k in redo.size():
		out["again"][at[k]] = second[k]
	return out


static func _spent(began: int, budget_s: float) -> bool:
	return budget_s > 0.0 and (Time.get_ticks_msec() - began) / 1000.0 >= budget_s


static func run_shared(jobs: Array, budget_s: float) -> Array:
	var started := Time.get_ticks_msec()
	var out := []
	for i in jobs.size():
		var job: Dictionary = jobs[i]
		var wall := (budget_s - (Time.get_ticks_msec() - started) / 1000.0) / (jobs.size() - i)
		var child_start := Time.get_ticks_msec()
		var result: Dictionary = run([job], wall)[0]
		result["seconds"] = (Time.get_ticks_msec() - child_start) / 1000.0
		result["wall"] = wall
		out.append(result)
	return out


static func _start(job: Dictionary, log_path: String, project: String) -> Dictionary:
	var args: Array = ["--headless", "--fixed-fps", str(job.get("fps", 90)), "--log-file", log_path, "--path", project,
		"--script", job["script"], "--"] + job.get("args", [])
	if job["script"] in ["res://tools/bot_run.gd", "res://tools/posture_sweep.gd",
		"res://tests/posture_bands_mind_test.gd", "res://tests/posture_bands_swarm_test.gd"]:
		args.append("--gate=1")
	var env_words: Array = []
	var home := String(job.get("home", ""))
	if home != "":
		ensure_home_dirs(home)
		env_words.append_array(home_env(home))
	var extra_env = job.get("env", {})
	if extra_env is Dictionary:
		for key in extra_env:
			env_words.append("%s=%s" % [String(key), String(extra_env[key])])
	var pid := -1
	if env_words.is_empty():
		pid = OS.create_process(OS.get_executable_path(), PackedStringArray(args))
	else:
		var cmd_args: Array = env_words + [OS.get_executable_path()] + args
		pid = OS.create_process("env", PackedStringArray(cmd_args))
	return {"pid": pid, "log": log_path,
		"start": Time.get_ticks_msec(), "live": pid > 0, "timed_out": false}


# The child's check lines and verdict, and any script error it logged.
static func summary(result: Dictionary) -> Dictionary:
	var checks := []
	var errors := []
	var verdict := ""
	var verdict_line := RegEx.create_from_string("^[\\w.-]+( \\([^)]*\\))?: (PASS|FAIL)\\b")
	for line in String(result["log"]).split("\n"):
		if line.begins_with("["):
			checks.append(line)
		elif (line.contains("SCRIPT ERROR") or line.begins_with("ERROR")) and not TeardownNoise.is_noise(line):
			errors.append(line.strip_edges())
		elif verdict_line.search(line) != null:
			# A trailing note after PASS is dropped, so callers can still test ends_with(": PASS").
			var found := verdict_line.search(line)
			verdict = found.get_string() if found.get_string(2) == "PASS" else line.strip_edges()
	return {"checks": checks, "errors": errors, "verdict": verdict}
