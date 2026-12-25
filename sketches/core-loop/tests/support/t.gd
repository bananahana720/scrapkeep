extends RefCounted

const DID_NOT_RUN := 75
# Words of the game's own that a runner may add to any test. They choose the ground, never a part of the test.
const GAME_WORDS := ["--table="]
# With no word of its own a test runs whole: with a game's word added it makes more than this share of its checks. Half
# is too few: a file that holds two checks, the second in a loop, made only the first when it ran none of its parts.
const LEAST_SHARE := 0.5

var refused := false
var suite := ""
var checks := 0
var failures := 0
var skips := 0
var known_failures := 0
var newly_passing := 0


# The runner looks for the name in front of the verdict: without one a green test counts as ended early.
func _init(suite_name: String) -> void:
	suite = suite_name
	var wanted := unmet_fixed_fps(command_line())
	if wanted > 0:
		refused = true
		print("%s: DID NOT RUN, its header asks for --fixed-fps %d and the command has none; add it after godot" % [suite, wanted])
		# Bound to the tree, not to this object: a caller may keep no reference and only read `refused`.
		(Engine.get_main_loop() as SceneTree).quit.call_deferred(DID_NOT_RUN)


# Godot keeps the flags it takes for itself out of OS.get_cmdline_args(), so this asks Linux.
# Elsewhere the list is empty and nothing is refused.
static func command_line() -> PackedStringArray:
	var file := FileAccess.open("/proc/self/cmdline", FileAccess.READ)
	if file == null:
		return PackedStringArray()
	var bytes := file.get_buffer(65536)
	var words := PackedStringArray()
	var from := 0
	for i in bytes.size():
		if bytes[i] == 0:
			words.append(bytes.slice(from, i).get_string_from_utf8())
			from = i + 1
	return words


# The frame rate the started script asks for in its first five lines, when the command gives none.
# Without it the clock follows the machine and a test that counts frames goes red for no fault.
static func unmet_fixed_fps(command: PackedStringArray) -> int:
	if command.has("--fixed-fps") or command.has("--write-movie"):
		return 0
	var at := maxi(command.find("-s"), command.find("--script"))
	if at < 0 or at + 1 >= command.size():
		return 0
	var path := command[at + 1]
	if not path.contains("://") and not path.is_absolute_path():
		path = "res://" + path
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return 0
	var header := RegEx.create_from_string("^#\\s*smoke:.*\\bfixed-fps=(\\d+)\\b")
	for i in 5:
		var found := header.search(file.get_line())
		if found:
			return int(found.get_string(1))
	return 0


static func plant_active(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args()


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


# The words after "--" that are meant for the test: which part to run, what to plant.
static func own_words(words := OS.get_cmdline_user_args()) -> PackedStringArray:
	var own := PackedStringArray()
	for word in words:
		if not GAME_WORDS.any(func(begins): return word.begins_with(begins)):
			own.append(word)
	return own


# Checks written in a test's file. A check in a loop counts once, so a whole run makes about as many or more.
static func checks_held(source: String) -> int:
	var site := RegEx.create_from_string("(?m)^[^#\\n]*\\b_?t\\.(?:check|eq|near)\\(")
	return site.search_all(source).size()


# Why a run that failed nothing still shows nothing: a test that took "--table=park" for the name of one of its parts
# ran none of them and used to pass.
static func too_few(made: int, held: int, words: PackedStringArray) -> String:
	if made == 0:
		return "made no check"
	if not words.is_empty() and own_words(words).is_empty() and made <= held * LEAST_SHARE:
		return "made %d of the %d checks it holds, with only %s added" % [made, held, " ".join(words)]
	return ""


# A test that starts itself again leaves part of its checks to its children, so its file says nothing of its own share.
func _held() -> int:
	for path: String in ["res://tests/%s.gd" % suite, "res://tests/%s_test.gd" % suite]:
		if FileAccess.file_exists(path):
			var source := FileAccess.get_file_as_string(path)
			return 0 if source.contains(path.get_file()) else checks_held(source)
	return 0


func verdict() -> int:
	if refused:
		return DID_NOT_RUN
	var short := too_few(checks + skips + known_failures + newly_passing, _held(), OS.get_cmdline_user_args())
	if failures == 0 and short != "":
		check("the test ran whole", false, short)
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
