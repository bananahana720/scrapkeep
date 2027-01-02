extends SceneTree


const EnvTags := preload("res://src/build/env_tags.gd")
const PartResource := preload("res://src/build/part_resource.gd")
const JuryRig := preload("res://src/build/jury_rig_synergies.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("experimental_builds_ecology_test")


func _initialize() -> void:
	_test_env_tags_schema_and_reactions()
	_test_env_tags_bounded_cascade()
	_test_tres_part_catalogue_and_weld_chainsaw_synergy()
	_test_emergent_tag_and_signal_synergies_zero_hardcode()
	_test_overclock_vent_vs_stall_rule9()
	_test_qa_regressions_linear_reentrancy_telegraph()
	_test_batch2_parts_and_cross_world_synergies()
	_test_clean_reset_and_repeatability()
	EnvTags.reset()
	PartResource.reset()
	JuryRig.reset()
	quit(_t.verdict())


func _test_env_tags_schema_and_reactions() -> void:
	_t.eq("canonical tag count is 6", EnvTags.CANONICAL_TAGS.size(), 6)
	var valid_p := EnvTags.make_payload(EnvTags.TAG_SLAG_COATED, Vector3(1, 0, 2), 4.0, "test_slag", 1.2, 5.0)
	_t.eq("valid payload passes schema check", EnvTags.validate_payload(valid_p), [])
	var bad_p := {"tag": &"unknown_tag", "origin": Vector3.ZERO}
	_t.check("invalid payload reports schema problems", EnvTags.validate_payload(bad_p).size() > 0, "missing keys caught")

	var field := EnvTags.new()
	field.apply_tag(EnvTags.make_payload(EnvTags.TAG_SLAG_COATED, Vector3.ZERO, 4.0, "slag_pool", 1.0, 5.0))
	var res_arc := field.apply_tag(EnvTags.make_payload(EnvTags.TAG_ELECTRIFIED, Vector3(1.0, 0.0, 0.0), 3.0, "arc_bolt", 1.0, 3.0))
	_t.check("slag + electrified triggers conductive_arc_chain",
		res_arc["reactions"].size() == 1 and res_arc["reactions"][0]["reaction_id"] == &"conductive_arc_chain",
		"reactions=%s" % str(res_arc["reactions"].size()))

	field.clear()
	field.apply_tag(EnvTags.make_payload(EnvTags.TAG_COOLANT_BRITTLE, Vector3(10, 0, 0), 4.0, "coolant", 1.0, 5.0))
	var res_steam := field.apply_tag(EnvTags.make_payload(EnvTags.TAG_BURNING, Vector3(11, 0, 0), 3.5, "flame", 1.0, 3.0))
	_t.check("burning + coolant_brittle triggers thermal_shatter_steam",
		res_steam["reactions"].size() == 1 and res_steam["reactions"][0]["reaction_id"] == &"thermal_shatter_steam",
		"got %s" % str(res_steam["reactions"]))
	_t.check("thermal_shatter_steam emits bounded soaked_conductive condensate",
		_tags_at(field, Vector3(10.5, 0, 0), 1.0).has(EnvTags.TAG_SOAKED_CONDUCTIVE),
		"tags=%s" % str(_tags_at(field, Vector3(10.5, 0, 0), 1.0)))

	field.clear()
	field.apply_tag(EnvTags.make_payload(EnvTags.TAG_MAGNETIC, Vector3(20, 0, 0), 4.0, "coil", 1.0, 4.0))
	var res_rail := field.apply_tag(EnvTags.make_payload(EnvTags.TAG_ELECTRIFIED, Vector3(21, 0, 0), 3.0, "spike", 1.0, 3.0))
	_t.check("magnetic + electrified triggers rail_surge with momentum boost",
		res_rail["reactions"].size() == 1 and res_rail["reactions"][0]["reaction_id"] == &"rail_surge"
			and float(res_rail["reactions"][0]["ball_boost_mps"]) > 0.0,
		"rail=%s" % str(res_rail["reactions"]))

	field.step(10.0)
	_t.eq("TTL step expires all zones cleanly", field.zones_at(Vector3.ZERO, 1000.0).size(), 0)


func _test_env_tags_bounded_cascade() -> void:
	var field := EnvTags.new()
	for i in 10:
		var pos := Vector3(float(i % 3) * 0.8, 0.0, float(i / 3) * 0.8)
		var tag: StringName = EnvTags.TAG_COOLANT_BRITTLE if i % 2 == 0 else EnvTags.TAG_SLAG_COATED
		field.apply_tag(EnvTags.make_payload(tag, pos, 5.0, "seed_%d" % i, 1.0, 8.0))
	var burn_res := field.apply_tag(EnvTags.make_payload(EnvTags.TAG_BURNING, Vector3(0.5, 0.0, 0.5), 8.0, "mega_burn", 1.5, 4.0))
	_t.check("cascade stress completes deterministically with bounded depth",
		burn_res["ok"] and int(burn_res["max_depth_reached"]) <= EnvTags.MAX_CASCADE_DEPTH,
		"depth=%d max=%d" % [int(burn_res["max_depth_reached"]), EnvTags.MAX_CASCADE_DEPTH])
	_t.check("cascade stress respects MAX_REACTIONS_PER_PASS ceiling",
		burn_res["reactions"].size() <= EnvTags.MAX_REACTIONS_PER_PASS,
		"reactions=%d cap=%d" % [burn_res["reactions"].size(), EnvTags.MAX_REACTIONS_PER_PASS])


func _test_tres_part_catalogue_and_weld_chainsaw_synergy() -> void:
	_t.eq("all 8 .tres PartResources load and validate cleanly", JuryRig.validate_catalogue(), [])
	_t.eq("catalogue loads 8 .tres parts", JuryRig.catalogue().size(), 8)

	var field := EnvTags.new()
	var rig := JuryRig.new(field)
	var emerged: Array[Dictionary] = []
	rig.synergy_emerged.connect(func(s: Dictionary) -> void: emerged.append(s))

	_t.check("equip Arc Welder Dash .tres", rig.equip_by_id(&"arc_welder_dash")["ok"])
	_t.check("equip Magnetized Sawblades .tres", rig.equip_by_id(&"magnetized_sawblades")["ok"])

	var dash_res := rig.dispatch(PartResource.TRIG_ON_DASH, {
		"origin": Vector3.ZERO,
		"dir": Vector3.FORWARD,
		"dash_length_m": 8.0,
		"ball_speed_mps": 18.0,
	})
	_t.check("Arc Welder Dash lays intact conductive slag + electrified seam",
		_tags_at(field, Vector3(0, 0, -4.0), 2.0).has(EnvTags.TAG_SLAG_COATED)
			and _tags_at(field, Vector3(0, 0, -8.0), 1.5).has(EnvTags.TAG_ELECTRIFIED),
		"mid=%s tip=%s" % [str(_tags_at(field, Vector3(0, 0, -4.0), 2.0)), str(_tags_at(field, Vector3(0, 0, -8.0), 1.5))])
	_t.check("Arc Welder Dash adds line heat", dash_res["heat"] > 0.0, "heat=%.1f" % float(dash_res["heat"]))

	var targets := [
		{"id": "pig_1", "pos": Vector3(0.5, 0, -4.0)},
		{"id": "pig_2", "pos": Vector3(2.0, 0, -4.5)},
		{"id": "pig_3", "pos": Vector3(-1.5, 0, -5.0)},
		{"id": "pig_4", "pos": Vector3(3.0, 0, -3.5)},
	]
	var fire_res := rig.dispatch(PartResource.TRIG_ON_WEAPON_FIRE, {
		"origin": Vector3.ZERO,
		"dir": Vector3.FORWARD,
		"target_pos": Vector3(0.0, 0.0, -4.0),
		"targets": targets,
		"ball_speed_mps": 16.0,
	})
	_t.check("Magnetized Sawblades chain lightning across >= 3 targets over slag seam",
		fire_res["chain_hits"].size() >= 3,
		"chain_hits=%d" % fire_res["chain_hits"].size())
	var saw_synergy := emerged.any(func(s: Dictionary) -> bool:
		var prods: Array = s["producers"]
		return prods.has(&"arc_welder_dash") and prods.has(&"magnetized_sawblades")
	)
	_t.check("Arc Welder Dash + Magnetized Sawblades synergy emerges via tags/signals",
		saw_synergy, "emerged=%s" % str(emerged))


func _test_emergent_tag_and_signal_synergies_zero_hardcode() -> void:
	var field := EnvTags.new()
	var rig := JuryRig.new(field)
	rig.equip_by_id(&"hoard_coil_ballast")
	rig.equip_by_id(&"harpoon_grounding_spike")
	rig.add_heat(35.0)
	rig.dispatch(PartResource.TRIG_ON_SCRAP_PICKUP, {"origin": Vector3(5, 0, 5), "ball_speed_mps": 15.0})
	var heat_before := rig.heat
	var snap_res := rig.dispatch(PartResource.TRIG_ON_HARPOON_SNAP, {
		"origin": Vector3(5, 0, 5),
		"anchor_pos": Vector3(6, 0, 5),
		"clean_snap": true,
		"ball_speed_mps": 18.0,
	})
	_t.check("Harpoon Grounding Spike refunds heat on clean snap", rig.heat < heat_before,
		"before=%.1f after=%.1f" % [heat_before, rig.heat])
	var rail_syn: bool = (snap_res["synergies"] as Array).any(func(s: Dictionary) -> bool:
		return s["via"] == &"rail_surge" and (s["producers"] as Array).has(&"hoard_coil_ballast")
	)
	_t.check("Hoard-Coil + Grounding Spike rail_surge synergy emerges cleanly", rail_syn, "syn=%s" % str(snap_res["synergies"]))

	field.clear()
	rig.clear()
	rig.equip_by_id(&"slag_skid_crucible")
	rig.equip_by_id(&"brine_tap_vent")
	rig.add_heat(70.0)
	rig.dispatch(PartResource.TRIG_ON_SLAM, {"origin": Vector3.ZERO, "ball_speed_mps": 16.0})
	_t.check("Slag-Skid Crucible preserves BOTH burning and slag_coated on floor",
		_tags_at(field, Vector3.ZERO, 1.0).has(EnvTags.TAG_BURNING)
			and _tags_at(field, Vector3.ZERO, 1.0).has(EnvTags.TAG_SLAG_COATED),
		"tags=%s" % str(_tags_at(field, Vector3.ZERO, 1.0)))
	_t.eq("Slag-Skid Crucible pushes rig into REDLINE", rig.heat_band(), JuryRig.BAND_REDLINE)
	var vent := rig.attempt_redline_vent(Vector3(0.5, 0.0, 0.0), 16.0, &"slam")
	_t.check("Brine-Tap redline vent triggers thermal_shatter_steam + emergent synergy",
		vent["vented"]
			and (vent["reactions"] as Array).any(func(r: Dictionary) -> bool: return r["reaction_id"] == &"thermal_shatter_steam")
			and (vent["synergies"] as Array).any(func(s: Dictionary) -> bool: return s["via"] == &"thermal_shatter_steam"),
		"reactions=%s" % str(vent["reactions"]))

	field.clear()
	rig.clear()
	rig.equip_by_id(&"requisition_leech")
	rig.equip_by_id(&"thermite_flail_spool")
	field.apply_tag(EnvTags.make_payload(EnvTags.TAG_COOLANT_BRITTLE, Vector3(2, 0, 2), 4.0, "coolant_tank:t1", 1.0, 5.0))
	field.apply_tag(EnvTags.make_payload(EnvTags.TAG_BURNING, Vector3(12, 0, 2), 3.0, "slag_drum:d1", 1.0, 5.0))
	var rup := rig.dispatch(PartResource.TRIG_ON_PROP_RUPTURE, {
		"origin": Vector3(2, 0, 2),
		"targets": [{"id": "sniper_1", "pos": Vector3(12, 0, 2)}],
	})
	_t.check("Requisition Leech siphons coolant_brittle onto burning target and wakes Thermite Flail",
		rup["chain_hits"].size() == 1
			and (rup["reactions"] as Array).any(func(r: Dictionary) -> bool: return r["reaction_id"] == &"thermal_shatter_steam")
			and (rup["synergies"] as Array).any(func(s: Dictionary) -> bool: return s["kind"] == &"signal_chain_synergy"),
		"synergies=%s" % str(rup["synergies"]))

	field.clear()
	rig.clear()
	var custom_cryo := PartResource.from_dict({
		"id": &"custom_cryo_anchor",
		"display_name": "Cryo Anchor",
		"maker": &"spillway_works",
		"slot": PartResource.Slot.WEAPON,
		"rarity": &"jury_rigged",
		"trigger": PartResource.TRIG_ON_HARPOON_SNAP,
		"emits_tags": [EnvTags.TAG_COOLANT_BRITTLE],
		"consumes_tags": [EnvTags.TAG_SLAG_COATED],
		"heat_cost": -10.0,
		"effect_id": &"custom_cryo_emit",
		"params": {"radius_m": 5.5, "ttl_s": 4.0},
		"summary": "Harpoon snaps coat the anchor in brittle coolant.",
		"trade_off": "Requires a live anchor line before venting chill.",
		"visual_tell": "Ice ring around the snapped hook.",
		"audio_tell": "Sharp frost snap on cable release.",
	})
	_t.eq("custom 9th PartResource validates", custom_cryo.validate(), [])
	rig.equip_by_id(&"slag_skid_crucible")
	rig.equip(custom_cryo)
	rig.dispatch(PartResource.TRIG_ON_SLAM, {"origin": Vector3.ZERO, "ball_speed_mps": 16.0})
	var custom_res := rig.dispatch(PartResource.TRIG_ON_HARPOON_SNAP, {"origin": Vector3.ZERO, "anchor_pos": Vector3(0.5, 0, 0)})
	var custom_syn: bool = (custom_res["synergies"] as Array).any(func(s: Dictionary) -> bool:
		return (s["producers"] as Array).has(&"custom_cryo_anchor") and (s["producers"] as Array).has(&"slag_skid_crucible")
	)
	_t.check("unlisted custom PartResource composes with existing .tres part via tags alone",
		custom_syn, "synergies=%s" % str(custom_res["synergies"]))


func _test_overclock_vent_vs_stall_rule9() -> void:
	var field := EnvTags.new()
	var rig := JuryRig.new(field)
	_t.near("COOL overclock scale is 1.0", rig.overclock_scale(), 1.0)
	rig.add_heat(55.0)
	_t.eq("55 heat is HOT band", rig.heat_band(), JuryRig.BAND_HOT)
	_t.check("HOT amplifies overclock scale > 1.2", rig.overclock_scale() > 1.2, "scale=%.2f" % rig.overclock_scale())
	rig.add_heat(35.0)
	_t.eq("90 heat is REDLINE band", rig.heat_band(), JuryRig.BAND_REDLINE)
	_t.near("REDLINE peaks overclock scale at 1.75", rig.overclock_scale(), 1.75)

	var fast_step := rig.step(0.5, 16.0)
	_t.near("fast rolling at REDLINE cooks zero hull", fast_step["cook_damage"], 0.0)
	_t.check("fast rolling cools more than stalling", fast_step["cooled"] >= 4.0, "cooled=%.2f" % float(fast_step["cooled"]))

	rig.add_heat(20.0)
	var stall_step := rig.step(1.0, 1.0)
	_t.check("stalling at REDLINE cooks hull plating", stall_step["cook_damage"] > 5.0,
		"cook=%.2f" % float(stall_step["cook_damage"]))

	var bad_vent := rig.attempt_redline_vent(Vector3.ZERO, 4.0, &"slam")
	_t.eq("slow vent at REDLINE is refused", bad_vent["vented"], false)
	var good_vent := rig.attempt_redline_vent(Vector3.ZERO, 16.0, &"slam")
	_t.eq("fast slam vent at REDLINE succeeds", good_vent["vented"], true)
	_t.check("fast vent drops heat below REDLINE", rig.heat < JuryRig.HEAT_REDLINE_AT, "heat=%.1f" % rig.heat)


func _test_qa_regressions_linear_reentrancy_telegraph() -> void:
	var field := EnvTags.new()
	var rig := JuryRig.new(field)
	rig.equip_by_id(&"slag_skid_crucible")
	rig.equip_by_id(&"brine_tap_vent")
	rig.add_heat(65.0)
	var rig_ref: WeakRef = weakref(rig)
	var reentrant_calls := [0]
	var vent_results: Array[Dictionary] = []
	rig.part_fired.connect(func(_r: Dictionary) -> void:
		var r_inst: Variant = rig_ref.get_ref()
		if r_inst == null:
			return
		reentrant_calls[0] += 1
		r_inst.dispatch(PartResource.TRIG_ON_SLAM, {"origin": Vector3.ZERO, "ball_speed_mps": 16.0})
	)
	rig.heat_band_changed.connect(func(_old: StringName, new_b: StringName) -> void:
		var r_inst: Variant = rig_ref.get_ref()
		if r_inst == null or new_b != JuryRig.BAND_REDLINE:
			return
		vent_results.append(r_inst.attempt_redline_vent(Vector3.ZERO, 16.0, &"slam"))
	)
	var disp := rig.dispatch(PartResource.TRIG_ON_SLAM, {"origin": Vector3.ZERO, "ball_speed_mps": 16.0})
	_t.check("re-entrant part_fired stays bounded and resolves slag_skid_crucible once",
		disp["fired"].size() <= 2 and reentrant_calls[0] <= 2,
		"fired=%d reentrant=%d" % [disp["fired"].size(), reentrant_calls[0]])
	_t.check("re-entrant attempt_redline_vent on heat_band_changed does not double-vent heat",
		rig.heat > 0.0 and rig.heat < JuryRig.HEAT_REDLINE_AT,
		"heat=%.1f vents=%d" % [rig.heat, vent_results.size()])


func _test_batch2_parts_and_cross_world_synergies() -> void:
	_t.eq("Batch 1 catalogue remains 8 parts for compatibility", JuryRig.catalogue().size(), 8)
	_t.eq("Batch 2 catalogue loads 6 new .tres parts", JuryRig.catalogue_batch2().size(), 6)
	_t.eq("Combined catalogue loads 14 .tres parts", JuryRig.all_catalogue().size(), 14)
	_t.eq("All 14 .tres PartResources pass validation", JuryRig.validate_all_catalogues(), [])

	var rig_src := FileAccess.get_file_as_string("res://src/build/jury_rig_synergies.gd")
	var pair_re := RegEx.new()
	var hardcoded_pair_hits: Array[String] = []
	for p: PartResource in JuryRig.all_catalogue():
		var pid_s := String(p.id)
		var _ok := pair_re.compile('(part\\.id\\s*==|has_part\\(|==\\s*)&"' + pid_s + '"')
		if pair_re.search(rig_src) != null:
			hardcoded_pair_hits.append(pid_s)
	_t.eq("zero hardcoded part-ID pairwise checks in jury_rig_synergies.gd", hardcoded_pair_hits, [])

	var slot_counts := {0: 0, 1: 0, 2: 0}
	for p: PartResource in JuryRig.catalogue_batch2():
		slot_counts[int(p.slot)] = int(slot_counts[int(p.slot)]) + 1
	_t.eq("Batch 2 covers all 3 slots evenly (2 WEAPON, 2 DASH_LINE, 2 CORE_HUSK)", slot_counts, {0: 2, 1: 2, 2: 2})

	var f_trade := EnvTags.new()
	var r_trade := JuryRig.new(f_trade)
	_equip(r_trade, [&"caustic_bore_auger"])
	var stall_fire := r_trade.dispatch(PartResource.TRIG_ON_WEAPON_FIRE, {"origin": Vector3.ZERO, "dir": Vector3.FORWARD, "ball_speed_mps": 3.0})
	var fast_fire := r_trade.dispatch(PartResource.TRIG_ON_WEAPON_FIRE, {"origin": Vector3.ZERO, "dir": Vector3.FORWARD, "ball_speed_mps": 16.0})
	_t.check("caustic_bore_auger penalizes stalled fire with extra overpressure heat",
		float(stall_fire["fired"][0]["heat_delta"]) > float(fast_fire["fired"][0]["heat_delta"]) + 5.0,
		"stall=%.1f fast=%.1f" % [float(stall_fire["fired"][0]["heat_delta"]), float(fast_fire["fired"][0]["heat_delta"])])

	var f1 := EnvTags.new()
	var r1 := JuryRig.new(f1)
	var syn1: Array[Dictionary] = []
	var _cr1 := r1.synergy_emerged.connect(func(s: Dictionary) -> void: syn1.append(s))
	_equip(r1, [&"cryo_slurry_manifold", &"tremor_pile_driver", &"caustic_bore_auger"])
	var targets := [
		{"id": "t1", "pos": Vector3(1.0, 0.0, 0.0)},
		{"id": "t2", "pos": Vector3(-1.5, 0.0, 1.0)},
		{"id": "t3", "pos": Vector3(0.5, 0.0, -2.0)},
	]
	_run_trigger(r1, PartResource.TRIG_ON_PROP_RUPTURE, {"origin": Vector3.ZERO, "ball_speed_mps": 15.0})
	_run_trigger(r1, PartResource.TRIG_ON_SLAM, {"origin": Vector3.ZERO, "ball_speed_mps": 16.0})
	var auger_res: Dictionary = r1.dispatch(PartResource.TRIG_ON_WEAPON_FIRE, {
		"origin": Vector3(0.0, 0.0, 4.0), "dir": Vector3.FORWARD, "target_pos": Vector3.ZERO,
		"targets": targets, "ball_speed_mps": 16.0,
	})
	var has_dig_syn := syn1.any(func(s: Dictionary) -> bool:
		var prods: Array = s["producers"]
		return prods.has(&"cryo_slurry_manifold") and prods.has(&"tremor_pile_driver")
	)
	_t.check("Synergy 1 (Dig Corrosive-Cryo Bore Cascade) emerges via tags without pairwise checks",
		has_dig_syn and _rows(auger_res, "chain_hits").size() >= 2,
		"synergies=%d auger_hits=%d" % [syn1.size(), _rows(auger_res, "chain_hits").size()])

	var f2 := EnvTags.new()
	var r2 := JuryRig.new(f2)
	var syn2: Array[Dictionary] = []
	var _cr2 := r2.synergy_emerged.connect(func(s: Dictionary) -> void: syn2.append(s))
	_equip(r2, [&"gale_shear_slipstream", &"choir_arc_lance", &"overclock_capacitor_shunt"])
	_run_trigger(r2, PartResource.TRIG_ON_DASH, {"origin": Vector3.ZERO, "dir": Vector3.FORWARD, "dash_length_m": 6.0, "ball_speed_mps": 17.0})
	var lance_res: Dictionary = r2.dispatch(PartResource.TRIG_ON_WEAPON_FIRE, {
		"origin": Vector3.ZERO, "dir": Vector3.FORWARD, "target_pos": Vector3(0.0, 0.0, -6.0),
		"targets": [
			{"id": "h1", "pos": Vector3(0.5, 0.0, -6.0)},
			{"id": "h2", "pos": Vector3(-1.0, 0.0, -5.5)},
			{"id": "h3", "pos": Vector3(1.5, 0.0, -6.5)},
		],
		"ball_speed_mps": 17.0,
	})
	var shunt_woke := _rows(lance_res, "fired").any(func(fp: Dictionary) -> bool: return fp["part_id"] == &"overclock_capacitor_shunt")
	var has_hd_syn := syn2.any(func(s: Dictionary) -> bool:
		var prods: Array = s["producers"]
		return prods.has(&"choir_arc_lance") and (prods.has(&"gale_shear_slipstream") or prods.has(&"overclock_capacitor_shunt"))
	)
	_t.check("Synergy 2 (Highdraft Gale-Choir Railstorm) chains dash -> lance -> reactive shunt",
		shunt_woke and has_hd_syn and _rows(lance_res, "chain_hits").size() >= 3,
		"shunt_woke=%s synergies=%d hits=%d" % [str(shunt_woke), syn2.size(), _rows(lance_res, "chain_hits").size()])

	var f3 := EnvTags.new()
	var r3 := JuryRig.new(f3)
	var syn3: Array[Dictionary] = []
	var _cr3 := r3.synergy_emerged.connect(func(s: Dictionary) -> void: syn3.append(s))
	_equip(r3, [&"slag_skid_crucible", &"caustic_bore_auger", &"overclock_capacitor_shunt"])
	_run_trigger(r3, PartResource.TRIG_ON_SLAM, {"origin": Vector3.ZERO, "ball_speed_mps": 16.0})
	var press_res: Dictionary = r3.dispatch(PartResource.TRIG_ON_WEAPON_FIRE, {
		"origin": Vector3(0.0, 0.0, 4.0), "dir": Vector3.FORWARD, "target_pos": Vector3.ZERO,
		"targets": targets, "ball_speed_mps": 16.0,
	})
	var saw_boiler_and_shunt := _rows(press_res, "reactions").any(func(rx: Dictionary) -> bool: return rx["reaction_id"] == &"boiler_cloud") \
		and _rows(press_res, "fired").any(func(fp: Dictionary) -> bool: return fp["part_id"] == &"overclock_capacitor_shunt")
	_t.check("Synergy 3 (Cross-World Quench-Discharge Press) mixes Batch 1 + Batch 2 seamlessly",
		saw_boiler_and_shunt and syn3.size() >= 2,
		"boiler_and_shunt=%s synergies=%d" % [str(saw_boiler_and_shunt), syn3.size()])


func _test_clean_reset_and_repeatability() -> void:
	var field := EnvTags.new()
	var rig := JuryRig.new(field)
	field.apply_tag(EnvTags.make_payload(EnvTags.TAG_SLAG_COATED, Vector3.ZERO, 3.0, "s", 1.0, 5.0))
	rig.equip_by_id(&"arc_welder_dash")
	rig.add_heat(50.0)
	rig.clear()
	field.clear()
	_t.eq("EnvTags clear leaves zero zones", field.zones_at(Vector3.ZERO, 1000.0).size(), 0)
	_t.near("JuryRig clear resets heat to 0", rig.heat, 0.0)
	_t.eq("JuryRig clear empties equipped parts", rig.equipped_parts().size(), 0)


static func _tags_at(field: EnvTags, point: Vector3, radius_m: float) -> Array:
	return field.zones_at(point, radius_m).map(func(zone: Dictionary) -> StringName: return zone["tag"])


static func _equip(rig: JuryRig, ids: Array[StringName]) -> void:
	for id in ids:
		var _worn: Dictionary = rig.equip_by_id(id)


static func _run_trigger(rig: JuryRig, trigger: StringName, what: Dictionary) -> void:
	var _out: Dictionary = rig.dispatch(trigger, what)


static func _rows(result: Dictionary, key: String) -> Array:
	return result[key]
