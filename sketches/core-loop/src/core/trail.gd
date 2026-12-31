extends RefCounted

# Riding along a track in the ground ("trace_rows" of kind "track", presentation/trail_ride.gd) and what stays of it from
# run to run.
# A park whose track was ridden to its end once hangs its part among the first three hooks of every later run, the
# newest first and after that one after the other.

const ParkDefs := preload("res://src/core/park_defs.gd")

const KEY := "trail"
# One a park, in the order the parks come.
const PARTS := ["arc_coil", "frost_vane", "cross_split", "chain_arc", "spiral_wave", "rime_rounds"]
# The slowest moment of a ride, in m/s, gives its rank. Below the first one it breaks.
const RANKS_MPS := [24.0, 32.0, 40.0]


# park -> part.
static func parts() -> Dictionary:
	var out := {}
	for k in PARTS.size():
		out[ParkDefs.of(k + 1)["map"]] = PARTS[k]
	return out


static func rank_of(slowest_mps: float) -> int:
	return RANKS_MPS.filter(func(mps: float) -> bool: return slowest_mps >= mps).size()


# park -> {"far": the best share of a track ridden, "rank": 0 until one was ridden to its end, "track": the id of the one
# with that share}. A damaged row counts as none.
static func kept(profile: RefCounted) -> Dictionary:
	var out := {}
	var saved: Variant = profile.camp_get(KEY, {}) if profile != null else {}
	for park: String in parts():
		var row: Variant = saved.get(park) if saved is Dictionary else null
		if row is Dictionary and row.get("far") is float and (row.get("rank") is float or row.get("rank") is int):
			out[park] = {"far": clampf(row["far"], 0.0, 1.0), "rank": clampi(int(row["rank"]), 0, RANKS_MPS.size()),
				"track": str(row.get("track", ""))}
	return out


# True when this ride went farther or faster than any before it.
static func keep(profile: RefCounted, park: String, track: String, far: float, rank: int) -> bool:
	if profile == null or not parts().has(park):
		return false
	var all := kept(profile)
	var was: Dictionary = all.get(park, {"far": 0.0, "rank": 0, "track": ""})
	if far <= was["far"] and rank <= was["rank"]:
		return false
	all[park] = {"far": maxf(far, was["far"]), "rank": maxi(rank, was["rank"]), "track": track if far >= was["far"] else was["track"]}
	profile.camp_set(KEY, all)
	if was["rank"] == 0 and rank > 0:
		profile.camp_set(KEY + "_new", park)
	return true


# In how many parks a track was ridden to its end.
static func ridden(profile: RefCounted) -> int:
	return kept(profile).values().filter(func(row: Dictionary) -> bool: return row["rank"] > 0).size()


# The part for this run's first hooks that is not one of `offered`, or "".
static func gift(profile: RefCounted, run_seed: int, offered: Array) -> String:
	var all := kept(profile)
	var won: Array = parts().keys().filter(func(park: String) -> bool: return all.get(park, {}).get("rank", 0) > 0 and not parts()[park] in offered)
	if won.is_empty():
		return ""
	var fresh: Variant = profile.camp_get(KEY + "_new", "")
	return parts()[fresh if won.has(fresh) else won[posmod(run_seed, won.size())]]


static func gift_taken_up(profile: RefCounted) -> void:
	profile.camp_set(KEY + "_new", "")


# One entry a park, in order: how far, and the rank.
static func marks(profile: RefCounted) -> Array:
	var all := kept(profile)
	return parts().keys().map(func(park: String) -> Array: return ["trail", all.get(park, {}).get("far", 0.0), all.get(park, {}).get("rank", 0)])
