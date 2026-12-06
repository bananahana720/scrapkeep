extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--child-xfail"):
		var sub := T.new("sub_xfail")
		sub.check("normal check", true)
		sub.skip("missing asset", "no ogg")
		var r_fail := sub.known_failure("open bug", false, "still broken")
		var r_pass := sub.known_failure("fixed bug", true, "now works")
		print("COUNTS checks=%d failures=%d skips=%d xfail=%d xpass=%d r_fail=%s r_pass=%s plant=%s" % [
			sub.checks, sub.failures, sub.skips, sub.known_failures, sub.newly_passing, r_fail, r_pass, T.plant_active("--plant-probe")])
		quit(sub.verdict())
		return

	var t := T.new("t_known_failure_test")
	t.check("plant_active returns false for absent flag", not T.plant_active("--nonexistent-plant-flag"))
	var base := OS.get_user_data_dir().path_join("t-known-failure-%d" % OS.get_process_id())
	var results := ChildRuns.run([{
		"script": "res://tests/t_known_failure_test.gd",
		"home": base.path_join("home"),
		"args": ["--child-xfail", "--plant-probe"],
	}], 30.0)
	var res: Dictionary = results[0]
	var log_text := String(res["log"])
	t.check("child ran clean", res["code"] == 0 and not res["timed_out"], "code=%s" % res["code"])
	t.check("child counts and plant_active match",
		log_text.contains("COUNTS checks=1 failures=0 skips=1 xfail=1 xpass=1 r_fail=false r_pass=true plant=true"),
		"child counts mismatch")
	t.check("skip prints SKIP line", log_text.contains("SKIP missing asset (no ogg)"))
	t.check("known_failure(false) prints XFAIL without -> FAIL",
		log_text.contains("XFAIL [open bug] still broken") and not log_text.contains("open bug] still broken -> FAIL"))
	t.check("known_failure(true) prints XPASS without -> PASS",
		log_text.contains("XPASS [fixed bug] now works") and not log_text.contains("fixed bug] now works -> PASS"))
	t.check("verdict line includes skipped, xfail, and xpass counts",
		log_text.contains("sub_xfail: PASS (1 checks, 1 skipped, 1 xfail, 1 xpass)"),
		"verdict line mismatch")
	ChildRuns.remove_tree(base)
	quit(t.verdict())
