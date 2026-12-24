extends RefCounted

# A pocket's door keeps 200 m from the next one and is seen from the road. These places break that rule on purpose, each with
# its reason. Every other breach stays red, so does a door that comes nearer than `least`, and so does a row nobody needs any more.

const SHORT_CUT := "the short cut's door leads into the room with the bounty, which is its reward"
const AGREED := {
	"park_sinkhole": [
		{"pocket": "sealed_crosscut", "rule": "door_to_door", "to": "east_chamber_bounty", "least": 120, "why": SHORT_CUT},
		{"pocket": "east_chamber_bounty", "rule": "door_to_door", "to": "sealed_crosscut", "least": 120, "why": SHORT_CUT},
		{"pocket": "sealed_crosscut", "rule": "sight", "why": "it is a hidden way and wants to be found"},
	],
}


## What is left of a graph's breaches, and every agreed one that is gone.
static func open_breaches(map_id: String, breaches: Array) -> Array:
	var left := breaches.duplicate()
	for row: Dictionary in AGREED.get(map_id, []):
		var met := left.filter(func(breach: Dictionary) -> bool: return _covers(row, breach))
		if met.is_empty():
			left.append("agreed and not needed: %s %s" % [row["pocket"], row["rule"]])
		for breach: Dictionary in met:
			left.erase(breach)
	return left


static func may_hide(map_id: String, pocket: String) -> bool:
	return AGREED.get(map_id, []).any(func(row: Dictionary) -> bool: return row["pocket"] == pocket and row["rule"] == "sight")


static func _covers(row: Dictionary, breach: Dictionary) -> bool:
	if breach["pocket"] != row["pocket"] or breach["rule"] != row["rule"]:
		return false
	var detail := String(breach["detail"])
	return not row.has("to") or (detail.contains(" m from %s," % row["to"]) and detail.to_int() >= int(row["least"]))
