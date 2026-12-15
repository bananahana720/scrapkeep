extends SceneTree

const Parts := preload("res://src/build/parts.gd")
const Items := preload("res://src/build/items.gd")
const Triggers := preload("res://src/build/triggers.gd")
const Panels := preload("res://src/build/panels.gd")
const Attachments := preload("res://src/build/attachments.gd")
const Relics := preload("res://src/build/relics.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const Synergies := preload("res://src/build/synergies.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Game := preload("res://src/game.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Intent := preload("res://src/movement/intent.gd")
const BuffLedger := preload("res://src/core/buff_ledger.gd")
const Palette := preload("res://src/core/palette.gd")
const WordBudget := preload("res://src/core/word_budget.gd")
const RunState := preload("res://src/core/run_state.gd")
const BuildReadout := preload("res://src/ui/build_readout.gd")
const BuildRead := preload("res://src/ui/build_read.gd")
const RewardView := preload("res://src/ui/reward_view.gd")
const PickupLines := preload("res://src/ui/pickup_lines.gd")
const NixieRail := preload("res://src/ui/nixie_rail.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	await process_frame
	var t := T.new("lenticular_items_test")
	Parts.reset_for_tests()
	BuffLedger.reset_for_tests()

	# 1. C6 Lenticular coverage across Parts, Items, Panels, Attachments, Relics.
	var missing_muts: Array = []
	var missing_stories: Array = []
	for pid in Parts.CATALOGUE:
		if Parts.lenticular_mutation(pid).is_empty() and Parts.def(pid).effect.is_empty() and Parts.def(pid).patterns.is_empty() and Parts.def(pid).elements.is_empty():
			missing_muts.append(pid)
		if Parts.story_of(pid).is_empty():
			missing_stories.append(pid)
	for iid in Items.flat_item_ids():
		if Parts.lenticular_mutation(iid).is_empty() or Items.micro_of(iid).is_empty():
			missing_muts.append(iid)
		if Parts.story_of(iid).is_empty():
			missing_stories.append(iid)
	t.check("every flat CATALOGUE and Items item has a lenticular micro-mutation", missing_muts.is_empty(), str(missing_muts))
	t.check("every CATALOGUE and flat Items entry has a maker story", missing_stories.is_empty(), str(missing_stories))

	var discrepancies := []
	for pid in Parts.CATALOGUE.keys() + Items.flat_item_ids():
		var listed := Parts.lenticular_mutation(pid)
		var fitted := Parts.active_lenticular_mutations([pid, pid])
		if fitted != ([] if listed.is_empty() else [listed]):
			discrepancies.append(pid)
	t.check("the description and the fitted effect agree, including duplicate copies", discrepancies.is_empty(), str(discrepancies))

	var panel_missing: Array = []
	for pid in Panels.ROWS:
		if Panels.micro_of(pid).is_empty() or Panels.story_of(pid).is_empty():
			panel_missing.append(pid)
	t.check("every panel has a micro-mutation and maker story", panel_missing.is_empty(), str(panel_missing))

	var attach_missing: Array = []
	for aid in Attachments.ROWS:
		if Attachments.micro_of(aid).is_empty() or Attachments.story_of(aid).is_empty():
			attach_missing.append(aid)
	t.check("every attachment has a micro-mutation and maker story", attach_missing.is_empty(), str(attach_missing))

	var relic_story_missing: Array = []
	var relic_micro_missing: Array = []
	for rid in Relics.all_ids():
		if Relics.story_of(rid).is_empty():
			relic_story_missing.append(rid)
		var row := Relics.row(rid)
		if String(row.get("swap", "")) == "" and Relics.micro_of(rid).is_empty():
			relic_micro_missing.append(rid)
	t.check("every relic has a maker story", relic_story_missing.is_empty(), str(relic_story_missing))
	t.check("every cooldown/charge relic has a micro-mutation", relic_micro_missing.is_empty(), str(relic_micro_missing))

	# 2. Redundant pair bonds consolidate pairs cleanly.
	var half_held := ["hot_rivets", "light_frame"]
	t.check("single halves do not activate pair bonds", Parts.active_pair_bonds(half_held).is_empty(), str(Parts.active_pair_bonds(half_held)))
	var paired_held := ["hot_rivets", "slag_rounds", "light_frame", "low_rider", "load_dividend"]
	var bonds := Parts.active_pair_bonds(paired_held)
	t.eq("paired items activate consolidated pair bonds", bonds.size(), 2)

	await _fight(t)
	var run := RunState.new()
	run.run_seed_override = 202
	run.begin(null)
	run.add_curse("ember_mark", 2, "blood_shrine", 2)

	# 4. C8 BuildReadout & BuildRead unification + WordBudget >= 15 px.
	var rich_held := ["hot_rivets", "slag_rounds", "gatling_heart", "loose_trigger", "double_feed", "load_dividend", "cracked_plating", "cap_relay"]
	run.parts.assign(rich_held)
	var readout := BuildReadout.new()
	readout.show_build(rich_held, {}, [], [], {"curses": run.curse_summary()})
	var snap: Dictionary = readout.snapshot()
	t.check("BuildReadout surfaces makers, synergies, micro-mutations, pair_bonds, stories, and curses",
		not snap["makers"].is_empty() and not snap["synergies"].is_empty() and not snap["micro_mutations"].is_empty()
		and not snap["pair_bonds"].is_empty() and not snap["stories"].is_empty() and bool(snap["curses"].get("cursed", false)),
		str(snap.keys()))
	var words := readout.visible_text()
	t.check("BuildReadout shows the curse count, live damage bonus and paired parts",
		words.contains("2 curses") and words.contains("+%d%% hit damage" % roundi(run.curse_damage_bonus() * 100.0))
		and words.contains("Paired"), words)
	t.check("BuildReadout renders Part stories cleanly", words.contains(Parts.story_of("hot_rivets")), words)
	var labels := readout.find_children("*", "Label", true, false)
	var px_ok := not labels.is_empty()
	for lbl in labels:
		if lbl.get_theme_font_size("font_size") < WordBudget.CAPTION_MIN_PX:
			px_ok = false
	t.check("BuildReadout rendered labels meet WordBudget.CAPTION_MIN_PX (>= 15)", px_ok, "count=%d" % labels.size())

	var read := BuildRead.new()
	var panel_only_run := RunState.new()
	panel_only_run.panels.assign(["vent_louvre", "punch_rivet"])
	read.refresh(panel_only_run)
	t.eq("BuildRead preserves exact panel-only line count", read.lines.size(), 2)
	read.refresh(run)
	t.check("BuildRead surfaces maker sets, tricks, bonds, and curses when held",
		read.lines.any(func(l): return l.begins_with("Maker ")) and read.lines.any(func(l): return l.begins_with("Curses ")),
		str(read.lines))
	read.free()
	readout.free()

	# 5. C8 RewardView partner_wire across W52, evolutions, cross-system, and pair bonds.
	var wire_evo := RewardView.partner_wire({"part": "hot_rivets", "held": ["slag_rounds"]})
	t.check("RewardView partner_wire lights Slag Weld / pair bond", wire_evo.get("link") == "lit" and wire_evo.get("shape") != "", str(wire_evo))
	var cross_dict := Synergies.all_cross_system()
	if cross_dict.has("pendulum_tesla"):
		var wire_cross := RewardView.partner_wire({"part": "live_line", "held": ["static_burr"]})
		t.check("RewardView partner_wire detects cross-system synergy", wire_cross.get("link") == "lit", str(wire_cross))
	for key in ["slag_vent", "pack_relay"]:
		var pair := Synergies.callout(key)
		var wire := RewardView.partner_wire({"part": pair.b, "held": [pair.a]})
		t.check("the second part of %s lights up" % key, wire.get("link") == "lit", str(wire))
	var wire_live_fallback := RewardView.partner_wire({"part": "beacon_lamp", "held": ["live_line", "storm_mast", "crush_guard"]})
	t.check("RewardView partner_wire skips dormant evolution to link live partner",
		wire_live_fallback.get("link") == "lit" and wire_live_fallback.get("label") == "Pendulum Tesla"
		and wire_live_fallback.get("partner_icon") == Parts.icon_of("crush_guard"), str(wire_live_fallback))
	var wire_dormant_self := RewardView.partner_wire({"part": "storm_mast", "held": ["live_line", "storm_mast"]})
	var wire_live_self := RewardView.partner_wire({"part": "storm_mast", "held": ["focus_lens", "live_line", "storm_mast"]})
	t.check("RewardView partner_wire hides dormant evolved card and lights live evolved card",
		wire_dormant_self.get("link") == "" and wire_live_self.get("link") == "lit"
		and wire_live_self.get("label") == "Pendulum Tesla",
		"dorm=%s live=%s" % [wire_dormant_self, wire_live_self])

	# 6. C8 PickupLines canonical MakerSets slogans + caption size.
	var missing_slogans: Array = []
	for maker_id in MakerSets.SETS:
		if PickupLines.maker_slogan(String(maker_id)).is_empty():
			missing_slogans.append(maker_id)
	for legacy_id in ["fleet", "keeper", "works", "rogue", "patch"]:
		if PickupLines.maker_slogan(legacy_id).is_empty():
			missing_slogans.append(legacy_id)
	t.check("PickupLines covers all 7 MakerSets + legacy keys", missing_slogans.is_empty(), str(missing_slogans))
	t.check("PickupLines FONT >= WordBudget.CAPTION_MIN_PX", PickupLines.FONT >= WordBudget.CAPTION_MIN_PX, str(PickupLines.FONT))

	# 7. C8 BuffLedger short combat buff flashes + color/shape pairing across 60/90/120 Hz.
	var ledger := BuffLedger.new()
	ledger.post("quick_brace", {"icon": "cat_defense", "tone": Color.CYAN, "duration_s": 1.2})
	t.eq("default <3s buff stays off rail without override", ledger.active_rows().size(), 0)
	var flashes := ledger.short_flashes()
	t.eq("short <3s buff creates a diegetic flash entry", flashes.size(), 1)
	t.check("short flash carries paired shape and font_px >= 15",
		String(flashes[0].get("shape", "")) != "" and int(flashes[0].get("font_px", 0)) >= WordBudget.CAPTION_MIN_PX,
		str(flashes[0]))
	ledger.post_short_flash("short_surge", "el_arc", Palette.AMBER, 1.5, "", "Arc surge", true)
	var rail := ledger.active_rows()
	t.eq("post_short_flash pins <3s buff visibly to rail", rail.size(), 1)
	t.check("rail row pairs tone color with shape carrier", String(rail[0].get("shape", "")) == "spark", str(rail[0]))

	# NixieRail renders pinned/short_flash rows < 3.0 s visibly with color + shape pairing,
	# while unpinned < 3.0 s rows without short_flash remain rejected by NixieRail.wants_tube().
	var nr := NixieRail.new()
	root.add_child(nr)
	nr.set_rows(rail)
	t.check("NixieRail accepts pinned <3s short_flash row", NixieRail.wants_tube(rail[0]) and nr.showing(),
		"wants=%s showing=%s" % [str(NixieRail.wants_tube(rail[0])), str(nr.showing())])
	t.check("NixieRail pairs filament shape and digit on <3s short_flash",
		nr.shown_filaments() == ["chain"] and nr.shown_digits() == [2],
		"fil=%s dig=%s" % [str(nr.shown_filaments()), str(nr.shown_digits())])
	t.check("NixieRail rejects unpinned <3s row without short_flash",
		not NixieRail.wants_tube({"id": "unpinned_short", "icon": "cat_defense", "duration_s": 1.2, "left_s": 1.2}), "")
	nr.free()

	# {Panels,Attachments,Relics}.MICRO_MUTATIONS resolve cleanly through Parts.active_lenticular_mutations.
	var mixed_muts := Parts.active_lenticular_mutations(["vent_louvre", "bored_chamber", Relics.part_of("quick_fuse")])
	t.check("Parts.active_lenticular_mutations includes Panels/Attachments/Relics micro-mutations",
		mixed_muts.size() >= 3, "count=%d" % mixed_muts.size())

	var rem_by_hz: Array = []
	for hz in [60, 90, 120]:
		var b := BuffLedger.new()
		b.post_short_flash("hz_buff", "cat_mobility", Color.ORANGE, 1.0, "", "", true)
		var dt := 1.0 / float(hz)
		for _i in (hz / 2):
			b.step(dt)
		rem_by_hz.append(float(b.active_rows()[0]["left_s"]))
	t.near("60/90/120 Hz short-buff decay consistent", float(rem_by_hz[0]), float(rem_by_hz[2]), 0.01)

	Parts.reset_for_tests()
	BuffLedger.reset_for_tests()
	quit(t.verdict())


func _fight(t) -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.bot_driven = false
	game.player.source = Intent.Scripted.new()
	game.flow.launch_from_title(ClassDef.by_id("pylon_engineer"))
	for tick in 8:
		await physics_frame
	game.flow.take_start_pick(0)
	var at: Vector3 = game.player.ball_position()
	var build = game.build
	var field = build.field
	var bus = build.bus
	field.register_material("water", func(p: Vector3) -> Dictionary:
		return {"surface_y": at.y} if p.distance_to(at) < 18.0 else {})
	var reacted := []
	field.resolved.connect(func(row): reacted.append(row.element))
	var foe = game.combat.spawn_enemy("chaser", at + Vector3.RIGHT * 1.5)
	foe.max_hp = 1000.0
	foe.hp = foe.max_hp
	game.run.parts.assign(["pylon_capacitor", "cloak_flask", "tracer_round", "load_dividend", "hot_rivets", "slag_rounds"])
	game.run.add_curse("ember_mark", 2, "blood_shrine", 2)
	build.recompute(true)
	bus.clear()
	field.clear()
	var mutations := Parts.active_lenticular_mutations(game.run.parts).map(func(row): return row.id)
	var bonds := Parts.active_pair_bonds(game.run.parts).map(func(row): return row.id)
	t.check("the fitted parts include hot tracer, curse dividend and slag weld",
		"hot_trace_round" in mutations and "curse_dividend_link" in mutations and "slag_rivet_weld" in bonds)
	t.check("the curse dividend reaches live damage", build.damage_mult() > 1.0)
	game.events.cloak_broken.emit("shot")
	t.eq("one cloak break queues one extra reaction", bus.pending.size(), 2)
	bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("breaking cloak freezes one foothold", field.slab_count(), 1)
	game.events.enemy_struck.emit(foe, "ram", 25.0)
	t.eq("all the hit upgrades share one extra roll", bus.pending.size(), 2)
	bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("the hot shot melts the ice once", reacted, ["frost", "heat"])
	t.check("the steam hits the target", field.slab_count() == 0 and foe.hp < foe.max_hp)
	var flashes: Array = game.ctx.buffs.short_flashes().map(func(row): return row.id)
	t.check("both hit upgrades light up", "lenticular_load_dividend" in flashes and "lenticular_hot_rivets" in flashes)
	var damage := []
	game.events.enemy_struck.connect(func(_enemy, kind, force):
		if kind == "synergy":
			damage.append(force))
	game.run.parts.assign(["focus_lens", "focus_lens"])
	build.recompute(true)
	field.clear()
	game.events.enemy_struck.emit(foe, "ram", 25.0)
	game.run.parts.clear()
	build.recompute(true)
	bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("the original shot keeps its lens, even after an immediate refit", damage.size(), 1)
	game.events.enemy_struck.emit(foe, "ram", 25.0)
	t.eq("subsequent shots get no upgrade roll", bus.pending.size(), 1)
	bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("unfitting the lens ends the bonus hit", damage.size(), 1)
	game.run.parts.assign(["cell_weapon"])
	build.recompute(true)
	field.clear()
	reacted.clear()
	game.events.enemy_struck.emit(foe, "ram", 25.0)
	bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("one hot hit raises one steam cloud", field.steam_cloud_count(), 1)
	t.eq("the bonus damage does not set off the same reaction again", reacted, ["heat"])
	# Check the sting on dry ground first. Water conducts a separate hit.
	foe.global_position = at + Vector3.RIGHT * 21.0
	field.clear()
	game.run.parts.assign(["runner_overclock"])
	build.recompute(true)
	bus.clear()
	damage.clear()
	var live := []
	for strike in range(1, 9):
		if strike == 3:
			game.run.parts.append("light_frame")
			build.recompute(true)
		if strike == 7:
			game.events.enemy_struck.emit(foe, "fusion", 12.0)
			bus.run(build.resolve_commitment, build.loot_rng)
		var before := damage.size()
		game.events.enemy_struck.emit(foe, "runner", 25.0)
		bus.run(build.resolve_commitment, build.loot_rng)
		if damage.size() != before:
			live.append(strike)
	t.eq("Overclock counts direct hits through a refit and ignores chain damage", live, [4, 8])
	t.eq("Overclock has exactly two bonus hits", damage.size(), 2)
	for strike in 3:
		game.events.enemy_struck.emit(foe, "ram", 25.0)
	game.run.parts.clear()
	build.recompute(true)
	game.run.parts.assign(["runner_overclock"])
	build.recompute(true)
	game.events.enemy_struck.emit(foe, "ram", 25.0)
	bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("unfitting Overclock discharges it", damage.size(), 2)
	foe.global_position = at + Vector3.RIGHT * 1.5
	reacted.clear()
	for strike in 3:
		game.events.enemy_struck.emit(foe, "ram", 25.0)
	bus.run(build.resolve_commitment, build.loot_rng)
	t.eq("the fourth hit also conducts through water", reacted, ["arc"])
	t.eq("water holds one arc zone", field.zone_count(), 1)
	t.eq("wet ground does not duplicate the instant sting", damage.size(), 3)
	var before_zaps: float = foe.hp
	for pulse in 5:
		field.step(0.25)
		bus.run(build.resolve_commitment, build.loot_rng)
	t.check("the charged water hurts the enemy", foe.hp < before_zaps)
	t.eq("water pulses cannot charge their own Overclock", damage.size(), 3)
	game.run.parts.assign(["rivet_seam"])
	build.recompute(true)
	build.scrap.clear()
	game.run.hp = game.run.max_hp - 10.0
	var start_hp: float = game.run.hp
	var start_scrap: int = game.run.scrap
	var rng := RandomNumberGenerator.new()
	rng.seed = 415
	var welds := []
	for pieces in [49, 1, 101, 48, 1]:
		build.scrap.drop_line(at - Vector3.UP * 1.2, Vector3.FORWARD, 0.0, pieces, rng)
		for tick in 4:
			build.collect_pickups(at, 0.0, 1.0 / 90.0)
			bus.run(build.resolve_commitment, build.loot_rng)
		welds.append(int(game.run.hp - start_hp))
	t.eq("the hull collected all 200 scrap", game.run.scrap - start_scrap, 200)
	t.eq("Rivet Seam keeps the remainder and pays both welds from a large haul", welds, [0, 2, 6, 6, 8])
	_check_dormant_partner_wire(t, game)
	_check_panel_reactions(t, game)
	game.free()
	await process_frame


func _check_dormant_partner_wire(t, game) -> void:
	var build = game.build
	var shop = build.shop
	var run = game.run
	run.parts.clear()
	run.clear_consumables()
	build.makers.reset()
	Fabricators.reset_ingots(run)
	build.recompute(true)
	run.add_cogs(5000)
	shop.enter()

	# 1. command_grid (cap_relay + overcharge_coil) uniquely supplies anchor/pull.
	shop.shelf = [
		{"part_id": "cap_relay", "sold": false, "odds": []},
		{"part_id": "overcharge_coil", "sold": false, "odds": []},
		{"part_id": "static_burr", "sold": false, "odds": []},
	]
	var buy_cap: Dictionary = shop.buy(0)
	var buy_coil: Dictionary = shop.buy(1)
	var arc_offer := String(shop.shelf_offers()[2]["part_id"])
	var live_wire := RewardView.partner_wire({"part": arc_offer, "held": run.parts})
	t.check("live command_grid lights up Pendulum Tesla for an offered arc part",
		bool(buy_cap.get("ok", false)) and bool(buy_coil.get("ok", false))
		and "command_grid" in run.parts and Synergies.evolved_live("command_grid", run.parts)
		and live_wire.get("link") == "lit" and live_wire.get("shape") == "ring"
		and live_wire.get("label") == "Pendulum Tesla",
		"parts=%s wire=%s" % [run.parts, live_wire])

	# Scrap overcharge_coil via real shop scrapper -> command_grid dormant; unrelated offer matches live-only oracle,
	# while offering the missing ingredient legitimately lights up because buying it revives command_grid.
	var scrap_coil: Dictionary = shop.scrap_to_ingot("overcharge_coil")
	shop.shelf[1]["sold"] = false
	var coil_offer := String(shop.shelf_offers()[1]["part_id"])
	var dormant_arc := RewardView.partner_wire({"part": arc_offer, "held": run.parts})
	var oracle_arc := RewardView.partner_wire({"part": arc_offer, "held": ["cap_relay"]})
	var revive_preview := RewardView.partner_wire({"part": coil_offer, "held": run.parts})
	var revive_hex := RewardView.partner_wire({"part": coil_offer, "held": ["magnet_spool"] + Array(run.parts)})
	t.check("scrapping one ingredient hides dormant command_grid from unrelated offers while revival offer lights up",
		bool(scrap_coil.get("ok", false)) and "command_grid" in run.parts and not Synergies.evolved_live("command_grid", run.parts)
		and dormant_arc == oracle_arc and dormant_arc.get("link") != "lit"
		and revive_preview.get("link") == "lit"
		and revive_hex.get("link") == "lit" and revive_hex.get("shape") == "hex" and revive_hex.get("label") == "Command Grid",
		"parts=%s dorm=%s oracle=%s revive=%s hex=%s" % [run.parts, dormant_arc, oracle_arc, revive_preview, revive_hex])

	# Scrap the second ingredient via real shop sell -> both ingredients missing; single ingredient only hints.
	var sell_cap: Dictionary = shop.sell("cap_relay")
	shop.shelf[0]["sold"] = false
	var both_missing_arc := RewardView.partner_wire({"part": arc_offer, "held": run.parts})
	var empty_oracle_arc := RewardView.partner_wire({"part": arc_offer, "held": []})
	var both_missing_coil := RewardView.partner_wire({"part": coil_offer, "held": run.parts})
	var dormant_self := RewardView.partner_wire({"part": "command_grid", "held": run.parts})
	t.check("with a second missing ingredient, dormant command_grid stays invisible and single ingredient only hints",
		bool(sell_cap.get("ok", false)) and Array(run.parts) == ["command_grid"]
		and both_missing_arc == empty_oracle_arc and both_missing_arc.get("link") != "lit"
		and both_missing_coil.get("link") == "hint" and both_missing_coil.get("shape") == "hex" and both_missing_coil.get("label") == "Command Grid"
		and dormant_self.get("link") == "",
		"parts=%s arc=%s coil=%s self=%s" % [run.parts, both_missing_arc, both_missing_coil, dormant_self])

	# Restore only cap_relay via shop buy: still missing overcharge_coil, so command_grid stays invisible until second is bought.
	var rebuy_cap: Dictionary = shop.buy(0)
	var half_arc := RewardView.partner_wire({"part": arc_offer, "held": run.parts})
	var half_coil := RewardView.partner_wire({"part": coil_offer, "held": run.parts})
	t.check("restoring only one of two missing ingredients keeps dormant command_grid invisible until final ingredient is offered",
		bool(rebuy_cap.get("ok", false)) and not Synergies.evolved_live("command_grid", run.parts)
		and half_arc == oracle_arc and half_arc.get("link") != "lit"
		and half_coil.get("link") == "lit",
		"parts=%s arc=%s coil=%s" % [run.parts, half_arc, half_coil])

	# Buy back overcharge_coil via shop buy: revives command_grid once and restores Pendulum Tesla preview.
	var rebuy_coil: Dictionary = shop.buy(1)
	var restored_arc := RewardView.partner_wire({"part": arc_offer, "held": run.parts})
	t.check("buying back the final missing ingredient revives command_grid once and restores Pendulum Tesla preview",
		bool(rebuy_coil.get("ok", false)) and run.parts.count("command_grid") == 1 and Synergies.evolved_live("command_grid", run.parts)
		and restored_arc.get("link") == "lit" and restored_arc.get("shape") == "ring"
		and restored_arc.get("label") == "Pendulum Tesla",
		"parts=%s wire=%s" % [run.parts, restored_arc])

	# 2. bladestorm_rotor (spiral_wave + loose_trigger): cross-maker evolution exercises direct hex revival on live shop offer.
	run.parts.clear()
	build.makers.reset()
	build.recompute(true)
	shop.shelf = [
		{"part_id": "spiral_wave", "sold": false, "odds": []},
		{"part_id": "loose_trigger", "sold": false, "odds": []},
		{"part_id": "static_burr", "sold": false, "odds": []},
	]
	shop.buy(0)
	shop.buy(1)
	var scrap_trig: Dictionary = shop.scrap_to_ingot("loose_trigger")
	shop.shelf[1]["sold"] = false
	var trig_offer := String(shop.shelf_offers()[1]["part_id"])
	var bs_dormant_arc := RewardView.partner_wire({"part": arc_offer, "held": run.parts})
	var bs_oracle_arc := RewardView.partner_wire({"part": arc_offer, "held": ["spiral_wave"]})
	var bs_revive_trig := RewardView.partner_wire({"part": trig_offer, "held": run.parts})
	var rebuy_trig: Dictionary = shop.buy(1)
	var bs_restored_arc := RewardView.partner_wire({"part": arc_offer, "held": run.parts})
	t.check("dormant bladestorm_rotor hides Overclocked Circuit, lights hex revival for loose_trigger, and restores on rebuy",
		bool(scrap_trig.get("ok", false)) and not Fabricators.can_scrap("spiral_wave", run)
		and bs_dormant_arc == bs_oracle_arc and bs_dormant_arc.get("link") != "lit"
		and bs_revive_trig.get("link") == "lit" and bs_revive_trig.get("shape") == "hex" and bs_revive_trig.get("label") == "Bladestorm Rotor"
		and bool(rebuy_trig.get("ok", false)) and run.parts.count("bladestorm_rotor") == 1 and Synergies.evolved_live("bladestorm_rotor", run.parts)
		and bs_restored_arc.get("link") == "lit" and bs_restored_arc.get("label") == "Overclocked Circuit",
		"dorm=%s revive=%s rest=%s" % [bs_dormant_arc, bs_revive_trig, bs_restored_arc])

	shop.leave()


func _check_panel_reactions(t, game) -> void:
	var run = game.run
	var build = game.build
	run.class_def = ClassDef.by_id("runner_gunner").duplicate()
	run.parts.assign(["gatling_heart", "gatling_heart"])
	run.panels.clear()
	build.recompute()
	var at: Vector3 = game.player.shown_position()
	run.add_panel("vent_louvre", at, false)
	run.add_panel("vent_louvre", at, false)
	t.eq("Excess louvres convert to punch", build.panel_overflow, 2)
	var stats: Dictionary = build.panel_effective.duplicate()
	for owned in [0, 1, 2, 1, 0]:
		run.panels.assign(["vent_louvre", "vent_louvre"])
		for i in owned:
			run.panels[1 - i] = "punch_rivet"
		build.recompute()
		if owned == 1:
			t.eq("A real and a converted rivet give equal stats", build.panel_effective, stats)
		build.bus.clear()
		build.post_trigger(Triggers.Kind.ON_HIT, "ram", Triggers.DISCRETE_PROC, at)
		var rivets := 0
		for entry in build.bus.pending:
			if entry.get("part_id") == "punch_rivet":
				rivets += 1
		t.eq("Only a fitted rivet triggers once on hit with %d fitted" % owned, rivets, int(owned > 0))
	build.bus.clear()
	run.class_def.weapon_id = "sticky_charge"
	build.recompute()
	t.eq("Changing weapon gives the louvres room again", build.panel_overflow, 0)
	run.class_def.weapon_id = "rapid_laser"
	run.parts.clear()
	build.recompute()
	t.eq("Removing rate parts also releases excess louvres", build.panel_overflow, 0)
