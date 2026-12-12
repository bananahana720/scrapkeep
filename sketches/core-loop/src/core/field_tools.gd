extends RefCounted

const RELAY := "pump_relay"
const BELLOWS := "quarry_bellows"
const REEL := "mooring_reel"
const RUN_KEY := "field_tools"

const ROWS := {
	RELAY: {
		"world": 1, "name": "Pump Relay", "shape": "wave", "icon": RELAY,
		"action": "Ram two machines in 2s for lightning.",
		"story": "The old pump crew used a second knock to close the circuit.",
	},
	BELLOWS: {
		"world": 2, "name": "Quarry Bellows", "shape": "burst", "icon": BELLOWS,
		"action": "Slam to leave a steam lift.",
		"story": "Miners rode these vents home when the cage broke.",
	},
	REEL: {
		"world": 3, "name": "Mooring Reel", "shape": "ring", "icon": REEL,
		"action": "Sling on a taut line to regain a jump.",
		"story": "The top crew wound a spare turn for the trip back.",
	},
}


static func for_world(world: int) -> String:
	for id in ROWS:
		if ROWS[id].world == world:
			return id
	return ""


static func recovered(profile, id: String) -> bool:
	return profile != null and ROWS.has(id) and profile.stat("salvaged." + id) >= 1.0


static func fitted(run, id: String) -> bool:
	if run == null or not run.extra.has(RUN_KEY):
		return false
	var tools = run.extra[RUN_KEY]
	return tools is Array and id in tools and ROWS.has(id)


static func active(run) -> Array:
	return ROWS.keys().filter(func(id): return fitted(run, id))


static func instructions(run) -> Array[String]:
	var lines: Array[String] = []
	if run != null and run.get("extra") is Dictionary:
		for id in active(run):
			var tool: Dictionary = ROWS[id]
			lines.append("%s · %s" % [tool.name, tool.action])
	return lines


static func fit(run, id: String) -> bool:
	if run == null or not ROWS.has(id) or fitted(run, id):
		return false
	var tools := active(run)
	tools.append(id)
	run.extra[RUN_KEY] = tools
	return true


static func recover(run, profile, world: int) -> String:
	var id := for_world(world)
	if not fit(run, id):
		return ""
	if profile != null and not recovered(profile, id):
		profile.set_stat("salvaged." + id, 1.0)
		if profile.can_save and not profile.save():
			push_warning("Could not save field tool: %s" % profile.last_error)
	return id


static func borrow(run, profile, world: int) -> void:
	var id := for_world(world)
	if recovered(profile, id):
		fit(run, id)


static func restore(run, saved: Array) -> void:
	run.extra.erase(RUN_KEY)
	for id in saved:
		if id is String:
			fit(run, id)
