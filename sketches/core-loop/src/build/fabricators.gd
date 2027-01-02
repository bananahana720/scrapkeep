extends RefCounted

# What a part costs, and the rules for scrapping one into an ingot and pressing one from it.

const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const RingRows := preload("res://src/core/ring_rows.gd")

const COG_PRICES := {
	"reroll_base": 30, "reroll_growth": 1.5, "cell_base": 40, "cell_growth": 1.6, "sell_share": 0.5,
	"weigh_lump": 50, "mass_per_cog": 2.0,
}
const INGOT_TIERS := [1, 2, 3]
const INGOT_RARITY := {1: "common", 2: "rare", 3: "relic"}
const INGOT_NAMES := {1: "Common Scrap Ingot", 2: "Rare Scrap Ingot", 3: "Relic Scrap Ingot"}


static func price(part_id: String, stage: int, purchases := 0) -> int:
	return RingRows.part_price(stage, _tier(part_id), purchases)


# What one copy more than a part can hold is worth: the share a sale pays. Nobody is paid for a burden.
static func surplus_price(part_id: String, stage: int) -> int:
	return 0 if Parts.is_burden(part_id) else floori(float(price(part_id, stage)) * float(COG_PRICES["sell_share"]))


static func off_shelf_price(tier: int, stage: int, purchases := 0) -> int:
	return RingRows.part_price(stage, tier, purchases)


static func _tier(part_id: String) -> int:
	if Relics.is_relic(part_id):
		return 3
	var d: Resource = Parts.def(part_id)
	return d.tier if d != null else 1


static func tier_of(part_id: String) -> int:
	return clampi(_tier(part_id), INGOT_TIERS[0], INGOT_TIERS[-1])


static func can_scrap(part_id: String, run) -> bool:
	if run == null or part_id == "" or not (part_id in run.parts):
		return false
	var d: Resource = Parts.def(part_id)
	return d != null and d.patterns.is_empty() and not Relics.is_relic(part_id) and String(d.rarity) != "relic"


static func _ingot_store(run) -> Dictionary:
	if run == null:
		return {1: 0, 2: 0, 3: 0}
	var raw: Dictionary = run.scrap_ingots
	if raw.is_empty():
		raw = {1: 0, 2: 0, 3: 0}
		run.scrap_ingots = raw
	for t in INGOT_TIERS:
		if not raw.has(t):
			raw[t] = 0
	return raw


static func scrap_ingots(run) -> Dictionary:
	var store := _ingot_store(run)
	return {1: int(store.get(1, 0)), 2: int(store.get(2, 0)), 3: int(store.get(3, 0))}


static func ingot_count(run, tier: int) -> int:
	if not tier in INGOT_TIERS:
		return 0
	return int(_ingot_store(run).get(tier, 0))


static func reset_ingots(run) -> void:
	if run == null:
		return
	run.scrap_ingots = {1: 0, 2: 0, 3: 0}


static func ingots_to_doc(run) -> Dictionary:
	var counts := scrap_ingots(run)
	return {"1": int(counts[1]), "2": int(counts[2]), "3": int(counts[3])}


static func ingots_from_doc(run, doc) -> bool:
	if run == null or not (doc is Dictionary):
		return false
	var next := {}
	for t in INGOT_TIERS:
		var raw = doc.get(str(t), doc.get(t, 0))
		if not (typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT) or not is_finite(float(raw)) \
				or float(raw) < 0.0 or float(raw) != floorf(float(raw)):
			return false
		next[t] = int(raw)
	run.scrap_ingots = next
	return true


static func scrap_part(run, part_id: String, build = null) -> Dictionary:
	if run == null or part_id == "" or run.parts.is_empty():
		return {"ok": false, "reason": "empty", "part_id": part_id}
	if not (part_id in run.parts):
		return {"ok": false, "reason": "not_held", "part_id": part_id}
	if not can_scrap(part_id, run):
		return {"ok": false, "reason": "welded", "part_id": part_id}
	var tier := tier_of(part_id)
	if not run.remove_part(part_id):
		return {"ok": false, "reason": "not_held", "part_id": part_id}
	var store := _ingot_store(run)
	store[tier] = int(store.get(tier, 0)) + 1
	if build != null and build.has_method("recompute"):
		build.recompute()
	return {
		"ok": true,
		"reason": "ok",
		"part_id": part_id,
		"tier": tier,
		"rarity": String(INGOT_RARITY.get(tier, "common")),
		"ingot_name": String(INGOT_NAMES.get(tier, "Scrap Ingot")),
		"ingots": int(store[tier]),
	}


static func press_quote(target_id: String, fuel_id: String, run) -> Dictionary:
	if run == null or target_id == "":
		return {"ok": false, "reason": "empty", "part_id": target_id}
	var d: Resource = Parts.def(target_id)
	if d == null or Relics.is_relic(target_id) or String(d.rarity) == "relic":
		return {"ok": false, "reason": "invalid_target", "part_id": target_id}
	if Parts.stacked_out(target_id, run.parts) or Parts.maxed(target_id, run.parts):
		return {"ok": false, "reason": "capped", "part_id": target_id}
	var tier := tier_of(target_id)
	var ingot := fuel_id == "" and int(run.scrap_ingots.get(tier, 0)) > 0
	if not ingot and (fuel_id == target_id or not can_scrap(fuel_id, run) or tier_of(fuel_id) != tier):
		return {"ok": false, "reason": "no_fuel", "part_id": target_id, "tier": tier}
	return {"ok": true, "reason": "ok", "part_id": target_id, "tier": tier,
		"paid_kind": "ingot" if ingot else "part", "sacrificed": fuel_id}


static func press_part(run, target_part_id: String, rng: RandomNumberGenerator = null, build = null, fuel_id := "") -> Dictionary:
	var quote := press_quote(target_part_id, fuel_id, run)
	if not quote.ok and quote.reason == "no_fuel" and fuel_id == "" and rng != null:
		# Legacy seeded presses explicitly request a random same-tier part.
		var fuel: Array = run.parts.filter(func(id):
			return id != target_part_id and tier_of(id) == quote.tier and can_scrap(id, run))
		if not fuel.is_empty():
			quote = press_quote(target_part_id, fuel[rng.randi_range(0, fuel.size() - 1)], run)
	if not quote.ok:
		return quote
	var store := _ingot_store(run)
	if quote.paid_kind == "ingot":
		store[quote.tier] -= 1
	elif not run.remove_part(quote.sacrificed):
		return {"ok": false, "reason": "no_fuel", "part_id": target_part_id}
	run.add_part(target_part_id, "part_press")
	if build != null and build.has_method("recompute"):
		build.recompute()
	quote["ingots_left"] = store[quote.tier]
	return quote
