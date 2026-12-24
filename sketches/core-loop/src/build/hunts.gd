extends RefCounted

const Synergies := preload("res://src/build/synergies.gd")

# Pairs a player hunts. Whoever holds one half has a hole on the ball in the shape of the other,
# and a guard wears it: its row in guard_rows.gd says `"wears": "missing_half"`. No offer names the
# missing half until that guard is met, or `kept_until_stage` is behind. `outline` is a pair of
# shapes in pair_shapes.gd that close into each other.
const ROWS := {
	"wrecking_ball": {"kept_until_stage": 2, "outline": "bayonet"},
}
const MISSING_HALF := "missing_half"


static func has(pair_id: String) -> bool:
	return ROWS.has(pair_id)


# The half a run starts with, then the half a guard wears.
static func halves(pair_id: String) -> Array:
	var call := Synergies.callout(pair_id)
	return [String(call["a"]), String(call["b"])]


static func pair_of(part_id: String) -> String:
	for pair_id in ROWS:
		if part_id in halves(pair_id):
			return pair_id
	return ""


# Every half of every pair: a rack hangs none of them by chance.
static func parts() -> Array:
	var out: Array = []
	for pair_id in ROWS:
		out.append_array(halves(pair_id))
	return out


# The half that would fill the hole, or "" with neither half or both.
static func missing(pair_id: String, held: Array) -> String:
	var pair := halves(pair_id)
	if (pair[0] in held) == (pair[1] in held):
		return ""
	return pair[1] if pair[0] in held else pair[0]


static func closed(pair_id: String, held: Array) -> bool:
	return has(pair_id) and halves(pair_id).all(func(id): return id in held)


# Whether taking `part_id` has just closed its pair. `held` already counts it.
static func closes(part_id: String, held: Array) -> bool:
	var pair_id := pair_of(part_id)
	return pair_id != "" and missing(pair_id, held) == "" and held.count(part_id) == 1


static func open(held: Array) -> Array:
	return ROWS.keys().filter(func(pair_id): return missing(pair_id, held) != "")


# The pair whose halves sit on the ball: a hole still open first, else one that has locked.
static func shown(held: Array) -> String:
	var holes := open(held)
	if not holes.is_empty():
		return holes[0]
	for pair_id in ROWS:
		if halves(pair_id)[0] in held:
			return pair_id
	return ""


# 0 for the half a run starts with, 1 for the half a guard wears, -1 for any other part.
static func side_of(part_id: String) -> int:
	var pair_id := pair_of(part_id)
	return -1 if pair_id == "" else halves(pair_id).find(part_id)


static func outline(pair_id: String) -> String:
	return String(ROWS[pair_id]["outline"])


static func withheld(held: Array, stage: int, met: Dictionary) -> Array:
	return open(held).filter(func(pair_id): return _kept(pair_id, stage, met)).map(func(pair_id): return missing(pair_id, held))


# Missing halves whose guard is behind: the next shelf carries them.
static func promised(held: Array, stage: int, met: Dictionary) -> Array:
	return open(held).filter(func(pair_id): return not _kept(pair_id, stage, met)).map(func(pair_id): return missing(pair_id, held))


static func _kept(pair_id: String, stage: int, met: Dictionary) -> bool:
	return stage <= int(ROWS[pair_id]["kept_until_stage"]) and not met.has(pair_id)
