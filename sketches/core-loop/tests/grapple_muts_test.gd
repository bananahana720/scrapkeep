extends SceneTree

# W47-GRAPPLE-MUTS-CODE: Proves all 7 single-part-swap grapple build mutations (Master Bible §3.2,
# Rules G0 & G1, TADR-008, Andrew Call #4, Reviewer #60):
#   1. Hot-Wire Arc Cutter (heat · Line · AMBER #E5A044 glow, never HAZARD)
#   2. Det-Cord Line (burst/split · Line · sequenced depth-1 deferred charges, Destructibles.tla safe)
#   3. Dragnet Siphon (salvage · Head · 5 m tether vacuum for scrap, cogs, W47-C1 cradles)
#   4. Sonic Snap-Sling (speed · Drive · pendulum apex +12 m/s Blazing burst + Air-Jump refresh)
#   5. Live-Bus Conductor (arc/chain · Head · AMBER #E5A044 bus charge from powered props, zero mint/purple/HAZARD)
#   6. Tether-Slam Clutch (pull/kinetic · Drive · Smash while tethered yanks to midpoint for 2x crush)
#   7. Wrecking Flail (mass/heft · Head · taut swing +1 effective Heft tier, once-per-piece safe)
# Plus grapple_rig.gd single-part swap binding across all 6 pilots, per-instance mesh/material
# duplication with `amber_glow`, and bone-local Blender actuator verification (`mouth`, `pawl`,
# `jaw.0`/`jaw.1`, `flail`).

const ShellBurst := preload("res://src/presentation/shell_burst.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const ChainState := preload("res://src/combat/chain.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const GrappleRig := preload("res://src/presentation/grapple_rig.gd")
const Palette := preload("res://src/core/palette.gd")
const Parts := preload("res://src/build/parts.gd")
const Items := preload("res://src/build/items.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const Synergies := preload("res://src/build/synergies.gd")
const BuildReadout := preload("res://src/ui/build_readout.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")

const DT := 1.0 / 60.0

var _t := T.new("grapple_muts_test")
var _game
var _combat
var _player
var _build
var _source := Intent.Scripted.new()


class StubPlayer extends Node3D:
	var class_def: Resource
	var kit := preload("res://src/movement/augment_kit.gd").new()
	var chain := ChainState.new()
	var pos := Vector3(0.0, 2.0, 0.0)
	var vel := Vector3.ZERO

	func setup_class(def: Resource) -> void:
		class_def = def
		kit.enabled[Augments.GRAPPLE] = true
		kit.drop_line("reset")
		chain.reset()

	func shown_position() -> Vector3:
		return pos

	func ball_position() -> Vector3:
		return pos

	func active_line_id() -> String:
		return String(class_def.line_id) if class_def != null else "line_reel"

	func grapple_rig_state() -> Dictionary:
		return {
			"class_id": String(class_def.id) if class_def != null else "",
			"line_id": active_line_id(),
			"hooked": kit.hooked,
			"on_body": kit.on_body,
			"winching": kit.winching,
			"rope": kit.rope,
			"anchor": kit.anchor,
			"anchor_body": kit.anchor_body,
			"anchor_normal": kit.anchor_normal,
			"aim": kit.aim,
			"line_state": kit.line_state,
			"shown_position": pos,
			"velocity": vel,
			"chain": chain.snapshot(),
		}


func _initialize() -> void:
	_check_tables_and_palette_contracts()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run_live.call_deferred()


func _sim(ticks: int) -> void:
	for _i in ticks:
		await physics_frame


func _check_tables_and_palette_contracts() -> void:
	var ids := Parts.grapple_mutation_ids()
	_t.eq("all 7 grapple mutations registered", ids.size(), 7)
	_t.eq("grapple_mutation_problems() is clean", Parts.grapple_mutation_problems(), [])
	_t.eq("G0 single ChainState preserved", ChainState.MAX_CHAINS_PER_PILOT, 1)

	var expected_swaps := {
		"hot_wire": "line",
		"det_cord": "line",
		"dragnet_siphon": "head",
		"sonic_snap_sling": "drive",
		"live_bus": "head",
		"tether_slam": "drive",
		"wrecking_flail": "head",
	}
	var all_glbs := true
	var swap_ok := true
	for mid in expected_swaps:
		var row := Parts.grapple_mutation(mid)
		if String(row.get("swaps", "")) != String(expected_swaps[mid]):
			swap_ok = false
		if not ResourceLoader.exists(String(row.get("glb_path", ""))):
			all_glbs = false
	_t.check("every mutation swaps exact G1 slot (Head/Line/Drive only)", swap_ok)
	_t.check("all 7 mutation GLBs exist on disk", all_glbs)

	# Cobalt item trigger and Maker Set resolution (single slot per swap; latest wins contested slot).
	var from_item := Parts.active_grapple_mutations(["sunforged_core"])
	_t.check("Cobalt item awakens hot_wire on line slot only",
		from_item.keys() == ["line"] and String(from_item["line"]["id"]) == "hot_wire", str(from_item))
	var contested := Parts.active_grapple_mutations(["sunforged_core", "warhead_slug"])
	_t.check("contested line slot resolves to strictly 1 mutation (latest pickup)",
		contested.keys() == ["line"] and String(contested["line"]["id"]) == "det_cord", str(contested))
	var multi_slot := Parts.active_grapple_mutations(["sunforged_core", "salvage_drone", "slipstream"])
	_t.check("distinct slots compose cleanly (head + line + drive)",
		multi_slot.size() == 3 and String(multi_slot["line"]["id"]) == "hot_wire"
		and String(multi_slot["head"]["id"]) == "dragnet_siphon"
		and String(multi_slot["drive"]["id"]) == "sonic_snap_sling", str(multi_slot))
	# All 7 Maker Sets map 1-to-1 to the 7 mutations.
	var maker_muts := {}
	for mk in MakerSets.SETS:
		var m := MakerSets.grapple_mutation_for_maker(mk)
		if m != "":
			maker_muts[m] = mk
	_t.eq("all 7 Maker Sets map 1-to-1 to the 7 grapple mutations", maker_muts.size(), 7)
	# 3 Spillway parts wake hot_wire via Maker Set.
	var spillway_live := MakerSets.live_grapple_mutations(["quick_spool", "cap_relay", "reserve_tank"])
	_t.check("3 Spillway Works pieces wake hot_wire via MakerSets", "hot_wire" in spillway_live, str(spillway_live))
	# 2 Moss pieces wake dragnet_siphon via Maker Set.
	var moss_live := MakerSets.live_grapple_mutations(["fast_hands", "cell_weapon"])
	_t.check("2 Moss's Spares pieces wake dragnet_siphon via MakerSets", "dragnet_siphon" in moss_live, str(moss_live))

	# Dormant evolved parts must not grant or contest grapple mutations until both ingredients are held.
	var evo_live := Parts.active_grapple_mutations(["focus_lens", "live_line", "storm_mast"])
	var evo_dormant := Parts.active_grapple_mutations(["live_line", "storm_mast"])
	var evo_both_missing := Parts.active_grapple_mutations(["storm_mast"])
	var evo_dup_dormant := Parts.active_grapple_mutations(["live_line", "storm_mast", "storm_mast"])
	var evo_contested_fallback := Parts.active_grapple_mutations(["cache_key", "live_line", "storm_mast"])
	var evo_revived_sn := Parts.active_grapple_mutations([&"storm_mast", &"focus_lens", &"live_line"])
	_t.check("dormant evolved parts stay invisible to active_grapple_mutations and restore when live",
		String((evo_live.get("head", {}) as Dictionary).get("id", "")) == "live_bus"
		and evo_dormant.is_empty() and evo_both_missing.is_empty() and evo_dup_dormant.is_empty()
		and String((evo_contested_fallback.get("head", {}) as Dictionary).get("id", "")) == "dragnet_siphon"
		and String((evo_revived_sn.get("head", {}) as Dictionary).get("id", "")) == "live_bus",
		"live=%s dorm=%s fb=%s rev=%s" % [evo_live, evo_dormant, evo_contested_fallback, evo_revived_sn])


func _check_rig_swaps_materials_and_actuators() -> void:
	# 1. Single-part swap across all 6 pilots (including Tally shell_hardware): swaps strictly 1 slot.
	var all_pilots_ok := true
	for def in ClassDef.all():
		var stub := StubPlayer.new()
		root.add_child(stub)
		stub.setup_class(def)
		stub.chain.set_mutations({"line": "hot_wire"})
		var ev := GameEvents.new()
		var rig := GrappleRig.new()
		root.add_child(rig)
		rig.setup_standalone(stub, ev)
		var p := rig.parts()
		if int(p["rig_count"]) != 1 or p["swapped_slots"] != ["line"] or String(p["active_mutations"].get("line", "")) != "hot_wire":
			all_pilots_ok = false
		rig.free()
		ev.free()
		stub.free()
	_t.check("all 6 pilots (including Tally) bind single-part swap via single ChainState", all_pilots_ok)

	# 2. `amber_glow` material slot + per-instance mesh/material duplication (never mutates PackedScene).
	var sable := _class_by_id("pylon_engineer")
	for mid in ["hot_wire", "live_bus"]:
		var stub_a := StubPlayer.new()
		var stub_b := StubPlayer.new()
		root.add_child(stub_a)
		root.add_child(stub_b)
		stub_a.setup_class(sable)
		stub_b.setup_class(sable)
		var ev_a := GameEvents.new()
		var ev_b := GameEvents.new()
		var rig_a := GrappleRig.new()
		var rig_b := GrappleRig.new()
		root.add_child(rig_a)
		root.add_child(rig_b)
		rig_a.setup_standalone(stub_a, ev_a)
		rig_b.setup_standalone(stub_b, ev_b)
		rig_a.set_mutation(mid)
		rig_b.set_mutation(mid)
		var target_node: Node3D = rig_a.line_node if mid == "hot_wire" else rig_a.head_node
		var target_node_b: Node3D = rig_b.line_node if mid == "hot_wire" else rig_b.head_node
		var found_amber := false
		var vcol_ok := true
		var bad_color := false
		var mi_a: MeshInstance3D = null
		var mi_b: MeshInstance3D = null
		for child in target_node.find_children("*", "MeshInstance3D", true, false):
			mi_a = child as MeshInstance3D
			for s in mi_a.mesh.get_surface_count():
				var mat := mi_a.mesh.surface_get_material(s) as StandardMaterial3D
				if mat == null:
					continue
				if not mat.vertex_color_use_as_albedo:
					vcol_ok = false
				if String(mat.resource_name) == "amber_glow":
					found_amber = mat.emission_enabled and absf(mat.emission_energy_multiplier - 1.65) < 0.05 \
						and mat.emission.is_equal_approx(Palette.AMBER.lightened(0.20))
					if mat.emission.is_equal_approx(Palette.HAZARD) or mat.emission.is_equal_approx(Palette.ARC) \
							or mat.emission.is_equal_approx(Palette.KINDNESS):
						bad_color = true
		for child in target_node_b.find_children("*", "MeshInstance3D", true, false):
			mi_b = child as MeshInstance3D
		var isolated := mi_a != null and mi_b != null and mi_a.mesh != mi_b.mesh
		# Verify cached PackedScene mesh was NOT mutated.
		var packed := load(GrappleRig.mutation_glb_path(mid)) as PackedScene
		var raw_inst := packed.instantiate()
		var raw_mi := raw_inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var packed_untouched := raw_mi.mesh != mi_a.mesh
		raw_inst.free()
		_t.check("%s wires amber_glow (AMBER #E5A044 emit 1.65, vertex colors, zero HAZARD/ARC/KINDNESS) with per-instance mesh copy" % mid,
			found_amber and vcol_ok and not bad_color and isolated and packed_untouched,
			"amber=%s vcol=%s bad=%s iso=%s packed=%s" % [found_amber, vcol_ok, bad_color, isolated, packed_untouched])
		# Committed TADR-008 geometry uses AMBER while hooked with hot_wire/live_bus.
		var anchor := Vector3(0.0, 4.0, -10.0)
		Augments.attach(stub_a.kit, stub_a.pos, anchor, Vector3.BACK, null)
		rig_a.step(DT)
		var cmat := rig_a.committed_mesh_node.material_override as StandardMaterial3D
		_t.check("%s committed geometry uses warm AMBER (never HAZARD)" % mid,
			cmat != null and absf(cmat.albedo_color.r - Palette.AMBER.r) < 0.02 and absf(cmat.albedo_color.g - Palette.AMBER.g) < 0.02)
		rig_a.free()
		rig_b.free()
		ev_a.free()
		ev_b.free()
		stub_a.free()
		stub_b.free()

	# 3. Bone-local Blender space actuator tests for all 4 skinned mutations.
	var anchor := Vector3(0.0, 4.0, -12.0)

	# 3a. Dragnet Siphon: `mouth` rotates -42 deg about Blender +X (Godot +X).
	var ds_stub := StubPlayer.new()
	root.add_child(ds_stub)
	ds_stub.setup_class(sable)
	var ds_ev := GameEvents.new()
	var ds_rig := GrappleRig.new()
	root.add_child(ds_rig)
	ds_rig.setup_standalone(ds_stub, ds_ev)
	ds_rig.set_mutation("dragnet_siphon")
	var m_idx := ds_rig.head_skeleton.find_bone("mouth")
	var m_rest := ds_rig.head_skeleton.get_bone_global_pose(m_idx).basis
	Augments.attach(ds_stub.kit, ds_stub.pos, anchor, Vector3.BACK, null)
	ds_rig.step(DT)
	var m_rel := m_rest.inverse() * ds_rig.head_skeleton.get_bone_global_pose(m_idx).basis
	_t.check("dragnet_siphon mouth bone rotates -42 deg about Blender +X",
		m_idx >= 0 and absf(float(ds_rig.actuator_state().get("mouth_deg", 0.0)) + 42.0) < 0.05
		and absf(m_rel.x.x - 1.0) < 0.001 and absf(m_rel.y.z) > 0.5,
		"state=%s rel_x=%s rel_y=%s" % [ds_rig.actuator_state(), m_rel.x, m_rel.y])
	ds_rig.free()
	ds_ev.free()
	ds_stub.free()

	# 3b. Sonic Snap-Sling: `DriveRig` bone `pawl` lifts/clicks about Blender +X.
	var ss_stub := StubPlayer.new()
	root.add_child(ss_stub)
	ss_stub.setup_class(sable)
	var ss_ev := GameEvents.new()
	var ss_rig := GrappleRig.new()
	root.add_child(ss_rig)
	ss_rig.setup_standalone(ss_stub, ss_ev)
	ss_rig.set_mutation("sonic_snap_sling")
	var p_idx := ss_rig.drive_skeleton.find_bone("pawl") if ss_rig.drive_skeleton != null else -1
	var p_rest := ss_rig.drive_skeleton.get_bone_global_pose(p_idx).basis if p_idx >= 0 else Basis.IDENTITY
	Augments.attach(ss_stub.kit, ss_stub.pos, anchor, Vector3.BACK, null)
	ss_ev.grapple_fired.emit(anchor)
	ss_rig.step(DT)
	ss_rig.step(DT)
	var p_rel := p_rest.inverse() * ss_rig.drive_skeleton.get_bone_global_pose(p_idx).basis if p_idx >= 0 else Basis.IDENTITY
	var p_deg := float(ss_rig.actuator_state().get("pawl_deg", 0.0))
	_t.check("sonic_snap_sling DriveRig pawl bone clicks about Blender +X",
		p_idx >= 0 and p_deg > 5.0 and p_deg <= 22.1 and absf(p_rel.x.x - 1.0) < 0.001 and absf(p_rel.y.z) > 0.08,
		"p_idx=%d deg=%.2f rel_x=%s rel_y=%s" % [p_idx, p_deg, p_rel.x, p_rel.y])
	ss_rig.free()
	ss_ev.free()
	ss_stub.free()

	# 3c. Live-Bus Conductor: `jaw.0` (-22) & `jaw.1` (+22) clamp symmetrically inward about Blender +Z (Godot +Y, zero Y drift).
	var lb_stub := StubPlayer.new()
	root.add_child(lb_stub)
	lb_stub.setup_class(sable)
	var lb_ev := GameEvents.new()
	var lb_rig := GrappleRig.new()
	root.add_child(lb_rig)
	lb_rig.setup_standalone(lb_stub, lb_ev)
	lb_rig.set_mutation("live_bus")
	var j0 := lb_rig.head_skeleton.find_bone("jaw.0")
	var j1 := lb_rig.head_skeleton.find_bone("jaw.1")
	var tip_local := Vector3(0.0, 0.20, 0.0) # Blender +Y = Godot -Z
	var j0_before: Vector3 = lb_rig.head_skeleton.get_bone_global_pose(j0) * tip_local
	var j1_before: Vector3 = lb_rig.head_skeleton.get_bone_global_pose(j1) * tip_local
	Augments.attach(lb_stub.kit, lb_stub.pos, anchor, Vector3.BACK, null)
	lb_rig.step(DT)
	var j0_after: Vector3 = lb_rig.head_skeleton.get_bone_global_pose(j0) * tip_local
	var j1_after: Vector3 = lb_rig.head_skeleton.get_bone_global_pose(j1) * tip_local
	# Left jaw (j0, x < 0) moves inward (+X), right jaw (j1, x > 0) moves inward (-X), zero vertical Y drift!
	var clamped_inward := (j0_after.x > j0_before.x + 0.04) and (j1_after.x < j1_before.x - 0.04)
	var zero_y_drift := absf(j0_after.y - j0_before.y) < 0.0005 and absf(j1_after.y - j1_before.y) < 0.0005
	_t.check("live_bus jaw.0/jaw.1 clamp symmetrically inward about Blender +Z (zero vertical Y drift)",
		j0 >= 0 and j1 >= 0 and clamped_inward and zero_y_drift,
		"j0=%s->%s j1=%s->%s" % [j0_before, j0_after, j1_before, j1_after])
	lb_rig.free()
	lb_ev.free()
	lb_stub.free()

	# 3d. Wrecking Flail: `flail` bone swings about Blender +X (Godot +X).
	var wf_stub := StubPlayer.new()
	root.add_child(wf_stub)
	wf_stub.setup_class(sable)
	wf_stub.vel = Vector3(14.0, 0.0, 0.0)
	var wf_ev := GameEvents.new()
	var wf_rig := GrappleRig.new()
	root.add_child(wf_rig)
	wf_rig.setup_standalone(wf_stub, wf_ev)
	wf_rig.set_mutation("wrecking_flail")
	var f_idx := wf_rig.head_skeleton.find_bone("flail")
	var f_rest := wf_rig.head_skeleton.get_bone_global_pose(f_idx).basis
	Augments.attach(wf_stub.kit, wf_stub.pos, anchor, Vector3.BACK, null)
	wf_ev.grapple_fired.emit(anchor)
	wf_rig.step(DT)
	var f_rel := f_rest.inverse() * wf_rig.head_skeleton.get_bone_global_pose(f_idx).basis
	var f_deg := float(wf_rig.actuator_state().get("flail_deg", 0.0))
	_t.check("wrecking_flail flail bone swings about Blender +X",
		f_idx >= 0 and absf(f_deg) > 5.0 and absf(f_deg) <= 28.05 and absf(f_rel.x.x - 1.0) < 0.001 and absf(f_rel.y.z) > 0.08,
		"f_idx=%d deg=%.2f rel_x=%s rel_y=%s" % [f_idx, f_deg, f_rel.x, f_rel.y])
	wf_rig.free()
	wf_ev.free()
	wf_stub.free()


func _run_live() -> void:
	while _game.flow == null:
		await physics_frame
	_check_rig_swaps_materials_and_actuators()
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0) # Sable
	await _sim(6)
	_combat = _game.ctx.spawner
	_build = _game.ctx.build

	await _check_hot_wire_gameplay()
	await _check_det_cord_gameplay()
	await _check_dragnet_siphon_gameplay()
	await _check_sonic_snap_sling_gameplay()
	await _check_live_bus_gameplay()
	await _check_tether_slam_gameplay()
	await _check_wrecking_flail_gameplay()
	await _check_attempt_reset_hygiene()
	await _check_dormant_evolution_grapple_mutations()
	await _check_hot_wire_swing()

	Consumables._reset()
	GrappleRig._reset()
	_game.free()
	quit(_t.verdict())


func _equip_only(part_ids: Array) -> void:
	_game.ctx.run.parts.assign(part_ids)
	_build.effects.refresh(_game.ctx.run.parts)
	_combat._rebuild_patterns()


func _check_hot_wire_gameplay() -> void:
	_combat._start_attempt()
	_equip_only(["grapple_mut:hot_wire"])
	await _sim(2)
	var ball_at: Vector3 = _player.ball_position()
	var anchor := ball_at + Vector3(0.0, 0.5, -12.0)

	# Ordinary enemy on tether line.
	var chaser = _combat.spawn_enemy("chaser", ball_at + Vector3(0.2, 0.0, -5.0))
	# Boom tender with floats crossing the tether line.
	var tender = _combat.spawn_enemy("boom_tender", ball_at + Vector3(0.0, 0.0, -9.0))
	# Tier 1, Tier 2, and Tier 3 Heft Destructibles along the tether.
	var dest := Destructibles.new()
	var rows := [
		{"id": "hw_t1", "tier": 1, "at": ball_at + Vector3(0.0, 0.5, -3.0), "size": Vector3(1.5, 1.5, 1.5)},
		{"id": "hw_t2", "tier": 2, "at": ball_at + Vector3(0.0, 0.5, -7.0), "size": Vector3(1.5, 1.5, 1.5)},
		{"id": "hw_t3", "tier": 3, "at": ball_at + Vector3(0.0, 0.5, -10.5), "size": Vector3(1.5, 1.5, 1.5)},
	]
	dest.build(rows, {"root": _game.ctx.root, "events": _game.ctx.events, "combat": _combat, "no_visuals": true, "run_id": "hw", "stage": 1})
	dest.finish_build()
	var prev_dest = _game.ctx.destructibles
	_game.ctx.destructibles = dest
	await _sim(2)

	# Align boom tender heading so float 0 lies directly on the tether segment.
	tender._origin = ball_at + Vector3(2.07, 0.0, -6.0)
	tender._heading = Vector3(-1.0, 0.0, 0.0)
	var pops_before: int = tender.pops

	Augments.attach(_player.kit, ball_at, anchor, Vector3.BACK, null)
	_game.ctx.events.grapple_fired.emit(anchor)
	await _sim(3)
	_t.eq("a hot line that hangs still leaves the machine on it alone", int(_combat.last_grapple_mut.get("enemies", -1)), 0)
	_player.reset_to(ball_at, Vector3(16.0, 0.0, 0.0))
	Augments.attach(_player.kit, ball_at, anchor, Vector3.BACK, null)
	await _sim(3)
	var chaser_sliced: bool = int(_combat.last_grapple_mut.get("enemies", 0)) == 1
	var float_popped: bool = is_instance_valid(tender) and tender.pops > pops_before
	var t1_cut: bool = dest.state_of("hw_t1") == "shattered"
	var t2_cut: bool = dest.state_of("hw_t2") == "shattered"
	var t3_intact: bool = dest.state_of("hw_t3") == "intact"
	var loot_once := dest.loot()
	await _sim(3)
	var loot_twice := dest.loot()
	_t.check("1. Hot-Wire Arc Cutter slices enemy, pops boom float, cuts Tier 1-2 props (leaves Tier 3 intact, pays once)",
		chaser_sliced and float_popped and t1_cut and t2_cut and t3_intact and loot_once == loot_twice
		and _combat.last_grapple_mut.get("color", Color.BLACK).is_equal_approx(Palette.AMBER),
		"sliced=%s float=%s t1=%s t2=%s t3=%s" % [chaser_sliced, float_popped, t1_cut, t2_cut, t3_intact])

	_player.kit.drop_line("reset")
	_game.ctx.destructibles = prev_dest
	dest.teardown()
	dest.queue_free()
	for n in [chaser, tender]:
		if is_instance_valid(n):
			n.queue_free()
	await _sim(2)


# One swing past a post, at a ball's ordinary speed, with three machines side by side under the line.
func _check_hot_wire_swing() -> void:
	_combat._start_attempt()
	_equip_only(["grapple_mut:hot_wire"])
	await _sim(2)
	var ball_at: Vector3 = _player.ball_position()
	var anchor := ball_at + Vector3(0.0, 1.0, -20.0)
	var row: Array = []
	for i in 3:
		row.append(_combat.spawn_enemy("chaser", ball_at + Vector3(4.0 + 4.0 * i, 0.0, -9.0)))
	await _sim(2)
	for one: Node3D in row:
		one.hp = 500.0
	var before := row.map(func(one: Node3D) -> float: return one.hp)
	_player.reset_to(ball_at, Vector3(24.0, 0.0, 0.0))
	Augments.attach(_player.kit, ball_at, anchor, Vector3.BACK, null)
	_game.ctx.events.grapple_fired.emit(anchor)
	var cuts := 0
	var seen: Dictionary = {}
	for _i in 90:
		await _sim(1)
		if _combat.last_grapple_mut.hash() != seen.hash():
			seen = _combat.last_grapple_mut.duplicate()
			cuts += int(seen.get("enemies", 0))
	var lost := []
	for i in 3:
		lost.append(before[i] - row[i].hp if is_instance_valid(row[i]) else before[i])
	_t.check("one swing at 24 m/s cuts three machines under the line", cuts >= 3 and lost.min() >= 48.0, "cuts=%d of %s lost %s" % [cuts, before, lost])
	_player.kit.drop_line("reset")


func _check_det_cord_gameplay() -> void:
	_combat._start_attempt()
	_equip_only(["grapple_mut:det_cord"])
	await _sim(2)
	var ball_at: Vector3 = _player.ball_position()
	var anchor := ball_at + Vector3(0.0, 0.5, -14.0)

	var chaser = _combat.spawn_enemy("chaser", ball_at + Vector3(0.0, 0.0, -7.0))
	var dest := Destructibles.new()
	var rows := [{"id": "dc_t2", "tier": 2, "at": ball_at + Vector3(0.0, 0.5, -5.0), "size": Vector3(1.8, 1.8, 1.8)}]
	dest.build(rows, {"root": _game.ctx.root, "events": _game.ctx.events, "combat": _combat, "no_visuals": true, "run_id": "dc", "stage": 1})
	dest.finish_build()
	var prev_dest = _game.ctx.destructibles
	_game.ctx.destructibles = dest
	await _sim(2)

	var hp_before: float = chaser.hp
	Augments.attach(_player.kit, ball_at, anchor, Vector3.BACK, null)
	_game.ctx.events.grapple_fired.emit(anchor)
	await _sim(2)
	# Release tether -> enqueues sequenced shaped charges down tether path.
	_player.kit.drop_line("let_go")
	_game.ctx.events.grapple_released.emit()
	var queued: int = _combat.det_cord_pending()
	await _sim(30) # ~0.5 s for all sequenced nodes to detonate
	var damaged: bool = (not is_instance_valid(chaser)) or chaser.is_dead() or chaser.hp < hp_before
	var broke: bool = dest.state_of("dc_t2") == "shattered"
	var loot_once := dest.loot()
	var drained: bool = _combat.det_cord_pending() == 0
	# Second tick pass must never re-pay.
	await _sim(3)
	_t.check("2. Det-Cord Line detonates sequenced depth-1 charges on release and cracks destructibles once",
		queued >= 2 and drained and damaged and broke and dest.loot() == loot_once,
		"queued=%d drained=%s dmg=%s broke=%s" % [queued, drained, damaged, broke])

	_game.ctx.destructibles = prev_dest
	dest.teardown()
	dest.queue_free()
	if is_instance_valid(chaser):
		chaser.queue_free()
	await _sim(2)


func _check_dragnet_siphon_gameplay() -> void:
	_combat._start_attempt()
	_equip_only(["grapple_mut:dragnet_siphon"])
	_game.ctx.run.clear_consumables()
	await _sim(2)
	var ball_at: Vector3 = _player.ball_position()
	var anchor := ball_at + Vector3(0.0, 1.0, -14.0)
	var mid_spot := ball_at + Vector3(2.5, 0.0, -7.0) # 2.5 m off tether span (< 5 m radius), far from ball magnet

	var scrap_before: int = _game.ctx.run.scrap
	var cogs_before: int = _game.ctx.run.cogs
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	_build.scrap.drop(mid_spot, 3, rng)
	_build.scrap.drop_cogs(mid_spot, 2)
	var cradle = _combat.drop_consumable(Consumables.MOSS_PATCH, mid_spot + Vector3(0.0, 0.0, 1.0))
	var cradle_start: Vector3 = cradle.global_position
	await _sim(1)

	Augments.attach(_player.kit, ball_at, anchor, Vector3.BACK, null)
	_game.ctx.events.grapple_fired.emit(anchor)
	await _sim(25) # Pull along tether into ball
	var got_scrap: bool = _game.ctx.run.scrap > scrap_before
	var got_cogs: bool = _game.ctx.run.cogs > cogs_before
	var got_cons: bool = _game.ctx.run.peek_consumable() == Consumables.MOSS_PATCH \
		or (is_instance_valid(cradle) and cradle.global_position.distance_to(ball_at) < cradle_start.distance_to(ball_at) - 2.0)
	_t.check("3. Dragnet Siphon vacuums scrap, cogs, and W47-C1 pocket consumable cradle within 5 m of tether",
		got_scrap and got_cogs and got_cons and _combat.grapple_mut_count("dragnet_siphon") > 0,
		"scrap=%d->%d cogs=%d->%d belt=%s" % [scrap_before, _game.ctx.run.scrap, cogs_before, _game.ctx.run.cogs, _game.ctx.run.consumables])

	_player.kit.drop_line("reset")
	_game.ctx.run.clear_consumables()
	await _sim(2)


func _check_sonic_snap_sling_gameplay() -> void:
	_combat._start_attempt()
	_equip_only(["grapple_mut:sonic_snap_sling"])
	await _sim(2)
	# Pure apex predicate check: diving steeply is NOT apex; bottom of arc IS apex.
	_t.check("Sonic Snap-Sling rejects non-apex dive",
		not _combat.is_pendulum_apex(Vector3(0, 6, 0), Vector3(0, 14, -8), Vector3(0, -14, -8), 6.0, 0.25, false))
	_t.check("Sonic Snap-Sling accepts pendulum bottom apex",
		_combat.is_pendulum_apex(Vector3(0, 6, -8), Vector3(0, 14, -8), Vector3(0, 0.4, -12), 5.8, 0.25, true))

	var ball_at: Vector3 = _player.ball_position()
	var anchor := ball_at + Vector3(0.0, 10.0, -8.0)
	_player.state.air_actions = 0
	_player.set_velocity_now(Vector3(0.0, -0.5, -10.0), "test")
	Augments.attach(_player.kit, ball_at, anchor, Vector3.BACK, null)
	_game.ctx.events.grapple_fired.emit(anchor)
	await _sim(6) # >= 0.05 s swing time below anchor
	_player.set_velocity_now(Vector3(0.0, 0.2, -10.0), "test")
	var speed_before := Vector2(_player.state.velocity.x, _player.state.velocity.z).length()
	var blazing_floor: float = _player.tuning.f("cruise") * float(SpeedTier.MULTIPLES[SpeedTier.BLAZING])
	_player.kit.drop_line("let_go")
	_game.ctx.events.grapple_released.emit()
	await _sim(1)
	var speed_after := Vector2(_player.state.velocity.x, _player.state.velocity.z).length()
	_t.check("4. Sonic Snap-Sling apex release grants +12 m/s Blazing burst + Air-Jump refresh",
		speed_after >= speed_before + 11.5 and speed_after >= blazing_floor - 0.5 and _player.state.air_actions >= 1,
		"before=%.2f after=%.2f blazing=%.2f air=%d" % [speed_before, speed_after, blazing_floor, _player.state.air_actions])
	await _sim(2)


func _check_live_bus_gameplay() -> void:
	_combat._start_attempt()
	_equip_only(["grapple_mut:live_bus"])
	await _sim(2)
	var ball_at: Vector3 = _player.ball_position()

	# Plain wall latch must NOT charge Live-Bus.
	var plain_anchor := ball_at + Vector3(0.0, 3.0, -10.0)
	Augments.attach(_player.kit, ball_at, plain_anchor, Vector3.BACK, null)
	_game.ctx.events.grapple_fired.emit(plain_anchor)
	await _sim(2)
	var plain_charged: bool = _combat.live_bus_charged()
	_player.kit.drop_line("let_go")
	_game.ctx.events.grapple_released.emit()
	await _sim(1)

	# Powered world prop (sluice_valve_bite + WORLD_ANCHOR_GROUP) MUST charge Live-Bus in AMBER.
	var valve := StaticBody3D.new()
	valve.name = "TestSluiceValve"
	valve.add_to_group("sluice_valve_bite")
	valve.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	_game.ctx.root.add_child(valve)
	valve.global_position = ball_at + Vector3(0.0, 3.0, -8.0)
	Augments.attach(_player.kit, ball_at, valve.global_position, Vector3.BACK, valve)
	_game.ctx.events.grapple_fired.emit(valve.global_position)
	await _sim(2)
	var powered_charged: bool = _combat.live_bus_charged()
	var charge_color: Color = _combat.last_grapple_mut.get("color", Color.BLACK)

	# Next strike on an enemy deals boosted 1.65x damage, discharges amber arc to neighbor, and consumes charge.
	var e1 = _combat.spawn_enemy("chaser", ball_at + Vector3(6.0, 0.0, 0.0))
	var e2 = _combat.spawn_enemy("chaser", ball_at + Vector3(9.0, 0.0, 0.0))
	await _sim(2)
	var mult_with_charge: float = _combat._strike_mult(e1, "arc_caster", "weapon")
	var e2_hp_before: float = e2.hp
	_combat.strike(e1, "arc_caster", 10.0, "", "weapon")
	await _sim(1)
	var consumed: bool = not _combat.live_bus_charged()
	var e2_zapped: bool = (not is_instance_valid(e2)) or e2.is_dead() or e2.hp < e2_hp_before
	_t.check("5. Live-Bus Conductor charges on powered prop only (AMBER #E5A044), boosts next strike 1.65x, arcs amber, consumes once",
		not plain_charged and powered_charged and charge_color.is_equal_approx(Palette.AMBER)
		and mult_with_charge >= 1.64 and consumed and e2_zapped,
		"plain=%s charged=%s mult=%.2f consumed=%s e2_zapped=%s" % [plain_charged, powered_charged, mult_with_charge, consumed, e2_zapped])

	_player.kit.drop_line("reset")
	valve.queue_free()
	for n in [e1, e2]:
		if is_instance_valid(n):
			n.queue_free()
	await _sim(2)


func _check_tether_slam_gameplay() -> void:
	_combat._start_attempt()
	_equip_only(["grapple_mut:tether_slam"])
	await _sim(2)
	var ball_at: Vector3 = _player.ball_position()
	var enemy = _combat.spawn_enemy("chaser", ball_at + Vector3(0.0, 0.0, -12.0))
	await _sim(2)
	var dist_before: float = enemy.global_position.distance_to(ball_at)
	Augments.attach(_player.kit, ball_at, enemy.global_position, Vector3.BACK, enemy)
	_game.ctx.events.grapple_fired.emit(enemy.global_position)
	await _sim(1)
	# Commit Smash while tethered (Ctrl on body line sets LINE_SMASH).
	Augments.commit_smash(_player.kit, _player.tuning, _player.state.velocity)
	await _sim(1)
	var dist_after: float = enemy.global_position.distance_to(ball_at)
	var mult_armed: float = _combat._strike_mult(enemy, "slam", "drop_or_slam")
	var hp_before: float = enemy.hp
	_combat.strike(enemy, "slam", 15.0, "", "drop_or_slam")
	await _sim(1)
	var mult_after: float = _combat._strike_mult(enemy, "slam", "drop_or_slam")
	_t.check("6. Tether-Slam Clutch yanks target and ball to midpoint for 2x crush slam (consumes once)",
		dist_after < dist_before - 2.0 and absf(mult_armed - 2.0) < 0.05 and absf(mult_after - 1.0) < 0.05
		and ((not is_instance_valid(enemy)) or enemy.is_dead() or enemy.hp < hp_before),
		"dist=%.2f->%.2f mult=%.2f->%.2f" % [dist_before, dist_after, mult_armed, mult_after])

	_player.kit.drop_line("reset")
	if is_instance_valid(enemy):
		enemy.queue_free()
	await _sim(2)


func _check_wrecking_flail_gameplay() -> void:
	_combat._start_attempt()
	_equip_only(["grapple_mut:wrecking_flail"])
	_player.set_velocity_now(Vector3.ZERO, "test")
	await _sim(2)
	_player.set_velocity_now(Vector3.ZERO, "test")
	var ball_at: Vector3 = _player.ball_position()
	var anchor := ball_at + Vector3(0.0, 8.0, -10.0)
	# Ensure player is at Heft Class I.
	var hc: int = _game.ctx.run.heft_class()
	var dest := Destructibles.new()
	var rows := [
		{"id": "wf_t2", "tier": hc + 1, "at": ball_at + Vector3(2.4, 0.5, 0.0), "size": Vector3(1.6, 1.6, 1.6)},
		{"id": "wf_t3", "tier": hc + 2, "at": ball_at + Vector3(-2.4, 0.5, 0.0), "size": Vector3(1.6, 1.6, 1.6)},
	]
	dest.build(rows, {"root": _game.ctx.root, "events": _game.ctx.events, "combat": _combat, "no_visuals": true, "run_id": "wf", "stage": 1})
	dest.finish_build()
	var prev_dest = _game.ctx.destructibles
	_game.ctx.destructibles = dest
	var brute = _combat.spawn_enemy("plated_brute", ball_at + Vector3(1.2, 0.0, 1.8))
	@warning_ignore("unsafe_method_access")
	var driller: Variant = _combat.spawn_enemy("drill_crew", ball_at + Vector3(1.2, 0.0, -2.2))
	await _sim(2)
	# As a leader stands in the park: larger than its file.
	brute.scale = Vector3.ONE * 1.35
	var plates_before: int = brute.plates
	var wore := [_wears_armour(brute), _wears_armour(driller)]
	var flung_before := _flung()
	ball_at = _player.ball_position()
	anchor = ball_at + Vector3(0.0, 8.0, -10.0)
	_player.set_velocity_now(Vector3(16.0, 0.0, 0.0), "test")
	Augments.attach(_player.kit, ball_at, anchor, Vector3.BACK, null)
	_game.ctx.events.grapple_fired.emit(anchor)
	await _sim(3)
	var t_plus1_broke: bool = dest.state_of("wf_t2") == "shattered"
	var t_plus2_intact: bool = dest.state_of("wf_t3") == "intact"
	var loot_once := dest.loot()
	var plate_stripped: bool = is_instance_valid(brute) and brute.plates < plates_before
	@warning_ignore("return_value_discarded")
	_t.eq("7. before the swing both machines wear their armour", wore, [true, true])
	@warning_ignore("return_value_discarded")
	_t.check("7. the brute's armour flies off when the flail takes it", brute.plates == 0 and not _wears_armour(brute) and _flung() > flung_before,
		"plates %d, still drawn %s, pieces in the air %d" % [brute.plates, _wears_armour(brute), _flung() - flung_before])
	@warning_ignore("return_value_discarded")
	_t.near("7. it flies off as big as it was worn", _flung_size(), 1.35, 0.01)
	@warning_ignore("return_value_discarded")
	_t.check("7. the drill crew's shield comes off when the flail takes it", driller.plates == 0 and not _wears_armour(driller),
		"plates %d, still drawn %s" % [driller.plates, _wears_armour(driller)])
	await _sim(3)
	_t.check("7. Wrecking Flail adds strictly +1 effective Heft tier on taut swing (breaks Tier+1 once, spares Tier+2, strips armor)",
		t_plus1_broke and t_plus2_intact and dest.loot() == loot_once and plate_stripped,
		"hc=%d t+1=%s t+2=%s plates=%d->%d" % [hc, t_plus1_broke, t_plus2_intact, plates_before, brute.plates if is_instance_valid(brute) else -1])

	_player.kit.drop_line("reset")
	_game.ctx.destructibles = prev_dest
	dest.teardown()
	dest.queue_free()
	if is_instance_valid(brute):
		brute.queue_free()
	if is_instance_valid(driller):
		@warning_ignore("unsafe_method_access")
		driller.queue_free()
	await _sim(2)


# What the player sees of it.
func _wears_armour(enemy: Node3D) -> bool:
	@warning_ignore("unsafe_property_access")
	if enemy.kind == "plated_brute":
		return (enemy.find_child("BrutePlates", true, false) as MeshInstance3D).is_visible_in_tree()
	@warning_ignore("unsafe_property_access")
	if enemy.machine != null:
		@warning_ignore("unsafe_method_access", "unsafe_property_access")
		return enemy.machine.parts().any(func(part: Variant) -> Variant: return part.name == "Part_Shield")
	return (enemy.find_child("DrillPlate", true, false) as MeshInstance3D).is_visible_in_tree()


func _flung() -> int:
	return root.find_children("FlungBrutePlate*", "Node3D", true, false).size()


func _flung_size() -> float:
	for holder in root.find_children("FlungBrutePlate*", "Node3D", true, false):
		for view: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
			if view.mesh != null and view.is_visible_in_tree() and not view is ShellBurst:
				return view.global_basis.get_scale().x
	return 0.0


func _check_attempt_reset_hygiene() -> void:
	# Queue pending det_cord charges and live_bus charge, then cross attempt boundary -> all must clear!
	_equip_only(["grapple_mut:det_cord", "grapple_mut:live_bus"])
	var ball_at: Vector3 = _player.ball_position()
	_combat._enqueue_det_cord(ball_at, ball_at + Vector3(0.0, 0.0, -15.0))
	_combat._live_bus_charges = 1
	_combat._live_bus_charged_until = _combat._clock + 8.0
	var had_pending: bool = _combat.det_cord_pending() > 0 and _combat.live_bus_charged()
	_combat._start_attempt()
	await _sim(2)
	_t.check("attempt boundary clears pending det_cord queue and live_bus charge (DeferredEffects.tla)",
		had_pending and _combat.det_cord_pending() == 0 and not _combat.live_bus_charged())


func _check_dormant_evolution_grapple_mutations() -> void:
	var run = _game.ctx.run
	run.parts.clear()
	run.clear_consumables()
	_build.makers.reset()
	Fabricators.reset_ingots(run)
	_build.recompute(true)

	# Normal evolution path: focus_lens + live_line -> storm_mast -> live_bus (head).
	run.add_part("focus_lens", "gate")
	run.add_part("live_line", "gate")
	var live_slots: Dictionary = _combat.active_grapple_mutations()
	var live_readout: Array = BuildReadout.describe(run.parts).get("grapple_mutations", [])
	_t.check("live storm_mast activates live_bus across effects, combat, chain, and readout",
		"storm_mast" in run.parts
		and String((live_slots.get("head", {}) as Dictionary).get("id", "")) == "live_bus"
		and _combat.has_grapple_mutation("live_bus")
		and _build.effects.has_grapple_mutation("live_bus")
		and String(_player.chain.active_mutations().get("head", "")) == "live_bus"
		and live_readout.any(func(gm): return String(gm.get("id", "")) == "live_bus"),
		"parts=%s slots=%s chain=%s" % [run.parts, live_slots, _player.chain.active_mutations()])

	# Normal scrap of first ingredient puts storm_mast dormant and removes live_bus everywhere.
	var scrap1 := Fabricators.scrap_part(run, "focus_lens", _build)
	var dorm1_slots: Dictionary = _combat.active_grapple_mutations()
	var dorm1_readout: Array = BuildReadout.describe(run.parts).get("grapple_mutations", [])
	var ball_at: Vector3 = _player.ball_position()
	var valve := StaticBody3D.new()
	valve.name = "DormantTestSluiceValve"
	valve.add_to_group("sluice_valve_bite")
	valve.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	_game.ctx.root.add_child(valve)
	valve.global_position = ball_at + Vector3(0.0, 3.0, -8.0)
	Augments.attach(_player.kit, ball_at, valve.global_position, Vector3.BACK, valve)
	_game.ctx.events.grapple_fired.emit(valve.global_position)
	await _sim(2)
	var dorm1_charged: bool = _combat.live_bus_charged()
	_player.kit.drop_line("let_go")
	_game.ctx.events.grapple_released.emit()
	await _sim(1)
	_t.check("scrapping focus_lens puts storm_mast dormant and drops live_bus on all live paths",
		bool(scrap1.get("ok", false)) and "storm_mast" in run.parts
		and Parts.active_grapple_mutations(run.parts).is_empty()
		and not _build.effects.has_grapple_mutation("live_bus")
		and dorm1_slots.is_empty() and not _combat.has_grapple_mutation("live_bus")
		and _player.chain.active_mutations().is_empty()
		and dorm1_readout.is_empty() and not dorm1_charged,
		"parts=%s slots=%s chain=%s charged=%s" % [run.parts, dorm1_slots, _player.chain.active_mutations(), dorm1_charged])

	# Scrap second ingredient too, then restore only the first: stays dormant while second is missing.
	var scrap2 := Fabricators.scrap_part(run, "live_line", _build)
	var dorm2_slots: Dictionary = _combat.active_grapple_mutations()
	run.add_part("focus_lens", "shop")
	var partial_slots: Dictionary = _combat.active_grapple_mutations()
	_t.check("second missing ingredient keeps storm_mast dormant through single-ingredient restoration",
		bool(scrap2.get("ok", false)) and dorm2_slots.is_empty()
		and Array(run.parts) == ["storm_mast", "focus_lens"]
		and partial_slots.is_empty() and not _build.effects.has_grapple_mutation("live_bus")
		and _player.chain.active_mutations().is_empty(),
		"parts=%s dorm2=%s partial=%s" % [run.parts, dorm2_slots, partial_slots])

	# Restore the second missing ingredient: revives storm_mast once and restores live_bus charging.
	run.add_part("live_line", "shop")
	var restored_slots: Dictionary = _combat.active_grapple_mutations()
	ball_at = _player.ball_position()
	valve.global_position = ball_at + Vector3(0.0, 3.0, -8.0)
	Augments.attach(_player.kit, ball_at, valve.global_position, Vector3.BACK, valve)
	_game.ctx.events.grapple_fired.emit(valve.global_position)
	await _sim(2)
	var restored_charged: bool = _combat.live_bus_charged()
	_player.kit.drop_line("reset")
	valve.queue_free()
	await _sim(2)
	_t.check("restoring both missing ingredients revives storm_mast once and restores live_bus",
		run.parts.count("storm_mast") == 1
		and String((restored_slots.get("head", {}) as Dictionary).get("id", "")) == "live_bus"
		and _build.effects.has_grapple_mutation("live_bus")
		and String(_player.chain.active_mutations().get("head", "")) == "live_bus"
		and restored_charged,
		"parts=%s slots=%s charged=%s" % [run.parts, restored_slots, restored_charged])

	# Contested slot via normal shop sell falls back to live cache_key and restores on reacquire.
	run.parts.clear()
	_build.makers.reset()
	_build.recompute(true)
	run.add_part("cache_key", "gate")
	run.add_part("focus_lens", "gate")
	run.add_part("live_line", "gate")
	var contested_before: String = String((_combat.active_grapple_mutations().get("head", {}) as Dictionary).get("id", ""))
	_build.shop.enter()
	var sold: Dictionary = _build.shop.sell("focus_lens")
	var contested_fallback: String = String((_combat.active_grapple_mutations().get("head", {}) as Dictionary).get("id", ""))
	var chain_fallback: String = String(_player.chain.active_mutations().get("head", ""))
	run.add_part("focus_lens", "shop")
	var contested_restored: String = String((_combat.active_grapple_mutations().get("head", {}) as Dictionary).get("id", ""))
	_build.shop.leave()
	_t.check("shop sell puts storm_mast dormant, falls back to cache_key dragnet_siphon, and restores on reacquire",
		bool(sold.get("ok", false)) and contested_before == "live_bus"
		and contested_fallback == "dragnet_siphon" and chain_fallback == "dragnet_siphon"
		and contested_restored == "live_bus",
		"before=%s fallback=%s chain=%s restored=%s" % [contested_before, contested_fallback, chain_fallback, contested_restored])

	# Sweep every reachable scrappable ingredient across all 7 grapple-mutating evolutions.
	var checked := 0
	var bad: Array = []
	var all_evos := Synergies.all_evolutions_w52()
	for raw_evo in all_evos:
		var evo := String(raw_evo)
		var mid := Parts.grapple_mutation_id_of(evo)
		if mid == "":
			continue
		var slot := String(Parts.grapple_mutation(mid).get("swaps", ""))
		var pair: Array = all_evos[evo]
		run.parts.clear()
		_build.makers.reset()
		Fabricators.reset_ingots(run)
		_build.recompute(true)
		run.add_part(String(pair[0]), "gate")
		run.add_part(String(pair[1]), "gate")
		# What a hunted pair grows into comes with the next park.
		_build.grant_evolutions(true)
		if String((_combat.active_grapple_mutations().get(slot, {}) as Dictionary).get("id", "")) != mid:
			bad.append([evo, "not_live", _combat.active_grapple_mutations()])
			continue
		for raw_ing in pair:
			var ing := String(raw_ing)
			if not Fabricators.can_scrap(ing, run):
				continue
			checked += 1
			var res := Fabricators.scrap_part(run, ing, _build)
			var after_scrap: Dictionary = _combat.active_grapple_mutations()
			if not bool(res.get("ok", false)) or not (evo in run.parts) or not after_scrap.is_empty() \
					or _build.effects.has_grapple_mutation(mid) or not _player.chain.active_mutations().is_empty():
				bad.append([evo, ing, "dormant_leak", after_scrap])
			run.add_part(ing, "shop")
			var after_restore: Dictionary = _combat.active_grapple_mutations()
			if run.parts.count(evo) != 1 or String((after_restore.get(slot, {}) as Dictionary).get("id", "")) != mid \
					or String(_player.chain.active_mutations().get(slot, "")) != mid:
				bad.append([evo, ing, "restore_miss", after_restore])
	_t.check("all 7 grapple-mutating evolutions drop mutations across all 12 reachable scrap paths and restore cleanly",
		checked == 12 and bad.is_empty(), "checked=%d bad=%s" % [checked, bad.slice(0, 4)])


static func _class_by_id(id: String) -> Resource:
	for def in ClassDef.all():
		if String(def.id) == id:
			return def
	return ClassDef.all()[0]
