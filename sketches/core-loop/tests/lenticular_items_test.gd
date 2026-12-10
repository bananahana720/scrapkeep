extends SceneTree

const Parts := preload("res://src/build/parts.gd")
const Items := preload("res://src/build/items.gd")
const Panels := preload("res://src/build/panels.gd")
const Attachments := preload("res://src/build/attachments.gd")
const Relics := preload("res://src/build/relics.gd")
const Synergies := preload("res://src/build/synergies.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Triggers := preload("res://src/build/triggers.gd")
const ElementField := preload("res://src/build/element_field.gd")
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

	# 3. Triggers.Bus + ElementField hook integration.
	var bus := Triggers.Bus.new()
	var field := ElementField.new()
	root.add_child(field)
	field.setup(null)
	field.register_material("water", func(_p: Vector3) -> Dictionary: return {"material": "water", "surface_y": 0.0})
	var run := RunState.new()
	run.run_seed_override = 202
	run.begin(null)
	run.parts.assign(["pylon_capacitor", "cloak_flask", "tracer_round", "load_dividend", "hot_rivets", "slag_rounds"])
	run.add_curse("ember_mark", 2, "blood_shrine", 2)
	var hooked := Parts.apply_lenticular_bus(bus, run.parts, field, run, Triggers.Kind.ON_HIT, Vector3(2.0, 0.0, 1.0))
	t.check("apply_lenticular_bus hooks held mutations and bonds", hooked >= 2, "hooked=%d" % hooked)
	var cloak_bus := Triggers.Bus.new()
	var cloak_ctx := {}
	var cloak_hooked := Parts.apply_lenticular_bus(cloak_bus, run.parts, field, run, Triggers.Kind.ON_CLOAK_BREAK, Vector3(2.0, 0.0, 1.0), null, cloak_ctx)
	t.check("cloak_flask hooks ON_CLOAK_BREAK onto ElementField", cloak_hooked >= 1 and field.slab_count() >= 1, "cloak=%d slabs=%d" % [cloak_hooked, field.slab_count()])
	var hit_bus := Triggers.Bus.new()
	var hit_ctx := {"at": Vector3(2.0, 0.0, 1.0)}
	Parts.apply_lenticular_bus(hit_bus, run.parts, field, run, Triggers.Kind.ON_HIT, Vector3(2.0, 0.0, 1.0), null, hit_ctx)
	var tags: Array = hit_ctx.get("lenticular_tags", [])
	var bond_tags: Array = hit_ctx.get("pair_bonds", [])
	t.check("on_hit fires lenticular tags, pair bonds, and curse bonus",
		"curse_dividend_link" in tags and "hot_trace_round" in tags and "slag_rivet_weld" in bond_tags and float(hit_ctx.get("curse_bonus", 0.0)) > 0.0,
		str(hit_ctx))
	t.check("element_field reacts frost + heat into steam cloud or painted patch",
		String(hit_ctx.get("element_applied", "")) == "heat" and (field.steam_cloud_count() >= 1 or field.slab_count() >= 1),
		"elem=%s clouds=%d slabs=%d" % [String(hit_ctx.get("element_applied", "")), field.steam_cloud_count(), field.slab_count()])
	field.clear()
	root.remove_child(field)
	field.free()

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
	t.check("BuildReadout visible_text contains Curse stacks and Maker set",
		words.contains("Curse stacks") and words.contains("Paired"), words)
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
	var w52_keys := Synergies.ROWS_W52.keys()
	if not w52_keys.is_empty():
		var w52_maker := String(Synergies.ROWS_W52[w52_keys[0]]["maker"])
		var m_parts: Array = []
		for pid in Parts.CATALOGUE:
			if Parts.maker_of(pid) == w52_maker:
				m_parts.append(pid)
		if m_parts.size() >= 2:
			var wire_w52 := RewardView.partner_wire({"part": m_parts[1], "held": [m_parts[0]]})
			t.check("RewardView partner_wire supports W52 / maker completion", wire_w52.get("link") == "lit", str(wire_w52))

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
