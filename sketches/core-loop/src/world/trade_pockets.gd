extends RefCounted

const Library := preload("res://src/world/pockets/pocket_library.gd")
const Worlds := preload("res://src/core/worlds.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Graph := preload("res://src/world/park/park_graph.gd")
const FAMILIES := {
	"risk": ["blood_counter", "curse_counter", "sacrifice_counter", "scrap_counter"],
	"safe": ["ward_counter", "core_counter", "rivet_counter", "coil_counter"],
}
const BASE_CHANCE := 0.45
const CLEAR_M := 40.0
const PLACE_TRIES := 64
# Where the two counters stand beside the stall's middle, and how much higher or lower than it their ground may lie:
# further is a deck or a cliff, not a slope.
const COUNTER_X: Array[float] = [-4.0, 4.0]
const COUNTER_SEAT_M := 4.0
# A counter's foot from its middle, and how far its ground may fall or rise from there to a corner before one side of the
# foot hangs in the air.
const COUNTER_FOOT := Vector2(1.1, 0.8)
const CORNER_M := 0.6
const POOL_FLOOR := 0.2
const CURSE_CHANCE := 1.0 / 7.0
const SACRIFICE_CHANCE := 1.0 / 7.0
const FULL_HEALTH_BUMP := 0.25
const DOOR_WORDS := {
	"risk": {"name": "Keeper's gamble", "line": "Nobody makes you."},
	"safe": {"name": "Foreman's kindness", "line": "A small efficiency fee. You're welcome."},
}
const KINDNESS_RARITIES := ["common"]
const GAMBLE_RARITIES := ["rare"]
const GAMBLE_HIGH_RARITIES := ["rare", "relic"]

const OVERTIME_CONTRACT := "overtime_contract"
const SALVAGE_AUCTION := "salvage_auction"
const BIDS := [40, 90, 160]
const CONTRACT_META := "w50_trade_contracts"
const CONTRACTS := {
	OVERTIME_CONTRACT: {
		"id": OVERTIME_CONTRACT,
		"name": "Double Shift",
		"family": "risk",
		"interior_base": "scrap_counter",
		"time_limit_s": 45.0,
		"payout_cogs": 140,
		"penalty_hp_share": 0.15,
		"floor_share": 0.10,
		"line": "Beat the whistle for double shift pay.",
	},
	SALVAGE_AUCTION: {
		"id": SALVAGE_AUCTION,
		"name": "Scrap Auction",
		"family": "safe",
		"interior_base": "rivet_counter",
		"min_bid": BIDS[0],
		"rare_threshold": BIDS[1],
		"relic_threshold": BIDS[2],
		"line": "Name your cogs. Highest bid takes the crate.",
	},
}

static func memory() -> Dictionary:
	return {"risk_taken": false, "last_appeared": -100, "last_seen": -100, "last_refused": -100, "seen": [], "offers": {}, "decisions": {}}

static func recency(age: int) -> float:
	return 0.25 if age == 1 else 0.5 if age == 2 else 1.0

static func odds(mem: Dictionary, stage: int) -> Dictionary:
	var recent := recency(stage - int(mem.last_appeared))
	var risk_weight := recency(stage - int(mem.last_refused))
	return {"chance": BASE_CHANCE * recent, "recency": recent,
		"safe_share": 0.0 if mem.risk_taken else 1.0 / (1.0 + risk_weight),
		"refusal_weight": risk_weight, "skip_time": 0.0}

static func draw(mem: Dictionary, stage: int, rng: RandomNumberGenerator, full_health: bool, kindness_sealed := false) -> Dictionary:
	var modifiers := odds(mem, stage)
	if kindness_sealed:
		modifiers["safe_share"] = 0.0
	if rng.randf() >= float(modifiers.chance):
		return {}
	var family := "safe" if rng.randf() < float(modifiers.safe_share) else "risk"
	var id: String
	var sacrifice_odds := SACRIFICE_CHANCE + (FULL_HEALTH_BUMP if full_health else 0.0)
	var world := ParkDefs.world_of(stage)
	if not Worlds.uses_world_one_rules(world):
		var counters := Library.trade_ids(world)
		if counters.is_empty():
			return {}
		id = counters[rng.randi_range(0, counters.size() - 1)]
	elif family == "risk":
		var roll := rng.randf()
		if roll < CURSE_CHANCE:
			id = "curse_counter"
		elif roll < CURSE_CHANCE + sacrifice_odds:
			id = "sacrifice_counter"
		else:
			id = "blood_counter" if rng.randf() < 0.5 else "scrap_counter"
	else:
		id = String(FAMILIES.safe[rng.randi_range(0, FAMILIES.safe.size() - 1)])
	return modifiers.merged({"stage": stage, "family": family, "interior_id": id,
		"curse": id == "curse_counter", "sacrifice": id == "sacrifice_counter",
		"sacrifice_chance": sacrifice_odds, "full_health_bump": full_health,
		"pool_floor": POOL_FLOOR if id == "curse_counter" else 0.0})

static func appear(mem: Dictionary, offer: Dictionary) -> void:
	mem.last_appeared = maxi(int(mem.last_appeared), int(offer.stage))

static func see(mem: Dictionary, offer: Dictionary) -> void:
	if (mem.seen as Array).any(func(row): return row.stage == offer.stage):
		return
	mem.seen.append(offer.duplicate(true))
	mem.last_seen = offer.stage

static func decide(mem: Dictionary, offer: Dictionary, took: bool) -> void:
	var key := str(offer.stage)
	if bool(mem.decisions.get(key, false)):
		return
	mem.decisions[key] = took
	if took and offer.family == "risk":
		mem.risk_taken = true
	elif not took:
		mem.last_refused = offer.stage

static func accept_offer(mem: Dictionary, offer: Dictionary, run = null) -> Dictionary:
	decide(mem, offer, true)
	var explicit := 0
	if bool(offer.get("curse", false)) and run != null and run.has_method("add_curse"):
		var cid := "trade_stage_%d" % int(offer.get("stage", 0))
		explicit = int(run.add_curse(cid, 1, "trade_pocket", int(offer.get("tier", 1))))
	return {"accepted": true, "curse_stacks": curse_stacks(run), "explicit_stacks": explicit}


static func curse_stacks(run) -> int:
	if run == null:
		return 0
	if run.has_method("curse_stacks"):
		return int(run.curse_stacks())
	var total := 0
	var mem = run.get("trade_memory") if "trade_memory" in run else null
	if mem is Dictionary:
		var decisions: Dictionary = mem.get("decisions", {})
		var offers: Dictionary = mem.get("offers", {})
		var counted_stages := {}
		for key in offers:
			var spec = offers[key]
			if spec is Dictionary and not spec.is_empty():
				var off: Dictionary = spec.get("trade", {})
				var st := str(off.get("stage", key))
				if bool(off.get("curse", false)) and bool(decisions.get(st, false)):
					counted_stages[st] = true
					total += 1
		for off in mem.get("seen", []):
			if off is Dictionary:
				var st := str(off.get("stage", ""))
				if not counted_stages.has(st) and bool(off.get("curse", false)) and bool(decisions.get(st, false)):
					counted_stages[st] = true
					total += 1
	var cstate = run.get("trade_contracts") if "trade_contracts" in run else null
	if cstate is Dictionary and int(cstate.get("contract_curses", 0)) > 0:
		total += int(cstate.get("contract_curses", 0))
	return total


static func contract_for_stage(stage: int, run_seed: int) -> Dictionary:
	var h := absi(hash([run_seed, stage, "trade_contract"]))
	var cid := OVERTIME_CONTRACT if (h % 2) == 0 else SALVAGE_AUCTION
	var row: Dictionary = (CONTRACTS[cid] as Dictionary).duplicate(true)
	row["stage"] = stage
	return row


static func stage_contract_devices(stage: int, run_seed: int, at: Vector2) -> Array:
	var contract := contract_for_stage(stage, run_seed)
	var cid := String(contract["id"])
	if cid == OVERTIME_CONTRACT:
		return [{"id": cid, "device": "trade_chest", "contract": cid, "family": "risk", "tier": 2, "pay": "health", "owner": "gamble", "at": at, "rarities": GAMBLE_HIGH_RARITIES.duplicate(), "high_impact": true}]
	return [{"id": cid, "device": "trade_chest", "contract": cid, "family": "safe", "tier": 1, "pay": "cogs", "owner": "kindness", "at": at, "rarities": GAMBLE_RARITIES.duplicate(), "high_impact": true}]


static func door_words(offer: Dictionary, counter: String) -> String:
	var row: Dictionary = DOOR_WORDS[String(offer.family)]
	return "%s · %s\n%s" % [row.name, counter, row.line]

static func is_risky_offer(offer: Dictionary) -> bool:
	return String(offer.get("family", "safe")) == "risk" \
		or String(offer.get("owner", "")) == "gamble" \
		or String(offer.get("id", "")) == OVERTIME_CONTRACT


static func reward_rarities_for(offer: Dictionary, stage := -1) -> Array:
	if not is_risky_offer(offer):
		return KINDNESS_RARITIES.duplicate()
	var at_stage := int(offer.get("stage", 1)) if stage < 0 else stage
	if bool(offer.get("curse", false)) or bool(offer.get("sacrifice", false)) \
			or int(offer.get("tier", 1)) >= 2 or at_stage >= 3 or String(offer.get("id", "")) == OVERTIME_CONTRACT:
		return GAMBLE_HIGH_RARITIES.duplicate()
	return GAMBLE_RARITIES.duplicate()


static func devices(offer: Dictionary) -> Array:
	var risk: bool = String(offer.get("family", "safe")) == "risk"
	var owner := "gamble" if risk else "kindness"
	var stage := int(offer.get("stage", 1))
	var chest_tier := 1 if not risk else maxi(2, int(offer.get("tier", 1)))
	var rarities := reward_rarities_for(offer, stage)
	var counter := String(offer.get("interior_id", ""))
	return [{"device": "blood_shrine" if risk else "healing_ward", "tier": 1, "counter": counter,
		"pay": "health" if risk else "cores", "owner": owner, "rarities": rarities, "high_impact": risk},
		{"device": "trade_chest", "tier": chest_tier, "counter": counter, "pay": "health" if risk else "cogs",
		"owner": owner, "rarities": rarities, "high_impact": risk}]

static func curse_tier(rng: RandomNumberGenerator) -> int:
	var weights := [1.0, 0.5, POOL_FLOOR]
	var roll := rng.randf() * 1.7
	for i in weights.size():
		roll -= maxf(float(weights[i]), POOL_FLOOR)
		if roll <= 0.0:
			return i + 1
	return 3

static func doors(map) -> Array:
	var out := []
	for row in map.park.activity_rows:
		out.append({"id": String(row.id), "at": Vector2(row.at[0], row.at[1])})
	for row in map.park.contraption_rows:
		if row.has("door"):
			out.append({"id": String(row.id), "at": Vector2(row.door.at[0], row.door.at[1])})
		elif row.get("cache") is Dictionary and row.cache.has("face"):
			out.append({"id": String(row.id), "at": Vector2(row.at[0], row.at[1])})
	return out

static func candidates(graph, map) -> PackedInt32Array:
	var out := PackedInt32Array()
	var blocked: Array = doors(map)
	for spec in map.activity_sites:
		blocked.append({"at": spec.at})
	var lines := {}
	for n: int in graph.node_count():
		if int(graph.flags(n)) & Graph.LINE != 0:
			var p: Vector3 = graph.position(n)
			var cell := Vector2i(floori(p.x / CLEAR_M), floori(p.z / CLEAR_M))
			if not lines.has(cell):
				lines[cell] = []
			lines[cell].append(Vector2(p.x, p.z))
	for n in graph.node_count():
		var flags: int = graph.flags(n)
		if flags & Graph.DOOR_OK == 0 or flags & (Graph.LINE | Graph.WARDEN | Graph.DECK | Graph.UNDER) != 0:
			continue
		var p: Vector3 = graph.position(n)
		var at := Vector2(p.x, p.z)
		if blocked.any(func(row): return at.distance_to(row.at) <= CLEAR_M + 22.0):
			continue
		var near_line := false
		var cell := Vector2i(floori(p.x / CLEAR_M), floori(p.z / CLEAR_M))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for q in lines.get(cell + Vector2i(dx, dz), []):
					if at.distance_to(q) <= CLEAR_M:
						near_line = true
		if not near_line and float(graph.d_spawn_node(n)) < INF and float(graph.d_landmark_node(n)) < INF:
			out.append(n)
	return out

# A spot that `stands` turns down is drawn again.
static func place(graph, map, rng: RandomNumberGenerator, pool: PackedInt32Array, stands := Callable()) -> Dictionary:
	if graph == null or pool.is_empty():
		return {}
	for i in PLACE_TRIES:
		var node := pool[rng.randi_range(0, pool.size() - 1)]
		var p: Vector3 = graph.position(node)
		var at := Vector2(p.x, p.z)
		if not stands.is_valid() or stands.call(at):
			return {"node": node, "at": at}
	return {}

# Whether each of the stall's counters has ground under it, to all four corners: `height` says how high the ground is at x, z.
static func counters_stand(at: Vector2, height: Callable) -> bool:
	var middle: float = height.call(at.x, at.y)
	return COUNTER_X.all(func(x: float) -> bool:
		var foot := at + Vector2(x, 0.0)
		return absf(float(height.call(foot.x, foot.y)) - middle) <= COUNTER_SEAT_M and tilt(foot, height) <= CORNER_M)

# How far the ground at the worst corner of a counter's foot lies from the ground under its middle.
static func tilt(foot: Vector2, height: Callable) -> float:
	var middle: float = height.call(foot.x, foot.y)
	var worst := 0.0
	for side: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var corner := foot + side * COUNTER_FOOT
		worst = maxf(worst, absf(float(height.call(corner.x, corner.y)) - middle))
	return worst

static func stage_site(graph, map, run, layout_seed: int, pool: PackedInt32Array, stands := Callable()) -> Dictionary:
	if graph == null:
		return {}
	var key := str(run.stage)
	if run.trade_memory.offers.has(key):
		return run.trade_memory.offers[key].duplicate(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([layout_seed, run.run_seed, run.stage, "trade_layout"])
	var sealed_kindness: bool = run != null and run.has_method("override_on") and run.override_on("kindness_sealed")
	var offer := draw(run.trade_memory, run.stage, rng, run.hp >= run.max_hp, sealed_kindness)
	var spec := {}
	if not offer.is_empty():
		var spot := place(graph, map, rng, pool, stands)
		if not spot.is_empty():
			var interior := Library.trade(String(offer.interior_id))
			offer["tier"] = curse_tier(rng) if offer.curse else 1
			spec = Library.site_spec(interior).merged(spot).merged({"id": "curse" if offer.curse else "sacrifice" if offer.sacrifice else "trade_" + String(offer.family), "trade": offer})
			appear(run.trade_memory, offer)
	run.trade_memory.offers[key] = spec.duplicate(true)
	return spec

static func to_doc(mem: Dictionary) -> Dictionary:
	var doc: Dictionary = mem.duplicate(true)
	for key in doc.offers:
		var spec: Dictionary = doc.offers[key]
		if not spec.is_empty():
			doc.offers[key] = {"node": spec.node, "at": [spec.at.x, spec.at.y], "trade": spec.trade.duplicate(true)}
	return doc

static func from_doc(doc: Dictionary) -> Dictionary:
	var mem: Dictionary = doc.duplicate(true)
	for key in ["last_appeared", "last_seen", "last_refused"]:
		mem[key] = int(mem[key])
	for key in mem.offers:
		var saved: Dictionary = mem.offers[key]
		if not saved.is_empty():
			var offer: Dictionary = saved.trade
			mem.offers[key] = Library.site_spec(Library.trade(offer.interior_id)).merged({
				"node": int(saved.node), "at": Vector2(saved.at[0], saved.at[1]),
				"id": "curse" if offer.curse else "sacrifice" if offer.sacrifice else "trade_" + String(offer.family), "trade": offer})
	return mem

static func _stage_ok(value, entrance: int) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(value) and value == floorf(value) and value >= 1 and value <= entrance

static func _offer_ok(offer, entrance: int) -> bool:
	if not offer is Dictionary or not _stage_ok(offer.get("stage"), entrance):
		return false
	var family = offer.get("family")
	if not family is String or not FAMILIES.has(family):
		return false
	# Older runs drew the original eight counters in every world.
	var counter = offer.get("interior_id")
	if counter not in FAMILIES[family]:
		var world := ParkDefs.world_of(int(offer.stage))
		if Worlds.uses_world_one_rules(world) or counter not in Library.trade_ids(world):
			return false
	for key in ["curse", "sacrifice", "full_health_bump"]:
		if not offer.get(key) is bool:
			return false
	if offer.curse != (offer.interior_id == "curse_counter") or offer.sacrifice != (offer.interior_id == "sacrifice_counter"):
		return false
	for key in ["chance", "recency", "safe_share", "refusal_weight", "skip_time", "sacrifice_chance", "pool_floor"]:
		var value = offer.get(key)
		if not (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) or not is_finite(value) or value < 0.0 or value > 1.0:
			return false
	return offer.skip_time == 0.0 and _stage_ok(offer.get("tier"), 3)

static func validate_doc(doc, entrance: int) -> String:
	if not doc is Dictionary or not doc.get("risk_taken") is bool:
		return "invalid trade risk memory"
	for key in ["last_appeared", "last_seen", "last_refused"]:
		var value = doc.get(key)
		if not _stage_ok(value, entrance) and not ((typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and value == -100):
			return "invalid trade timestamp: " + key
	if not doc.get("seen") is Array or not doc.get("offers") is Dictionary or not doc.get("decisions") is Dictionary:
		return "invalid trade history"
	if not preload("res://src/world/hull_mark.gd").doc_ok(doc):
		return "invalid hull mark"
	var seen := {}
	for offer in doc.seen:
		if not _offer_ok(offer, entrance) or seen.has(int(offer.stage)):
			return "invalid seen trade"
		seen[int(offer.stage)] = true
	for key in doc.decisions:
		if not key is String or not key.is_valid_int() or key != str(int(key)) or not _stage_ok(int(key), entrance) or not doc.decisions[key] is bool:
			return "invalid trade decision"
	for key in doc.offers:
		if not key is String or not key.is_valid_int() or key != str(int(key)) or not _stage_ok(int(key), entrance):
			return "invalid trade offer stage"
		var spec = doc.offers[key]
		if not spec is Dictionary:
			return "invalid trade placement"
		if spec.is_empty():
			continue
		if not _offer_ok(spec.get("trade"), entrance) or int(spec.trade.stage) != int(key):
			return "invalid placed trade"
		var node = spec.get("node")
		if not (typeof(node) == TYPE_INT or typeof(node) == TYPE_FLOAT) or not is_finite(node) or node < 0 or node != floorf(node):
			return "invalid trade node"
		var at = spec.get("at")
		if not at is Array or at.size() != 2:
			return "invalid trade position"
		for value in at:
			if not (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) or not is_finite(value):
				return "invalid trade position"
	return ""


static func contract_ids() -> Array[String]:
	return [OVERTIME_CONTRACT, SALVAGE_AUCTION]


static func contract_of(id: String) -> Dictionary:
	return CONTRACTS.get(id, {})


static func door_words_for_contract(id: String) -> String:
	var row: Dictionary = CONTRACTS.get(id, {})
	if row.is_empty():
		return ""
	return door_words({"family": String(row["family"])}, String(row["name"]))


static func empty_contracts(stage := 0) -> Dictionary:
	return {
		"stage": stage,
		"overtime_signed": false,
		"signed_at_s": 0.0,
		"overtime_settled": false,
		"auction_spent": false,
		"auctions_won": 0,
		"contract_curses": 0,
	}


static func contracts_to_doc(raw) -> Dictionary:
	if not (raw is Dictionary) or raw.is_empty():
		return {}
	var doc := {
		"stage": int(raw.get("stage", 0)),
		"overtime_signed": bool(raw.get("overtime_signed", false)),
		"signed_at_s": float(raw.get("signed_at_s", 0.0)),
		"overtime_settled": bool(raw.get("overtime_settled", false)),
		"auction_spent": bool(raw.get("auction_spent", false)),
		"auctions_won": int(raw.get("auctions_won", 0)),
	}
	var curses_n := int(raw.get("contract_curses", 0))
	if curses_n > 0:
		doc["contract_curses"] = curses_n
	return doc


static func contracts_from_doc(doc) -> Dictionary:
	if not (doc is Dictionary) or doc.is_empty():
		return {}
	return {
		"stage": int(doc.get("stage", 0)),
		"overtime_signed": bool(doc.get("overtime_signed", false)),
		"signed_at_s": float(doc.get("signed_at_s", 0.0)),
		"overtime_settled": bool(doc.get("overtime_settled", false)),
		"auction_spent": bool(doc.get("auction_spent", false)),
		"auctions_won": int(doc.get("auctions_won", 0)),
		"contract_curses": int(doc.get("contract_curses", 0)),
	}


static func validate_contracts_doc(doc, entrance: int) -> String:
	if not doc is Dictionary:
		return "invalid trade contracts"
	if doc.is_empty():
		return ""
	if not _stage_ok(doc.get("stage"), entrance):
		return "invalid trade contracts stage"
	for key in ["overtime_signed", "overtime_settled", "auction_spent"]:
		if not doc.get(key) is bool:
			return "invalid trade contracts flag: " + key
	if bool(doc["overtime_settled"]) and not bool(doc["overtime_signed"]):
		return "invalid trade contracts: overtime settled without signing"
	var signed_at = doc.get("signed_at_s", 0.0)
	if typeof(signed_at) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(signed_at) or signed_at < 0.0:
		return "invalid trade contract signing time"
	var won = doc.get("auctions_won")
	if not (typeof(won) == TYPE_INT or typeof(won) == TYPE_FLOAT) or not is_finite(won) or won < 0 or won != floorf(won):
		return "invalid trade contracts auctions_won"
	if doc.has("contract_curses"):
		var cc = doc.get("contract_curses")
		if not (typeof(cc) == TYPE_INT or typeof(cc) == TYPE_FLOAT) or not is_finite(cc) or cc < 0 or cc != floorf(cc):
			return "invalid trade contracts contract_curses"
	return ""


static func _contract_state(run) -> Dictionary:
	if run == null:
		return empty_contracts(0)
	var cur := int(run.stage)
	var raw = run.trade_contracts if "trade_contracts" in run else null
	if not (raw is Dictionary) or int(raw.get("stage", -1)) != cur:
		raw = empty_contracts(cur)
		if "trade_contracts" in run:
			run.trade_contracts = raw
	return raw


static func contract_status(run) -> Dictionary:
	if run == null:
		return empty_contracts()
	var cur := int(run.stage)
	var raw = run.trade_contracts if "trade_contracts" in run else null
	if not (raw is Dictionary) or int(raw.get("stage", -1)) != cur:
		return empty_contracts(cur)
	return contracts_from_doc(raw)


static func overtime_active(run) -> bool:
	if run == null or not "trade_contracts" in run:
		return false
	var state: Dictionary = run.trade_contracts
	return state.get("stage") == run.stage and state.get("overtime_signed", false) and not state.get("overtime_settled", false)


static func sign_overtime_contract(run) -> Dictionary:
	if run == null or not run.alive():
		return {"ok": false, "reason": "dead"}
	var st := _contract_state(run)
	if bool(st.get("overtime_signed", false)):
		return {"ok": false, "reason": "already_signed"}
	st["overtime_signed"] = true
	st["signed_at_s"] = run.stage_time
	st["overtime_settled"] = false
	var row: Dictionary = CONTRACTS[OVERTIME_CONTRACT]
	return {"ok": true, "contract": OVERTIME_CONTRACT, "time_limit_s": float(row["time_limit_s"]), "payout_cogs": int(row["payout_cogs"])}


static func settle_overtime_contract(run, clear_seconds: float, at := Vector3.ZERO) -> Dictionary:
	if run == null or not run.alive():
		return {"ok": false, "reason": "dead"}
	var st := _contract_state(run)
	if not bool(st.get("overtime_signed", false)):
		return {"ok": false, "reason": "not_signed"}
	if bool(st.get("overtime_settled", false)):
		return {"ok": false, "reason": "already_settled"}
	st["overtime_settled"] = true
	var row: Dictionary = CONTRACTS[OVERTIME_CONTRACT]
	var elapsed := clear_seconds - float(st.get("signed_at_s", 0.0))
	if elapsed >= 0.0 and elapsed <= float(row["time_limit_s"]):
		var payout := int(row["payout_cogs"])
		if run.has_method("curse_payout_bonus"):
			payout = roundi(float(payout) * (1.0 + float(run.curse_payout_bonus())))
		run.add_cogs(payout)
		run.add_core("overtime_contract", at)
		var PartsScript = load("res://src/build/parts.gd")
		var rarities: Array = GAMBLE_HIGH_RARITIES.duplicate() if int(run.stage) >= 3 else GAMBLE_RARITIES.duplicate()
		var contract_rng := RandomNumberGenerator.new()
		contract_rng.seed = hash([run.run_seed, run.stage, "overtime_contract"])
		var picks: Array = PartsScript.roll_high_impact(contract_rng, rarities, run.class_id(), run.parts, 1, [], {}, int(run.stage), int(run.stage) >= 3)
		var granted := ""
		if not picks.is_empty():
			granted = String(picks[0])
			run.add_part(granted, "overtime_contract")
		return {"ok": true, "won": true, "cogs_paid": payout, "hp_lost": 0.0, "part_id": granted, "rarities": rarities}
	var floor_hp: float = ceilf(float(run.max_hp) * float(row["floor_share"]))
	var want_loss: float = round(float(run.max_hp) * float(row["penalty_hp_share"]))
	var actual_loss: float = maxf(0.0, minf(want_loss, float(run.hp) - floor_hp))
	run.hp -= actual_loss
	run.since_damage = 0.0
	st["contract_curses"] = int(st.get("contract_curses", 0)) + 1
	if run.has_method("add_curse"):
		run.add_curse("overtime_contract_%d" % int(run.stage), 1, "trade_pocket", 1)
	return {"ok": true, "won": false, "cogs_paid": 0, "hp_lost": actual_loss, "floor_hp": floor_hp, "curse_stacks": curse_stacks(run)}


static func bid_salvage_auction(run, bid_cogs: int, rng: RandomNumberGenerator = null) -> Dictionary:
	if run == null or not run.alive():
		return {"ok": false, "reason": "dead"}
	var st := _contract_state(run)
	if bool(st.get("auction_spent", false)):
		return {"ok": false, "reason": "already_spent"}
	var row: Dictionary = CONTRACTS[SALVAGE_AUCTION]
	if bid_cogs < int(row["min_bid"]):
		return {"ok": false, "reason": "bid_too_low", "min_bid": int(row["min_bid"])}
	if int(run.cogs) < bid_cogs:
		return {"ok": false, "reason": "cant_afford", "cogs": int(run.cogs)}
	var PartsScript = load("res://src/build/parts.gd")
	var high_bid := bid_cogs >= int(row["rare_threshold"])
	var relic_bid := bid_cogs >= int(row["relic_threshold"])
	var rarities: Array = GAMBLE_HIGH_RARITIES.duplicate() if relic_bid else (GAMBLE_RARITIES.duplicate() if high_bid else KINDNESS_RARITIES.duplicate())
	var roll_rng := rng
	if roll_rng == null:
		roll_rng = RandomNumberGenerator.new()
		roll_rng.seed = hash([run.run_seed, run.stage, "salvage_auction", bid_cogs, int(st.get("auctions_won", 0))])
	var picks: Array = PartsScript.roll_high_impact(roll_rng, rarities, run.class_id(), run.parts, 1, [], {}, int(run.stage), relic_bid) \
		if high_bid else PartsScript.roll(roll_rng, rarities, run.class_id(), run.parts, 1)
	if picks.is_empty() or (high_bid and not PartsScript.is_high_impact(picks[0])):
		return {"ok": false, "reason": "empty_pool"}
	if not run.spend_cogs(bid_cogs):
		return {"ok": false, "reason": "cant_afford"}
	var part_id := String(picks[0])
	st["auction_spent"] = true
	st["auctions_won"] = int(st.get("auctions_won", 0)) + 1
	run.add_part(part_id, "salvage_auction")
	return {"ok": true, "contract": SALVAGE_AUCTION, "bid": bid_cogs, "part_id": part_id, "rarities": rarities, "high_impact": high_bid}
