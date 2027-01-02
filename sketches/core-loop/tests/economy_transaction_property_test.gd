extends SceneTree

const T := preload("res://tests/support/t.gd")
const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Companion := preload("res://src/core/companion.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const Parts := preload("res://src/build/parts.gd")
const Consumables := preload("res://src/build/consumables.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")

# Stateful property test for Scrapkeep's economy, trade contracts, upgrade tree, retry-rewind, and entrance-doc serialization.
# Drives 120 seeded x 30-step random command sequences against live RunState, TradePockets, and UpgradeTree, checking:
#   - non-negative currency / inventory / capacity bounds on every step;
#   - a part bought costs its price, and one copy too many never pays back what it cost;
#   - exact retry-rewind equivalence for RunState + TradePockets contracts;
#   - entrance-doc JSON round-trip validity and contract preservation (plus atomic rejection of malformed docs).

const SEEDS := 120
const STEPS := 30


var _t := T.new("economy_transaction_property_test")
var _classes: Array = []


func _initialize() -> void:
	_classes = ClassDef.all()
	_check_stateful_sequences()
	_check_trade_contract_rewind_and_persistence()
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
	var tree := UpgradeTree.new(events)
	tree.reset(run.class_id())
	return {"events": events, "run": run, "tree": tree}


func _check_bounds(run: RunState, label: String, violations: Array[String]) -> void:
	if run.cogs < 0:
		violations.append("%s: negative cogs %d" % [label, run.cogs])
	if run.scrap < 0:
		violations.append("%s: negative scrap %d" % [label, run.scrap])
	if run.mass < -0.0001:
		violations.append("%s: negative mass %.3f" % [label, run.mass])
	if run.bonus_cores < 0:
		violations.append("%s: negative bonus_cores %d" % [label, run.bonus_cores])
	if run.consumables.size() > run.consumable_capacity():
		violations.append("%s: consumables %d > cap %d" % [label, run.consumables.size(), run.consumable_capacity()])
	if run.consumable_slots < RunState.CONSUMABLE_SLOTS_DEFAULT or run.consumable_slots > RunState.CONSUMABLE_SLOTS_MAX:
		violations.append("%s: consumable_slots %d out of range" % [label, run.consumable_slots])
	if run.hp <= 0.0 or run.hp > run.max_hp + 0.001:
		violations.append("%s: hp %.2f outside (0, %.2f]" % [label, run.hp, run.max_hp])
	var cs := TradePockets.contract_status(run)
	if bool(cs["overtime_settled"]) and not bool(cs["overtime_signed"]):
		violations.append("%s: overtime_settled without overtime_signed" % label)
	if int(cs["auctions_won"]) < 0:
		violations.append("%s: negative auctions_won %d" % [label, int(cs["auctions_won"])])
	if run.has_meta(TradePockets.CONTRACT_META):
		violations.append("%s: leaked legacy w50_trade_contracts meta side-channel" % label)


func _check_stateful_sequences() -> void:
	var violations: Array[String] = []
	var total_steps := 0
	var rewind_checks := 0
	var doc_checks := 0
	var contract_ops := 0
	var bought := 0

	for s in SEEDS:
		var seed_val := 51000 + s
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_val
		var sess := _make_session(seed_val)
		var events: GameEvents = sess["events"]
		var run: RunState = sess["run"]
		var tree: UpgradeTree = sess["tree"]

		# Seed modest starting resources so every economy branch fires across seeds.
		run.add_cogs(rng.randi_range(80, 420))
		run.add_scrap(rng.randi_range(60, 260), Vector3.ZERO)
		run.add_core("property_seed", Vector3.ZERO)
		run.snapshot(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 0.0, 12.0), 0.25)

		for step in STEPS:
			total_steps += 1
			var tag := "seed=%d step=%d" % [seed_val, step]
			var op := rng.randi_range(0, 11)
			match op:
				0: # buy a part off a hook
					var pool := Parts.offer_pool(run.class_id(), ["common", "rare"])
					var id := String(pool[rng.randi_range(0, pool.size() - 1)])
					var price := Fabricators.price(id, run.stage)
					var cogs_before := run.cogs
					var paid := run.spend_cogs(price)
					if paid != (cogs_before >= price) or run.cogs != cogs_before - (price if paid else 0):
						violations.append("%s: buying %s for %d left %d of %d cogs" % [tag, id, price, run.cogs, cogs_before])
					if Fabricators.surplus_price(id, run.stage) >= price:
						violations.append("%s: %s pays back what it cost" % [tag, id])
					if paid:
						bought += 1
						run.add_part(id, "fabricator")
				1: # a part leaves for another
					if not run.parts.is_empty():
						var held := run.parts.size()
						if not run.remove_part(run.parts[rng.randi_range(0, held - 1)]) or run.parts.size() != held - 1:
							violations.append("%s: a part did not leave" % tag)
				2: # earn cogs
					run.add_cogs(120)
				3: # second pocket
					var _wider := run.expand_consumable_belt()
				4: # one-use item
					var _kept := run.add_consumable(Consumables.ORDER[rng.randi_range(0, Consumables.ORDER.size() - 1)])
				5: # sign overtime contract
					var before_status := TradePockets.contract_status(run)
					var res := TradePockets.sign_overtime_contract(run)
					contract_ops += 1
					if bool(before_status["overtime_signed"]) and bool(res["ok"]):
						violations.append("%s: overtime contract double-signed" % tag)
				6: # settle overtime contract (fast or late)
					var before_status := TradePockets.contract_status(run)
					var clear_s := 20.0 if rng.randf() < 0.6 else 90.0
					var res := TradePockets.settle_overtime_contract(run, clear_s)
					contract_ops += 1
					if (not bool(before_status["overtime_signed"]) or bool(before_status["overtime_settled"])) and bool(res["ok"]):
						violations.append("%s: overtime contract settled illegally" % tag)
				7: # bid salvage auction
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
				8: # upgrade tree checkpoint & pick
					tree.open_checkpoint()
					var depth := tree.picks.size() + 1
					var offered := tree.offered(run.class_id(), depth)
					if not offered.is_empty():
						var pick_id := String(offered[rng.randi_range(0, offered.size() - 1)]["id"])
						tree.pick(pick_id)
				9: # stage advance + fresh snapshot
					run.enter_stage(run.stage + 1)
					run.add_cogs(rng.randi_range(40, 140))
					run.add_scrap(rng.randi_range(30, 100), Vector3.ZERO)
					run.add_core("stage_clear", Vector3.ZERO)
					run.snapshot(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 0.0, 12.0), 0.25)
				10: # snapshot -> mutate (contracts + economy) -> restore
					var pre_contracts := TradePockets.contract_status(run)
					var pre_cogs := run.cogs
					var pre_scrap := run.scrap
					var pre_parts := run.parts.duplicate()
					var pre_slots := run.consumable_slots
					var pre_items := run.consumables.duplicate()
					run.snapshot(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 0.0, 12.0), 0.25)
					# Mutate both contracts and currency before rewinding.
					run.add_cogs(250)
					if not bool(pre_contracts["overtime_signed"]):
						TradePockets.sign_overtime_contract(run)
					if not bool(pre_contracts["auction_spent"]):
						TradePockets.bid_salvage_auction(run, 40)
					var _wider := run.expand_consumable_belt()
					run.clear_consumables()
					run.restore()
					rewind_checks += 1
					var post_contracts := TradePockets.contract_status(run)
					if post_contracts != pre_contracts:
						violations.append("%s: restore() failed to rewind trade contracts (%s != %s)" % [tag, str(post_contracts), str(pre_contracts)])
					if run.cogs != pre_cogs or run.scrap != pre_scrap or run.parts != pre_parts or run.consumable_slots != pre_slots or run.consumables != pre_items:
						violations.append("%s: restore() failed to rewind currencies/inventory" % tag)
				11: # entrance doc JSON round-trip (while mid-stage, not carrying cleared-only keys)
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
							if loaded.cogs != run.cogs or loaded.scrap != run.scrap or loaded.parts != run.parts or loaded.consumable_slots != run.consumable_slots or loaded.consumables != run.consumables:
								violations.append("%s: entrance doc economy mismatch" % tag)

			_check_bounds(run, tag, violations)
			if violations.size() >= 12:
				break
		events.free()
		if violations.size() >= 12:
			break

	_t.check("120 seeds x 30 steps stateful economy property suite holds all invariants",
		violations.is_empty() and total_steps == SEEDS * STEPS and rewind_checks > 0 and doc_checks > 0 and contract_ops > 0 and bought > 0,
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
