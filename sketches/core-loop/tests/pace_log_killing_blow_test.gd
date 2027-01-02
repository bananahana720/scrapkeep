extends "res://tools/pace_log.gd"
# smoke: fixed-fps=90 timeout=120s
# guards: tools/pace_log.gd _before_game_free

# Rule: the log of a run that ends in a death (tools/pace_log.gd) holds the killing blow, once, as its last blow and in
# front of its last row. This is a real one-park run of that tool, which takes a small blow and later a deadly one. Where
# the tool would close the game, the test reads the log.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")
const EXPECTED_CHECKS := 5
const SMALL := "chaser"
const DEADLY := "rogue_crane"
const SMALL_TICK := 20
const DEADLY_TICK := 40

var _t := T.new("pace_log_killing_blow_test")


# The options of the run, in place of a command line.
static func _parse(_args: PackedStringArray) -> Dictionary:
	return {"out": OS.get_user_data_dir().path_join("killing-blow-%d" % OS.get_process_id()), "policy": "skipper", "seeds": "1",
		"pilot": "runner_gunner", "stages": "1", "warm-opening": "0", "bot-no-mix": "1", "bot-no-visuals": "1"}


func _physics_process(delta: float) -> bool:
	if _pace != null and _tick == SMALL_TICK:
		_strike(5.0, SMALL)
	elif _pace != null and _tick == DEADLY_TICK:
		_strike(99999.0, DEADLY)
	return super(delta)


func _strike(amount: float, source: String) -> void:
	var run: RunState = _game.run
	run.damage(amount, source)


func _finish() -> void:
	var rows: Array[Dictionary] = []
	for line in FileAccess.get_file_as_string(_out.path_join("pace-1.ndjson")).split("\n", false):
		rows.append(JSON.parse_string(line))
	ChildRuns.remove_tree(_out)
	var sources: Array[String] = []
	for row in rows:
		if row["k"] == "blow":
			sources.append(row["source"])
	var last: Dictionary = rows.back() if not rows.is_empty() else {}
	var _ended := _t.check("the last row says that the run was lost", last.get("k") == "end" and last.get("outcome") in ["died", "lost"], str(last))
	var _small := _t.check("the small blow has its row", sources.has(SMALL), str(sources))
	var _last := _t.check("the last blow is the killing one", not sources.is_empty() and sources.back() == DEADLY, str(sources))
	var _once := _t.eq("it is written once", sources.count(DEADLY), 1)
	var _count := _t.eq("check count", _t.checks + 1, EXPECTED_CHECKS)
	quit(_t.verdict())
