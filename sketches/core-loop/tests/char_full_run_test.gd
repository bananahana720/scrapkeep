extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")

# The scripted full run (spine_run_test) reaches the summary for every class, not only
# the engineer it runs as by default. Each other class runs the same script in its own
# headless process with "--class=N", so the run is the real flow from title to summary.
#
# Evidence limit: calm scripted runs through the seams; they say nothing about feel or
# about fighting as the class.

const CLASSES := [1, 2]
const TIMEOUT_S := 300.0


func _initialize() -> void:
	var jobs := []
	for index in CLASSES:
		jobs.append({"script": "res://tests/spine_run_test.gd", "fps": 15, "args": ["--class=%d" % index]})
	var results := ChildRuns.run(jobs, TIMEOUT_S, 2)
	var failures := 0
	var verdict_line := RegEx.create_from_string("^spine_run_test: (PASS|FAIL)\\b")
	for i in CLASSES.size():
		var index: int = CLASSES[i]
		var result: Dictionary = results[i]
		var code: int = result["code"]
		var text := String(result["log"])
		var verdict := ""
		for line in text.split("\n"):
			if verdict_line.search(line) != null:
				verdict = line
		var ok: bool = code == 0 and not result["timed_out"] and verdict.begins_with("spine_run_test: PASS") and not text.contains("SCRIPT ERROR")
		if not ok:
			failures += 1
			for line in text.split("\n"):
				if line.contains("-> FAIL") or line.contains("SCRIPT ERROR"):
					print("  ", line)
		print("[class %d full run] exit %d, %s -> %s" % [index, code, verdict if verdict != "" else "no verdict", "PASS" if ok else "FAIL"])
	print("char_full_run_test: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(0 if failures == 0 else 1)
