extends RefCounted

const Worlds := preload("res://src/core/worlds.gd")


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
	return 3


static func has_vault() -> bool:
	return false
