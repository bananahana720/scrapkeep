extends RefCounted

var suite := ""
var checks := 0
var failures := 0
var skips := 0
var known_failures := 0
var newly_passing := 0


func _init(suite_name: String = "") -> void:
	suite = suite_name


static func plant_active(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args()


static func remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for sub in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


func check(label: String, ok: bool, detail: String = "") -> bool:
	checks += 1
	if not ok:
		failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])
	return ok


# A check this run could not make (a gitignored asset, a device). It prints a SKIP line and
# the verdict counts it, so a pass with skips never reads as a full pass.
func skip(label: String, reason: String) -> void:
	skips += 1
	print("SKIP %s (%s)" % [label, reason])


# An open-problem check kept separate from skip() and -> PASS/FAIL so countChecks() never
# confuses it with a pass/fail check while sketch-fast can report XFAIL and newly passing XPASS.
func known_failure(label: String, ok: bool, detail: String = "") -> bool:
	if ok:
		newly_passing += 1
		print("XPASS [%s]%s" % [label, " " + detail if detail != "" else ""])
	else:
		known_failures += 1
		print("XFAIL [%s]%s" % [label, " " + detail if detail != "" else ""])
	return ok


func eq(label: String, got, want) -> bool:
	var comparable: bool = typeof(got) == typeof(want) or got == null or want == null \
		or ((got is int or got is float) and (want is int or want is float)) \
		or ((got is String or got is StringName) and (want is String or want is StringName))
	if comparable and got == want:
		return check(label, true)
	return check(label, false, "got %s, want %s" % [_value(got), _value(want)])


static func _value(value) -> String:
	return var_to_str(value) if value is String or value is StringName else str(value)


func near(label: String, got: float, want: float, tolerance: float = 0.0001) -> bool:
	return check(label, absf(got - want) <= tolerance, "got %s, want %s within %s" % [got, want, tolerance])


func verdict() -> int:
	var notes: Array[String] = []
	if skips > 0:
		notes.append("%d skipped" % skips)
	if known_failures > 0:
		notes.append("%d xfail" % known_failures)
	if newly_passing > 0:
		notes.append("%d xpass" % newly_passing)
	var extra := ", " + ", ".join(notes) if not notes.is_empty() else ""
	if failures == 0:
		print("%s: PASS (%d checks%s)" % [suite, checks, extra])
		return 0
	print("%s: FAIL (%d of %d checks%s)" % [suite, failures, checks, extra])
	return 1
