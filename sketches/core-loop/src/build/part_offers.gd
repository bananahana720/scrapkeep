extends RefCounted

const PartDef := preload("res://src/build/part_def.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Items := preload("res://src/build/items.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Nemesis := preload("res://src/combat/nemesis.gd")
const Relics := preload("res://src/build/relics.gd")
const MakerDefs := preload("res://src/build/maker_defs.gd")
const PartMutations := preload("res://src/build/part_mutations.gd")

const SOURCE_RARITIES := {
	"fabricator": ["common"],
	"vault": ["rare"],
	"milestone": ["relic"],
}

const WORLD_ESCALATION_STAGE_W2 := 3
const WORLD_ESCALATION_STAGE_W3 := 5

const SOURCE_RARITIES_BY_WORLD := {
	1: {"fabricator": ["common"], "vault": ["rare"], "milestone": ["relic"]},
	2: {"fabricator": ["common", "rare"], "vault": ["rare", "relic"], "milestone": ["relic"]},
	3: {"fabricator": ["common", "rare"], "vault": ["rare", "relic"], "milestone": ["relic"]},
}

const GATE_RARITIES_BY_WORLD := {
	1: [["common"], ["common", "rare"], ["rare", "relic"]],
	2: [["common", "rare"], ["rare"], ["rare", "relic"]],
	3: [["common", "rare"], ["rare", "relic"], ["rare", "relic"]],
}

const STAGE_RARE_MULT := {1: 1.0, 2: 2.8, 3: 5.5}

const VERB_EFFECTS := [
	"pike_fuse", "dash_wake", "reel_chain", "slam_crack", "second_bell", "line_leash",
	"boomerang_return", "orbital_satellites", "prism_refract", "coin_shot",
	"slag_zone", "pocket_aura", "seismic_cone", "air_static",
]

const WORLD_VERB_PARTS := [
	"slag_pike", "halo_rig", "backwash", "barbed_reel", "faultline_cap", "second_bell",
	"long_leash", "fan_spread", "helix_drill", "basalt_ram", "storm_capacitor",
	"boomerang_spool", "orbital_flywheel", "prism_splitter", "slag_furnace",
]

const ARCHETYPES := {
	"heavy_melee": {
		"makers": ["fleet_surplus", "waking", "moss"],
		"anchors": ["ram_plow", "basalt_ram", "drop_weight", "ballast_drum", "faultline_cap",
			"barbed_reel", "impact_driver", "winch_pawl", "ten_pin", "pin_setter",
			"warhead_slug", "orbital_flywheel", "brace_frame", "re_rack"],
		"grapple_muts": ["wrecking_flail", "tether_slam", "dragnet_siphon"],
	},
	"run_n_gun": {
		"makers": ["redjaw", "fleet_surplus", "highdraft_roosts"],
		"anchors": ["gatling_heart", "fan_spread", "helix_drill", "double_feed", "slag_pike",
			"halo_rig", "brass_drum", "heavy_breech", "cross_split", "spiral_wave",
			"chain_arc", "boomerang_spool", "prism_splitter", "slag_furnace", "runner_overclock"],
		"grapple_muts": ["det_cord", "sonic_snap_sling"],
	},
	"spell_cast": {
		"makers": ["spillway_works", "highdraft_roosts", "mind_glass"],
		"anchors": ["spare_cell", "storm_capacitor", "second_bell", "overcharge_coil",
			"echo_charge", "cap_relay", "quick_spool", "reserve_tank", "backwash",
			"long_leash", "galvanic_rounds", "rime_rounds", "arc_coil", "pylon_capacitor"],
		"grapple_muts": ["hot_wire", "live_bus"],
	},
}

const MILESTONE_FOR_EVENT := {
	"surge_run": "rime_heart",
	"hold_the_relay": "tempest_core",
}
const MILESTONE_ORDER := ["scrap_gravity", "tempest_core", "rime_heart"]

const SYNERGY_BAIT := 0.35
const HIGH_IMPACT_SYNERGY_BAIT := 0.50

const MAKER_NUDGE_AT := 2
const MAKER_NUDGE := 1.1
const ARCHETYPE_NUDGE_AT := 2
const ARCHETYPE_NUDGE := 1.45
const WORLD_VERB_NUDGE := 1.35
const WORLD_SIGNATURE_NUDGE := 1.6

const ANSWERS := {
	"long_barrel": ["range"], "focus_lens": ["range"], "horizon_optic": ["range"],
	"tracer_round": ["range", "fuse"],
	"cross_split": ["spread"], "spiral_wave": ["spread"], "chain_arc": ["spread"], "fan_spread": ["spread"],
	"helix_drill": ["spread"], "ring_wave": ["spread"], "tempest_core": ["spread"], "arc_coil": ["spread"],
	"static_burr": ["spread"],
	"loose_trigger": ["fuse"], "double_feed": ["fuse"], "gatling_heart": ["fuse"],
	"brace_frame": ["cc"],
	"hot_rivets": ["plating"], "slag_rounds": ["plating"], "sunforged_core": ["plating"], "ram_plow": ["plating"],
	"overpressure": ["plating"], "warhead_slug": ["plating"], "clean_break": ["plating"], "ballast_drum": ["plating"],
}

const PATTERN_PARTS := ["spiral_wave", "cross_split", "chain_arc"]
const PATTERN_GUARANTEE_STAGE := 2
const RUNG_FLOOR := 1

const GENERATED_SHARE := 0.25

const KITS := {
	"pylon_engineer": {"skill": ["arc", "anchor"], "defence": ["arc", "anchor", "kinetic"]},
	"runner_gunner": {"skill": ["speed"], "movement": ["speed"]},
	"demolitions_caster": {"weapon": ["arc", "chain", "frost", "spiral"], "movement": []},
	"tarn": {"weapon": ["kinetic"], "defence": ["kinetic", "anchor"]},
	"tally": {"weapon": ["split"], "defence": ["speed", "mass"]},
	"remembered_cannon": {"weapon": ["mass"], "skill": ["mass", "kinetic", "speed"]},
}
const KIT_SHARE := 0.7
const REST_OF_NEUTRAL := 0.15
const KIT_PART_CAP := 0.25
const MOVEMENT_SHARE := 0.12
const CLASS_MOVEMENT_SHARE := 0.06
const NEUTRAL_SHELF := ["hot_rivets", "loose_trigger", "long_barrel", "rivet_plating", "rivet_seam", "magnet_spool", "fast_hands"]
const _NEUTRAL_SHELF_SET := {
	"hot_rivets": true, "loose_trigger": true, "long_barrel": true,
	"rivet_plating": true, "rivet_seam": true, "magnet_spool": true, "fast_hands": true,
}
const NEUTRAL_LEAN := 4.0
const NEUTRAL_WEAPON_EASE := 0.1
const NEUTRAL_REPEAT_CAP := 2

static var maker_nudge_on := true
static var archetype_nudge_on := true
static var answer_nudge_on := true
static var _answering_by_class := {}
static var _std_ops := {}
static var _std_ops_epoch := -1
static var _std_row_fn: Callable
static var _std_def_fn: Callable
static var _std_all_rows: Dictionary = {}
static var _pool_cache := {}
static var _bucket_cache := {}
static var _kit_cache := {}
static var _harder_cache := {}
static var _rarity_cache := {}


static func reset_for_tests() -> void:
	maker_nudge_on = true
	archetype_nudge_on = true
	answer_nudge_on = true
	_answering_by_class.clear()
	_std_ops = {}
	_std_ops_epoch = -1
	_std_row_fn = Callable()
	_std_def_fn = Callable()
	_std_all_rows = {}
	_pool_cache.clear()
	_bucket_cache.clear()
	_kit_cache.clear()
	_harder_cache.clear()
	_rarity_cache.clear()


static func bind_standard_ops(ops: Dictionary, epoch: int) -> void:
	_std_ops = ops
	_std_ops_epoch = epoch
	_std_row_fn = ops["row"]
	_std_def_fn = ops["def"]
	_std_all_rows = (ops["all_rows"] as Callable).call()
	_pool_cache.clear()
	if _bucket_cache.is_empty():
		for key in _std_all_rows:
			var r: Dictionary = _std_all_rows[key]
			_bucket_cache[key] = _compute_bucket(r)
			_rarity_cache[key] = String(r.get("rarity", "common"))


static func _kit_map_for(class_id: String) -> Dictionary:
	if _kit_cache.has(class_id):
		return _kit_cache[class_id]
	var kit_spec: Dictionary = KITS[class_id]
	var out := {}
	for key in _std_all_rows:
		var r: Dictionary = _std_all_rows[key]
		var matched := String(r.get("class_id", "")) == class_id
		if not matched:
			var tags: Array = kit_spec.get(_bucket_cache[key], [])
			for tag in r.get("tags", []):
				if tag in tags:
					matched = true
					break
		out[key] = matched
	_kit_cache[class_id] = out
	return out


static func _answering(class_id: String) -> Dictionary:
	if not _answering_by_class.has(class_id):
		var ids := {}
		for part_id in ANSWERS:
			if Nemesis.answers(class_id, ANSWERS[part_id]):
				ids[part_id] = true
		_answering_by_class[class_id] = ids
	return _answering_by_class[class_id]


static func pick_rarity_scaled(rng: RandomNumberGenerator, allowed: Array, rare_mult: float, active_tier: int) -> String:
	var tier_mult: float = float(RunTier.row(active_tier).rare_weight) if active_tier != 0 else 1.0
	var combined_rare := tier_mult * rare_mult
	if is_equal_approx(combined_rare, 1.0):
		return ItemGen.pick_rarity(rng, allowed)
	var total := 0.0
	var weights := {}
	for rarity in allowed:
		weights[rarity] = ItemGen.weight_of(rarity) * (combined_rare if rarity == "rare" else 1.0)
		total += weights[rarity]
	var x := rng.randf() * total
	for rarity in allowed:
		x -= weights[rarity]
		if x < 0.0:
			return rarity
	return allowed[-1]


static func world_for_stage(stage: int) -> int:
	return 1 if stage < WORLD_ESCALATION_STAGE_W2 else (2 if stage < WORLD_ESCALATION_STAGE_W3 else 3)


static func stage_rare_mult(stage: int) -> float:
	return float(STAGE_RARE_MULT.get(world_for_stage(stage), 1.0))


static func source_rarities(source: String, stage := 1) -> Array:
	var table: Dictionary = SOURCE_RARITIES_BY_WORLD.get(world_for_stage(stage), SOURCE_RARITIES)
	return (table.get(source, SOURCE_RARITIES.get(source, ["common"])) as Array).duplicate()


static func gate_rarities(bonus_cores: int, stage := 1) -> Array:
	var tiers: Array = GATE_RARITIES_BY_WORLD.get(world_for_stage(stage), GATE_RARITIES_BY_WORLD[1])
	return (tiers[clampi(bonus_cores, 0, tiers.size() - 1)] as Array).duplicate()


static func listed_only() -> bool:
	return Synergies.table != null and Synergies.table.parts_listed()


static func rung_of(part_id: String, def_fn: Callable) -> int:
	var d: Resource = def_fn.call(part_id)
	return maxi(0, PartDef.RARITIES.find(ItemGen.resolve_rarity(String(d.rarity)))) if d != null else 0


static func changes_behaviour(part_id: String, def_fn: Callable) -> bool:
	if PartMutations.is_grapple_mutation_part(part_id):
		return true
	var d: Resource = def_fn.call(part_id)
	if d == null:
		return false
	return d.changes_behaviour() or String(d.effect.get("do", "")) in VERB_EFFECTS


static func is_high_impact(part_id: String, def_fn: Callable) -> bool:
	if Relics.is_relic(part_id) or PartMutations.is_grapple_mutation_part(part_id) or changes_behaviour(part_id, def_fn):
		return true
	if Items.grapple_mutation_of(part_id) != "":
		return true
	var d: Resource = def_fn.call(part_id)
	return d != null and d.bits != 0 and rung_of(part_id, def_fn) >= RUNG_FLOOR


static func _offer_pool_raw(class_id: String, rarities: Array, ops: Dictionary) -> Array:
	var use_cache := _std_ops_epoch >= 0 and is_same(ops, _std_ops)
	var cache_key := ""
	if use_cache:
		cache_key = "%d:%d:%s:%s" % [_std_ops_epoch, Synergies.table_epoch(), class_id, ",".join(rarities)]
		if _pool_cache.has(cache_key):
			return _pool_cache[cache_key]
	var pool: Array = []
	var all: Dictionary = _std_all_rows if use_cache else ops["all_rows"].call()
	var listed := listed_only()
	var opened: Dictionary = ops["opened_items"]
	var is_burden_fn: Callable = ops["is_burden"]
	var seam_met_fn: Callable = ops["seam_met"]
	var rarity_set := {}
	for rr in rarities:
		rarity_set[rr] = true
	for key in all:
		var r: Dictionary = all[key]
		if listed and not Synergies.table.part_in_play(key) and not opened.has(key):
			continue
		if is_burden_fn.call(key):
			continue
		if not rarity_set.has(r["rarity"]) or r.get("shop_only", false) or not seam_met_fn.call(r.get("needs", "")):
			continue
		var only: String = r.get("class_id", "")
		if only != "" and only != class_id:
			continue
		pool.append(key)
	if use_cache:
		_pool_cache[cache_key] = pool
	return pool


static func offer_pool(class_id: String, rarities: Array, ops: Dictionary) -> Array:
	rarities = ItemGen.resolve_rarities(rarities)
	var raw := _offer_pool_raw(class_id, rarities, ops)
	return raw.duplicate() if (_std_ops_epoch >= 0 and is_same(ops, _std_ops)) else raw


static func odds_for(rarities: Array, class_id: String, ops: Dictionary) -> Array:
	var live: Array = []
	for r in ItemGen.resolve_rarities(rarities):
		if not _offer_pool_raw(class_id, [r], ops).is_empty():
			live.append(r)
	return ItemGen.odds(live)


static func _compute_bucket(r: Dictionary) -> String:
	var family := String(r.get("family", ""))
	var touches := String(r.get("touches", ""))
	if touches in ["haul", "special"] or family == "class":
		return "skill"
	if family in ["weapon", "pattern"] or touches == "fire":
		return "weapon"
	if family == "mobility" or r.get("mods", {}).has("cruise"):
		return "movement"
	var shown: String = r.get("icon", PartDef.ICON_FOR_FAMILY.get(family, "utility"))
	match shown:
		"defense":
			return "defence"
		"damage", "transform":
			return "weapon"
		"mobility":
			return "movement"
	return "skill"


static func bucket_of(part_id: String, row_fn: Callable) -> String:
	if _std_ops_epoch >= 0 and row_fn == _std_row_fn:
		if _bucket_cache.has(part_id):
			return _bucket_cache[part_id]
		var r: Dictionary = _std_all_rows.get(part_id, {})
		if r.is_empty():
			r = row_fn.call(part_id)
			return _compute_bucket(r)
		var b := _compute_bucket(r)
		_bucket_cache[part_id] = b
		return b
	return _compute_bucket(row_fn.call(part_id))


static func in_kit(class_id: String, part_id: String, row_fn: Callable) -> bool:
	if not KITS.has(class_id):
		return false
	if _std_ops_epoch >= 0 and row_fn == _std_row_fn:
		var cls_cache: Dictionary = _kit_cache.get(class_id, {})
		if cls_cache.has(part_id):
			return cls_cache[part_id]
		var r: Dictionary = _std_all_rows.get(part_id, {})
		if r.is_empty():
			r = row_fn.call(part_id)
			if String(r.get("class_id", "")) == class_id:
				return true
			var dyn_tags: Array = KITS[class_id].get(_compute_bucket(r), [])
			for tag in r.get("tags", []):
				if tag in dyn_tags:
					return true
			return false
		var matched := String(r.get("class_id", "")) == class_id
		if not matched:
			var tags: Array = KITS[class_id].get(bucket_of(part_id, row_fn), [])
			for tag in r.get("tags", []):
				if tag in tags:
					matched = true
					break
		if not _kit_cache.has(class_id):
			_kit_cache[class_id] = {}
		_kit_cache[class_id][part_id] = matched
		return matched
	var r: Dictionary = row_fn.call(part_id)
	if String(r.get("class_id", "")) == class_id:
		return true
	var tags: Array = KITS[class_id].get(bucket_of(part_id, row_fn), [])
	for tag in r.get("tags", []):
		if tag in tags:
			return true
	return false


static func _hits_harder(part_id: String, def_fn: Callable) -> bool:
	if _std_ops_epoch >= 0 and def_fn == _std_def_fn and _std_all_rows.has(part_id):
		if _harder_cache.has(part_id):
			return _harder_cache[part_id]
		var d: Resource = def_fn.call(part_id)
		var hard: bool = d.hits_harder()
		_harder_cache[part_id] = hard
		return hard
	return def_fn.call(part_id).hits_harder()


static func _neutral_slot(class_id: String, pool: Array, offered: Dictionary, row_fn: Callable) -> Array:
	var out: Array = []
	for key in pool:
		if _NEUTRAL_SHELF_SET.has(key) and not in_kit(class_id, key, row_fn) \
				and int(offered.get(key, 0)) < NEUTRAL_REPEAT_CAP:
			out.append(key)
	return out


static func _uncapped(class_id: String, pool: Array, offered: Dictionary, row_fn: Callable) -> Array:
	if offered.is_empty():
		return pool
	var out: Array = []
	for key in pool:
		if not _NEUTRAL_SHELF_SET.has(key) or in_kit(class_id, key, row_fn) \
				or int(offered.get(key, 0)) < NEUTRAL_REPEAT_CAP:
			out.append(key)
	return out


static func swap_stacked_out(rng: RandomNumberGenerator, class_id: String, held: Array, picks: Array, pool: Array,
		offered: Dictionary, ops: Dictionary) -> Array:
	if held.is_empty() or picks.is_empty():
		return picks.duplicate()
	var stacked_out_fn: Callable = ops["stacked_out"]
	var any_stacked := false
	for key in picks:
		if stacked_out_fn.call(key, held):
			any_stacked = true
			break
	if not any_stacked:
		return picks.duplicate()
	var row_fn: Callable = ops["row"]
	var def_fn: Callable = ops["def"]
	var out: Array = []
	var left: Array = []
	for key in _uncapped(class_id, pool, offered, row_fn):
		if not stacked_out_fn.call(key, held) and not key in picks:
			left.append(key)
	for key in picks:
		if not stacked_out_fn.call(key, held):
			out.append(key)
			continue
		var hard := _hits_harder(key, def_fn)
		var shelf := _NEUTRAL_SHELF_SET.has(key)
		var kept: Array = []
		for k in left:
			if (not hard or _hits_harder(k, def_fn)) and (not shelf or _NEUTRAL_SHELF_SET.has(k)):
				kept.append(k)
		if kept.is_empty():
			kept = left
		var bucket := bucket_of(key, row_fn)
		var kit := in_kit(class_id, key, row_fn)
		var same: Array = []
		for k in kept:
			if bucket_of(k, row_fn) == bucket and in_kit(class_id, k, row_fn) == kit:
				same.append(k)
		if same.is_empty():
			for k in kept:
				if bucket_of(k, row_fn) == bucket:
					same.append(k)
		if same.is_empty():
			same = kept
		if same.is_empty():
			continue
		var swap: String = same[rng.randi_range(0, same.size() - 1)]
		out.append(swap)
		left.erase(swap)
	return out


static func _lean_slot(rng: RandomNumberGenerator, rarity: String, class_id: String, pool: Array,
		offered: Dictionary, picks: Array, exclude: Array, nudge: Dictionary, ops: Dictionary) -> String:
	if not listed_only() and rng.randf() < (1.0 - KIT_SHARE) * GENERATED_SHARE:
		var recipe := ItemGen.roll_id(rng, rarity)
		return "" if recipe in picks or recipe in exclude else recipe
	var slot := slot_weights(rarity, class_id, pool, offered, nudge, ops)
	if slot["candidates"].is_empty():
		return ""
	return pick_weight(rng, slot["candidates"], slot["weights"])


static func slot_weights(rarity: String, class_id: String, pool: Array, offered: Dictionary,
		nudge: Dictionary, ops: Dictionary) -> Dictionary:
	var row_fn: Callable = ops["row"]
	var kit: Dictionary = KITS[class_id]
	var is_std := _std_ops_epoch >= 0 and is_same(ops, _std_ops)
	var all: Dictionary = _std_all_rows if is_std else ops["all_rows"].call()
	var cls_kit: Dictionary = _kit_map_for(class_id) if is_std else {}
	var has_offered := not offered.is_empty()
	var candidates: Array = []
	var open: Array = []
	if is_std:
		for key in pool:
			var in_k: bool = cls_kit.get(key, false)
			if has_offered and not in_k and _NEUTRAL_SHELF_SET.has(key) and int(offered.get(key, 0)) >= NEUTRAL_REPEAT_CAP:
				continue
			open.append(key)
			if _rarity_cache.get(key, "common") == rarity:
				candidates.append(key)
	else:
		open = _uncapped(class_id, pool, offered, row_fn)
		for key in open:
			var row_entry = all.get(key)
			var r_str: String = String(row_entry.get("rarity", "common")) if row_entry is Dictionary else "common"
			if r_str == rarity:
				candidates.append(key)
	if candidates.is_empty():
		candidates = open
	if candidates.is_empty():
		return {"candidates": [], "weights": {}}
	var moving_list: Array = []
	var still_list: Array = []
	var shelf_list: Array = []
	var rest_list: Array = []
	var key_buckets := {}
	if is_std:
		for key in candidates:
			var b: String = _bucket_cache[key] if _bucket_cache.has(key) else bucket_of(key, row_fn)
			key_buckets[key] = b
			if cls_kit.get(key, false):
				if b == "movement":
					moving_list.append(key)
				else:
					still_list.append(key)
			elif _NEUTRAL_SHELF_SET.has(key):
				shelf_list.append(key)
			else:
				rest_list.append(key)
	else:
		for key in candidates:
			var b := bucket_of(key, row_fn)
			key_buckets[key] = b
			if in_kit(class_id, key, row_fn):
				if b == "movement":
					moving_list.append(key)
				else:
					still_list.append(key)
			elif _NEUTRAL_SHELF_SET.has(key):
				shelf_list.append(key)
			else:
				rest_list.append(key)
	var moving := MOVEMENT_SHARE if kit.has("movement") \
		else minf(MOVEMENT_SHARE, CLASS_MOVEMENT_SHARE * moving_list.size())
	var neutral := 1.0 - KIT_SHARE
	var rest_share := neutral * REST_OF_NEUTRAL if not rest_list.is_empty() else 0.0
	var s_moving := moving
	var s_still := KIT_SHARE - moving
	var s_shelf := neutral - rest_share
	var s_rest := rest_share
	if moving_list.is_empty():
		s_still += s_moving
		s_moving = 0.0
	if still_list.is_empty():
		if not shelf_list.is_empty():
			s_shelf += s_still
		else:
			s_rest += s_still
		s_still = 0.0
	if shelf_list.is_empty():
		if not still_list.is_empty():
			s_still += s_shelf
		else:
			s_rest += s_shelf
		s_shelf = 0.0
	if rest_list.is_empty() and s_rest > 0.0:
		s_moving += s_rest
		s_rest = 0.0
	var weights := {}
	var has_movement_kit := kit.has("movement")
	var has_weapon_kit := kit.has("weapon")
	var has_shelf := not shelf_list.is_empty()
	var group_lists: Array = [moving_list, still_list, shelf_list, rest_list]
	var group_shares: Array[float] = [s_moving, s_still, s_shelf, s_rest]
	for gi in 4:
		var g_list: Array = group_lists[gi]
		if g_list.is_empty():
			continue
		var g_share: float = group_shares[gi]
		var sum := 0.0
		var is_shelf := gi == 2
		var is_rest := gi == 3
		for key in g_list:
			var lean := 1.0
			if is_shelf or is_rest:
				var b: String = key_buckets[key]
				if is_shelf and kit.has(b) and (b != "weapon" or has_movement_kit):
					lean = NEUTRAL_LEAN
				elif (is_shelf or has_shelf) and b == "weapon" and not has_weapon_kit:
					lean = NEUTRAL_WEAPON_EASE
			var val: float = lean / (1.0 + float(offered.get(key, 0))) if has_offered else lean
			weights[key] = val
			sum += val
		for key in g_list:
			weights[key] = g_share * float(weights[key]) / sum
	var excess := 0.0
	for key in moving_list:
		var w: float = weights[key]
		if w > KIT_PART_CAP:
			excess += w - KIT_PART_CAP
			weights[key] = KIT_PART_CAP
	for key in still_list:
		var w: float = weights[key]
		if w > KIT_PART_CAP:
			excess += w - KIT_PART_CAP
			weights[key] = KIT_PART_CAP
	if excess > 0.0:
		for g_list in [shelf_list, rest_list]:
			if excess > 0.0 and not g_list.is_empty():
				var room := 0.0
				for key in g_list:
					room += float(weights[key])
				var inv_n := 1.0 / float(g_list.size())
				for key in g_list:
					var w: float = weights[key]
					weights[key] = w + excess * (w / room if room > 0.0 else inv_n)
				excess = 0.0
	if not nudge.is_empty():
		for gi in 4:
			var g_list: Array = group_lists[gi]
			if g_list.is_empty():
				continue
			var touched := false
			for key in g_list:
				if nudge.has(key):
					touched = true
					break
			if not touched:
				continue
			var before := {}
			var after := {}
			for key in g_list:
				var b: String = key_buckets[key]
				var w0: float = weights[key]
				var w1: float = w0 * float(nudge.get(key, 1.0))
				weights[key] = w1
				before[b] = float(before.get(b, 0.0)) + w0
				after[b] = float(after.get(b, 0.0)) + w1
			for key in g_list:
				var b: String = key_buckets[key]
				var ab: float = after[b]
				if ab > 0.0:
					weights[key] = float(weights[key]) * (float(before[b]) / ab)
	return {"candidates": candidates, "weights": weights}


static func pick_weight(rng: RandomNumberGenerator, keys: Array, weights: Dictionary) -> String:
	var total := 0.0
	for key in keys:
		total += weights.get(key, 0.0)
	var x := rng.randf()
	if total <= 0.0:
		return keys[mini(int(x * keys.size()), keys.size() - 1)]
	x *= total
	for key in keys:
		x -= weights.get(key, 0.0)
		if x < 0.0:
			return key
	return keys[-1]


static func milestone_for(event_id: String, held: Array) -> String:
	if MILESTONE_FOR_EVENT.has(event_id):
		return MILESTONE_FOR_EVENT[event_id]
	for key in MILESTONE_ORDER:
		if not key in held:
			return key
	return MILESTONE_ORDER[0]


static func _completing_wanted(held: Array, maker_counts_fn: Callable) -> Dictionary:
	if held.is_empty():
		return {}
	var counted: Dictionary = maker_counts_fn.call(held)
	var wanted := {}
	for trick_id in Synergies.ROWS:
		var row_s: Dictionary = Synergies.ROWS[trick_id]
		if not row_s.has("callout") or int(counted.get(row_s["maker"], 0)) != Synergies.AT - 1:
			continue
		if not Synergies.in_play(trick_id):
			continue
		var call: Dictionary = row_s["callout"]
		if call["a"] in held and not call["b"] in held:
			wanted[call["b"]] = true
		elif call["b"] in held and not call["a"] in held:
			wanted[call["a"]] = true
	return wanted


static func completing_part(held: Array, pool: Array, maker_counts_fn: Callable) -> String:
	var wanted := _completing_wanted(held, maker_counts_fn)
	if wanted.is_empty():
		return ""
	for key in pool:
		if wanted.has(key):
			return key
	return ""


static func floor_gate(rng: RandomNumberGenerator, picks: Array, class_id: String, held: Array,
		offered: Dictionary, count: int, ops: Dictionary) -> Array:
	var def_fn: Callable = ops["def"]
	if picks.is_empty() or picks.any(func(key): return rung_of(key, def_fn) >= RUNG_FLOOR and changes_behaviour(key, def_fn)):
		return picks
	var out := picks.duplicate()
	var slot := -1
	for i in out.size():
		if rung_of(out[i], def_fn) == RUNG_FLOOR:
			slot = i
			break
	if slot < 0:
		slot = 0
		while slot < out.size() and (out[slot] in PATTERN_PARTS or rung_of(out[slot], def_fn) > RUNG_FLOOR):
			slot += 1
	if slot >= out.size() and out.size() >= count:
		if out.any(func(key): return rung_of(key, def_fn) > RUNG_FLOOR):
			return picks
		slot = out.size()
		for i in range(out.size() - 1, -1, -1):
			if rung_of(out[i], def_fn) < RUNG_FLOOR:
				slot = i
				break
		if slot >= out.size():
			return picks
	var others: Array = out.filter(func(key): return key != out[slot]) if slot < out.size() else out
	var needs_hitter: bool = slot < out.size() and def_fn.call(out[slot]) != null and def_fn.call(out[slot]).hits_harder() \
		and not others.any(func(key): return def_fn.call(key) != null and def_fn.call(key).hits_harder())
	var plain: Array = offer_pool(class_id, ["rare"], ops).filter(func(key): return not changes_behaviour(key, def_fn) \
		or (needs_hitter and not def_fn.call(key).hits_harder()))
	var cobalt: Array = roll(rng, ["rare"], class_id, held, 1, picks + plain, offered, ops)
	if cobalt.is_empty():
		var soft: Array = offer_pool(class_id, ["rare"], ops).filter(func(key): return needs_hitter and not def_fn.call(key).hits_harder())
		cobalt = roll(rng, ["rare"], class_id, held, 1, picks + soft, offered, ops)
	if cobalt.is_empty():
		return picks
	if slot < out.size():
		out[slot] = cobalt[0]
	else:
		out.append(cobalt[0])
	return out


static func _draw_weighted(rng: RandomNumberGenerator, rarities: Array, class_id: String, held: Array, count: int,
		pool: Array, picks: Array, exclude: Array, offered: Dictionary, leans: bool, nudge: Dictionary,
		rare_mult: float, ops: Dictionary) -> void:
	var all: Dictionary = ops["all_rows"].call()
	var stacked_out_fn: Callable = ops["stacked_out"]
	var row_fn: Callable = ops["row"]
	var active_tier: int = ops["active_tier"].call()
	var tries := 0
	while picks.size() < count and not pool.is_empty() and tries < count * 8:
		tries += 1
		var rarity := pick_rarity_scaled(rng, rarities, rare_mult, active_tier)
		if leans:
			var slot := _lean_slot(rng, rarity, class_id, pool, offered, picks, exclude, nudge, ops)
			if slot != "":
				picks.append(slot)
				pool.erase(slot)
			continue
		if not listed_only() and rng.randf() < GENERATED_SHARE:
			var recipe := ItemGen.roll_id(rng, rarity)
			if not recipe in picks and not recipe in exclude and not stacked_out_fn.call(recipe, held):
				picks.append(recipe)
			continue
		var bucket: Array = pool.filter(func(key): return String(all.get(key, {}).get("rarity", "common")) == rarity)
		if bucket.is_empty():
			bucket = pool
		var chosen := weighted(rng, bucket, offered, {}, nudge, row_fn)
		picks.append(chosen)
		pool.erase(chosen)


static func _ensure_hitter(rng: RandomNumberGenerator, class_id: String, picks: Array, pool: Array,
		offered: Dictionary, leans: bool, bait: String, ops: Dictionary) -> void:
	if picks.size() < 2:
		return
	var def_fn: Callable = ops["def"]
	for key in picks:
		if _hits_harder(key, def_fn):
			return
	var row_fn: Callable = ops["row"]
	var harder: Array = []
	for key in pool:
		if _hits_harder(key, def_fn):
			harder.append(key)
	if leans:
		var kit: Array = []
		var still: Array = []
		for key in harder:
			if in_kit(class_id, key, row_fn):
				kit.append(key)
				if bucket_of(key, row_fn) != "movement":
					still.append(key)
		if not still.is_empty():
			harder = still
		elif not kit.is_empty():
			harder = kit
		else:
			var shelf := _neutral_slot(class_id, harder, offered, row_fn)
			if not shelf.is_empty():
				harder = shelf
			else:
				var uncap := _uncapped(class_id, harder, offered, row_fn)
				if not uncap.is_empty():
					harder = uncap
	var at := picks.size() - 1
	if leans:
		var first := 1 if not picks.is_empty() and picks[0] == bait else 0
		var prefer_kit: bool = not (KITS[class_id] as Dictionary).has("weapon") and not harder.is_empty() and in_kit(class_id, harder[0], row_fn)
		var chosen := -1
		if prefer_kit:
			for i in range(picks.size() - 1, first - 1, -1):
				if in_kit(class_id, picks[i], row_fn) and bucket_of(picks[i], row_fn) != "movement":
					chosen = i
					break
		if chosen < 0:
			for i in range(picks.size() - 1, first - 1, -1):
				if not (in_kit(class_id, picks[i], row_fn) and bucket_of(picks[i], row_fn) == "movement"):
					chosen = i
					break
		if chosen >= 0:
			at = chosen
	if not harder.is_empty():
		picks[at] = harder[rng.randi_range(0, harder.size() - 1)]


static func roll(rng: RandomNumberGenerator, rarities: Array, class_id: String, held: Array, count: int,
		exclude: Array, offered: Dictionary, ops: Dictionary) -> Array:
	rarities = ItemGen.resolve_rarities(rarities)
	var base_pool := _offer_pool_raw(class_id, rarities, ops)
	var pool: Array
	if exclude.is_empty() and held.size() < PartDef.MAX_LEVEL:
		pool = base_pool.duplicate()
	else:
		var maxed_fn: Callable = ops["maxed"]
		pool = []
		var check_ex := not exclude.is_empty()
		var check_max := held.size() >= PartDef.MAX_LEVEL
		for key in base_pool:
			if check_ex and key in exclude:
				continue
			if check_max and maxed_fn.call(key, held):
				continue
			pool.append(key)
	var picks: Array = []
	var leans := KITS.has(class_id)
	var nudge := answer_nudge(class_id, pool, maker_nudge(held, pool, ops), ops)
	var bait_pick := bait(class_id, held, pool, offered, count, ops)
	if bait_pick != "" and rng.randf() < SYNERGY_BAIT:
		picks.append(bait_pick)
		pool.erase(bait_pick)
	_draw_weighted(rng, rarities, class_id, held, count, pool, picks, exclude, offered, leans, nudge, 1.0, ops)
	_ensure_hitter(rng, class_id, picks, pool, offered, leans, bait_pick, ops)
	if leans:
		keep_a_neutral(rng, class_id, picks, pool, offered, 1 if not picks.is_empty() and picks[0] == bait_pick else 0, ops)
	return swap_stacked_out(rng, class_id, held, picks, pool, offered, ops)


static func keep_a_neutral(rng: RandomNumberGenerator, class_id: String, picks: Array, pool: Array,
		offered: Dictionary, first: int, ops: Dictionary) -> void:
	if picks.size() < 2:
		return
	var row_fn: Callable = ops["row"]
	for key in picks:
		if _NEUTRAL_SHELF_SET.has(key) or in_kit(class_id, key, row_fn):
			return
	var rest: Array = []
	for key in pool:
		if not key in picks:
			rest.append(key)
	var shelf := _neutral_slot(class_id, rest, offered, row_fn)
	if shelf.is_empty():
		return
	var def_fn: Callable = ops["def"]
	var rarity_of_fn: Callable = ops["rarity_of"]
	var hitters: Array = []
	for key in picks:
		if _hits_harder(key, def_fn):
			hitters.append(key)
	var shelf_rarity = rarity_of_fn.call(shelf[0])
	for i in range(first, picks.size()):
		if rarity_of_fn.call(picks[i]) != shelf_rarity:
			continue
		if picks.size() < 2 or hitters.size() != 1 or picks[i] != hitters[0]:
			picks[i] = shelf[rng.randi_range(0, shelf.size() - 1)]
			return


static func bait(class_id: String, held: Array, pool: Array, offered: Dictionary, count: int, ops: Dictionary) -> String:
	var maker_counts_fn: Callable = ops["maker_counts"]
	var wanted := _completing_wanted(held, maker_counts_fn)
	if wanted.is_empty():
		return ""
	if not KITS.has(class_id):
		for key in pool:
			if wanted.has(key):
				return key
		return ""
	var row_fn: Callable = ops["row"]
	var open := _uncapped(class_id, pool, offered, row_fn)
	for key in open:
		if wanted.has(key) and (_NEUTRAL_SHELF_SET.has(key) or in_kit(class_id, key, row_fn)):
			return key
	if count >= 2:
		return ""
	for key in open:
		if wanted.has(key):
			return key
	return ""


static func _near(class_id: String, pool: Array, row_fn: Callable) -> Array:
	var out: Array = []
	for key in pool:
		if _NEUTRAL_SHELF_SET.has(key) or in_kit(class_id, key, row_fn):
			out.append(key)
	return out


static func maker_nudge(held: Array, pool: Array, ops: Dictionary) -> Dictionary:
	if not maker_nudge_on or held.size() < MAKER_NUDGE_AT:
		return {}
	var pieces := {}
	var table: Dictionary = _std_all_rows if (_std_ops_epoch >= 0 and is_same(ops, _std_ops)) else ops["all_rows"].call()
	var active_makers := {}
	for part_id in held:
		var row_entry = table.get(part_id)
		var maker := String(row_entry.get("maker", "")) if row_entry is Dictionary else ""
		if maker != "":
			if not pieces.has(maker):
				pieces[maker] = {}
			pieces[maker][part_id] = true
			if (pieces[maker] as Dictionary).size() >= MAKER_NUDGE_AT:
				active_makers[maker] = true
	if active_makers.is_empty():
		return {}
	var out := {}
	for part_id in pool:
		var row_entry = table.get(part_id)
		var maker := String(row_entry.get("maker", "")) if row_entry is Dictionary else ""
		if active_makers.has(maker) and not part_id in held:
			out[part_id] = MAKER_NUDGE
	return out


static func answers_of(part_id: String) -> Array:
	return ANSWERS.get(part_id, [])


static func answer_nudge(class_id: String, pool: Array, nudge: Dictionary, _ops: Dictionary = {}) -> Dictionary:
	if not answer_nudge_on or Nemesis.of(class_id).is_empty():
		return nudge
	var answering: Dictionary = _answering(class_id)
	var out := nudge
	var copied := false
	for part_id in pool:
		if answering.has(part_id):
			if not copied:
				out = nudge.duplicate()
				copied = true
			out[part_id] = float(out.get(part_id, 1.0)) * Nemesis.OFFER_WEIGHT
	return out


static func nudged(raw: Dictionary, nudge: Dictionary, row_fn: Callable) -> Dictionary:
	if nudge.is_empty():
		return raw
	var touched := false
	for key in nudge:
		if raw.has(key):
			touched = true
			break
	if not touched:
		return raw
	var before := {}
	var after := {}
	var out := {}
	var buckets := {}
	for key in raw:
		var b := bucket_of(key, row_fn)
		buckets[key] = b
		out[key] = float(raw[key]) * float(nudge.get(key, 1.0))
		before[b] = float(before.get(b, 0.0)) + float(raw[key])
		after[b] = float(after.get(b, 0.0)) + out[key]
	for key in out:
		var b: String = buckets[key]
		if after[b] > 0.0:
			out[key] *= before[b] / after[b]
	return out


static func weighted(rng: RandomNumberGenerator, bucket: Array, offered: Dictionary, lean: Dictionary,
		nudge: Dictionary, row_fn: Callable) -> String:
	var raw := {}
	var total := 0.0
	for key in bucket:
		raw[key] = lean.get(key, 1.0) / (1.0 + offered.get(key, 0))
	raw = nudged(raw, nudge, row_fn)
	for key in bucket:
		total += raw[key]
	var x := rng.randf() * total
	for key in bucket:
		x -= raw[key]
		if x < 0.0:
			return key
	return bucket[-1]


static func holds_pattern(held: Array, def_fn: Callable) -> bool:
	return held.any(func(key): return def_fn.call(key) != null and not def_fn.call(key).patterns.is_empty())


static func dominant_archetype(held: Array, maker_of_fn: Callable) -> String:
	if held.is_empty():
		return ""
	var scores := {}
	var seen := {}
	for raw_id in held:
		var part_id := String(raw_id)
		if seen.has(part_id):
			continue
		seen[part_id] = true
		var gmut := PartMutations.grapple_mutation_id_of(part_id)
		var maker := String(maker_of_fn.call(part_id))
		for arch in ARCHETYPES:
			var spec: Dictionary = ARCHETYPES[arch]
			var pts := 0
			if part_id in (spec["anchors"] as Array):
				pts += 2
			elif gmut != "" and gmut in (spec["grapple_muts"] as Array):
				pts += 2
			elif Relics.is_relic(part_id) and maker in (spec["makers"] as Array):
				pts += 1
			if pts > 0:
				scores[arch] = int(scores.get(arch, 0)) + pts
	var best_arch := ""
	var best_score := 0
	for arch in ARCHETYPES:
		var sc := int(scores.get(arch, 0))
		if sc >= ARCHETYPE_NUDGE_AT * 2 and sc > best_score:
			best_score = sc
			best_arch = arch
	return best_arch


static func archetype_nudge(held: Array, pool: Array, ops: Dictionary) -> Dictionary:
	if not archetype_nudge_on:
		return {}
	var arch := dominant_archetype(held, ops["maker_of"])
	if arch == "":
		return {}
	var spec: Dictionary = ARCHETYPES[arch]
	var anchors: Array = spec["anchors"]
	var gmuts: Array = spec["grapple_muts"]
	var out := {}
	for part_id in pool:
		var pid := String(part_id)
		if pid in held:
			continue
		var gm := Items.grapple_mutation_of(pid)
		if pid in anchors or (gm != "" and gm in gmuts):
			out[pid] = ARCHETYPE_NUDGE
	return out


static func world_nudge(stage: int, pool: Array, ops: Dictionary) -> Dictionary:
	if stage < WORLD_ESCALATION_STAGE_W2:
		return {}
	var world := world_for_stage(stage)
	var table: Dictionary = ops["all_rows"].call()
	var def_fn: Callable = ops["def"]
	var out := {}
	for part_id in pool:
		var pid := String(part_id)
		var row_world := int(table.get(pid, {}).get("world", 0))
		if row_world == world:
			out[pid] = WORLD_SIGNATURE_NUDGE
		elif pid in WORLD_VERB_PARTS or changes_behaviour(pid, def_fn):
			out[pid] = WORLD_VERB_NUDGE
	return out


static func _merge_nudges(base: Dictionary, extra: Dictionary) -> Dictionary:
	if extra.is_empty():
		return base
	var out := base.duplicate()
	for key in extra:
		out[key] = float(out.get(key, 1.0)) * float(extra[key])
	return out


static func completing_archetype_part(held: Array, pool: Array, ops: Dictionary) -> String:
	var maker_counts_fn: Callable = ops["maker_counts"]
	var maker_of_fn: Callable = ops["maker_of"]
	var base := completing_part(held, pool, maker_counts_fn)
	if base != "":
		return base
	var evos := Synergies.all_evolutions()
	for evo_id in evos:
		if evo_id in held:
			continue
		var pair: Array = evos[evo_id]
		if pair.size() != 2:
			continue
		if pair[0] in held and not pair[1] in held and pair[1] in pool:
			return String(pair[1])
		if pair[1] in held and not pair[0] in held and pair[0] in pool:
			return String(pair[0])
	var counted: Dictionary = maker_counts_fn.call(held)
	for maker in MakerDefs.SETS:
		var need := int(MakerDefs.SETS[maker]["pieces"])
		if int(counted.get(maker, 0)) == need - 1:
			for key in pool:
				if not key in held and String(maker_of_fn.call(String(key))) == maker:
					return String(key)
	return ""


static func roll_for_stage(rng: RandomNumberGenerator, rarities: Array, class_id: String, held: Array, count: int,
		stage: int, exclude: Array, offered: Dictionary, high_impact: bool, ops: Dictionary) -> Array:
	rarities = ItemGen.resolve_rarities(rarities)
	var maxed_fn: Callable = ops["maxed"]
	var stacked_out_fn: Callable = ops["stacked_out"]
	var def_fn: Callable = ops["def"]
	var row_fn: Callable = ops["row"]
	var full_pool: Array = offer_pool(class_id, rarities, ops).filter(func(key): return not key in exclude and not maxed_fn.call(key, held) and not stacked_out_fn.call(key, held))
	if full_pool.is_empty():
		return []
	var pool := full_pool
	if high_impact:
		var impact_pool: Array = full_pool.filter(func(key): return is_high_impact(key, def_fn))
		if impact_pool.size() >= count:
			pool = impact_pool
		elif not impact_pool.is_empty():
			pool = impact_pool
	var picks: Array = []
	var leans := KITS.has(class_id)
	var nudge := maker_nudge(held, pool, ops)
	nudge = _merge_nudges(nudge, archetype_nudge(held, pool, ops))
	nudge = _merge_nudges(nudge, world_nudge(stage, pool, ops))
	nudge = answer_nudge(class_id, pool, nudge, ops)
	var bait_pool := _near(class_id, _uncapped(class_id, pool, offered, row_fn), row_fn) if leans else pool
	var bait := completing_archetype_part(held, bait_pool, ops)
	if bait == "" and not bait_pool.is_empty():
		bait = completing_archetype_part(held, pool, ops)
	var bait_chance := HIGH_IMPACT_SYNERGY_BAIT if high_impact else SYNERGY_BAIT
	if bait != "" and rng.randf() < bait_chance:
		picks.append(bait)
		pool.erase(bait)
	var rare_mult := stage_rare_mult(stage)
	_draw_weighted(rng, rarities, class_id, held, count, pool, picks, exclude, offered, leans, nudge, rare_mult, ops)
	if picks.size() < count and pool != full_pool:
		var rest: Array = full_pool.filter(func(key): return not key in picks)
		for extra in roll(rng, rarities, class_id, held, count - picks.size(), exclude + picks, offered, ops):
			if not extra in picks:
				picks.append(extra)
		if picks.size() < count and not rest.is_empty():
			for key in rest:
				if picks.size() >= count:
					break
				if not key in picks:
					picks.append(key)
	_ensure_hitter(rng, class_id, picks, pool, offered, leans, bait, ops)
	if leans and not high_impact:
		keep_a_neutral(rng, class_id, picks, pool, offered, 1 if not picks.is_empty() and picks[0] == bait else 0, ops)
	return swap_stacked_out(rng, class_id, held, picks, full_pool, offered, ops)


static func roll_high_impact(rng: RandomNumberGenerator, rarities: Array, class_id: String, held: Array, count: int,
		exclude: Array, offered: Dictionary, stage: int, allow_pilot_relic: bool, tree, ops: Dictionary) -> Array:
	rarities = ItemGen.resolve_rarities(rarities)
	var picks: Array = []
	var slice_locked: bool = listed_only() and not Synergies.table.part_in_play("slag_pike")
	if allow_pilot_relic and not slice_locked and "relic" in rarities and count >= 1 and class_id in Relics.pilots():
		var world := world_for_stage(stage)
		var relic_pool := Relics.eligible_swaps(class_id, Relics.held(held), tree, world, stage >= WORLD_ESCALATION_STAGE_W2)
		if relic_pool.is_empty():
			relic_pool = Relics.eligible(class_id, Relics.held(held), tree, world, true)
		relic_pool = relic_pool.filter(func(id): return not Relics.part_of(id) in exclude)
		if not relic_pool.is_empty():
			var has_other := not offer_pool(class_id, rarities.filter(func(r): return r != "relic"), ops).is_empty()
			var relic_chance := 0.45 if has_other else 1.0
			if rng.randf() < relic_chance:
				var chosen_relic := String(relic_pool[rng.randi_range(0, relic_pool.size() - 1)])
				picks.append(Relics.part_of(chosen_relic))
	var need := count - picks.size()
	if need > 0:
		var rolled := roll_for_stage(rng, rarities, class_id, held, need, stage, exclude + picks, offered, true, ops)
		picks.append_array(rolled)
	return picks


static func roll_gate(rng: RandomNumberGenerator, rarities: Array, class_id: String, held: Array, count: int,
		stage: int, offered: Dictionary, ops: Dictionary) -> Array:
	var def_fn: Callable = ops["def"]
	var row_fn: Callable = ops["row"]
	rarities = ItemGen.resolve_rarities(rarities)
	var picks: Array = roll(rng, rarities, class_id, held, count, [], offered, ops)
	if stage != PATTERN_GUARANTEE_STAGE or count < 1 or holds_pattern(held, def_fn) \
			or picks.any(func(key): return key in PATTERN_PARTS):
		return picks
	var eligible: Array = PATTERN_PARTS.filter(func(key): return def_fn.call(key).rarity in rarities)
	if eligible.is_empty():
		eligible = PATTERN_PARTS.duplicate()
	if KITS.has(class_id):
		var own: Array = eligible.filter(func(key): return in_kit(class_id, key, row_fn))
		eligible = own if not own.is_empty() else eligible
	var pattern: String = eligible[rng.randi_range(0, eligible.size() - 1)]
	if picks.size() < count:
		picks.append(pattern)
	elif picks.size() >= 2 or picks[0] != bait(class_id, held, offer_pool(class_id, rarities, ops), offered, count, ops):
		picks[picks.size() - 1] = pattern
	return picks
