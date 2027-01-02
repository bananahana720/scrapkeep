extends RefCounted

enum { SHUT, OPEN, BROKEN }

const CHIP := 0.3
const OPEN_SECONDS := 6.0
const OPEN_MIN := 0.6

var chip := CHIP
var open_seconds := OPEN_SECONDS
var enabled := true

var _parts := {}
var _bare := false


func _init(parts := [], numbers := {}, on := true) -> void:
	chip = float(numbers.get("chip", CHIP))
	open_seconds = float(numbers.get("open_seconds", OPEN_SECONDS))
	enabled = on
	for part in parts:
		var hp := float(part.get("seal_hp", 0.0))
		_parts[String(part["id"])] = {"seal_hp": hp, "max_hp": hp, "removes": String(part.get("removes", "")),
				"state": SHUT, "opened_at": 0.0, "first_open": 0.0}


static func off() -> RefCounted:
	return load("res://src/boss/weak_points.gd").new([], {}, false)


func active() -> bool:
	return enabled and not _parts.is_empty()


func unbroken() -> int:
	return _parts.values().filter(func(part: Dictionary) -> bool: return part["state"] != BROKEN).size()


func judge(hit: Dictionary) -> Dictionary:
	var id := String(hit.get("point", ""))
	var result := {"gain_scale": 1.0, "point": id, "damage": 0.0, "broke": false, "removes": ""}
	if not active():
		return result
	if bool(hit.get("reel", false)) and state(id) == OPEN:
		var part: Dictionary = _parts[id]
		var punch := maxf(0.0, float(hit.get("punch", 0.0)))
		result["damage"] = minf(punch, float(part["seal_hp"]))
		result["broke"] = punch >= float(part["seal_hp"])
		result["removes"] = part["removes"] if result["broke"] else ""
		return result
	result["gain_scale"] = 1.0 if _bare and open_points().is_empty() else chip
	return result


func apply(answer: Dictionary, now: float) -> void:
	if not active():
		return
	var id := String(answer.get("point", ""))
	if state(id) != OPEN or float(answer.get("gain_scale", 1.0)) < 1.0:
		return
	var part: Dictionary = _parts[id]
	part["opened_at"] = now
	part["seal_hp"] = maxf(0.0, float(part["seal_hp"]) - float(answer.get("damage", 0.0)))
	if bool(answer.get("broke", false)):
		part["seal_hp"] = 0.0
		part["state"] = BROKEN
		_bare = true


func open(id: String, now: float) -> bool:
	if not active() or state(id) != SHUT:
		return false
	var part: Dictionary = _parts[id]
	part["state"] = OPEN
	part["opened_at"] = now
	part["first_open"] = now
	_bare = false
	return true


func step(now: float) -> void:
	if not active():
		return
	for id in _parts:
		var part: Dictionary = _parts[id]
		if int(part["state"]) != OPEN:
			continue
		if now - float(part["first_open"]) < OPEN_MIN:
			continue
		if now - float(part["opened_at"]) >= open_seconds:
			part["state"] = SHUT


func bare() -> bool:
	return _bare


func has(id: String) -> bool:
	return _parts.has(id)


func state(id: String) -> int:
	return int(_parts[id]["state"]) if _parts.has(id) else SHUT


func open_points() -> Array:
	var out := []
	for id in _parts:
		if int(_parts[id]["state"]) == OPEN:
			out.append(id)
	return out


func seal_hp(id: String) -> float:
	return float(_parts[id]["seal_hp"]) if _parts.has(id) else 0.0


func removed_families() -> Array:
	var out := []
	for id in _parts:
		var family := String(_parts[id]["removes"])
		if int(_parts[id]["state"]) == BROKEN and family != "" and not out.has(family):
			out.append(family)
	return out
