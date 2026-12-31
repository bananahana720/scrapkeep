extends SceneTree
# guards: tests/support/t.gd verdict
# A test that prints a script error ends red by its own verdict, whoever started it and whatever it checked.
# crate_slot_test printed 122 of them and passed.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--child=clean") or args.has("--child=broken"):
		var sub := T.new("sub_errors")
		var _one := sub.check("one", true)
		if args.has("--child=broken"):
			_break()
		var _first := sub.verdict()
		quit(sub.verdict())
		return
	var t := T.new("t_script_errors_test")
	var base := OS.get_user_data_dir().path_join("t-script-errors-%d" % OS.get_process_id())
	var clean := _run(base.path_join("clean"), "--child=clean")
	var broken := _run(base.path_join("broken"), "--child=broken")
	ChildRuns.remove_tree(base)
	var _x := t.check("a test without a script error passes", clean["code"] == 0, "code %s" % clean["code"])
	_x = t.check("asking twice for the verdict is no error", not "ERROR" in String(clean["log"]))
	var said := String(broken["log"])
	_x = t.check("a test with one ends red though its checks passed", broken["code"] == 1 and "0 of 1 checks, 1 script errors" in said, "code %s" % broken["code"])
	_x = t.check("it says where the first one was", "first res://tests/t_script_errors_test.gd:" in said)
	_x = t.eq("a test that plants them says how many", T.planted_errors("# smoke: solo script-errors=3\nextends SceneTree"), 3)
	_x = t.eq("one that says nothing plants none", T.planted_errors("extends SceneTree"), 0)
	quit(t.verdict())


func _break() -> void:
	var nothing: Node = null
	nothing.queue_free()


# The error of the child is wanted, so its words stay out of this test's own output.
func _run(home: String, word: String) -> Dictionary:
	ChildRuns.ensure_home_dirs(home)
	var said: Array[String] = []
	var code := OS.execute("env", PackedStringArray(ChildRuns.home_env(home) + [OS.get_executable_path(), "--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tests/t_script_errors_test.gd", "--", word]), said, true)
	return {"code": code, "log": "".join(said)}
