extends RefCounted

# Riding along a track in the ground ("trace_rows" of kind "track", presentation/trail_ride.gd) and what stays of it from
# run to run.
# A park whose track was ridden to its end once hangs its part among the first three hooks of every later run, the
# newest first and after that one after the other.

const ParkDefs := preload("res://src/core/park_defs.gd")
const Profile := preload("res://src/core/profile.gd")
const RunState := preload("res://src/core/run_state.gd")

const KEY := "trail"
const NEWEST := "trail_new"
# One a park, in the order the parks come.
const PARTS: Array[String] = ["arc_coil", "frost_vane", "cross_split", "chain_arc", "spiral_wave", "rime_rounds"]
# The slowest moment of a ride, in m/s, gives its rank. Below the first one it breaks.
const RANKS_MPS: Array[float] = [24.0, 32.0, 40.0]


# park -> part.
static func parts() -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for k: int in PARTS.size():
		out[str(ParkDefs.of(k + 1)["map"])] = PARTS[k]
	return out


static func rank_of(slowest_mps: float) -> int:
	return RANKS_MPS.filter(func(mps: float) -> bool: return slowest_mps >= mps).size()


# park -> {"far": the best share of a track ridden, "rank": 0 until one was ridden to its end, "track": the id of the one
# with that share}. A damaged row counts as none.
static func kept(profile: Profile) -> Dictionary[String, Dictionary]:
	var out: Dictionary[String, Dictionary] = {}
	var saved: Variant = profile.camp_get(KEY) if profile != null else null
	if not saved is Dictionary:
		return out
	var rows: Dictionary = saved
	for park: String in parts():
		if not rows.get(park) is Dictionary:
			continue
		var row: Dictionary = rows[park]
		if typeof(row.get("far")) == TYPE_FLOAT and typeof(row.get("rank")) in [TYPE_FLOAT, TYPE_INT]:
			var far: float = row["far"]
			var rank: int = row["rank"]
			out[park] = {"far": clampf(far, 0.0, 1.0), "rank": clampi(rank, 0, RANKS_MPS.size()), "track": str(row.get("track", ""))}
	return out


static func keep(profile: Profile, park: String, track: String, far: float, rank: int) -> void:
	if profile == null or not parts().has(park):
		return
	var all := kept(profile)
	var best := _far(all, park)
	var was := _rank(all, park)
	if far <= best and rank <= was:
		return
	all[park] = {"far": maxf(far, best), "rank": maxi(rank, was), "track": track if far >= best else all[park]["track"]}
	profile.camp_set(KEY, all)
	if was == 0 and rank > 0:
		profile.camp_set(NEWEST, park)


# In how many parks a track was ridden to its end.
static func ridden(profile: Profile) -> int:
	return _won(kept(profile)).size()


# The part for this run's first hooks that is not one of `offered`, or "".
static func gift(profile: Profile, run_seed: int, offered: Array) -> String:
	var part_of := parts()
	var won := _won(kept(profile)).filter(func(park: String) -> bool: return not part_of[park] in offered)
	if won.is_empty():
		return ""
	var newest := str(profile.camp_get(NEWEST, ""))
	return part_of[newest if won.has(newest) else str(won[posmod(run_seed, won.size())])]


# A new run hangs it on its first hook, before the run is written down for Continue. A park's own standing gift hangs on
# the last one.
static func begin(profile: Profile, run: RunState) -> void:
	if profile == null or not run.start_pick_pending():
		return
	var part := gift(profile, run.run_seed, run.start_pick_options())
	if part != "":
		run.hold_in_start_pick(part, 0)
		profile.camp_set(NEWEST, "")


# One [how far, rank] a park, in order.
static func marks(profile: Profile) -> Array:
	var all := kept(profile)
	return parts().keys().map(func(park: String) -> Array: return [_far(all, park), _rank(all, park)])


static func _won(all: Dictionary[String, Dictionary]) -> Array:
	return parts().keys().filter(func(park: String) -> bool: return _rank(all, park) > 0)


static func _far(all: Dictionary[String, Dictionary], park: String) -> float:
	return all[park]["far"] if all.has(park) else 0.0


static func _rank(all: Dictionary[String, Dictionary], park: String) -> int:
	return all[park]["rank"] if all.has(park) else 0
