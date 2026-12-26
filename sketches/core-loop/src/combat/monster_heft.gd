extends RefCounted

const PATH := "res://data/challenge/monster_heft.json"
const AFTER_WARDEN := 0.8

static var _doc = null


static func threshold_for_stage(stage: int) -> float:
	return _number("wardens", str(stage))


# From this weight on one blow breaks two of the Warden's pieces, in a round that only repeats the one before.
static func heavy_for_stage(stage: int) -> float:
	return _number("heavy_blow", str(stage))


# From half that weight on one blow knocks a step out of the round that repeats.
static func middling_for_stage(stage: int) -> float:
	return heavy_for_stage(stage) * 0.5


# The weight a beaten Warden leaves on the ball at least: most of what the next park is made for. Zero after the last.
static func after_warden(stage: int) -> float:
	var next := threshold_for_stage(stage)
	return next * AFTER_WARDEN if is_finite(next) else 0.0


static func waking_threshold() -> float:
	return _number("waking")


static func mind_threshold() -> float:
	return _number("mind")


static func _number(key: String, sub := "") -> float:
	if _doc == null:
		_doc = {}
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		if parsed is Dictionary:
			_doc = parsed
	var value = _doc.get(key)
	if sub != "":
		value = value.get(sub) if value is Dictionary else null
	return float(value) if value is float or value is int else INF
