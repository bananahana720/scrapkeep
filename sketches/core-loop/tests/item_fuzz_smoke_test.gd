# smoke: timeout=300s (eight fixed-90-fps children of 20 s, bounded parallel batches)
extends SceneTree

# ChildRuns times each process in real seconds. The seeds themselves run on physics ticks.
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Triggers := preload("res://src/build/triggers.gd")
const SEEDS: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8]
const SECONDS := 20
const DEFAULT_CONCURRENCY := 4
const CHILD_TIMEOUT_S := 180.0
const OUTLIER := 3.0
const HARD := ["non_finite_ball", "non_finite_enemy", "bolts", "guard", "reduction"]
const HARD_PREFIXES := ["charges_", "floor_"]

var _failures := 0


func _child_jobs() -> int:
	var env_jobs := OS.get_environment("SMOKE_CHILD_JOBS").strip_edges()
	if env_jobs.is_valid_int() and int(env_jobs) >= 1:
		return mini(SEEDS.size(), int(env_jobs))
	return mini(DEFAULT_CONCURRENCY, maxi(1, OS.get_processor_count() / 2))


func _record(dir: String, expected: int) -> Dictionary:
	var file := FileAccess.open(dir.path_join("fuzz.ndjson"), FileAccess.READ)
	if file == null:
		return {}
	var row = JSON.parse_string(file.get_as_text().strip_edges())
	if row is Dictionary and int(row.get("seed", -1)) == expected:
		return row
	return {}


func _initialize() -> void:
	var out := OS.get_user_data_dir().path_join("item-fuzz-smoke-%d" % OS.get_process_id())
	var jobs: Array[Dictionary] = []
	var dirs: Array[String] = []
	for s in SEEDS:
		var dir := out.path_join("seed-%d" % s)
		dirs.append(dir)
		var home := dir.path_join("home")
		jobs.append({"script": "res://tools/item_fuzz.gd", "home": home,
			"env": {"CFFIXED_USER_HOME": home.path_join("data")} if OS.get_name() == "macOS" else {"HOME": home},
			"args": ["--child=1", "--seeds=%d" % s, "--seconds=%d" % SECONDS, "--out=" + dir]})
	var results := ChildRuns.run(jobs, CHILD_TIMEOUT_S, _child_jobs())
	var runs: Array[Dictionary] = []
	var code := 0
	var script_error := false
	for i in SEEDS.size():
		var result: Dictionary = results[i]
		var status := 124 if result.timed_out else int(result.code)
		var record := _record(dirs[i], SEEDS[i])
		if not record.is_empty():
			runs.append(record)
		var crashed := String(result.log).contains("SCRIPT ERROR")
		script_error = script_error or crashed
		if status != 0 or crashed or record.is_empty():
			print("[seed %d] exit %d, record %s, script error %s" % [SEEDS[i], status, not record.is_empty(), crashed])
			if code == 0:
				code = status if status != 0 else 1
	ChildRuns.remove_tree(out)

	var hard: Array = []
	var soft: Array = []
	var natural := {}
	var injected := {}
	for r in runs:
		for k in r["natural"]:
			natural[k] = true
		for k in r["injected"]:
			injected[k] = true
		for a in r["anomalies"]:
			if a["kind"] in HARD or HARD_PREFIXES.any(func(p): return String(a["kind"]).begins_with(p)):
				hard.append("seed %d %s %s" % [int(a["seed"]), a["kind"], a["reading"]])
			else:
				soft.append("seed %d %s %s" % [int(a["seed"]), a["kind"], a["reading"]])
	# Mirror item_fuzz.gd cross-seed outlier detection across all 8 seeds.
	var buckets := {}
	for r in runs:
		var key := int(r["size"]) / 3
		var list: Array = buckets.get(key, [])
		list.append(r)
		buckets[key] = list
	for key in buckets:
		var list: Array = buckets[key]
		if list.size() < 5:
			continue
		for stat in ["peak_speed", "kills"]:
			var values: Array = list.map(func(r): return float(r[stat]))
			values.sort()
			var median: float = values[values.size() / 2]
			if median <= 0.0:
				continue
			for r in list:
				if float(r[stat]) > OUTLIER * median:
					soft.append("seed %d outlier_%s %s" % [int(r["seed"]), stat, r[stat]])

	var seconds_ok := runs.all(func(r): return int(r["ticks"]) >= SECONDS * 90 or String(r["ended"]) != "")
	var covered := {}
	for k in natural:
		covered[k] = true
	for k in injected:
		covered[k] = true
	_report("fuzz slice ran", code == 0 and runs.size() == SEEDS.size() and not script_error and seconds_ok,
		"exit %d, %d seed records of %d s each, script error %s, every seed ran its span %s" % [code, runs.size(), SECONDS, script_error, seconds_ok])
	_report("every trigger reached", covered.size() == Triggers.NAMES.size() and Triggers.NAMES.all(func(k): return covered.has(k)),
		"%d of %d fired, %d naturally %s, %d by injection %s" % [covered.size(), Triggers.NAMES.size(),
			natural.size(), natural.keys(), injected.size(), injected.keys()])
	_report("hard invariants", hard.is_empty(), "violations %s" % [hard])
	print("[anomalies] %d soft anomalies for HAPPY-ACCIDENTS.md: %s -> PASS" % [soft.size(), soft])
	print("item_fuzz_smoke_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])
