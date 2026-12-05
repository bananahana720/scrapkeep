extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Companion := preload("res://src/core/companion.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const Progress := preload("res://src/core/progress.gd")
const Profile := preload("res://src/core/profile.gd")
const Relics := preload("res://src/build/relics.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const RunState := preload("res://src/core/run_state.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const WorkOrders := preload("res://src/core/work_orders.gd")
const Weapons := preload("res://src/combat/weapons.gd")

var _t := T.new("w50_systems_opt_regression_test")


func _chapter(id: String) -> Dictionary:
	for row in PilotStory.CHAPTERS:
		if String(row.get("id", "")) == id:
			return row
	return {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_bindings_and_story_and_lore()
	_test_run_state_ingots_and_overrides()
	_test_work_orders_and_progress_habits()
	await _test_live_game_wiring()
	quit(_t.verdict())


func _test_bindings_and_story_and_lore() -> void:
	var actions := Bindings.actions()
	_t.check("Bindings.CONSUMABLE_PAD defaults to JOY_BUTTON_LEFT_STICK",
		Bindings.CONSUMABLE_PAD == JOY_BUTTON_LEFT_STICK)
	_t.check("cl_consumable pad and cl_bay_2 do not collide",
		int(actions["cl_bay_2"].get("pad", -1)) != Bindings.CONSUMABLE_PAD)
	_t.check("cl_consumable keeps L3 unbound in InputMap so Settings pad rebind stays free",
		not actions["cl_consumable"].has("pad"))

	Bindings.reset_for_tests()
	_t.check("Clean L3 tap fires consumable on release",
		not Bindings.step_consumable_pad_state(true, false) and Bindings.step_consumable_pad_state(false, false))
	_t.check("L3 then R3 sitting-notes chord suppresses consumable fire",
		not Bindings.step_consumable_pad_state(true, false) and not Bindings.step_consumable_pad_state(true, true)
		and not Bindings.step_consumable_pad_state(false, true) and not Bindings.step_consumable_pad_state(false, false))
	_t.check("R3 then L3 sitting-notes chord suppresses consumable fire",
		not Bindings.step_consumable_pad_state(false, true) and not Bindings.step_consumable_pad_state(true, true)
		and not Bindings.step_consumable_pad_state(false, true) and not Bindings.step_consumable_pad_state(false, false))
	Bindings.reset_for_tests()

	for wire_id in PilotStory.PATCH_TRAIL:
		var wrow: Dictionary = PilotStory.PATCH_TRAIL[wire_id]
		if String(wrow.get("kind", "")) == "wire":
			_t.check("Patch wire trail %s has non-empty log body for in-world board" % String(wire_id),
				String(wrow.get("log", "")).strip_edges() != "")
	for cid in Consumables.ORDER_W50:
		_t.check("W50 consumable %s resolves existing GLB" % cid,
			ResourceLoader.exists(Consumables.model_path_of(cid)))
		_t.check("W50 consumable %s resolves existing SVG icon" % cid,
			ResourceLoader.exists(Consumables.ICON_DIR + Consumables.icon_of(cid) + ".svg"))
	var belt_icon := String(Consumables.gate_record(Consumables.BELT_OFFER_ID).get("icon", ""))
	_t.check("pocket_belt gate record resolves existing SVG icon",
		ResourceLoader.exists(Consumables.ICON_DIR + belt_icon + ".svg"))

	var kest_ch3 := _chapter("demolitions_caster.ch3")
	_t.check("kest ch3 accepts order:wo_kest_2", "order:wo_kest_2" in kest_ch3.get("accepts", []))
	var cannon_ch4 := _chapter("remembered_cannon.ch4")
	_t.check("cannon ch4 accepts order:wo_cannon_3", "order:wo_cannon_3" in cannon_ch4.get("accepts", []))
	var patch_ch2 := _chapter("patch.ch2")
	_t.check("patch ch2 accepts codex:patch.wire.w1 not wo_patch_1",
		"codex:patch.wire.w1" in patch_ch2.get("accepts", []) and not ("order:wo_patch_1" in patch_ch2.get("accepts", [])))
	var sable_ch5 := _chapter("pylon_engineer.ch5")
	_t.check("sable ch5 accepts crown_mark_sable",
		"crown_mark_sable" in sable_ch5.get("accepts", []) and not ("first_win" in sable_ch5.get("accepts", [])))
	var moss_ch2 := _chapter("moss.ch2")
	var moss_ch5 := _chapter("moss.ch5")
	_t.check("moss chapters stay gender-neutral",
		not String(moss_ch2.get("note", "")).contains("he still") and not String(moss_ch5.get("note", "")).contains("his own"))

	for key in LoreRows.WORLD_TWO_COLD_OPEN:
		var entry: Dictionary = LoreRows.WORLD_TWO_COLD_OPEN[key]
		var blob := "%s %s" % [String(entry.get("title", "")), String(entry.get("line", ""))]
		_t.check("WORLD_TWO_COLD_OPEN[%s] has no em-dash" % String(key), not blob.contains("—"))
	for row in LoreRows.KEST_RESCUE_BANTER:
		var blob := String(row.get("line", row.get("text", ""))) if row is Dictionary else String(row)
		_t.check("KEST_RESCUE_BANTER has no em-dash", not blob.contains("—"))

	_t.check("CAP_CHARGE headline clean of Tier 5 jargon",
		not String(Consumables.row_of(Consumables.CAP_CHARGE)["headline"]).contains("Tier 5"))
	_t.check("OVERCLOCK_CARD headline clean of CD jargon",
		not String(Consumables.row_of(Consumables.OVERCLOCK_CARD)["headline"]).contains("CD"))
	_t.check("ANCHOR_FLARE headline clean of sky-grapple jargon",
		not String(Consumables.row_of(Consumables.ANCHOR_FLARE)["headline"]).contains("sky-grapple"))


func _test_run_state_ingots_and_overrides() -> void:
	var ev := preload("res://src/core/game_events.gd").new()
	var run := RunState.new(ev, 42)
	var def = preload("res://src/core/class_def.gd").by_id("pylon_engineer")
	run.begin(def)
	_t.eq("every ingot tier has a rarity word", Fabricators.INGOT_RARITY.keys(), RunState.INGOT_TIERS)
	var normal_hp := run.base_max_hp()
	run.extra["overrides"] = ["code_glass_rail"]
	_t.check("RunState.override_on exposes code_glass_rail effects",
		run.override_on("hull_half") and run.override_on("impact_force_2x"))
	_t.check("hull_half halves base_max_hp",
		is_equal_approx(run.base_max_hp(), normal_hp * 0.5))

	run.ingots_from_doc({"1": 2, "2": 1, "3": 0})
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	run.ingots_from_doc({"1": 5, "2": 3, "3": 1})
	run.restore()
	var restored_ingots := run.scrap_ingots()
	_t.check("RunState.restore rewinds scrap_ingots to checkpoint",
		int(restored_ingots.get(1, 0)) == 2 and int(restored_ingots.get(2, 0)) == 1)

	var doc := run.to_entrance_doc(null)
	_t.check("Entrance doc with scrap_ingots validates cleanly",
		doc.has("scrap_ingots") and RunState.validate_entrance_doc(doc) == "")
	var bad_doc := doc.duplicate(true)
	bad_doc["scrap_ingots"] = {"1": -1}
	_t.check("Negative scrap_ingots in entrance doc rejected",
		RunState.validate_entrance_doc(bad_doc) != "")
	for key in ["4", "0", "01"]:
		bad_doc["scrap_ingots"] = {key: 1}
		_t.eq("scrap_ingots tier %s in entrance doc rejected" % key, RunState.validate_entrance_doc(bad_doc), "invalid scrap_ingots tier: %s" % key)
	_t.eq("a retry restores every ingot tier", restored_ingots, {1: 2, 2: 1, 3: 0})
	_t.eq("the run is at stage 1 before the next begin()", run.stage, 1)
	var ctx = preload("res://src/core/context.gd").new()
	ctx.run = run
	Consumables.fire_w50(Consumables.DUPLICATOR_SPOOL, ctx, null, Vector3.ZERO)
	Consumables.fire_w50(Consumables.OVERLOAD_FUSE, ctx, null, Vector3.ZERO)
	_t.check("the duplicator and the overload fuse arm on a real run",
		Consumables.duplicator_armed(run) and Consumables.overload_armed(run))
	_t.check("the overtime contract signs on a real run",
		bool(TradePockets.sign_overtime_contract(run).get("ok", false)) and bool(TradePockets.contract_status(run)["overtime_signed"]))
	var scoop := Companion.new()
	scoop.acquire("cog_scoop")
	scoop.acquire("ram_prow")
	_t.eq("cog_scoop assembles with ram_prow", scoop.assemble(["cog_scoop", "ram_prow"]), "")
	var scoop_doc := scoop.to_dict()
	run.companion = scoop_doc.duplicate(true)
	Companion.on_salvage_kill(run)
	_t.eq("two salvage kills make a streak of 2", int(Companion.on_salvage_kill(run).get("streak", -1)), 2)
	run.add_ingots(3, 4)
	run.begin(def)
	_t.eq("begin() resets every ingot tier", run.scrap_ingots(), {1: 0, 2: 0, 3: 0})
	_t.eq("begin() leaves no ingots in the save", run.ingots_to_doc(), {"1": 0, "2": 0, "3": 0})
	_t.check("begin() disarms the duplicator and the overload fuse",
		not Consumables.duplicator_armed(run) and not Consumables.overload_armed(run))
	var fresh_contract := TradePockets.contract_status(run)
	_t.check("begin() clears the overtime contract",
		not bool(fresh_contract["overtime_signed"]) and not bool(fresh_contract["overtime_settled"])
			and not bool(fresh_contract["auction_spent"]) and int(fresh_contract["auctions_won"]) == 0)
	run.companion = scoop_doc.duplicate(true)
	_t.eq("begin() restarts the salvage streak", int(Companion.on_salvage_kill(run).get("streak", -1)), 1)

	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var drew_risk_only := true
	for _i in 30:
		var offer := TradePockets.draw(TradePockets.memory(), 1, rng, false, true)
		if not offer.is_empty() and String(offer.get("family", "")) != "risk":
			drew_risk_only = false
	_t.check("kindness_sealed prevents safe/kindness trade counters", drew_risk_only)

	var pid_dir := "user://test-%d" % OS.get_process_id()
	var p := Profile.new(pid_dir.path_join("override-check.json"))
	p.can_save = false
	_t.check("Bot runs never activate overrides",
		MetaOptions.active_overrides(p, true, false).is_empty())
	ev.free()


func _test_work_orders_and_progress_habits() -> void:
	var pid_dir := "user://test-%d" % OS.get_process_id()
	var p := Profile.new(pid_dir.path_join("wo-check.json"))
	p.can_save = false
	p.unlock_pilot("runner_gunner")
	var pinned_rivet: Array = WorkOrders.ensure_default_pin(p, false, "runner_gunner")
	var pin_rivet := String(pinned_rivet[0]) if not pinned_rivet.is_empty() else ""
	_t.check("ensure_default_pin prefers available Crew Order for current pilot",
		String(WorkOrders.order(pin_rivet).get("pilot", "")) == "runner_gunner")

	var ev := preload("res://src/core/game_events.gd").new()
	var run := RunState.new(ev, 99)
	run.bot_driven = false
	var def = preload("res://src/core/class_def.gd").by_id("pylon_engineer")
	run.begin(def)
	var codex := preload("res://src/core/codex.gd").new()
	var prog := Progress.new()
	prog.setup(ev, run, p, Callable(), codex)

	var rogue_facts: Array[String] = []
	ev.world_fact.connect(func(kind: String, _at: Vector3): rogue_facts.append(kind))
	ev.enemy_killed.emit("rogue_crane", Vector3.ZERO, 10)
	_t.check("Rogue kill emits rogue_downed world_fact", "rogue_downed" in rogue_facts)
	_t.check("Rogue kill marks patch.rogue.w1 in codex", codex.known("patch.rogue.w1"))

	WorkOrders.begin_run(run, p, false, false)
	_t.check("WorkOrders.begin_run attaches tracker to run.extra", run.extra.has(WorkOrders.RUN_KEY))
	prog._wo_tracker = {}
	prog.reconcile_settled()
	_t.check("Progress.reconcile_settled restores _wo_tracker on Continue", not prog._wo_tracker.is_empty())
	ev.free()
	codex.free()
	prog.free()


func _test_live_game_wiring() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.bot_driven = false
	_t.check("game.bot_driven setter syncs to run.bot_driven", game.run.bot_driven == false)

	game.flow.press_start()
	game.flow.choose_class(0)
	var picks: Array = ["rivet_plating", "magnet_spool"]
	game.build.gates.open(picks, game.player.ball_position(), Vector3.FORWARD, game.run.parts)
	var before_ids: Array = game.build.gates.offers.map(func(o): return String(o["part_id"]))
	game.run.bonus_cores = 1
	var cogs_before: int = int(game.run.cogs)
	var dice_res: Dictionary = game.combat.consumables.use_consumable(Consumables.SCRAP_DICE)
	var after_ids: Array = game.build.gates.offers.map(func(o): return String(o["part_id"]))
	_t.check("Audit Die rerolls standing reward gates", int(dice_res.get("rerolled_gates", 0)) > 0)
	_t.check("Audit Die replaces gate part_ids", after_ids != before_ids)
	_t.check("RewardGates._ids matches rebuilt offers", game.build.gates._ids == after_ids)
	_t.check("Audit Die spends 1 bonus core as Foreman fee when held",
		game.run.bonus_cores == 0 and String(dice_res.get("cost", "")) == "core")
	_t.check("Audit Die spends 0 cogs", int(game.run.cogs) == cogs_before)
	game.build.gates.close()

	game.run.bonus_cores = 1
	var empty_dice: Dictionary = game.combat.consumables.use_consumable(Consumables.SCRAP_DICE)
	_t.check("Audit Die charges 0 fee when 0 offers reroll",
		int(empty_dice.get("rerolled_gates", 0)) == 0 and int(empty_dice.get("rerolled_shop", 0)) == 0
		and String(empty_dice.get("cost", "")) == "none" and int(game.run.bonus_cores) == 1)

	game.run.extra["overrides"] = ["code_cut_governor"]
	game.player.state.grounded = true
	var hp_before_stall: float = float(game.run.hp)
	game.flow.start_card.visible = true
	_t.check("Flow.start_pick_open() reports open start card", game.flow.start_pick_open())
	game.world._step_cut_governor(0.5, Vector3.ZERO, Vector3.ZERO, false)
	_t.check("Cut Governor does not drain hull while start pick card is open",
		is_equal_approx(float(game.run.hp), hp_before_stall))
	game.flow.start_card.visible = false
	game.world._step_cut_governor(0.5, Vector3.ZERO, Vector3.ZERO, false)
	_t.check("Cut Governor drains hull when grounded and stalled",
		float(game.run.hp) < hp_before_stall)
	game.player.state.grounded = false
	game.player.state.air_actions = 0
	var cruise_v := Vector3(0.0, 0.0, -game.tuning.f("cruise") - 1.0)
	game.world._step_cut_governor(0.05, Vector3.ZERO, cruise_v, false)
	_t.check("Cut Governor refills 1 air action at cruise speed",
		game.player.state.air_actions == 1)
	game.player.state.air_actions = 0
	game.world._step_cut_governor(0.05, Vector3.ZERO, cruise_v, false)
	_t.check("Cut Governor caps air refill to 1 per airborne excursion",
		game.player.state.air_actions == 0)
	game.run.extra.erase("overrides")

	var look := RewardGates.taken_look(Consumables.BELT_OFFER_ID)
	_t.check("RewardGates.taken_look handles consumable offers", String(look.get("name", "")) == "Pocket Belt")
	var slots_before: int = int(game.run.consumable_slots)
	game.build._on_gate_chosen(Consumables.BELT_OFFER_ID)
	_t.check("Choosing belt gate offer expands consumable slots",
		int(game.run.consumable_slots) == mini(RunState.CONSUMABLE_SLOTS_MAX, slots_before + 1))

	game.combat.consumables.use_consumable(Consumables.DUPLICATOR_SPOOL)
	var cores_before: int = int(game.run.bonus_cores)
	game.run.add_core("test_vault", Vector3.ZERO)
	_t.check("Carbon Tape clones core_gained once", int(game.run.bonus_cores) == cores_before + 2)
	_t.check("Carbon Tape disarms after 1 clone", not Consumables.duplicator_armed(game.run))

	game.combat.consumables.use_consumable(Consumables.DUPLICATOR_SPOOL)
	var parts_before: int = (game.run.parts as Array).size()
	game.run.add_part("rivet_plating", "test_cache")
	_t.check("Carbon Tape clones part_gained once", (game.run.parts as Array).size() == parts_before + 2)

	game.combat.consumables.use_consumable(Consumables.OVERLOAD_FUSE)
	_t.check("Breaker Fuse arms overload_fuse", Consumables.overload_armed(game.run))
	var rec := {"landing_hits": 0, "damage": 0.0}
	game.combat.ultimate.report_landing(rec, "cable_run", game.player.ball_position(), [1, 40.0])
	_t.check("Breaker Fuse fires and disarms on ultimate landing", not Consumables.overload_armed(game.run))

	var warden = game.combat.spawn_enemy("warden", game.player.ball_position() + Vector3(2.0, 0.0, 0.0))
	if warden != null:
		warden.global_position = game.player.ball_position() + Vector3(2.0, 0.0, 0.0)
	_t.check("Warden exposes apply_posture_hit()", warden != null and warden.has_method("apply_posture_hit"))
	var cap_res: Dictionary = game.combat.consumables.use_consumable(Consumables.CAP_CHARGE)
	_t.check("Blasting Cap hits Warden cleanly without type error", int(cap_res.get("hits", 0)) >= 1)

	var pre_status := TradePockets.contract_status(game.run)
	_t.check("TradePockets.contract_status() is read-only and does not mutate the run stash",
		not game.run.stash.has(TradePockets.CONTRACT_META) and not bool(pre_status["overtime_signed"]) and not bool(pre_status["auction_spent"]))
	var sign_res := TradePockets.sign_overtime_contract(game.run)
	_t.check("Overtime Contract signs and reflects in contract_status()",
		bool(sign_res.get("ok", false)) and bool(TradePockets.contract_status(game.run)["overtime_signed"]))
	var cogs_pre_settle: int = int(game.run.cogs)
	game.events.stage_cleared.emit(game.run.stage)
	_t.check("stage_cleared auto-settles signed Overtime Contract",
		int(game.run.cogs) > cogs_pre_settle and bool(TradePockets.contract_status(game.run)["overtime_settled"]))
	game.run.add_cogs(200)
	var auc1 := TradePockets.bid_salvage_auction(game.run, 40)
	var auc2 := TradePockets.bid_salvage_auction(game.run, 40)
	_t.check("Scrap Auction pays once per stage and refuses repeat bids with already_spent",
		bool(auc1.get("ok", false)) and bool(TradePockets.contract_status(game.run)["auction_spent"])
		and not bool(auc2.get("ok", false)) and String(auc2.get("reason", "")) == "already_spent")

	game.combat.orbitals.storm_charges = 5
	game.events.player_died.emit()
	_t.check("OrbitalSatellites resets on player_died", int(game.combat.orbitals.storm_charges) == 0)

	var rapid_p: Resource = game.combat._patterns.get(Weapons.RAPID_LASER)
	var hot: int = int(game.combat.weapon_driver.hot_reload_cylinder(Weapons.RAPID_LASER, rapid_p))
	_t.check("WeaponDriver.hot_reload_cylinder loads hot rounds", hot > 0)

	game.run.extra["overrides"] = ["code_open_manifest"]
	game.build.shop.stocked_for = []
	game.build.shop.enter()
	_t.check("code_open_manifest keeps shop shelves shut", game.build.shop.shelf.is_empty())

	var alt_pool := Relics.eligible("pylon_engineer", {}, null, 1, true)
	_t.check("Relics.eligible with include_alt=true exposes W50 alt relics",
		alt_pool.size() > Relics.eligible("pylon_engineer", {}, null, 1, false).size())

	game.free()
