extends RefCounted

const Worlds := preload("res://src/core/worlds.gd")

const PICK_ON_CLASS_UP := true
const ELITE := {"id": "elite", "kinds": ["plated_brute", "winch_drone"]}
const ELITE_ARRIVAL := 3
const POSTURE_CURVE := 2.0
const HIVE_HEAVY_RATIO := 0.7
const COMMON_PACKS := [
	{"id": "run_down", "kinds": ["chaser", "chaser", "chaser", "lobber"]},
	{"id": "grounded", "kinds": ["mag_trapper", "lobber", "lobber"]},
]


static func _of_defs(defs: Array, stage: int) -> Dictionary:
	return defs[clampi(stage, 1, defs.size()) - 1]


static func _is_last_in(defs: Array, stage: int) -> bool:
	return stage >= defs.size()


static func _in_lists(id: String, lists: Array) -> bool:
	for list in lists:
		if id in list:
			return true
	return false


static func parts_listed() -> bool:
	return true


static func elite_arrival() -> int:
	return ELITE_ARRIVAL


static func has_vault() -> bool:
	return false


static func elite() -> Dictionary:
	return ELITE
