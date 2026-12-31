extends RefCounted

const DID_NOT_RUN := 75
# Words of the game's own that a runner may add to any test. They choose the ground, never a part of the test.
const GAME_WORDS := ["--table="]
# With no word of its own a test runs whole: with a game's word added it makes more than this share of its checks. Half
# is too few: a file that holds two checks, the second in a loop, made only the first when it ran none of its parts.
const ONE_PART := "--only="
const LEAST_SHARE := 0.5

static var _parts := {}


# Hears every script error from the moment the test has its T. The engine only prints them, so a test whose function
# broke off half-way used to pass unless the program that started it read the whole output.
class ScriptErrors extends Logger:
	var _lock := Mutex.new()
	var _first := ""
	var _count := 0

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT:
			return
		_lock.lock()
		if _count == 0:
			_first = "%s:%d %s" % [file, line, rationale if rationale != "" else code]
		_count += 1
		_lock.unlock()

	func count() -> int:
		_lock.lock()
		var now := _count
		_lock.unlock()
		return now

	func first() -> String:
		_lock.lock()
		var now := _first
		_lock.unlock()
		return now


var refused := false
var suite := ""
var checks := 0
var failures := 0
var skips := 0
var known_failures := 0
var newly_passing := 0
var _errors := ScriptErrors.new()
var _listening := true


# The runner looks for the name in front of the verdict: without one a green test counts as ended early.
func _init(suite_name: String) -> void:
	suite = suite_name
	OS.add_logger(_errors)
	var wanted := unmet_fixed_fps(command_line())
	if wanted > 0:
		refused = true
		print("%s: DID NOT RUN, its header asks for --fixed-fps %d and the command has none; add it after godot" % [suite, wanted])
		# Bound to no object: a caller may keep no reference and only read `refused`. The tree is asked for later,
		# because a test that makes its T as a member does so before it is the main loop itself.
		(func() -> void: (Engine.get_main_loop() as SceneTree).quit(DID_NOT_RUN)).call_deferred()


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


# Whether this run plays a part of the test: all of them when no part is named after "--", else only the named ones. A
# word that no part answers to turns the run red (stray_words).
static func plays(part: String, unnamed := true) -> bool:
	_parts[part] = true
	var own := own_words()
	return unnamed if own.is_empty() else part in own


# The words nobody asks for. A flag or a word counts as asked for when it stands in quotes in the test, in a file it
# loads or, for a flag, in the game, or when it was a name given to plays(). A bare word behind "--flag" is that flag's
# value. What stands behind "--only=" names a part or a row, so it has to be known as well.
# "--plant-far" is also asked for by "--plant-" + "far", and "--rate=90" by a list of keys that holds "rate".
static func stray_words(words: PackedStringArray, texts: Callable, parts: Array) -> PackedStringArray:
	var stray := PackedStringArray()
	var value := false
	for word in own_words(words):
		var flag := word.begins_with("--")
		if (flag or not value) and not word in parts:
			if not _asked(word.trim_prefix("--").get_slice("=", 0), "--" if flag else "", texts.call(flag)):
				stray.append(word)
			elif word.begins_with(ONE_PART) and not _asked(word.trim_prefix(ONE_PART), "", texts.call(true)):
				stray.append(word)
		value = flag and not "=" in word or value and not flag
	return stray


static func _asked(name: String, dashes: String, texts: Array) -> bool:
	if _quoted(name, "=", texts) or _quoted(dashes + name, "=", texts):
		return true
	for i in name.length() if dashes != "" else 0:
		if name[i] == "-" and _quoted(dashes + name.left(i + 1), "%", texts) and _quoted(name.substr(i + 1), "=", texts):
			return true
	return false


static func _quoted(word: String, or_end: String, texts: Array) -> bool:
	return texts.any(func(text: String) -> bool:
		return ["\"", "'"].any(func(mark: String) -> bool:
			return text.contains(mark + word + mark) or text.contains(mark + word + or_end)))


# The text of a test, of every test file and tool it names, and of the game if it is asked for.
static func _texts_of(path: String, game: bool) -> Array:
	var named := RegEx.create_from_string("res://(?:tests|tools)/[\\w/]+\\.gd")
	var found := {}
	var next := [path]
	while not next.is_empty():
		var at: String = next.pop_back()
		if found.has(at) or not FileAccess.file_exists(at):
			continue
		found[at] = FileAccess.get_file_as_string(at)
		for hit in named.search_all(found[at]):
			next.append(hit.get_string())
	var folders := ["res://src"] if game else []
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				found[folder.path_join(file)] = FileAccess.get_file_as_string(folder.path_join(file))
		for sub in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(sub))
	return found.values()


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


func _file() -> String:
	for path: String in ["res://tests/%s.gd" % suite, "res://tests/%s_test.gd" % suite]:
		if FileAccess.file_exists(path):
			return path
	return ""


# A test that starts itself again leaves part of its checks to its children, so its file says nothing of its own share.
func _held() -> int:
	var path := _file()
	var source := FileAccess.get_file_as_string(path) if path != "" else ""
	return 0 if path == "" or source.contains(path.get_file()) else checks_held(source)


# Every word this run was given that nothing asks for, or none when the test's file is not known.
func _stray() -> PackedStringArray:
	var path := _file()
	if path == "" or own_words().is_empty():
		return PackedStringArray()
	var texts := {}
	return stray_words(OS.get_cmdline_user_args(), func(game: bool) -> Array:
		if not texts.has(game):
			texts[game] = _texts_of(path, game)
		return texts[game], _parts.keys())


# The script errors a test says it plants, in its first five lines. The runner reads the same words.
static func planted_errors(source: String) -> int:
	var header := RegEx.create_from_string("^#\\s*smoke:.*\\bscript-errors=(\\d+)\\b")
	for line in source.split("\n").slice(0, 5):
		var found := header.search(line)
		if found:
			return int(found.get_string(1))
	return 0


func verdict() -> int:
	# A test may ask twice, and the engine calls a second removal an error.
	if _listening:
		OS.remove_logger(_errors)
		_listening = false
	if refused:
		return DID_NOT_RUN
	var short := too_few(checks + skips + known_failures + newly_passing, _held(), OS.get_cmdline_user_args())
	if failures == 0 and short != "":
		check("the test ran whole", false, short)
	var stray := _stray()
	if not stray.is_empty():
		check("every word after -- names something", false, "nothing here is called %s" % ", ".join(stray))
	var notes: Array[String] = []
	if skips > 0:
		notes.append("%d skipped" % skips)
	if known_failures > 0:
		notes.append("%d xfail" % known_failures)
	if newly_passing > 0:
		notes.append("%d xpass" % newly_passing)
	var extra := ", " + ", ".join(notes) if not notes.is_empty() else ""
	var path := _file()
	var errors := _errors.count()
	if errors != (planted_errors(FileAccess.get_file_as_string(path)) if path != "" else 0):
		print("%s: FAIL (%d of %d checks%s, %d script errors, first %s)" % [suite, failures, checks, extra, errors, _errors.first()])
		return 1
	if failures == 0:
		print("%s: PASS (%d checks%s)" % [suite, checks, extra])
		return 0
	print("%s: FAIL (%d of %d checks%s)" % [suite, failures, checks, extra])
	return 1
