extends RefCounted

# What this run breaks machines with: the damage done by ramming and by shooting, saved with the run. Slams and what
# works by itself count for neither.

const KEY := "won_with"
const RAM := "ram"
const SHOT := "shot"
# Less than this is no habit yet. A light machine has about 40.
const LEAST := 400.0
const ANSWERED := "answered"


static func note(extra: Dictionary, way: String, dealt: float) -> void:
	if dealt <= 0.0 or not is_finite(dealt):
		return
	var sums := of(extra)
	sums[way] += dealt
	extra[KEY] = sums


# The way that did more, or "" while the run is too young.
static func most(extra: Dictionary) -> String:
	var sums := of(extra)
	if sums[RAM] + sums[SHOT] < LEAST:
		return ""
	return RAM if sums[RAM] >= sums[SHOT] else SHOT


# The habit a park answers. It is settled once, so that whoever continues a run meets the same machine again.
static func answered(extra: Dictionary, stage: int) -> String:
	var got: Variant = extra.get(ANSWERED)
	if got is Dictionary:
		var kept: Dictionary = got
		var settled: Variant = kept.get("way")
		if kept.get("stage") == stage and settled is String and settled in [RAM, SHOT]:
			return settled
	var way := most(extra)
	if way != "":
		extra[ANSWERED] = {"stage": stage, "way": way}
	return way


# A damaged save counts as a young run.
static func of(extra: Dictionary) -> Dictionary[String, float]:
	var got: Variant = extra.get(KEY)
	var sums: Dictionary[String, float] = {RAM: 0.0, SHOT: 0.0}
	if got is Dictionary:
		var kept: Dictionary = got
		for way: String in sums:
			var sum: Variant = kept.get(way)
			if sum is float or sum is int:
				var amount: float = sum
				sums[way] = maxf(0.0, amount) if is_finite(amount) else 0.0
	return sums
