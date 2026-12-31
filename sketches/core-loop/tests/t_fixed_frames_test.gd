extends SceneTree

# A test that asks for fixed frames says so itself when it is started without them.

const T := preload("res://tests/support/t.gd")
const ASKS := "user://asks_for_fixed_frames.gd"
# Its T is made with the test itself, before the test is the main loop: it must stop all the same.
const MEMBER := "user://asks_and_makes_its_t_first.gd"
const PLAIN := "user://asks_for_nothing.gd"

var t := T.new("t_fixed_frames_test")


func _initialize() -> void:
	_write(ASKS, "extends SceneTree\n\n# smoke: fixed-fps=90 (counted frames)\n")
	_write(PLAIN, "extends SceneTree\n\n\n\n\n# smoke: fixed-fps=90 below the first five lines\n")
	var started := func(extra: Array, script: String) -> int:
		return T.unmet_fixed_fps(PackedStringArray(["godot", "--headless"] + extra + ["-s", script]))
	t.eq("started without the flag", started.call([], ASKS), 90)
	t.eq("started with it", started.call(["--fixed-fps", "90"], ASKS), 0)
	t.eq("another rate chosen on purpose", started.call(["--fixed-fps", "120"], ASKS), 0)
	t.eq("a film, which fixes its own frames", started.call(["--write-movie", "a.avi"], ASKS), 0)
	t.eq("the long spelling of the script flag",
		T.unmet_fixed_fps(PackedStringArray(["godot", "--script", ASKS])), 90)
	t.eq("a header further down does not count", started.call([], PLAIN), 0)
	t.eq("no script named", T.unmet_fixed_fps(PackedStringArray(["godot"])), 0)
	if OS.get_name() == "Linux":
		t.check("this run's own command is readable", T.command_line().has("--path"), str(T.command_line()))
		_write(MEMBER, "extends SceneTree\n# smoke: fixed-fps=90\n\nvar t: RefCounted = load('res://tests/support/t.gd').new('asks_test')\n")
		var said: Array[String] = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--quit-after", "600", "--path", ProjectSettings.globalize_path("res://"),
			"--script", ProjectSettings.globalize_path(MEMBER)], said, true)
		var _stopped := t.check("started without the flag, the test stops at once and says so", code == T.DID_NOT_RUN and not "SCRIPT ERROR" in "".join(said), "exit %d" % code)
	quit(t.verdict())


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
