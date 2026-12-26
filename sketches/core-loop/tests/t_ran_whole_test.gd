extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")
const SOURCE := """
	t.check("one", true)
	if t.eq("two", 1, 1) and _t.near("three", 1.0, 1.0):
	# t.check("said in a comment", true)
	t.check("four", true)
"""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--child=none") or args.has("--child=skipped") or args.has("--child=one") or args.has("--child=mistyped"):
		_child(args)
		return
	var t := T.new("t_ran_whole_test")
	var park := PackedStringArray(["--table=park"])
	t.eq("a file's checks are counted by line and its comments are not", T.checks_held(SOURCE), 3)
	t.eq("the word that chooses the ground is not the test's own", T.own_words(["--table=park", "seated"]),
		PackedStringArray(["seated"]))
	t.check("no check at all is not a pass", T.too_few(0, 0, []) != "")
	t.check("a tenth of the checks is not a pass when only the ground was named", T.too_few(1, 10, park) != "")
	t.check("half of them is not", T.too_few(5, 10, park) != "")
	t.check("one of the two a file holds is not", T.too_few(1, 2, park) != "")
	t.eq("more than half is", T.too_few(6, 10, park), "")
	t.eq("the only check a file holds is", T.too_few(1, 1, park), "")
	t.eq("a part named in the test's own word is", T.too_few(1, 10, ["--table=park", "seated"]), "")
	t.eq("a run with no words is judged by its checks alone", T.too_few(1, 10, []), "")

	var texts := func(_game: bool) -> Array: return ["if \"--rate=\" in arg or '--deep' in args or \"--only=\" in arg or \"seated\" in parts: \"--plant-\" + kind, [\"far\", \"mass\"]"]
	t.eq("words the test, its parts or the runner know are no strangers", T.stray_words(
		["--table=park", "--rate=90", "--plant-far", "--mass=2", "--only=far", "seated", "skip1", "--deep", "3"], texts, ["skip0", "skip1"]), PackedStringArray())
	t.eq("a mistyped part, flag, row and first word are", T.stray_words(["seted", "--rate=90", "skip7", "--plant-fur", "--only=fur", "--dep"], texts, ["skip0"]),
		PackedStringArray(["seted", "skip7", "--plant-fur", "--only=fur", "--dep"]))

	var base := OS.get_user_data_dir().path_join("t-ran-whole-%d" % OS.get_process_id())
	var runs := []
	for made in ["none", "skipped", "one", "mistyped"]:
		runs.append(_run(base.path_join(made), ["--child=" + made] + (["sec" + "nd"] if made == "mistyped" else [])))
	ChildRuns.remove_tree(base)
	t.check("a test that checked nothing ends red", runs[0]["code"] == 1 and "ran whole" in String(runs[0]["log"]),
		"code %s" % runs[0]["code"])
	t.eq("a test that says why it could not check does not", runs[1]["code"], 0)
	t.eq("a test that checked something does not", runs[2]["code"], 0)
	t.check("a test asked for a part it does not have ends red", runs[3]["code"] == 1 and "nothing here is called secnd" in String(runs[3]["log"]),
		"code %s" % runs[3]["code"])
	quit(t.verdict())


# The red verdicts of these children are wanted, so they stay out of this test's own output, where the runner would
# read them as this test's verdict.
func _run(home: String, words: Array) -> Dictionary:
	ChildRuns.ensure_home_dirs(home)
	var said := []
	var code := OS.execute("env", PackedStringArray(ChildRuns.home_env(home) + [OS.get_executable_path(), "--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tests/t_ran_whole_test.gd", "--"] + words), said, true)
	return {"code": code, "log": "".join(said)}


func _child(args: PackedStringArray) -> void:
	var sub := T.new("t_ran_whole_test")
	if args.has("--child=skipped"):
		sub.skip("the sound", "the file is not here")
	elif args.has("--child=one") or args.has("--child=mistyped") and (sub.check("first", true) or T.plays("second")):
		sub.check("something", true)
	quit(sub.verdict())
