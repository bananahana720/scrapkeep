# smoke: solo timeout=90s (three small children, one held for its limit and the stall time)
extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")
const SELF := "res://tests/child_runs_limit_test.gd"

# ChildRuns stops a child that hangs, whether it spins or blocks, and lets a child finish that is only
# starved of processor time: LIMIT_S counts the child's own work, not the wall clock.

const LIMIT_S := 4.0
const STARVED_NAPS := 45
const WORK_PER_NAP := 400000


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--child="):
			_child(arg.trim_prefix("--child="))
			return
	var t := T.new("child_runs_limit_test")
	var jobs := []
	for kind in ["starved", "spins", "blocks"]:
		jobs.append({"script": SELF, "args": ["--child=" + kind]})
	var results := ChildRuns.run(jobs, LIMIT_S)
	var measured := ChildRuns.cpu_seconds(OS.get_process_id()) >= 0.0
	t.check("a starved child finishes past the limit", results[0]["timed_out"] == not measured and (not measured
		or results[0]["code"] == 0 and results[0]["seconds"] > LIMIT_S), _text(results[0]))
	t.check("a child that spins is stopped", results[1]["timed_out"] and results[1]["seconds"] >= LIMIT_S, _text(results[1]))
	t.check("a child that blocks is stopped", results[2]["timed_out"] and results[2]["seconds"] >= LIMIT_S, _text(results[2]))
	quit(t.verdict())


func _text(result: Dictionary) -> String:
	return "exit %d, timed out %s, %.1f s" % [result["code"], result["timed_out"], result["seconds"]]


func _child(kind: String) -> void:
	var naps := 0
	while kind != "starved" or naps < STARVED_NAPS:
		if kind == "blocks":
			ChildRuns.elapse_wall(600000)
		if kind == "starved":
			ChildRuns.elapse_wall(200)
			# The slice a busy machine still gives it: with none at all it would be a child that blocks.
			for i in WORK_PER_NAP:
				pass
			naps += 1
	quit(0)
