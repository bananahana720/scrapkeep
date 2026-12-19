extends RefCounted

const Util := preload("res://tools/alpha_gate/probe_util.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const UltimateMeter := preload("res://src/core/ultimate_meter.gd")
const Intent := preload("res://src/movement/intent.gd")
const BehavioralMutations := preload("res://tools/alpha_gate/behavioral_mutations.gd")
const BehavioralEncounters := preload("res://tools/alpha_gate/behavioral_encounters.gd")

const ABILITY_SLOTS := ["weapon", "movement", "special", "smash", "line", "ultimate"]


static func run(tree: SceneTree, plant := "") -> Dictionary:
	var game := await Util.boot_default_game(tree)
	game.bot_driven = false
	await Util.enter_play(tree, game, 0)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await Util.wait_stage_ready(tree, game, 1)

	var pilot_abilities := await _probe_pilot_abilities(tree, game)
	var actives := await _probe_actives(tree, game)
	var mutations_res := await BehavioralMutations.run(tree, game, plant)
	var encounters_res := await BehavioralEncounters.run(tree, game, plant)

	game.free()
	await tree.process_frame

	return {
		"pilot_abilities": pilot_abilities,
		"actives": actives,
		"micro_mutations": mutations_res["micro_mutations"],
		"grapple_mutations": mutations_res["grapple_mutations"],
		"pair_bonds": mutations_res["pair_bonds"],
		"contracts": encounters_res["contracts"],
		"meta_options": encounters_res["meta_options"],
		"elite_affixes": encounters_res["elite_affixes"],
		"wardens": encounters_res["wardens"],
		"bosses": encounters_res["bosses"],
		"plant": plant,
	}


static func reset_trial_arena(tree: SceneTree, game: Node, origin: Vector3, pilot_def: Resource = null, velocity := Vector3.ZERO) -> void:
	if pilot_def != null and (game.run.class_def == null or String(game.run.class_def.id) != String(pilot_def.id)):
		game.player.fit_class(pilot_def)
	game.run.parts.clear()
	game.run.panels.clear()
	if "attachments" in game.run and game.run.attachments is Dictionary:
		game.run.attachments.clear()
	game.run.scrap = 0
	game.run.cogs = 0
	game.run.hp = game.run.max_hp
	if "shield" in game.run:
		game.run.shield = 0.0
	if game.build != null and game.build.has_method("recompute"):
		game.build.recompute(true)
	if game.build != null and game.build.field != null and game.build.field.has_method("clear"):
		game.build.field.clear()
	if game.ctx.buffs != null and game.ctx.buffs.has_method("clear"):
		game.ctx.buffs.clear()
	if game.player.abilities != null and game.player.abilities.has_method("refill"):
		game.player.abilities.refill()
	game.player.state.boost_cooldown = 0.0
	game.player.state.carving = false
	if game.player.kit.hooked:
		game.player.release_grapple()
	if game.combat != null and game.combat.ultimate != null and game.combat.ultimate.meter != null:
		game.combat.ultimate.meter.value = 0.0
	game.player.reset_to(origin, velocity)
	if game.ctx.camera != null and game.ctx.camera.has_method("snap"):
		game.ctx.camera.snap(Vector3.FORWARD)
	await Util.step_physics(tree, 1)


static func spawn_dummies(tree: SceneTree, game: Node, positions: Array, kind := "chaser") -> Array:
	var out: Array = []
	for p in positions:
		var e: Node3D = game.combat.spawn_enemy(kind, p as Vector3)
		if is_instance_valid(e):
			out.append(e)
	await Util.step_physics(tree, 1)
	return out


static func clear_dummies(dummies: Array) -> void:
	for e in dummies:
		if is_instance_valid(e):
			e.queue_free()


static func capture_state(game: Node, dummies: Array) -> Dictionary:
	var p = game.player
	var run = game.run
	var field = game.build.field if game.build != null else null
	var buffs = game.ctx.buffs
	var combat = game.combat
	var cds := {}
	var charges := {}
	for slot_name in ["weapon", "movement", "special", "smash", "line"]:
		if p.abilities != null:
			cds[slot_name] = Util.round_f(float(p.abilities.cooldown_of(slot_name)))
			var sl = p.abilities.slot(slot_name)
			charges[slot_name] = int(sl.charges) if sl != null else 0
	var enemy_rows: Array = []
	for e in dummies:
		if not is_instance_valid(e):
			enemy_rows.append({"alive": false, "hp": 0.0, "pos": Vector3.ZERO, "vel": Vector3.ZERO, "posture": 0.0, "staggered": false})
			continue
		var hp := float(e.get("hp")) if "hp" in e else (float(e.health) if "health" in e else 0.0)
		var vel := Vector3.ZERO
		if "velocity" in e and e.velocity is Vector3:
			vel = e.velocity
		elif e is RigidBody3D:
			vel = (e as RigidBody3D).linear_velocity
		var posture := float(e.posture()) if e.has_method("posture") else 0.0
		var staggered := bool(e.staggered()) if e.has_method("staggered") else false
		enemy_rows.append({
			"alive": not (bool(e.get("dead")) if "dead" in e else false) and hp > 0.0,
			"hp": hp,
			"pos": e.global_position,
			"vel": vel,
			"posture": posture,
			"staggered": staggered,
		})
	var flash_ids: Array = []
	if buffs != null and buffs.has_method("short_flashes"):
		for f in buffs.short_flashes():
			if f is Dictionary:
				flash_ids.append(String(f.get("id", "")))
	var active_bolts := 0
	if combat != null and "bolts" in combat and combat.bolts is Array:
		active_bolts = (combat.bolts as Array).size()
	var ult_val := 0.0
	var ult_active := false
	if combat != null and combat.ultimate != null:
		if combat.ultimate.meter != null:
			ult_val = float(combat.ultimate.meter.value)
		if combat.ultimate.has_method("active"):
			ult_active = bool(combat.ultimate.active())
	return {
		"player_pos": p.shown_position(),
		"player_vel": p.state.velocity,
		"player_hp": float(run.hp),
		"player_shield": float(run.get("shield")) if "shield" in run else 0.0,
		"player_scrap": int(run.scrap),
		"player_cogs": int(run.cogs),
		"player_heft": float(run.heft()) if run.has_method("heft") else 0.0,
		"player_boost_cd": float(p.state.boost_cooldown),
		"player_hooked": bool(p.kit.hooked),
		"ability_cds": cds,
		"ability_charges": charges,
		"ult_val": ult_val,
		"ult_active": ult_active,
		"active_fires": int(combat.actives.fires) if combat != null and combat.actives != null else 0,
		"active_charges": int(combat.actives.charges) if combat != null and combat.actives != null else 0,
		"field_slabs": int(field.slab_count()) if field != null and field.has_method("slab_count") else 0,
		"field_zones": int(field.zone_count()) if field != null and field.has_method("zone_count") else 0,
		"field_steam": int(field.steam_cloud_count()) if field != null and field.has_method("steam_cloud_count") else 0,
		"combat_children": combat.get_child_count() if combat != null else 0,
		"root_children": game.ctx.root.get_child_count() if game.ctx.root != null else 0,
		"active_bolts": active_bolts,
		"enemies": enemy_rows,
		"flash_ids": flash_ids,
	}


static func classify_diff(ctrl: Dictionary, trt: Dictionary, extra_phys := {}, extra_ui := {}, allow_cd_only := false) -> Dictionary:
	var phys := {}
	var enemy_hp_d := 0.0
	var enemy_pos_d := 0.0
	var enemy_vel_d := 0.0
	var enemy_posture_d := 0.0
	var enemy_kill_d := 0
	var ce_list: Array = ctrl["enemies"]
	var te_list: Array = trt["enemies"]
	for i in mini(ce_list.size(), te_list.size()):
		var ce: Dictionary = ce_list[i]
		var te: Dictionary = te_list[i]
		enemy_hp_d += absf(float(ce["hp"]) - float(te["hp"]))
		if bool(ce["alive"]) != bool(te["alive"]):
			enemy_kill_d += 1
		enemy_pos_d = maxf(enemy_pos_d, (ce["pos"] as Vector3).distance_to(te["pos"] as Vector3))
		enemy_vel_d = maxf(enemy_vel_d, (ce["vel"] as Vector3).distance_to(te["vel"] as Vector3))
		enemy_posture_d += absf(float(ce["posture"]) - float(te["posture"]))
		if bool(ce["staggered"]) != bool(te["staggered"]):
			enemy_posture_d += 1.0
	if enemy_hp_d > 0.05:
		phys["enemy_hp_delta"] = Util.round_f(enemy_hp_d)
	if enemy_kill_d > 0:
		phys["enemy_kill_delta"] = enemy_kill_d
	if enemy_pos_d > 0.08:
		phys["enemy_pos_delta"] = Util.round_f(enemy_pos_d)
	if enemy_vel_d > 0.35:
		phys["enemy_vel_delta"] = Util.round_f(enemy_vel_d)
	if enemy_posture_d > 0.05:
		phys["enemy_posture_delta"] = Util.round_f(enemy_posture_d)

	var p_pos_d := (ctrl["player_pos"] as Vector3).distance_to(trt["player_pos"] as Vector3)
	var p_vel_d := (ctrl["player_vel"] as Vector3).distance_to(trt["player_vel"] as Vector3)
	if p_pos_d > 0.12:
		phys["player_pos_delta"] = Util.round_f(p_pos_d)
	if p_vel_d > 0.35:
		phys["player_vel_delta"] = Util.round_f(p_vel_d)
	if absf(float(ctrl["player_hp"]) - float(trt["player_hp"])) > 0.05:
		phys["player_hp_delta"] = Util.round_f(float(trt["player_hp"]) - float(ctrl["player_hp"]))
	if absf(float(ctrl["player_shield"]) - float(trt["player_shield"])) > 0.05:
		phys["player_shield_delta"] = Util.round_f(float(trt["player_shield"]) - float(ctrl["player_shield"]))
	if int(ctrl["player_scrap"]) != int(trt["player_scrap"]):
		phys["player_scrap_delta"] = int(trt["player_scrap"]) - int(ctrl["player_scrap"])
	if int(ctrl["player_cogs"]) != int(trt["player_cogs"]):
		phys["player_cogs_delta"] = int(trt["player_cogs"]) - int(ctrl["player_cogs"])
	if absf(float(ctrl["player_heft"]) - float(trt["player_heft"])) > 0.05:
		phys["player_heft_delta"] = Util.round_f(float(trt["player_heft"]) - float(ctrl["player_heft"]))
	if bool(ctrl["player_hooked"]) != bool(trt["player_hooked"]):
		phys["player_hooked_delta"] = bool(trt["player_hooked"])
	if bool(ctrl["ult_active"]) != bool(trt["ult_active"]):
		phys["ult_active_delta"] = bool(trt["ult_active"])

	var slab_d := int(trt["field_slabs"]) - int(ctrl["field_slabs"])
	var zone_d := int(trt["field_zones"]) - int(ctrl["field_zones"])
	var steam_d := int(trt["field_steam"]) - int(ctrl["field_steam"])
	if slab_d != 0:
		phys["field_slabs_delta"] = slab_d
	if zone_d != 0:
		phys["field_zones_delta"] = zone_d
	if steam_d != 0:
		phys["field_steam_delta"] = steam_d
	if int(trt["active_bolts"]) != int(ctrl["active_bolts"]):
		phys["bolts_delta"] = int(trt["active_bolts"]) - int(ctrl["active_bolts"])
	if int(trt["combat_children"]) != int(ctrl["combat_children"]):
		phys["combat_nodes_delta"] = int(trt["combat_children"]) - int(ctrl["combat_children"])
	if int(trt["root_children"]) != int(ctrl["root_children"]):
		phys["world_nodes_delta"] = int(trt["root_children"]) - int(ctrl["root_children"])

	if allow_cd_only:
		if absf(float(ctrl["player_boost_cd"]) - float(trt["player_boost_cd"])) > 0.03:
			phys["boost_cd_delta"] = Util.round_f(float(trt["player_boost_cd"]) - float(ctrl["player_boost_cd"]))
		for slot_name in ctrl["ability_cds"]:
			if absf(float(ctrl["ability_cds"][slot_name]) - float(trt["ability_cds"][slot_name])) > 0.03:
				phys["cd_%s_delta" % slot_name] = Util.round_f(float(trt["ability_cds"][slot_name]) - float(ctrl["ability_cds"][slot_name]))
			if int(ctrl["ability_charges"][slot_name]) != int(trt["ability_charges"][slot_name]):
				phys["charges_%s_delta" % slot_name] = int(trt["ability_charges"][slot_name]) - int(ctrl["ability_charges"][slot_name])

	for k in extra_phys:
		phys[k] = extra_phys[k]

	var new_flashes: Array = []
	var ctrl_flashes: Array = ctrl["flash_ids"]
	for fid in trt["flash_ids"]:
		if not ctrl_flashes.has(fid):
			new_flashes.append(fid)
	var ui := {}
	if not new_flashes.is_empty():
		ui["hud_flashes"] = new_flashes
	for k in extra_ui:
		ui[k] = extra_ui[k]

	var verdict := "dead_no_delta"
	if not phys.is_empty():
		verdict = "pass"
	elif not ui.is_empty():
		verdict = "hud_flash_placebo"
	return {
		"verdict": verdict,
		"physical_deltas": phys,
		"ui_only_deltas": ui,
	}


static func _probe_pilot_abilities(tree: SceneTree, game: Node) -> Array:
	var results: Array = []
	var base: Vector3 = game.ctx.terrain.spawn_point(1)
	var ground_y := float(game.ctx.terrain.height(base.x, base.z))
	var origin := Vector3(base.x, ground_y + 1.0, base.z)
	var prev_source = game.player.source

	for pilot in ClassDef.all():
		for slot_name in ABILITY_SLOTS:
			var ability_id := ""
			if slot_name == "ultimate":
				ability_id = String(pilot.get("ultimate_id")) if "ultimate_id" in pilot else "ultimate"
			else:
				ability_id = String(pilot.get("%s_id" % slot_name))
			var row := await _run_ability_trial(tree, game, pilot, slot_name, ability_id, origin)
			results.append(row)

	game.player.source = prev_source
	return results


static func _run_ability_trial(
	tree: SceneTree,
	game: Node,
	pilot: Resource,
	slot_name: String,
	ability_id: String,
	origin: Vector3
) -> Dictionary:
	var scripted := Intent.Scripted.new()
	game.player.source = scripted

	var snapshots := {}
	var event_counts := {"ctrl": {}, "trt": {}}
	for mode in ["ctrl", "trt"]:
		var start_pos := origin + (Vector3(0.0, 6.0, 0.0) if slot_name == "smash" else Vector3.ZERO)
		var start_vel := Vector3(0.0, 0.0, -8.0) if slot_name in ["movement", "smash"] else Vector3.ZERO
		await reset_trial_arena(tree, game, start_pos, pilot, start_vel)
		if slot_name == "ultimate" and game.combat.ultimate != null and game.combat.ultimate.meter != null:
			game.combat.ultimate.meter.value = UltimateMeter.CAP

		var aim_fwd := Vector3.FORWARD
		if game.ctx.camera != null and game.ctx.camera.has_method("aim_direction"):
			var ad: Vector3 = game.ctx.camera.aim_direction()
			if ad.length_squared() > 0.01:
				aim_fwd = Vector3(ad.x, 0.0, ad.z).normalized()
		var dummy_offsets := [
			aim_fwd * 6.0,
			aim_fwd * 9.5,
			aim_fwd * 7.5 + Vector3(1.8, 0.0, 0.0),
		]
		if slot_name == "smash":
			dummy_offsets = [Vector3(0.0, -5.0, 0.0), Vector3(1.5, -5.0, -1.5)]
		var positions: Array = []
		for off in dummy_offsets:
			var p: Vector3 = origin + off
			var gy := float(game.ctx.terrain.height(p.x, p.z))
			positions.append(Vector3(p.x, gy + 1.0, p.z))
		var dummies := await spawn_dummies(tree, game, positions, "chaser")

		var tracker := {"fired": 0, "slammed": 0, "grappled": 0, "struck": 0, "ult": 0}
		var cb_strike := func(_e, _k, _f): tracker["struck"] = int(tracker["struck"]) + 1
		var cb_slam := func(_a, _s, _fl): tracker["slammed"] = int(tracker["slammed"]) + 1
		var cb_grap := func(_a): tracker["grappled"] = int(tracker["grappled"]) + 1
		var cb_dash := func(_d): tracker["fired"] = int(tracker["fired"]) + 1
		game.events.enemy_struck.connect(cb_strike)
		game.events.slammed.connect(cb_slam)
		game.events.grapple_fired.connect(cb_grap)
		game.events.dashed.connect(cb_dash)
		game.events.boosted.connect(cb_dash)

		var peak_bolts := 0
		var peak_nodes := 0
		var ticks := 20 if slot_name in ["smash", "ultimate"] else 14
		for tick in ticks:
			scripted.hold.clear()
			scripted.press.clear()
			if mode == "trt":
				match slot_name:
					"weapon":
						if tick == 0 or tick == 4 or tick == 8:
							scripted.press["fire_pressed"] = true
						if tick < 10:
							scripted.hold["fire_held"] = true
						if tick == 10:
							scripted.press["fire_released"] = true
					"movement":
						scripted.hold["move"] = Vector2(0.0, -1.0)
						if tick == 0:
							scripted.press["shift_pressed"] = true
							scripted.press["movement_pressed"] = true
							scripted.press["boost_pressed"] = true
						scripted.hold["shift_held"] = true
						scripted.hold["movement_held"] = true
					"special":
						if tick == 0:
							scripted.press["special_pressed"] = true
						if tick < 6:
							scripted.hold["special_held"] = true
						if tick == 6:
							scripted.press["special_released"] = true
					"smash":
						scripted.hold["brake_held"] = true
					"line":
						if tick == 0:
							scripted.press["line_pressed"] = true
							scripted.press["harpoon_pressed"] = true
						if tick < 8:
							scripted.hold["line_held"] = true
							scripted.hold["harpoon_held"] = true
						if tick == 8:
							scripted.press["line_released"] = true
							scripted.press["harpoon_released"] = true
					"ultimate":
						if tick == 0:
							scripted.press["ultimate_pressed"] = true
			await Util.step_physics(tree, 1)
			if game.combat != null and "bolts" in game.combat and game.combat.bolts is Array:
				peak_bolts = maxi(peak_bolts, (game.combat.bolts as Array).size())
			peak_nodes = maxi(peak_nodes, game.ctx.root.get_child_count())
			if slot_name == "ultimate" and game.combat.ultimate != null and game.combat.ultimate.has_method("active") and game.combat.ultimate.active():
				tracker["ult"] = int(tracker["ult"]) + 1

		game.events.enemy_struck.disconnect(cb_strike)
		game.events.slammed.disconnect(cb_slam)
		game.events.grapple_fired.disconnect(cb_grap)
		game.events.dashed.disconnect(cb_dash)
		game.events.boosted.disconnect(cb_dash)

		var snap := capture_state(game, dummies)
		snap["peak_bolts"] = peak_bolts
		snap["peak_nodes"] = peak_nodes
		snapshots[mode] = snap
		event_counts[mode] = tracker
		clear_dummies(dummies)
		await Util.step_physics(tree, 1)

	var extra_phys := {}
	if int(snapshots["trt"]["peak_bolts"]) > int(snapshots["ctrl"]["peak_bolts"]):
		extra_phys["peak_bolts_delta"] = int(snapshots["trt"]["peak_bolts"]) - int(snapshots["ctrl"]["peak_bolts"])
	if int(snapshots["trt"]["peak_nodes"]) > int(snapshots["ctrl"]["peak_nodes"]):
		extra_phys["peak_nodes_delta"] = int(snapshots["trt"]["peak_nodes"]) - int(snapshots["ctrl"]["peak_nodes"])
	for k in ["fired", "slammed", "grappled", "struck", "ult"]:
		var d := int(event_counts["trt"][k]) - int(event_counts["ctrl"][k])
		if d > 0:
			extra_phys["event_%s_delta" % k] = d

	var verdict := classify_diff(snapshots["ctrl"], snapshots["trt"], extra_phys, {}, false)
	return {
		"pilot": pilot.id,
		"slot": slot_name,
		"ability_id": ability_id,
		"verdict": verdict["verdict"],
		"physical_deltas": verdict["physical_deltas"],
		"ui_only_deltas": verdict["ui_only_deltas"],
	}


static func _probe_actives(tree: SceneTree, game: Node) -> Array:
	var results: Array = []
	var base: Vector3 = game.ctx.terrain.spawn_point(1)
	var gy := float(game.ctx.terrain.height(base.x, base.z))
	var origin := Vector3(base.x, gy + 1.0, base.z)
	var pilot: Resource = ClassDef.all()[0]
	var rack = game.combat.actives
	if rack == null:
		return results

	var ids := ActiveDefs.ROWS.keys()
	ids.sort()
	for aid in ids:
		var snaps := {}
		var fired_counts := {"ctrl": 0, "trt": 0}
		var field_events := {"ctrl": 0, "trt": 0}
		for mode in ["ctrl", "trt"]:
			await reset_trial_arena(tree, game, origin, pilot, Vector3(0.0, 0.0, -6.0))
			game.run.hp = maxf(10.0, game.run.max_hp - 25.0)
			var dpos := [
				Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 6.0)) + 1.0, origin.z - 6.0),
				Vector3(origin.x + 2.5, float(game.ctx.terrain.height(origin.x + 2.5, origin.z - 9.0)) + 1.0, origin.z - 9.0),
			]
			var dummies := await spawn_dummies(tree, game, dpos, "chaser")
			var count_box := {"fired": 0, "field": 0}
			var cb_act := func(_id, _at, cnt): count_box["fired"] = int(count_box["fired"]) + maxi(1, int(cnt))
			var cb_field := func(_res): count_box["field"] = int(count_box["field"]) + 1
			game.events.active_fired.connect(cb_act)
			if game.build != null and game.build.field != null:
				game.build.field.resolved.connect(cb_field)

			rack.rack(String(aid), true)
			if mode == "trt":
				rack.press()
			var peak_nodes := 0
			for _t in 26:
				await Util.step_physics(tree, 1)
				peak_nodes = maxi(peak_nodes, game.ctx.root.get_child_count())

			game.events.active_fired.disconnect(cb_act)
			if game.build != null and game.build.field != null and game.build.field.resolved.is_connected(cb_field):
				game.build.field.resolved.disconnect(cb_field)

			var snap := capture_state(game, dummies)
			snap["peak_nodes"] = peak_nodes
			snaps[mode] = snap
			fired_counts[mode] = int(count_box["fired"])
			field_events[mode] = int(count_box["field"])
			clear_dummies(dummies)
			await Util.step_physics(tree, 1)

		var extra_phys := {}
		if int(snaps["trt"]["peak_nodes"]) > int(snaps["ctrl"]["peak_nodes"]):
			extra_phys["peak_nodes_delta"] = int(snaps["trt"]["peak_nodes"]) - int(snaps["ctrl"]["peak_nodes"])
		if int(field_events["trt"]) > int(field_events["ctrl"]):
			extra_phys["field_resolved_delta"] = int(field_events["trt"]) - int(field_events["ctrl"])
		var verdict := classify_diff(snaps["ctrl"], snaps["trt"], extra_phys, {}, false)
		results.append({
			"id": String(aid),
			"name": String(ActiveDefs.ROWS[aid].get("name", aid)),
			"active_fired_count": int(fired_counts["trt"]),
			"verdict": verdict["verdict"],
			"physical_deltas": verdict["physical_deltas"],
			"ui_only_deltas": verdict["ui_only_deltas"],
		})
	return results
