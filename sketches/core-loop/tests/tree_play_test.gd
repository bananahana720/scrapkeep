extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const ClassDef := preload("res://src/core/class_def.gd")

const BASE_TIMEOUT_S := 170.0
const PARALLEL := 3


static func _time_scale() -> float:
	var raw := OS.get_environment("SMOKE_TIME_SCALE")
	if raw.is_valid_float():
		return clampf(float(raw), 1.0, 4.0)
	return 1.0


func _initialize() -> void:
	var jobs := []
	for index in ClassDef.all().size():
		jobs.append({"script": "res://tests/trees/tree_play_run.gd", "args": ["--class=%d" % index]})
	var results := ChildRuns.run(jobs, BASE_TIMEOUT_S * _time_scale(), PARALLEL)
	var failures := 0
	for i in results.size():
		var s := ChildRuns.summary(results[i])
		var ok: bool = results[i]["code"] == 0 and String(s["verdict"]).ends_with(": PASS") and s["errors"].is_empty()
		if not ok:
			failures += 1
		for line in s["checks"]:
			print("  ", line)
		for line in s["errors"].slice(0, 12):
			print("  child: ", line)
		print("[class %d builds] exit %d%s, %s, %d script errors -> %s" % [i, results[i]["code"],
			" (timed out)" if results[i]["timed_out"] else "", s["verdict"] if s["verdict"] != "" else "no verdict",
			s["errors"].size(), "PASS" if ok else "FAIL"])
	print("tree_play_test: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(0 if failures == 0 else 1)
