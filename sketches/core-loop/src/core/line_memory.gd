extends RefCounted

# What lines remember from run to run, kept in the profile: how many runs there were, the run
# each line was last heard in, the facts of the run before, what was ever done in each park,
# where the player last came to grief, and on how many days the save was played. A profile from
# before this simply starts empty.

const MomentRows := preload("res://src/core/moment_rows.gd")

const SPOTS := 10
const HOLE_M := 30.0
const HOLE_TIMES := 3


static func blank() -> Dictionary:
	return {"runs": 0, "run_id": "", "heard": {}, "pilot_runs": {}, "spots": [],
		"now": {}, "now_where": {}, "last": {}, "last_where": {}, "marks": {},
		"clears": {}, "deaths": {}, "beaten": [], "thanked": {}, "before": {},
		"days": 0, "day": "", "told": "", "freed": []}


static func read(profile) -> Dictionary:
	var out := blank()
	var kept: Dictionary = profile.memory() if profile != null else {}
	for key in out:
		if typeof(kept.get(key)) == typeof(out[key]):
			out[key] = kept[key]
		elif typeof(out[key]) == TYPE_INT and typeof(kept.get(key)) == TYPE_FLOAT:
			out[key] = int(kept[key])
	return out


# True when `run_id` is a run these lines have not met: the run before it becomes "last".
# `ended` and `won` count the player's runs before it.
static func begin(memory: Dictionary, run_id: String, pilot: String, ended := 0, won := 0) -> bool:
	if memory.run_id == run_id and run_id != "":
		return false
	memory.runs += 1
	memory.run_id = run_id
	memory.last = memory.now
	memory.last_where = memory.now_where
	memory.now = {}
	memory.now_where = {}
	memory.before = {"runs": ended, "won": won, "clears": (memory.clears as Dictionary).duplicate(),
		"deaths": (memory.deaths as Dictionary).duplicate(), "beaten": (memory.beaten as Array).duplicate()}
	memory.pilot_runs[pilot] = int(memory.pilot_runs.get(pilot, 0)) + 1
	return true


# `today` is a date: the save is one evening older each new one.
static func play_on(memory: Dictionary, today: String) -> void:
	if memory.day != today:
		memory.day = today
		memory.days += 1


# Which of MomentRows.QUESTIONS the player has not yet seen answered for themself.
static func not_yet(memory: Dictionary) -> Array:
	var seen := {"where": "brindle" in memory.beaten, "cages": (memory.freed as Array).size() >= 2,
		"knock": "waking" in memory.beaten, "horn": "mind" in memory.beaten}
	return MomentRows.QUESTIONS.filter(func(q): return not seen.get(q, false))


static func freed(memory: Dictionary, who: String) -> void:
	if not (memory.freed as Array).has(who):
		memory.freed.append(who)


# What earlier runs left behind, as facts a line may need in `place`.
static func past(memory: Dictionary, place: String) -> Dictionary:
	var before: Dictionary = memory.before
	var out := {"runs": int(before.get("runs", 0))}
	for fact in memory.last:
		out["last_" + fact] = memory.last[fact]
		if String(fact).begins_with("rival_") and memory.last[fact] is String:
			out["last_rival_" + memory.last[fact]] = true
	if int(before.get("won", 0)) > 0:
		out["first_win"] = true
	var clears: Dictionary = before.get("clears", {})
	for map in clears:
		var park := String(map).trim_prefix("park_")
		out[park + "_clears"] = int(clears[map])
		out[park + "_done"] = true
	var died := int((before.get("deaths", {}) as Dictionary).get(place, 0))
	if died > 0:
		out["died_here"] = true
		out["scrape_left"] = true
		out["count"] = died
	for boss in before.get("beaten", []):
		out[String(boss) + "_done"] = true
	return out


static func cleared(memory: Dictionary, place: String, boss := "") -> void:
	memory.clears[place] = int(memory.clears.get(place, 0)) + 1
	if boss != "" and not (memory.beaten as Array).has(boss):
		memory.beaten.append(boss)


# How often `who` had been let out before this time.
static func thanked(memory: Dictionary, who: String) -> int:
	var before := int(memory.thanked.get(who, 0))
	memory.thanked[who] = before + 1
	return before


static func died(memory: Dictionary, place: String) -> void:
	memory.deaths[place] = int(memory.deaths.get(place, 0)) + 1


# `cause` is "fall" or what dealt the last blow. Returns how often the ball has fallen within
# HOLE_M of here, this time included if it was a fall.
static func came_to_grief(memory: Dictionary, place: String, at: Vector3, cause: String) -> int:
	memory.spots.append([place, snappedf(at.x, 0.1), snappedf(at.z, 0.1), cause])
	while memory.spots.size() > SPOTS:
		memory.spots.pop_front()
	return times_at(memory, place, at)


static func times_at(memory: Dictionary, place: String, at: Vector3) -> int:
	var count := 0
	for spot in memory.spots:
		if _is_spot(spot) and spot[0] == place and spot[3] == "fall" and Vector2(float(spot[1]) - at.x, float(spot[2]) - at.z).length() <= HOLE_M:
			count += 1
	return count


# The places in this park where the player has fallen often enough to know them: [at, times].
static func holes(memory: Dictionary, place: String) -> Array:
	var out: Array = []
	for spot in memory.spots:
		if not _is_spot(spot) or spot[0] != place or spot[3] != "fall":
			continue
		var at := Vector3(float(spot[1]), 0.0, float(spot[2]))
		var times := times_at(memory, place, at)
		if times >= HOLE_TIMES and not out.any(func(h): return h[0].distance_to(at) <= HOLE_M):
			out.append([at, times])
	return out


static func _is_spot(spot: Variant) -> bool:
	return spot is Array and spot.size() == 4


# In how many earlier runs the player got through `place` or ended there.
static func visits(memory: Dictionary, place: String) -> int:
	var before: Dictionary = memory.get("before", {})
	var clears: Dictionary = before.get("clears", {})
	var deaths: Dictionary = before.get("deaths", {})
	return int(clears.get(place, 0)) + int(deaths.get(place, 0))
