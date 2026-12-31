extends RefCounted

@warning_ignore_start("return_value_discarded")

# The part that stays where the ball last broke. In every later run a heavy local machine stands there and wears it
# (world/part_guard.gd), until somebody takes it back. The next death with a part on the ball leaves another one, and the
# old one is gone.

const Hunts := preload("res://src/build/hunts.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Parts := preload("res://src/build/parts.gd")
const Profile := preload("res://src/core/profile.gd")

const KEY := "left"


# The rarest one on the ball, and of those the one bolted on last. "" when it wears none that can lie about.
static func pick(worn: Array[String]) -> String:
	var best := ""
	for part: String in worn:
		if Parts.has(part) and not Parts.is_burden(part) and Hunts.pair_of(part) == "" \
				and (best == "" or Parts.rung_of(part) >= Parts.rung_of(best)):
			best = part
	return best


# `at` is where the ball was, or not finite for a boss's bowl, which has no place in the park.
static func leave(profile: Profile, worn: Array[String], map: String, at: Vector3) -> void:
	var part := pick(worn)
	if profile == null or part == "" or not maps().has(map):
		return
	var doc := profile.days()
	var row := {"part": part, "map": map}
	if at.is_finite():
		row["at"] = [snappedf(at.x, 0.1), snappedf(at.z, 0.1)]
	doc[KEY] = row
	profile.set_days(doc)


# {"part", "map", "at": a Vector2, not finite when the ball broke in a boss's bowl}, or an empty one. A damaged row counts as none.
static func left(profile: Profile) -> Dictionary:
	var saved: Variant = profile.days().get(KEY) if profile != null else null
	if not saved is Dictionary:
		return {}
	var row: Dictionary = saved
	if not row.get("part") is String or not row.get("map") is String:
		return {}
	var part: String = row["part"]
	var map: String = row["map"]
	if not Parts.has(part) or not maps().has(map):
		return {}
	var at := Vector2.INF
	if row.get("at") is Array:
		var spot: Array = row["at"]
		if spot.size() == 2 and typeof(spot[0]) in [TYPE_FLOAT, TYPE_INT] and typeof(spot[1]) in [TYPE_FLOAT, TYPE_INT]:
			var x: float = spot[0]
			var z: float = spot[1]
			at = Vector2(x, z)
	return {"part": part, "map": map, "at": at}


static func take_back(profile: Profile) -> void:
	if profile == null:
		return
	var doc := profile.days()
	doc.erase(KEY)
	profile.set_days(doc)


# Whether this pilot can wear it. Another pilot's own part waits for that pilot.
static func fits(part: String, class_id: String) -> bool:
	var only := str(Parts.row(part).get("class_id", ""))
	return only == "" or only == class_id


static func maps() -> Array:
	return range(1, ParkDefs.COUNT + 1).map(func(stage: int) -> String: return str(ParkDefs.of(stage)["map"]))
