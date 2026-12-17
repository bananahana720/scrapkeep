extends SceneTree

const T := preload("res://tests/support/t.gd")
const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Companion := preload("res://src/core/companion.gd")
const Shop := preload("res://src/build/shop.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const Parts := preload("res://src/build/parts.gd")
const Consumables := preload("res://src/build/consumables.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")

# Stateful property test for Scrapkeep's economy, workshop, trade contracts, upgrade tree,
# retry-rewind, and entrance-doc serialization.
# Drives 120 seeded x 30-step random command sequences against live RunState, Shop,
# Fabricators, TradePockets, and UpgradeTree, checking:
#   - non-negative currency / inventory / capacity bounds on every step;
#   - no within-stage infinite arbitrage (sell < buy, scrap+press conserves parts+ingots);
#   - exact retry-rewind equivalence for RunState + TradePockets contracts + all Shop RNG streams;
#   - entrance-doc JSON round-trip validity and contract preservation (plus atomic rejection of malformed docs).

const SEEDS := 120
const STEPS := 30


class StubTuning extends RefCounted:
	func option(key: String) -> String:
		if key == "moss_scale" or key == "carry_core":
			return "on"
		return ""


class StubCtx extends RefCounted:
	var run: RunState
	var events: GameEvents
	var tuning: StubTuning
	var flow = null
	var progress = null
	var player = null
	var codex = null
	var stages = null

	func _init(run_ref: RunState, events_ref: GameEvents) -> void:
		run = run_ref
		events = events_ref
		tuning = StubTuning.new()


var _t := T.new("economy_transaction_property_test")
var _classes: Array = []


func _initialize() -> void:
	_classes = ClassDef.all()
	_check_stateful_sequences()
	_check_trade_contract_rewind_and_persistence()
	_check_shop_rng_rewind_determinism()
	_check_no_within_stage_arbitrage()
	quit(_t.verdict())


func _make_companion() -> Dictionary:
	var comp := Companion.new()
	comp.acquire("primer_coil")
	comp.acquire("ram_prow")
	comp.assemble(["primer_coil", "ram_prow"])
	return comp.to_dict()


func _make_session(seed_val: int) -> Dictionary:
	var events := GameEvents.new()
	var run := RunState.new(events, seed_val)
	var pilot: Resource = _classes[seed_val % _classes.size()]
	run.run_seed_override = seed_val
	run.begin(pilot)
	run.companion = _make_companion()
	run.enter_stage(1)
	run.world = 1
	run.snapshot(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 0.0, 12.0), 0.25)
	var ctx := StubCtx.new(run, events)
	var shop := Shop.new(ctx, null)
	shop.reset_run()
	var tree := UpgradeTree.new(events)
	tree.reset(run.class_id())
	return {"events": events, "run": run, "ctx": ctx, "shop": shop, "tree": tree}


func _check_bounds(run: RunState, label: String, violations: Array[String]) -> void:
	if run.cogs < 0:
		violations.append("%s: negative cogs %d" % [label, run.cogs])
	if run.scrap < 0:
		violations.append("%s: negative scrap %d" % [label, run.scrap])
	if run.mass < -0.0001:
		violations.append("%s: negative mass %.3f" % [label, run.mass])
	if run.bonus_cores < 0:
		violations.append("%s: negative bonus_cores %d" % [label, run.bonus_cores])
	if run.carried_core < 0 or run.carried_core > 1:
		violations.append("%s: carried_core %d outside 0..1" % [label, run.carried_core])
	if run.consumables.size() > run.consumable_capacity():
		violations.append("%s: consumables %d > cap %d" % [label, run.consumables.size(), run.consumable_capacity()])
	if run.consumable_slots < RunState.CONSUMABLE_SLOTS_DEFAULT or run.consumable_slots > RunState.CONSUMABLE_SLOTS_MAX:
		violations.append("%s: consumable_slots %d out of range" % [label, run.consumable_slots])
	var ingots := Fabricators.scrap_ingots(run)
	for tier in Fabricators.INGOT_TIERS:
		if int(ingots.get(tier, 0)) < 0:
			violations.append("%s: negative tier %d ingots %d" % [label, tier, int(ingots.get(tier, 0))])
	if run.hp <= 0.0 or run.hp > run.max_hp + 0.001:
		violations.append("%s: hp %.2f outside (0, %.2f]" % [label, run.hp, run.max_hp])
	var cs := TradePockets.contract_status(run)
	if bool(cs["overtime_settled"]) and not bool(cs["overtime_signed"]):
		violations.append("%s: overtime_settled without overtime_signed" % label)
	if int(cs["auctions_won"]) < 0:
		violations.append("%s: negative auctions_won %d" % [label, int(cs["auctions_won"])])
	if run.has_meta(TradePockets.CONTRACT_META):
		violations.append("%s: leaked legacy w50_trade_contracts meta side-channel" % label)


func _ingot_total(run: RunState) -> int:
	var ingots := Fabricators.scrap_ingots(run)
	return int(ingots.get(1, 0)) + int(ingots.get(2, 0)) + int(ingots.get(3, 0))


func _common_scrappable_parts(class_id: String, count: int) -> Array[String]:
	var pool := Parts.offer_pool(class_id, ["common"])
	var out: Array[String] = []
	for pid in pool:
		var d: Resource = Parts.def(String(pid))
		if d != null and d.patterns.is_empty() and String(d.rarity) == "common" and int(d.tier) == 1 and int(d.stack_cap) >= 2:
			out.append(String(pid))
			if out.size() >= count:
				break
	return out


func _check_stateful_sequences() -> void:
	var violations: Array[String] = []
	var total_steps := 0
	var rewind_checks := 0
	var doc_checks := 0
	var contract_ops := 0
	var shop_ops := 0

	for s in SEEDS:
		var seed_val := 51000 + s
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_val
		var sess := _make_session(seed_val)
		var events: GameEvents = sess["events"]
		var run: RunState = sess["run"]
		var shop: Shop = sess["shop"]
		var tree: UpgradeTree = sess["tree"]

		# Seed modest starting resources so every economy branch fires across seeds.
		run.add_cogs(rng.randi_range(80, 420))
		run.add_scrap(rng.randi_range(60, 260), Vector3.ZERO)
		run.add_core("property_seed", Vector3.ZERO)
		run.snapshot(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 0.0, 12.0), 0.25)

		for step in STEPS:
			total_steps += 1
			var tag := "seed=%d step=%d" % [seed_val, step]
			var op := rng.randi_range(0, 18)
			match op:
				0: # enter shop
					shop.enter()
					shop_ops += 1
				1: # leave shop
					shop.leave()
					shop_ops += 1
				2: # buy shelf slot + verify sell quote < buy price if scrappable/sellable
					if not shop.inside:
						shop.enter()
					var offers := shop.shelf_offers()
					if not offers.is_empty():
						var idx := rng.randi_range(0, offers.size() - 1)
						var cogs_before := run.cogs
						var res := shop.buy(idx)
						shop_ops += 1
						if bool(res["ok"]):
							var paid := int(res["price"])
							if run.cogs != cogs_before - paid:
								violations.append("%s: buy cogs delta mismatch (%d -> %d, price %d)" % [tag, cogs_before, run.cogs, paid])
							var pid := String(res["part_id"])
							var sq := shop.sell_quote(pid)
							if sq >= paid and paid > 0:
								violations.append("%s: shelf buy/sell arbitrage on %s (buy %d, sell %d)" % [tag, pid, paid, sq])
				3: # sell a held part
					if not shop.inside:
						shop.enter()
					if not run.parts.is_empty():
						var pid := String(run.parts[rng.randi_range(0, run.parts.size() - 1)])
						var quote := shop.sell_quote(pid)
						var cogs_before := run.cogs
						var res := shop.sell(pid)
						shop_ops += 1
						if bool(res["ok"]) and run.cogs != cogs_before + quote:
							violations.append("%s: sell cogs mismatch (%d -> %d, quote %d)" % [tag, cogs_before, run.cogs, quote])
				4: # reroll shelf
					if not shop.inside:
						shop.enter()
					var rerolls_before := shop.rerolls_left
					var res := shop.reroll()
					shop_ops += 1
					if bool(res["ok"]) and shop.rerolls_left != rerolls_before - 1:
						violations.append("%s: rerolls_left did not decrement" % tag)
				5: # weigh mass -> cogs
					if not shop.inside:
						shop.enter()
					var mass_before := run.mass
					var res := shop.weigh()
					shop_ops += 1
					if bool(res["ok"]) and run.mass > mass_before:
						violations.append("%s: weigh increased mass" % tag)
				6: # stow core
					if not shop.inside:
						shop.enter()
					var cores_before := run.bonus_cores
					var res := shop.stow_core()
					shop_ops += 1
					if bool(res["ok"]) and (run.carried_core != 1 or run.bonus_cores != cores_before - 1):
						violations.append("%s: stow_core state mismatch" % tag)
				7: # scrap part to ingot (conserves parts + ingots)
					if not shop.inside:
						shop.enter()
					if not run.parts.is_empty():
						var pid := String(run.parts[rng.randi_range(0, run.parts.size() - 1)])
						var total_before := run.parts.size() + _ingot_total(run)
						var res := shop.scrap_to_ingot(pid)
						shop_ops += 1
						if bool(res["ok"]) and run.parts.size() + _ingot_total(run) != total_before:
							violations.append("%s: scrap_to_ingot broke parts+ingots conservation" % tag)
				8: # press duplicate (conserves parts + ingots)
					if not shop.inside:
						shop.enter()
					if not run.parts.is_empty():
						var target := String(run.parts[rng.randi_range(0, run.parts.size() - 1)])
						var total_before := run.parts.size() + _ingot_total(run)
						var res := shop.press_duplicate(target)
						shop_ops += 1
						if bool(res["ok"]) and run.parts.size() + _ingot_total(run) != total_before:
							violations.append("%s: press_duplicate broke parts+ingots conservation" % tag)
				9: # buy consumable / expand belt
					if not shop.inside:
						shop.enter()
					if rng.randf() < 0.5:
						shop.buy_belt_slot()
					else:
						var coffers := shop.consumable_offers()
						if not coffers.is_empty():
							shop.buy_consumable(rng.randi_range(0, coffers.size() - 1))
					shop_ops += 1
				10: # buy tri-terminal
					if not shop.inside:
						shop.enter()
					var toffers := shop.tri_terminal_offers()
					if not toffers.is_empty():
						var idx := rng.randi_range(0, toffers.size() - 1)
						var res := shop.buy_tri_terminal(idx)
						shop_ops += 1
						if bool(res["ok"]):
							var second := shop.buy_tri_terminal((idx + 1) % toffers.size())
							if bool(second["ok"]):
								violations.append("%s: tri_terminal allowed second purchase" % tag)
				11: # audit_reroll (consumes _tri_rng)
					if not shop.inside:
						shop.enter()
					shop.audit_reroll()
					shop_ops += 1
				12: # sign overtime contract
					var before_status := TradePockets.contract_status(run)
					var res := TradePockets.sign_overtime_contract(run)
					contract_ops += 1
					if bool(before_status["overtime_signed"]) and bool(res["ok"]):
						violations.append("%s: overtime contract double-signed" % tag)
				13: # settle overtime contract (fast or late)
					var before_status := TradePockets.contract_status(run)
					var clear_s := 20.0 if rng.randf() < 0.6 else 90.0
					var res := TradePockets.settle_overtime_contract(run, clear_s)
					contract_ops += 1
					if (not bool(before_status["overtime_signed"]) or bool(before_status["overtime_settled"])) and bool(res["ok"]):
						violations.append("%s: overtime contract settled illegally" % tag)
				14: # bid salvage auction
					var before_status := TradePockets.contract_status(run)
					var bid_choices: Array[int] = [10, 40, 90, 160]
					var bid: int = bid_choices[rng.randi_range(0, 3)]
					var cogs_before := run.cogs
					var res := TradePockets.bid_salvage_auction(run, bid)
					contract_ops += 1
					if bool(before_status["auction_spent"]) and bool(res["ok"]):
						violations.append("%s: salvage auction spent twice in same stage" % tag)
					if bool(res["ok"]) and run.cogs != cogs_before - bid:
						violations.append("%s: salvage auction cogs delta mismatch" % tag)
				15: # upgrade tree checkpoint & pick
					tree.open_checkpoint()
					var depth := tree.picks.size() + 1
					var offered := tree.offered(run.class_id(), depth)
					if not offered.is_empty():
						var pick_id := String(offered[rng.randi_range(0, offered.size() - 1)]["id"])
						tree.pick(pick_id)
				16: # stage advance + fresh snapshot
					shop.leave()
					run.enter_stage(run.stage + 1)
					run.add_cogs(rng.randi_range(40, 140))
					run.add_scrap(rng.randi_range(30, 100), Vector3.ZERO)
					run.add_core("stage_clear", Vector3.ZERO)
					run.snapshot(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 0.0, 12.0), 0.25)
				17: # snapshot -> mutate (contracts + economy + shop) -> restore + rewind_stage
					if not shop.inside:
						shop.enter()
					var pre_contracts := TradePockets.contract_status(run)
					var pre_cogs := run.cogs
					var pre_scrap := run.scrap
					var pre_parts := run.parts.duplicate()
					var pre_ingots := Fabricators.scrap_ingots(run)
					var pre_shelf := shop.shelf_offers().map(func(o): return [o["part_id"], o["sold"]])
					run.snapshot(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 0.0, 12.0), 0.25)
					# Mutate both contracts and currency before rewinding.
					run.add_cogs(250)
					if not bool(pre_contracts["overtime_signed"]):
						TradePockets.sign_overtime_contract(run)
					if not bool(pre_contracts["auction_spent"]):
						TradePockets.bid_salvage_auction(run, 40)
					shop.audit_reroll()
					run.restore()
					shop.rewind_stage()
					rewind_checks += 1
					var post_contracts := TradePockets.contract_status(run)
					if post_contracts != pre_contracts:
						violations.append("%s: restore() failed to rewind trade contracts (%s != %s)" % [tag, str(post_contracts), str(pre_contracts)])
					if run.cogs != pre_cogs or run.scrap != pre_scrap or run.parts != pre_parts or Fabricators.scrap_ingots(run) != pre_ingots:
						violations.append("%s: restore() failed to rewind currencies/inventory" % tag)
					if shop.shelf_offers().size() != pre_shelf.size():
						violations.append("%s: rewind_stage() changed shelf size" % tag)
				18: # entrance doc JSON round-trip (while mid-stage, not carrying cleared-only keys)
					var raw_doc := run.to_entrance_doc(tree)
					var json_doc = JSON.parse_string(JSON.stringify(raw_doc, "", true, true))
					var err := RunState.validate_entrance_doc(json_doc)
					doc_checks += 1
					if err != "":
						violations.append("%s: validate_entrance_doc failed: %s" % [tag, err])
					else:
						var loaded := RunState.new()
						var ok := loaded.from_entrance_doc(json_doc)
						if not ok:
							violations.append("%s: from_entrance_doc returned false on valid doc" % tag)
						else:
							var orig_cs := TradePockets.contract_status(run)
							var load_cs := TradePockets.contract_status(loaded)
							if load_cs != orig_cs:
								violations.append("%s: entrance doc lost trade contracts (%s != %s)" % [tag, str(load_cs), str(orig_cs)])
							if loaded.cogs != run.cogs or loaded.scrap != run.scrap or loaded.parts != run.parts or Fabricators.scrap_ingots(loaded) != Fabricators.scrap_ingots(run):
								violations.append("%s: entrance doc economy mismatch" % tag)

			_check_bounds(run, tag, violations)
			if violations.size() >= 12:
				break
		events.free()
		if violations.size() >= 12:
			break

	_t.check("120 seeds x 30 steps stateful economy property suite holds all invariants",
		violations.is_empty() and total_steps == SEEDS * STEPS and rewind_checks > 0 and doc_checks > 0 and contract_ops > 0 and shop_ops > 0,
		"steps=%d rewinds=%d docs=%d violations=%s" % [total_steps, rewind_checks, doc_checks, str(violations.slice(0, 6))])


func _check_trade_contract_rewind_and_persistence() -> void:
	# Bug A dedicated repro: trade contracts MUST survive snapshot/restore rewind AND entrance-doc round-trip,
	# without ever storing side-channel meta on RunState.
	var sess := _make_session(77001)
	var events: GameEvents = sess["events"]
	var run: RunState = sess["run"]
	run.add_cogs(300)
	run.snapshot(Vector3(1.0, 2.0, 3.0), Vector3.ZERO, 0.0)

	var pre := TradePockets.contract_status(run)
	var signed := TradePockets.sign_overtime_contract(run)
	var settled := TradePockets.settle_overtime_contract(run, 25.0)
	var bid := TradePockets.bid_salvage_auction(run, 90)
	_t.check("Bug A setup: contract signed/settled and auction spent before rewind",
		bool(signed["ok"]) and bool(settled["ok"]) and bool(bid["ok"]) and not run.has_meta(TradePockets.CONTRACT_META),
		"meta=%s status=%s" % [run.has_meta(TradePockets.CONTRACT_META), str(TradePockets.contract_status(run))])

	# 1. Entrance-doc round-trip MUST preserve contract status verbatim.
	var doc: Dictionary = JSON.parse_string(JSON.stringify(run.to_entrance_doc(), "", true, true))
	var valid_err := RunState.validate_entrance_doc(doc)
	var reloaded := RunState.new()
	var loaded_ok := reloaded.from_entrance_doc(doc)
	_t.check("Bug A entrance-doc preserves signed/settled/auction contract state",
		valid_err == "" and loaded_ok and TradePockets.contract_status(reloaded) == TradePockets.contract_status(run),
		"err='%s' orig=%s loaded=%s" % [valid_err, str(TradePockets.contract_status(run)), str(TradePockets.contract_status(reloaded))])

	# 2. Malformed trade_contracts doc MUST be rejected atomically.
	var bad_cases := [
		{"stage": 99, "overtime_signed": false, "overtime_settled": false, "auction_spent": false, "auctions_won": 0},
		{"stage": 1, "overtime_signed": false, "overtime_settled": true, "auction_spent": false, "auctions_won": 0},
		{"stage": 1, "overtime_signed": "yes", "overtime_settled": false, "auction_spent": false, "auctions_won": 0},
		{"stage": 1, "overtime_signed": false, "overtime_settled": false, "auction_spent": false, "auctions_won": -1},
	]
	var bad_rejected := true
	for bad_val in bad_cases:
		var bad_doc := doc.duplicate(true)
		bad_doc["trade_contracts"] = bad_val
		var err := RunState.validate_entrance_doc(bad_doc)
		var untouched := RunState.new()
		untouched.run_id = "keep_me"
		if err.is_empty() or untouched.from_entrance_doc(bad_doc) or untouched.run_id != "keep_me":
			bad_rejected = false
			break
	_t.check("Bug A malformed trade_contracts entrance docs rejected atomically", bad_rejected)

	# 3. Retry-rewind (restore) MUST revert contract state to the stage snapshot!
	run.restore()
	var after_restore := TradePockets.contract_status(run)
	_t.eq("Bug A restore() rewinds trade contracts to pre-mutation snapshot", after_restore, pre)
	var resign := TradePockets.sign_overtime_contract(run)
	var rebid := TradePockets.bid_salvage_auction(run, 40)
	_t.check("Bug A after restore() player can re-sign overtime contract and re-bid salvage auction",
		bool(resign["ok"]) and bool(rebid["ok"]), "resign=%s rebid=%s" % [str(resign), str(rebid)])
	events.free()


func _check_shop_rng_rewind_determinism() -> void:
	# Bug B dedicated repro: Shop.rewind_stage() MUST restore ALL four RNG streams
	# (_rng, _cons_rng, _tri_rng, _press_rng), so replaying press_duplicate, audit_reroll,
	# and reroll after a stage retry produces bit-for-bit identical outcomes across seeds.
	var press_mismatches := 0
	var tri_mismatches := 0
	var shelf_mismatches := 0
	var cons_mismatches := 0

	for s in 25:
		var seed_val := 88000 + s
		var sess := _make_session(seed_val)
		var events: GameEvents = sess["events"]
		var run: RunState = sess["run"]
		var shop: Shop = sess["shop"]

		# Give the player 6 distinct tier-1 scrappable parts so press_duplicate chooses
		# a sacrificed fuel part via _press_rng (5 fuel candidates => non-trivial RNG draw!).
		var common_parts := _common_scrappable_parts(run.class_id(), 6)
		for pid in common_parts:
			run.add_part(pid, "seed_fuel")
		run.add_cogs(2000)
		shop.enter()
		run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)

		# Attempt 1: consume _press_rng, _tri_rng (audit_reroll), _cons_rng stock, and _rng (reroll).
		var target := common_parts[0]
		var press1_seq: Array[String] = []
		for _i in 3:
			var pr := shop.press_duplicate(target)
			press1_seq.append(String(pr.get("sacrificed", "")))
		var audit1_seq: Array = []
		for _i in 3:
			shop.audit_reroll()
			audit1_seq.append(shop.shelf_offers().map(func(o): return String(o["part_id"])))
		var cons1 := shop.consumable_offers().map(func(o): return String(o["consumable_id"]))
		shop.buy_consumable(0)
		shop.reroll()
		var reroll1 := shop.shelf_offers().map(func(o): return String(o["part_id"]))

		# Rewind and replay the exact same commands on Attempt 2.
		run.restore()
		shop.rewind_stage()
		var cons2 := shop.consumable_offers().map(func(o): return String(o["consumable_id"]))
		if cons2 != cons1:
			cons_mismatches += 1
		var press2_seq: Array[String] = []
		for _i in 3:
			var pr := shop.press_duplicate(target)
			press2_seq.append(String(pr.get("sacrificed", "")))
		if press2_seq != press1_seq:
			press_mismatches += 1
		var audit2_seq: Array = []
		for _i in 3:
			shop.audit_reroll()
			audit2_seq.append(shop.shelf_offers().map(func(o): return String(o["part_id"])))
		if audit2_seq != audit1_seq:
			tri_mismatches += 1
		shop.reroll()
		var reroll2 := shop.shelf_offers().map(func(o): return String(o["part_id"]))
		if reroll2 != reroll1:
			shelf_mismatches += 1
		events.free()

	_t.check("Bug B rewind_stage restores _press_rng so press_duplicate fuel choice replays identically",
		press_mismatches == 0, "mismatches=%d/25" % press_mismatches)
	_t.check("Bug B rewind_stage restores _tri_rng so audit_reroll replays identically",
		tri_mismatches == 0, "mismatches=%d/25" % tri_mismatches)
	_t.check("Bug B rewind_stage restores _rng so reroll replays identically",
		shelf_mismatches == 0, "mismatches=%d/25" % shelf_mismatches)
	_t.check("Bug B rewind_stage restores consumable stock cleanly",
		cons_mismatches == 0, "mismatches=%d/25" % cons_mismatches)


func _check_no_within_stage_arbitrage() -> void:
	var sess := _make_session(99001)
	var events: GameEvents = sess["events"]
	var run: RunState = sess["run"]
	var shop: Shop = sess["shop"]
	run.add_cogs(3000)
	shop.enter()
	var start_cogs := run.cogs
	var profit_seen := false
	for offer in shop.shelf_offers():
		var idx := int(offer["index"])
		var before := run.cogs
		var b := shop.buy(idx)
		if bool(b["ok"]):
			var pid := String(b["part_id"])
			var s := shop.sell(pid)
			if bool(s["ok"]) and run.cogs >= before:
				profit_seen = true
	_t.check("buying and selling any shelf part never yields net cog profit",
		not profit_seen and run.cogs <= start_cogs, "start=%d end=%d" % [start_cogs, run.cogs])
	# Bonus Bug C regression caught by property suite: world-scrapping before first shop visit
	# must not let shop.rewind_stage() clobber RunState.restore()'s authoritative scrap_ingots.
	var parts_pool := _common_scrappable_parts(run.class_id(), 1)
	if not parts_pool.is_empty():
		shop.leave()
		run.enter_stage(run.stage + 1)
		var pid := parts_pool[0]
		run.add_part(pid, "world_drop")
		Fabricators.reset_ingots(run)
		run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
		var scrapped := Fabricators.scrap_part(run, pid)
		shop.enter()
		run.restore()
		shop.rewind_stage()
		_t.check("retry rewind does not duplicate ingots when world-scrapped before first shop visit",
			bool(scrapped["ok"]) and pid in run.parts and _ingot_total(run) == 0,
			"parts=%s ingots=%s" % [str(run.parts), str(Fabricators.scrap_ingots(run))])
	events.free()
