extends SceneTree
# guards: src/world/catch_net.gd _rank _look _try _times _makes_room step

# smoke: timeout=600s
# The net never keeps a ball long: from any fall it is back on a deck after at most two throws and 10 seconds.
#   - from everywhere under both parks, out to 60 m beyond their edges, slow and fast, at 60, 90 and 120 Hz. There the clock
#     starts where the ball falls through the net's height;
#   - off the edges of the Islands' decks, with a jump or without and with any steering. There it starts where the ball last stood on a deck.
# tests/crown_falls_test.gd asks the same of the Crown's edges.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")

# Every fourth at 60 Hz has the ball at (-380, -240) among them, whose third roll ends under a wall with no deck in reach.
const JOBS := [
	["park_crown", 60, ["--grid", "--every=4"]], ["park_crown", 90, ["--grid", "--every=6"]], ["park_crown", 120, ["--grid", "--every=6"]],
	["park_islands", 60, ["--grid", "--every=3"]], ["park_islands", 90, ["--grid", "--every=3"]], ["park_islands", 120, ["--grid", "--every=3"]],
	["park_islands", 90, ["--rims", "--count=400"]],
]
# At these rates the Crown's balls are flown in two halves, this far apart. In one piece they took up to 190 s, more than a
# child may use, so a slower machine stopped them before their end.
const OTHER_HALF := {"park_crown": {90: "--from=3", 120: "--from=3"}}
const WALL_S := 170.0
const CHILDREN := 4
const LEAST_THROWN := 300
const MOST_THROWS := 2
const LONGEST_S := 10.0
const TOLD := 10

var _t := T.new("net_ten_seconds_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var jobs := []
	var tells := []
	for i in JOBS.size():
		var half: String = OTHER_HALF.get(JOBS[i][0], {}).get(JOBS[i][1], "")
		for more: Array in [[], [half]] if half else [[]]:
			jobs.append({"script": "res://tools/catch_net_probe.gd", "args": ["--park=" + JOBS[i][0], "--hz=%d" % JOBS[i][1]] + JOBS[i][2] + more})
			tells.append(i)
	var results: Array = ChildRuns.run(jobs, WALL_S, CHILDREN)
	for i in JOBS.size():
		_judge("%s %s at %d Hz" % [JOBS[i][0], JOBS[i][2][0], JOBS[i][1]], range(jobs.size()).filter(func(k: int) -> bool: return tells[k] == i).map(
			func(k: int) -> Dictionary: return results[k]))
	quit(_t.verdict())


func _judge(what: String, results: Array) -> void:
	var falls := []
	for result: Dictionary in results:
		for line in String(result["log"]).split("\n"):
			if line.begins_with("DROP "):
				falls.append(JSON.parse_string(line.trim_prefix("DROP ")))
	var thrown := falls.filter(func(f: Array) -> bool: return f[8] > 0)
	var ended := results.all(func(result: Dictionary) -> bool: return result["code"] == 0)
	var ends := results.map(func(result: Dictionary) -> String:
		return "exit %d after %.0f s%s" % [result["code"], result["seconds"], ", stopped at its limit" if result["timed_out"] else ""])
	_t.check("%s: the net threw enough balls" % what, ended and thrown.size() >= LEAST_THROWN, "%d of %d, %s" % [thrown.size(), falls.size(), "; ".join(ends)])
	thrown.sort_custom(func(a: Array, b: Array) -> bool: return a[9] > b[9])
	for f: Array in thrown.slice(0, TOLD):
		print("SLOWEST %s: %.1f s, %d throws, from (%.0f, %.0f) at %.0f m/s, ends %s" % [what, f[9], f[8], f[2], f[3], f[4], f[7]])
	var bad := thrown.filter(func(f: Array) -> bool: return f[7] != "deck" or f[8] > MOST_THROWS or f[9] > LONGEST_S)
	_t.check("%s: every ball is back after two throws and ten seconds" % what, bad.is_empty(), "%d of %d are not" % [bad.size(), thrown.size()])
