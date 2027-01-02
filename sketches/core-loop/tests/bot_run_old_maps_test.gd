extends SceneTree
# guards: tools/bot_run.gd _initialize

# Rule: a robot's run on the old maps says so at its start, because no player sees them. On the player's maps, named or
# not, it says nothing. Each child here names a pilot that does not exist, so it ends before it builds a game.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

const WARNS := "bot_run: CAUTION: --table=%s "
const STOPS := "unknown --pilot=nobody"
const BAD_SWITCH := 2
const LIMIT_S := 60.0


func _initialize() -> void:
	var t := T.new("bot_run_old_maps_test")
	var home := OS.get_user_data_dir().path_join("bot-run-old-maps-%d" % OS.get_process_id())
	# The table a run names, and whether it is an old one.
	var tables := {"default": true, Game.LAUNCH_TABLE: false, "": false}
	var jobs := []
	for table: String in tables:
		var args := ["--out=" + home.path_join("out"), "--pilot=nobody"]
		if table != "":
			args.append("--table=" + table)
		jobs.append({"script": "res://tools/bot_run.gd", "home": home.path_join("home-%d" % jobs.size()), "args": args})
	var results: Array = ChildRuns.run(jobs, LIMIT_S, 1)
	for table: String in tables:
		var result: Dictionary = results.pop_front()
		var told: String = result["log"]
		var named := "--table=" + table if table != "" else "no --table"
		var old: bool = tables[table]
		var _reached := t.check("%s: the run got past its maps" % named, result["code"] == BAD_SWITCH and told.contains(STOPS), "exit %s" % result["code"])
		var _told := t.eq("%s: %s" % [named, "it warns of old maps" if old else "it does not warn"], told.contains(WARNS % table if old else "CAUTION"), old)
	ChildRuns.remove_tree(home)
	quit(t.verdict())
