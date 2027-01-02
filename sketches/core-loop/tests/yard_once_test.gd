# smoke: fixed-fps=60 (boots the game once, in a child)
# guards: src/game.gd _finish_gameplay_ready
extends SceneTree

# PLANT --plant-early-yard -> [a start at once leaves the yard to the tool]
# PLANT --plant-second-yard -> [the tool's yard is the only one]

# A tool without a picture (tools/yard_run.gd) starts the game at once and opens its yard itself. The game must not open
# one as well, or two packs arrive. The flag stands on the command line, so the game runs in a child of this test.

@warning_ignore_start("return_value_discarded")

const T := preload("res://tests/support/t.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
# Loaded by the child only: reading the whole game twice would double the time.
const GAME_PATH := "res://src/game.gd"
const YARD_PATH := "res://src/dev/yard.gd"

const YARD_FLAG := "--yard=one_chaser"
const REPORT := "YARDS "
const PLANTS: Array[String] = ["--plant-early-yard", "--plant-second-yard"]
const FRAMES := 3
const CHILD_S := 60.0


func _initialize() -> void:
	if YARD_FLAG in OS.get_cmdline_user_args():
		_play.call_deferred()
	else:
		_judge.call_deferred()


func _judge() -> void:
	var t := T.new("yard_once_test")
	var args: Array[String] = [YARD_FLAG]
	args.append_array(PLANTS.filter(T.plant_active))
	var result: Dictionary = ChildRuns.run([{"script": "res://tests/yard_once_test.gd", "args": args}], CHILD_S)[0]
	var output := String(result["log"])
	var counts := PackedStringArray()
	for line in output.split("\n"):
		if line.begins_with(REPORT):
			counts = line.trim_prefix(REPORT).strip_edges().split(" ")
	var clean: bool = result["code"] == 0 and not output.contains("SCRIPT ERROR") and counts.size() == 2
	if not t.check("the game with %s runs clean" % YARD_FLAG, clean, "exit %s, counts %s" % [result["code"], counts]):
		print(output)
		counts = ["none", "none"]
	t.eq("a start at once leaves the yard to the tool", counts[0], "0")
	t.eq("the tool's yard is the only one", counts[1], "1")
	quit(t.verdict())


func _play() -> void:
	var script: GDScript = load(GAME_PATH)
	var game: Node = script.call("new")
	game.set("test_mode", true)
	root.add_child(game)
	if T.plant_active("--plant-early-yard"):
		_open_yard(game)
	await _frames()
	var before := _yards(game)
	_open_yard(game)
	if T.plant_active("--plant-second-yard"):
		_open_yard(game)
	await _frames()
	print("%s%d %d" % [REPORT, before, _yards(game)])
	game.free()
	quit()


func _open_yard(game: Node) -> void:
	var yard: GDScript = load(YARD_PATH)
	yard.call("open", game)


func _frames() -> void:
	for i in FRAMES:
		await process_frame


# By script: a second node of the same name is renamed by the engine.
func _yards(game: Node) -> int:
	return game.get_children().filter(func(child: Node) -> bool: return child.get_script() == load(YARD_PATH)).size()
