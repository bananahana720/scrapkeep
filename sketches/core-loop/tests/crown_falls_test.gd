extends SceneTree
# guards: src/world/catch_net.gd step _rank _open_side

# A fall off the Crown never costs much: from any deck's edge, at any speed and with any steering, the net has the ball
# back on ground that leads on to the summit after at most two throws and 10 seconds.
#   - six falls that once took 13 to 26 seconds or ended on a dead end;
#   - 500 seeded falls at each of 60, 90 and 120 Hz, a quarter each with the stick let go, held outward, held any way
#     and turned every second (tools/catch_net_probe.gd flies them with the real ball);
#   - planted: a net that lets the ball steer past its deck breaks the promise.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Probe := preload("res://tools/catch_net_probe.gd")
const T := preload("res://tests/support/t.gd")

const PARK := "park_crown"
const CLOCKS := [60, 90, 120]
const FALLS := 500
const CHILDREN := 2
const PLANTED := 40
const MOST_THROWS := 2
const LONGEST_S := 10.0
const WALL_S := 170.0

var _t := T.new("crown_falls_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var jobs := []
	for hz: int in CLOCKS:
		jobs.append(_job(hz, ["--cases"]))
		for child in CHILDREN:
			jobs.append(_job(hz, ["--rims", "--seed=%d" % (child + 1), "--count=%d" % (FALLS / CHILDREN)]))
	jobs.append(_job(90, ["--rims", "--unled", "--count=%d" % PLANTED]))
	var results: Array = ChildRuns.run(jobs, WALL_S)
	_t.check("planted: a net that lets a ball steer past its deck breaks the promise", _falls(results.pop_back()).any(func(f): return not _kept(f)))
	for hz: int in CLOCKS:
		_judge("%d Hz: the six reported falls" % hz, _falls(results.pop_front()), Probe.CASES[PARK].size())
		var falls := []
		for child in CHILDREN:
			falls.append_array(_falls(results.pop_front()))
		_judge("%d Hz: the seeded falls" % hz, falls, FALLS)
	quit(_t.verdict())


func _job(hz: int, args: Array) -> Dictionary:
	return {"script": "res://tools/catch_net_probe.gd", "args": ["--park=" + PARK, "--hz=%d" % hz] + args}


func _falls(result: Dictionary) -> Array:
	var falls := []
	for line in String(result["log"]).split("\n"):
		if line.begins_with("DROP "):
			falls.append(JSON.parse_string(line.trim_prefix("DROP ")))
	return falls


func _kept(fall: Array) -> bool:
	return fall[7] == "deck" and fall[8] <= MOST_THROWS and fall[9] <= LONGEST_S and fall[18]


func _judge(what: String, falls: Array, want: int) -> void:
	_t.eq(what + " were all flown", falls.size(), want)
	var bad := falls.filter(func(f: Array) -> bool: return not _kept(f))
	_t.check(what + " end on ground that leads on, in two throws and 12 seconds", bad.is_empty(), "%d do not: %s" % [bad.size(), str(bad.slice(0, 3))])
