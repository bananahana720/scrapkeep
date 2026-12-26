extends RefCounted

const LINK := "chain_link"
const PIVOT := "chain_pivot"
const END := "chain_end"
const MISS := "chain_miss"
const MAX_CHAINS_PER_PILOT := 1

const PER_LINK := 0.3
const COMBO_CAP := 6
const BURST := {3: 4, 4: 6, 5: 9, 6: 12}
const GRACE := 0.8

var cap := COMBO_CAP
var combo := 0
var links := 0
var pivots := 0
var grace_left := 0.0
var finished: Array = []
var best_combo := 0
var misses := 0
var mutations := {}

var _active := false
var _pivot_run := 0
var _airborne := false
var _held := false
# The last chain was taken away (a fall, a restart), so it has no end of its own.
var _taken := false


func active() -> bool:
	return _active


func set_mutations(slots: Dictionary) -> void:
	mutations.clear()
	for slot in ["head", "line", "drive"]:
		if not slots.has(slot):
			continue
		var v: Variant = slots[slot]
		var mut_id := String(v["id"]) if v is Dictionary else String(v)
		if mut_id != "":
			mutations[slot] = mut_id


func active_mutations() -> Dictionary:
	return mutations.duplicate()


func snapshot() -> Dictionary:
	return {
		"active": _active,
		"combo": combo,
		"links": links,
		"pivots": pivots,
		"multiplier": multiplier(),
		"grace_left": grace_left,
		"mutations": mutations.duplicate(),
	}


func multiplier() -> float:
	return 1.0 + PER_LINK * maxf(0.0, minf(float(combo), float(cap)) - 1.0)


# An own pole holds the chain: it neither ends it as a second wall would nor counts as a hit,
# and the floor cannot end the chain while the line is on it.
func hold() -> void:
	grace_left = 0.0
	_held = true


func link(on_enemy: bool, grounded: bool) -> Array:
	var out: Array = []
	grace_left = 0.0
	_held = false
	if on_enemy:
		_active = true
		_taken = false
		combo += 1
		links += 1
		_pivot_run = 0
		_airborne = not grounded
		best_combo = maxi(best_combo, combo)
		out.append({"id": LINK, "cause": ""})
		return out
	if _active and _pivot_run >= 1:
		out.append_array(_end("double_pivot", false))
		return out
	_active = true
	pivots += 1
	_pivot_run += 1
	_airborne = not grounded
	out.append({"id": PIVOT, "cause": ""})
	return out


func let_go() -> void:
	if _active:
		grace_left = GRACE


func tick(delta: float, grounded: bool, hooked: bool) -> Array:
	if not _active:
		return []
	_held = _held and hooked
	if grounded and _airborne and not _held:
		return _end("ground", false)
	_airborne = not grounded
	if not hooked and grace_left > 0.0:
		grace_left = maxf(0.0, grace_left - delta)
		if grace_left <= 0.0:
			return _end("grace", false)
	return []


# How much of the time to hook on again is left once the line let go: 1 while it holds.
func time_left() -> float:
	return grace_left / GRACE if _active and grace_left > 0.0 else 1.0


func dry_fire() -> Array:
	var out: Array = []
	misses += 1
	if _active:
		out.append_array(_end("dry_fire", false))
	out.append({"id": MISS, "cause": ""})
	return out


func pay() -> Dictionary:
	var mult := multiplier()
	var events := _end("paid", true) if _active else []
	return {"mult": mult, "events": events}


func last_paid_combo() -> int:
	if finished.is_empty() or not finished.back().get("paid", false):
		return 0
	return int(finished.back().get("combo", 0))


# Whether the chain that has just gone was paid, and not dropped or taken away.
func cashed_in() -> bool:
	return not _taken and last_paid_combo() > 0


func last_burst() -> int:
	return int(BURST.get(mini(last_paid_combo(), COMBO_CAP), 0))


func reset() -> void:
	combo = 0
	links = 0
	pivots = 0
	grace_left = 0.0
	finished.clear()
	best_combo = 0
	misses = 0
	mutations.clear()
	_taken = false
	_active = false
	_pivot_run = 0
	_airborne = false
	_held = false


func clear_active() -> void:
	_taken = combo > 0
	combo = 0
	links = 0
	pivots = 0
	grace_left = 0.0
	_active = false
	_pivot_run = 0
	_airborne = false
	_held = false


func _end(cause: String, paid: bool) -> Array:
	finished.append({"links": links, "pivots": pivots, "combo": combo, "paid": paid, "cause": cause})
	combo = 0
	links = 0
	pivots = 0
	grace_left = 0.0
	_active = false
	_pivot_run = 0
	_airborne = false
	_held = false
	return [{"id": END, "cause": cause}]
