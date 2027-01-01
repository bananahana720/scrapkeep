extends SceneTree
# smoke: solo timeout=600s
# slow: thousands of falls of the real ball off the real decks, at 60, 90 and 120 Hz
# guards: src/world/catch_net.gd _look _rank
# guards: src/world/park/landing_places.gd _init

# A fall never starts the park's last fight: the net gives a ball back to the park it still has to see.
#   - a ball that last rolled on any other deck is not thrown onto the landmark's, slow or fast, along the park's road or
#     toward the landmark, in both parks with a net and at 60, 90 and 120 Hz;
#   - but one that leaps from the deck before it straight at the landmark's, and falls beyond the middle of that gap, always is. The first such ball in the Crown is one a player flew;
#   - a ball that last rolled on the landmark's deck comes back to it: a slow one on whatever side it left, a fast one that
#     left it beyond the line of arches. Any other fast one keeps its own way, but while the landmark's fight runs it
#     comes back too;
#   - a ball that jumps off the front of the Islands' first deck and falls short is not thrown back to it, though it hit the
#     cliff of the next deck on its way;
#   - on the third fall in a row between decks it knows, a ball may go over.
# This file flies the Islands; net_back_into_park_crown_test.gd flies the Crown, for together they take too long for one test.
# tools/catch_net_probe.gd flies the real ball off the real decks. tests/catch_net_test.gd holds how falls are counted.
# Planted fault: `-- --plant-no-spared-deck` flies them with a net that treats the landmark's deck like any other; it must fail.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Shares := preload("res://tests/support/shares.gd")
const T := preload("res://tests/support/t.gd")

const PLANT := "--plant-no-spared-deck"
# The parks each file flies.
const PARKS := {"net_back_into_park_test": ["park_islands"], "net_back_into_park_crown_test": ["park_crown"]}
# The park whose first gap has the next deck's cliff to hit.
const LIP_PARK := "park_islands"
const CLOCKS := [60, 90, 120]
const WALL_S := 170.0
const CHILDREN := 4
# The flights toward the landmark are told over so many children: in one piece the 120 Hz one needs all of WALL_S.
const SHARES := 2
const LEAST_THROWN := 40
const SLOW := 14.0
const FIRST_DECK := 0
# A leap: this fast and this straight at the landmark's deck, and this much of the gap behind it.
const LEAP := 15.0
const STRAIGHT := 0.5
const MIDDLE := 0.5

var _t := T.new(Shares.suite(self))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Shares.check_whole(_t, PARKS, ["park_islands", "park_crown"])
	var parks: Array = PARKS.get(Shares.suite(self), [])
	var jobs := []
	for park: String in parks:
		for hz: int in CLOCKS:
			jobs.append(_job(park, ["--hz=%d" % hz] + (["--no-spared-deck"] if T.plant_active(PLANT) else [])))
			for share in SHARES:
				jobs.append({"script": "res://tools/catch_net_probe.gd", "args": ["--toward", "--park=" + park, "--hz=%d" % hz, "--every=%d" % SHARES, "--from=%d" % share] + (["--no-spared-deck"] if T.plant_active(PLANT) else [])})
		jobs.append(_job(park, ["--hz=90", "--falls=2"]))
		jobs.append(_job(park, ["--hz=90", "--fight"]))
	if LIP_PARK in parks:
		for hz: int in CLOCKS:
			jobs.append({"script": "res://tools/catch_net_probe.gd", "args": ["--park=" + LIP_PARK, "--lip", "--count=120", "--hz=%d" % hz]})
	var results: Array = ChildRuns.run(jobs, WALL_S, CHILDREN)
	for park: String in parks:
		for hz: int in CLOCKS:
			_judge("%s at %d Hz" % [park, hz], results.pop_front())
			var toward := _thrown(results.pop_front())
			for _share in SHARES - 1:
				var more := _thrown(results.pop_front())
				toward = [toward[0] + more[0], toward[1] + more[1], toward[2], toward[3] and more[3], toward[4]]
			_t.check("%s at %d Hz: every fall on the way to the landmark was flown" % [park, hz], toward[3])
			_over_or_back("%s at %d Hz on the way to the landmark" % [park, hz], toward, true)
		var third := _thrown(results.pop_front())
		_t.check("%s: a third fall may go over" % park, third[0].any(func(f: Array) -> bool: return f[21] == third[2]))
		var fight := _thrown(results.pop_front())
		_t.check("%s: every ball of the fight stands on a deck" % park, fight[3] and fight[1].size() >= LEAST_THROWN, str(fight[1].size()))
		_none("%s: while the fight runs none is thrown off the landmark's deck" % park, fight[1].filter(func(f: Array) -> bool: return f[21] != fight[2]))
	if LIP_PARK in parks:
		for hz: int in CLOCKS:
			var front: Array = _falls(results.pop_front()).filter(func(f: Array) -> bool: return f.size() > 21 and f[8] > 0)
			_t.check("the first gap at %d Hz: enough balls fell short" % hz, front.size() >= LEAST_THROWN, str(front.size()))
			_none("the first gap at %d Hz: none is thrown back" % hz, front.filter(func(f: Array) -> bool: return f[21] == FIRST_DECK))
	quit(_t.verdict())


func _job(park: String, args: Array) -> Dictionary:
	return {"script": "res://tools/catch_net_probe.gd", "args": ["--ways", "--park=" + park] + args}


func _judge(what: String, result: Dictionary) -> void:
	var thrown := _thrown(result)
	var goal: int = thrown[2]
	_t.check("%s: every ball was flown and stands on a deck" % what, thrown[3], "exit %d" % result["code"])
	_t.check("%s: the net threw balls of all kinds" % what, thrown[0].size() >= LEAST_THROWN and thrown[1].size() >= LEAST_THROWN, "%d and %d" % [thrown[0].size(), thrown[1].size()])
	_over_or_back(what, thrown, false)
	var slow: Array = thrown[1].filter(func(f: Array) -> bool: return f[4] <= SLOW)
	var past: Array = thrown[1].filter(func(f: Array) -> bool: return f[4] > SLOW and Vector2(f[2] - thrown[4][2], f[3] - thrown[4][3]).dot(Vector2(thrown[4][4], thrown[4][5])) > 0.0)
	_t.check("%s: balls left the landmark's deck both ways" % what, slow.size() > 0 and past.size() > 0, "%d slow, %d past the arches" % [slow.size(), past.size()])
	_none("%s: a slow ball off the landmark's deck comes back to it" % what, slow.filter(func(f: Array) -> bool: return f[21] != goal))
	_none("%s: so does a fast one out past the arches" % what, past.filter(func(f: Array) -> bool: return f[21] != goal))


func _over_or_back(what: String, thrown: Array, leaps_wanted: bool) -> void:
	var leapt := func(f: Array) -> bool:
		return f[20] == thrown[4][6] and f[24] > MIDDLE and f[25] >= STRAIGHT and f[4] * f[25] >= LEAP
	var leaps: Array = thrown[0].filter(leapt)
	_t.check("%s: some leapt at the landmark" % what, not leaps.is_empty() or not leaps_wanted, str(leaps.size()))
	_none("%s: a leap beyond the middle always lands there" % what, leaps.filter(func(f: Array) -> bool: return f[21] != thrown[2]))
	_none("%s: no other ball from another deck does" % what, thrown[0].filter(func(f: Array) -> bool: return not leapt.call(f) and f[21] == thrown[2]))


# The falls off other decks, those off the landmark's, that deck's number, whether every planned ball stands on a deck, and
# the probe's PLAN line.
func _thrown(result: Dictionary) -> Array:
	var falls := _falls(result)
	var plan := [-1, -1, 0.0, 0.0, 0.0, 0.0, -1]
	for line in String(result["log"]).split("\n"):
		if line.begins_with("PLAN "):
			plan = JSON.parse_string(line.trim_prefix("PLAN "))
	var goal := int(plan[0])
	var whole: bool = goal >= 0 and falls.size() == int(plan[1]) and falls.all(func(f: Array) -> bool: return f[7] == "deck")
	var thrown := falls.filter(func(f: Array) -> bool: return f.size() > 21 and f[8] > 0)
	return [thrown.filter(func(f: Array) -> bool: return f[20] != goal), thrown.filter(func(f: Array) -> bool: return f[20] == goal), goal, whole, plan]


func _falls(result: Dictionary) -> Array:
	var falls := []
	for line in String(result["log"]).split("\n"):
		if line.begins_with("DROP "):
			falls.append(JSON.parse_string(line.trim_prefix("DROP ")))
	return falls


func _none(what: String, bad: Array) -> void:
	_t.check(what, bad.is_empty(), "%d do: %s" % [bad.size(), str(bad.slice(0, 3))])
