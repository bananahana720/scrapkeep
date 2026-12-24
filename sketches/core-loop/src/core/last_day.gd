extends RefCounted

# What a profile remembers of its days. A run is a day: when it is over, won or lost, it is the next
# morning. Everything here reads an older or damaged save as "did not happen".

const RunFacts := preload("res://src/core/run_facts.gd")

const KEPT := 10


# Books a day that ended with the ball broken, once, however often the same run reports it. `at` is the
# ball's place in the park, `foe` the picture of what did it.
static func note_death(profile, run_id: String, source: String, attack: String, map: String, at: Vector3, foe := "") -> bool:
	if not close(profile, run_id):
		return false
	var doc := _doc(profile)
	var ends := deaths(profile)
	for row in ends:
		row.erase("place")
	ends.append({"by": source, "attack": attack, "map": map, "foe": foe,
		"at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1), snappedf(at.z, 0.1)]})
	doc["ends"] = ends.slice(-KEPT)
	profile.set_days(doc)
	return true


# Ends the day of a run, won or lost. False when that day is over already.
static func close(profile, run_id: String) -> bool:
	if profile == null or run_id == "" or _doc(profile).get("run", "") == run_id:
		return false
	var doc := _doc(profile)
	doc["mornings"] = mornings(profile) + 1
	doc["run"] = run_id
	profile.set_days(doc)
	return true


# How many mornings came after a day's work. The very first one is 0.
static func mornings(profile) -> int:
	var count = _doc(profile).get("mornings", 0)
	return maxi(0, int(count)) if (count is int or count is float) and is_finite(float(count)) else 0


# The last deaths, oldest first. Every row has `by`, `attack`, `map`, `foe` ("" in an older save) and a Vector3 `place`.
static func deaths(profile) -> Array:
	var out := []
	var kept = _doc(profile).get("ends", [])
	for row in kept if kept is Array else []:
		if not (row is Dictionary) or not (row.get("by") is String) or not (row.get("map") is String):
			continue
		var at = row.get("at")
		if not (at is Array) or at.size() != 3 or not at.all(func(v): return (v is float or v is int) and is_finite(float(v))):
			continue
		var whole: Dictionary = row.duplicate()
		for key in ["attack", "foe"]:
			whole[key] = String(row[key]) if row.get(key) is String else ""
		whole["place"] = Vector3(at[0], at[1], at[2])
		out.append(whole)
	return out


# The last row of `deaths`, or an empty one.
static func last_hit(profile) -> Dictionary:
	var ends := deaths(profile)
	return ends[-1] if not ends.is_empty() else {}


static func last_killer(profile) -> String:
	return String(last_hit(profile).get("by", ""))


# The park and the point where the ball last broke: {map, at}, or an empty one. `map` is "" for a boss arena.
static func last_place(profile) -> Dictionary:
	var row := last_hit(profile)
	return {"map": row["map"], "at": row["place"]} if not row.is_empty() else {}


# Where the ball broke in this park, oldest first.
static func places(profile, map: String) -> Array:
	return deaths(profile).filter(func(row): return row["map"] == map).map(func(row): return row["place"])


# Gives a run that starts what came before it, so a line can ask for it. Nothing on the very first day. After a
# day that was won they still name the last death there was.
static func tell(profile, run) -> void:
	var count := mornings(profile)
	if count == 0:
		return
	RunFacts.note(run, "mornings", count)
	var row := last_hit(profile)
	if row.is_empty():
		return
	for fact: Array in [["last_killer", row["by"]], ["last_place", row["map"]]]:
		if fact[1] != "":
			RunFacts.note(run, fact[0], fact[1])


static func _doc(profile) -> Dictionary:
	return profile.days() if profile != null and profile.has_method("days") else {}
