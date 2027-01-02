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
	["park_crown", 60, ["--grid", "--every=4"]], ["park_crown", 90, ["--grid", "--every=3"]], ["park_crown", 120, ["--grid", "--every=3"]],
	["park_islands", 60, ["--grid", "--every=3"]], ["park_islands", 90, ["--grid", "--every=3"]], ["park_islands", 120, ["--grid", "--every=3"]],
	["park_islands", 90, ["--rims", "--count=400"]],
]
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
	var jobs := JOBS.map(func(job: Array) -> Dictionary:
		return {"script": "res://tools/catch_net_probe.gd", "args": ["--park=" + job[0], "--hz=%d" % job[1]] + job[2]})
	var results: Array = ChildRuns.run(jobs, WALL_S, CHILDREN)
	for i in JOBS.size():
		_judge("%s %s at %d Hz" % [JOBS[i][0], JOBS[i][2][0], JOBS[i][1]], results[i])
	quit(_t.verdict())


func _judge(what: String, result: Dictionary) -> void:
	var falls := []
	for line in String(result["log"]).split("\n"):
		if line.begins_with("DROP "):
			falls.append(JSON.parse_string(line.trim_prefix("DROP ")))
	var thrown := falls.filter(func(f: Array) -> bool: return f[8] > 0)
	_t.check("%s: the net threw enough balls" % what, result["code"] == 0 and thrown.size() >= LEAST_THROWN, "%d, exit %d after %.0f s%s" % [
		thrown.size(), result["code"], result["seconds"], ", stopped at its limit" if result["timed_out"] else ""])
	thrown.sort_custom(func(a: Array, b: Array) -> bool: return a[9] > b[9])
	for f: Array in thrown.slice(0, TOLD):
		print("SLOWEST %s: %.1f s, %d throws, from (%.0f, %.0f) at %.0f m/s, ends %s" % [what, f[9], f[8], f[2], f[3], f[4], f[7]])
	var bad := thrown.filter(func(f: Array) -> bool: return f[7] != "deck" or f[8] > MOST_THROWS or f[9] > LONGEST_S)
	_t.check("%s: every ball is back after two throws and ten seconds" % what, bad.is_empty(), "%d of %d are not" % [bad.size(), thrown.size()])
