extends RefCounted

const Util := preload("res://tools/alpha_gate/probe_util.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const UltimateMeter := preload("res://src/core/ultimate_meter.gd")
const Augments := preload("res://src/movement/augments.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Intent := preload("res://src/movement/intent.gd")
const BehavioralMutations := preload("res://tools/alpha_gate/behavioral_mutations.gd")
const BehavioralEncounters := preload("res://tools/alpha_gate/behavioral_encounters.gd")

const TornTools := preload("res://src/build/torn_tools.gd")
const ABILITY_SLOTS := ["weapon", "movement", "special", "smash", "line", "ultimate"]

const SETTLE_S := 1.5
const SETTLE_MOST_S := 6.0
const EPS_HP := 0.1
const EPS_POSTURE := 0.1
const EPS_SHIELD := 0.1
const EPS_HEFT := 0.05
const EPS_POS := 0.35
const EPS_VEL := 1.0
const EPS_CD := 0.05


# Two parts, each in a game of its own, so that neither comes near the time limit. The gate puts them together again.
# `part` is "abilities" or "encounters"; with none it runs both.
static func run(tree: SceneTree, plant := "", part := "") -> Dictionary:
	var game := await Util.boot_default_game(tree)
	game.bot_driven = false
	await Util.enter_play(tree, game, 0)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await Util.wait_stage_ready(tree, game, 1, 120, false)
	var found := {"plant": plant}
	if part != "encounters":
		found["default_systems"] = await default_systems(tree, game, plant)
	_pause_visual_dressing(game)
	game.ctx.calm = true
	clear_all_enemies(tree)
	# The Warden is gone with them, which counts as beaten. Its weight comes onto the ball before the first trial, not in one.
	await Util.step_physics(tree, ceili((game.flow.WEIGHT_AFTER_S + 0.5) * Engine.physics_ticks_per_second))

	if part != "encounters":
		found["no_input_baseline"] = await _probe_no_input_baseline(tree, game)
		found["pilot_abilities"] = await _probe_pilot_abilities(tree, game, plant)
		found["actives"] = await _probe_actives(tree, game)
		found.merge(await BehavioralMutations.run(tree, game, plant))
	if part != "abilities":
		found.merge(await BehavioralEncounters.run(tree, game, plant))

	game.free()
	await tree.process_frame
	return found


static func reset_trial_arena(
	tree: SceneTree,
	game: Node,
	origin: Vector3,
	pilot_def: Resource = null,
	velocity := Vector3.ZERO
) -> void:
	if game.combat != null and game.combat.ultimate != null:
		var ult = game.combat.ultimate
		if ult.has_method("active") and bool(ult.active()):
			var ph := String(ult.phase()) if ult.has_method("phase") else ""
			if ph == "windup" and ult.has_method("recall"):
				ult.recall()
			elif ph == "flight" and ult.has_method("bail"):
				ult.bail()
			if ult.has_method("active") and bool(ult.active()) and ult.has_method("step"):
				ult.step(1.0)
		if ult.meter != null:
			ult.meter.reset()
		if ult.has_method("clear_payloads"):
			ult.clear_payloads()
		if "stakes" in ult and ult.stakes != null and ult.stakes.has_method("fold"):
			ult.stakes.fold()

	if pilot_def != null:
		var p_diff: bool = game.player.class_def == null or String(game.player.class_def.id) != String(pilot_def.id)
		var r_diff: bool = game.run.class_def == null or String(game.run.class_def.id) != String(pilot_def.id)
		if p_diff or r_diff:
			game.run.class_def = pilot_def
			game.player.fit_class(pilot_def)

	game.run.parts.clear()
	game.run.panels.clear()
	if "attachments" in game.run and game.run.attachments is Dictionary:
		game.run.attachments.clear()
	if game.build != null and game.build.scrap != null and game.build.scrap.has_method("clear"):
		game.build.scrap.clear()
		assert(game.build.scrap.count() == 0 and game.build.scrap.cog_count() == 0, "Ground pickups survived trial reset")
	game.run.scrap = 0
	game.run.grant_start_mass(0.0)
	game.run.cogs = 0
	if game.build != null and game.build.has_method("recompute"):
		game.build.recompute(true)
	game.run.hp = game.run.max_hp
	if "shield" in game.run:
		game.run.shield = 0.0
	if game.build != null and game.build.field != null and game.build.field.has_method("clear"):
		game.build.field.clear()
	# The ball wears the tools of machines an earlier trial wrecked, and its next stomp fires them.
	var build: Object = game.get("build")
	var torn_tools: TornTools = build.get("torn_tools") if build != null else null
	if torn_tools != null:
		torn_tools.clear()
	if game.ctx.buffs != null and game.ctx.buffs.has_method("clear"):
		game.ctx.buffs.clear()
	if game.combat != null:
		if game.combat.bolts != null and game.combat.bolts.has_method("clear"):
			game.combat.bolts.clear()
		if game.combat.sticky != null and game.combat.sticky.has_method("clear"):
			game.combat.sticky.clear()
		if game.combat.actives != null and game.combat.actives.has_method("reset"):
			game.combat.actives.reset()
		if game.combat.ally_husks != null and game.combat.ally_husks.has_method("reset"):
			game.combat.ally_husks.reset()
		if game.combat.relic_swaps != null and game.combat.relic_swaps.has_method("reset"):
			game.combat.relic_swaps.reset()
		if game.combat.churn != null and game.combat.churn.has_method("reset"):
			game.combat.churn.reset()
		if game.combat.boils != null and game.combat.boils.has_method("reset"):
			game.combat.boils.reset()
		game.combat.tally.reset()
		game.combat.weapon_driver.reset()
		if game.combat.orbitals != null:
			# Its count of shots goes too, so that every trial has its own opening shot.
			game.combat.orbitals.reset_attempt()
			game.combat.orbitals.clear_telemetry()
		if "last_grapple_mut" in game.combat:
			game.combat.last_grapple_mut = {}
		if "last_micro_mutation" in game.combat:
			game.combat.last_micro_mutation = {}
	for shot in tree.get_nodes_in_group("enemy_shot"):
		if is_instance_valid(shot):
			shot.queue_free()
	clear_all_enemies(tree)
	# The pack remembers how long the ball has stood still. A trial must not inherit that from the one before it.
	AttackBudget.reset_tree(tree)
	if game.flow != null and game.flow.get("start_card") != null:
		game.flow.start_card.visible = false
	if game.player.abilities != null and game.player.abilities.has_method("refill"):
		game.player.abilities.refill()
	game.player.state.boost_cooldown = 0.0
	game.player.state.carving = false
	game.player.state.air_actions = 1
	if game.player.kit.hooked:
		game.player.release_grapple()
	game.player.reset_to(origin, velocity)
	if game.ctx.camera != null and game.ctx.camera.has_method("snap"):
		game.ctx.camera.snap(Vector3.FORWARD)
	await Util.step_physics(tree, 1)

	if pilot_def != null:
		assert(
			game.player.class_def != null and String(game.player.class_def.id) == String(pilot_def.id),
			"reset_trial_arena failed to fit player.class_def=%s" % String(pilot_def.id)
		)
		assert(
			game.run.class_def != null and String(game.run.class_def.id) == String(pilot_def.id),
			"reset_trial_arena failed to sync run.class_def=%s" % String(pilot_def.id)
		)
	if game.combat != null and game.combat.ultimate != null and game.combat.ultimate.has_method("active"):
		assert(
			not bool(game.combat.ultimate.active()),
			"reset_trial_arena leaked active ultimate phase=%s" % String(game.combat.ultimate.phase())
		)


# `still` takes the ball from them before they step once: whether that one step moves them hangs on their turn in the
# queue, and two trials would then begin with the enemies in different places.
static func spawn_dummies(tree: SceneTree, game: Node, positions: Array, kind := "chaser", still := false) -> Array:
	var out: Array = []
	for p in positions:
		var e: Node3D = game.combat.spawn_enemy(kind, p as Vector3)
		if is_instance_valid(e):
			# Ability and active trials measure kills without random pickup payouts.
			e.scrap_value = 0
			if still:
				e.target = null
			out.append(e)
	await Util.step_physics(tree, 1)
	return out


static func clear_dummies(dummies: Array) -> void:
	for e in dummies:
		if is_instance_valid(e):
			e.queue_free()


static func clear_all_enemies(tree: SceneTree) -> void:
	for e in tree.get_nodes_in_group("enemy"):
		if is_instance_valid(e):
			e.queue_free()


static func _pause_visual_dressing(game: Node) -> void:
	var pres = game.get("presentation")
	if pres == null:
		return
	for prop_name in ["park_props", "ambient_life", "set_dressing"]:
		var node = pres.get(prop_name)
		if is_instance_valid(node):
			(node as Node).set_process(false)
			(node as Node).set_physics_process(false)


static func count_active_bolts(combat: Node) -> int:
	if combat == null or not ("bolts" in combat) or combat.bolts == null:
		return 0
	return int(combat.bolts.live()) if combat.bolts.has_method("live") else 0


static func count_active_sticky(combat: Node) -> int:
	if combat == null or not ("sticky" in combat) or combat.sticky == null:
		return 0
	return (combat.sticky.live() as Array).size() if combat.sticky.has_method("live") else 0


static func count_active_slag_zones(combat: Node) -> int:
	if combat == null or not ("orbitals" in combat) or combat.orbitals == null:
		return 0
	return (combat.orbitals.slag_zones as Array).size() if "slag_zones" in combat.orbitals else 0


static func count_active_ally_husks(combat: Node) -> int:
	if combat == null or not ("ally_husks" in combat) or combat.ally_husks == null:
		return 0
	return (combat.ally_husks.husks as Array).size() if "husks" in combat.ally_husks else 0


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
		"active_bolts": count_active_bolts(combat),
		"active_sticky": count_active_sticky(combat),
		"active_slag_zones": count_active_slag_zones(combat),
		"active_ally_husks": count_active_ally_husks(combat),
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
	if enemy_hp_d > EPS_HP:
		phys["enemy_hp_delta"] = Util.round_f(enemy_hp_d)
	if enemy_kill_d > 0:
		phys["enemy_kill_delta"] = enemy_kill_d
	if enemy_pos_d > EPS_POS:
		phys["enemy_pos_delta"] = Util.round_f(enemy_pos_d)
	if enemy_vel_d > EPS_VEL:
		phys["enemy_vel_delta"] = Util.round_f(enemy_vel_d)
	if enemy_posture_d > EPS_POSTURE:
		phys["enemy_posture_delta"] = Util.round_f(enemy_posture_d)

	var p_pos_d := (ctrl["player_pos"] as Vector3).distance_to(trt["player_pos"] as Vector3)
	var p_vel_d := (ctrl["player_vel"] as Vector3).distance_to(trt["player_vel"] as Vector3)
	if p_pos_d > EPS_POS:
		phys["player_pos_delta"] = Util.round_f(p_pos_d)
	if p_vel_d > EPS_VEL:
		phys["player_vel_delta"] = Util.round_f(p_vel_d)
	if absf(float(ctrl["player_hp"]) - float(trt["player_hp"])) > EPS_HP:
		phys["player_hp_delta"] = Util.round_f(float(trt["player_hp"]) - float(ctrl["player_hp"]))
	if absf(float(ctrl["player_shield"]) - float(trt["player_shield"])) > EPS_SHIELD:
		phys["player_shield_delta"] = Util.round_f(float(trt["player_shield"]) - float(ctrl["player_shield"]))
	if int(ctrl["player_scrap"]) != int(trt["player_scrap"]):
		phys["player_scrap_delta"] = int(trt["player_scrap"]) - int(ctrl["player_scrap"])
	if int(ctrl["player_cogs"]) != int(trt["player_cogs"]):
		phys["player_cogs_delta"] = int(trt["player_cogs"]) - int(ctrl["player_cogs"])
	if absf(float(ctrl["player_heft"]) - float(trt["player_heft"])) > EPS_HEFT:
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
	if int(trt["active_sticky"]) != int(ctrl["active_sticky"]):
		phys["sticky_delta"] = int(trt["active_sticky"]) - int(ctrl["active_sticky"])
	if int(trt["active_slag_zones"]) != int(ctrl["active_slag_zones"]):
		phys["slag_zones_delta"] = int(trt["active_slag_zones"]) - int(ctrl["active_slag_zones"])
	if int(trt["active_ally_husks"]) != int(ctrl["active_ally_husks"]):
		phys["ally_husks_delta"] = int(trt["active_ally_husks"]) - int(ctrl["active_ally_husks"])

	if allow_cd_only:
		if absf(float(ctrl["player_boost_cd"]) - float(trt["player_boost_cd"])) > EPS_CD:
			phys["boost_cd_delta"] = Util.round_f(float(trt["player_boost_cd"]) - float(ctrl["player_boost_cd"]))
		for slot_name in ctrl["ability_cds"]:
			if absf(float(ctrl["ability_cds"][slot_name]) - float(trt["ability_cds"][slot_name])) > EPS_CD:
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


# Every trial without a key comes right after the one before it with its key, so that nothing which that one left behind
# may count as this one's work.
static func _probe_no_input_baseline(tree: SceneTree, game: Node) -> Dictionary:
	var base: Vector3 = game.ctx.terrain.spawn_point(1)
	var ground_y := float(game.ctx.terrain.height(base.x, base.z))
	var origin := Vector3(base.x, ground_y + 1.0, base.z)
	var prev_source = game.player.source
	var failures: Array = []
	var tested := 0
	var before: Array = []

	for pilot in ClassDef.all():
		for slot_name in ABILITY_SLOTS:
			var ability_id := String(pilot.get("ultimate_id")) if slot_name == "ultimate" else String(pilot.get("%s_id" % slot_name))
			if not before.is_empty():
				await _run_ability_trial(tree, game, before[0], before[1], before[2], origin, true)
			before = [pilot, slot_name, ability_id]
			var row := await _run_ability_trial(tree, game, pilot, slot_name, ability_id, origin, false)
			tested += 1
			if String(row["verdict"]) != "dead_no_delta":
				failures.append({
					"pilot": pilot.id,
					"slot": slot_name,
					"verdict": row["verdict"],
					"physical_deltas": row["physical_deltas"],
				})

	game.player.source = prev_source
	return {
		"slots_tested": tested,
		"false_passes": failures.size(),
		"failures": failures,
	}


static func _probe_pilot_abilities(tree: SceneTree, game: Node, plant := "") -> Array:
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
			var row := await _run_ability_trial(tree, game, pilot, slot_name, ability_id, origin, true, Util.plant_has(plant, "smash_dead"))
			results.append(row)

	game.player.source = prev_source
	return results


static func _run_ability_trial(
	tree: SceneTree,
	game: Node,
	pilot: Resource,
	slot_name: String,
	ability_id: String,
	origin: Vector3,
	inject_input := true,
	smash_dead := false
) -> Dictionary:
	var scripted := Intent.Scripted.new()
	game.player.source = scripted

	var snapshots := {}
	var event_counts := {"ctrl": {}, "trt": {}}
	for mode in ["ctrl", "trt"]:
		var start_pos := origin + (Vector3(0.0, 6.0, 0.0) if slot_name == "smash" else Vector3.ZERO)
		var start_vel := Vector3(0.0, 0.0, -8.0) if slot_name == "movement" else Vector3.ZERO
		await reset_trial_arena(tree, game, start_pos, pilot, start_vel)
		if slot_name == "smash" and smash_dead:
			game.player.kit.set_on(Augments.SLAM, false)
		if slot_name == "ultimate" and game.combat.ultimate != null and game.combat.ultimate.meter != null:
			game.combat.ultimate.meter.value = UltimateMeter.CAP

		var aim_fwd := Vector3.FORWARD
		var dummy_offsets := [
			aim_fwd * 4.0,
			aim_fwd * 7.5,
			aim_fwd * 6.0 + Vector3(1.6, 0.0, 0.0),
		]
		if slot_name == "smash":
			dummy_offsets = [Vector3(0.0, 0.0, 0.0), Vector3(1.5, 0.0, -1.5)]
		elif slot_name == "line":
			dummy_offsets = [aim_fwd * 6.0, aim_fwd * 10.0]
		var positions: Array = []
		for off in dummy_offsets:
			var p: Vector3 = origin + off
			var gy := float(game.ctx.terrain.height(p.x, p.z))
			positions.append(Vector3(p.x, gy + 1.0, p.z))
		# No pursuit and no lunges of their own. Damage and knockback stay live.
		var dummies := await spawn_dummies(tree, game, positions, "chaser", true)

		if slot_name == "line" and not dummies.is_empty() and is_instance_valid(dummies[0]):
			var hooked_target: Node3D = dummies[0]
			Augments.attach(
				game.player.kit,
				game.player.ball_position(),
				hooked_target.global_position,
				Vector3.UP,
				hooked_target
			)
			game.events.grapple_fired.emit(hooked_target.global_position)
			assert(bool(game.player.kit.hooked), "line trial requires kit.hooked == true before stimulus")

		var tracker := {
			"shot_fired": 0,
			"slot_cast": 0,
			"line_skill_fired": 0,
			"enemy_struck": 0,
			"slammed": 0,
			"grappled": 0,
			"dashed": 0,
			"ult_started": 0,
			"field_resolved": 0,
		}
		var cb_shot := func(_w, _f, _t): tracker["shot_fired"] = int(tracker["shot_fired"]) + 1
		var cb_slot := func(_s, _id, _at): tracker["slot_cast"] = int(tracker["slot_cast"]) + 1
		var cb_line := func(_id, _tgt, _at, _on): tracker["line_skill_fired"] = int(tracker["line_skill_fired"]) + 1
		var cb_strike := func(_e, _k, _f): tracker["enemy_struck"] = int(tracker["enemy_struck"]) + 1
		var cb_slam := func(_a, _s, _fl): tracker["slammed"] = int(tracker["slammed"]) + 1
		var cb_grap := func(_a): tracker["grappled"] = int(tracker["grappled"]) + 1
		var cb_dash := func(_d): tracker["dashed"] = int(tracker["dashed"]) + 1
		var cb_ult := func(_id, _path, _from, _to, _sec): tracker["ult_started"] = int(tracker["ult_started"]) + 1
		var cb_field := func(_res): tracker["field_resolved"] = int(tracker["field_resolved"]) + 1

		game.events.shot_fired.connect(cb_shot)
		game.events.slot_cast.connect(cb_slot)
		game.events.line_skill_fired.connect(cb_line)
		game.events.enemy_struck.connect(cb_strike)
		game.events.slammed.connect(cb_slam)
		game.events.grapple_fired.connect(cb_grap)
		game.events.dashed.connect(cb_dash)
		game.events.boosted.connect(cb_dash)
		game.events.ultimate_started.connect(cb_ult)
		if game.build != null and game.build.field != null:
			game.build.field.resolved.connect(cb_field)

		var peak_bolts := 0
		var peak_sticky := 0
		var peak_slag := 0
		var ticks := 16
		var hz := float(Engine.physics_ticks_per_second)
		match slot_name:
			"weapon":
				ticks = maxi(48, int(ceil(0.75 * hz)))
			"line":
				ticks = maxi(36, int(ceil(0.50 * hz)))
			"smash":
				ticks = maxi(36, int(ceil(0.50 * hz)))
			"ultimate":
				ticks = maxi(32, int(ceil(0.45 * hz)))
			"special":
				ticks = maxi(24, int(ceil(0.35 * hz)))
			"movement":
				ticks = maxi(18, int(ceil(0.25 * hz)))

		for tick in ticks:
			scripted.hold.clear()
			scripted.press.clear()
			if slot_name == "line":
				scripted.hold["harpoon_held"] = true
			if mode == "trt" and inject_input:
				match slot_name:
					"weapon":
						if tick == 0 or tick == 6 or tick == 12:
							scripted.press["fire_pressed"] = true
						if tick < 14:
							scripted.hold["fire_held"] = true
						if tick == 14:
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
						if tick < 6:
							scripted.hold["line_held"] = true
						if tick == 6:
							scripted.press["line_released"] = true
					"ultimate":
						if tick == 0:
							scripted.press["ultimate_pressed"] = true
			await Util.step_physics(tree, 1)
			peak_bolts = maxi(peak_bolts, count_active_bolts(game.combat))
			peak_sticky = maxi(peak_sticky, count_active_sticky(game.combat))
			peak_slag = maxi(peak_slag, count_active_slag_zones(game.combat))

		game.events.shot_fired.disconnect(cb_shot)
		game.events.slot_cast.disconnect(cb_slot)
		game.events.line_skill_fired.disconnect(cb_line)
		game.events.enemy_struck.disconnect(cb_strike)
		game.events.slammed.disconnect(cb_slam)
		game.events.grapple_fired.disconnect(cb_grap)
		game.events.dashed.disconnect(cb_dash)
		game.events.boosted.disconnect(cb_dash)
		game.events.ultimate_started.disconnect(cb_ult)
		if game.build != null and game.build.field != null and game.build.field.resolved.is_connected(cb_field):
			game.build.field.resolved.disconnect(cb_field)

		var snap := capture_state(game, dummies)
		snap["peak_bolts"] = peak_bolts
		snap["peak_sticky"] = peak_sticky
		snap["peak_slag"] = peak_slag
		snapshots[mode] = snap
		event_counts[mode] = tracker
		clear_dummies(dummies)
		# What an ability still has in the air or on the ground runs out here, with nobody to hit.
		await Util.step_physics(tree, int(SETTLE_S * hz) if mode == "trt" and inject_input else 1)
		var wait := int(SETTLE_MOST_S * hz)
		while game.combat.cannon_hazard_sets() > 0 and wait > 0:
			await Util.step_physics(tree, 1)
			wait -= 1
		assert(game.combat.cannon_hazard_sets() == 0, "a shell of this trial is still on its way")

	var extra_phys := {}
	if int(snapshots["trt"]["peak_bolts"]) > int(snapshots["ctrl"]["peak_bolts"]):
		extra_phys["peak_bolts_delta"] = int(snapshots["trt"]["peak_bolts"]) - int(snapshots["ctrl"]["peak_bolts"])
	if int(snapshots["trt"]["peak_sticky"]) > int(snapshots["ctrl"]["peak_sticky"]):
		extra_phys["peak_sticky_delta"] = int(snapshots["trt"]["peak_sticky"]) - int(snapshots["ctrl"]["peak_sticky"])
	if int(snapshots["trt"]["peak_slag"]) > int(snapshots["ctrl"]["peak_slag"]):
		extra_phys["peak_slag_delta"] = int(snapshots["trt"]["peak_slag"]) - int(snapshots["ctrl"]["peak_slag"])
	for k in ["shot_fired", "slot_cast", "line_skill_fired", "enemy_struck", "slammed", "grappled", "dashed", "ult_started", "field_resolved"]:
		var d := int(event_counts["trt"][k]) - int(event_counts["ctrl"][k])
		if d > 0:
			extra_phys["event_%s_delta" % k] = d

	var verdict := classify_diff(snapshots["ctrl"], snapshots["trt"], extra_phys, {}, false)
	if inject_input and slot_name == "weapon" and String(verdict["verdict"]) == "pass":
		var phys: Dictionary = verdict["physical_deltas"]
		var has_weapon_proof := (
			phys.has("event_shot_fired_delta")
			or phys.has("event_enemy_struck_delta")
			or phys.has("peak_bolts_delta")
			or phys.has("peak_sticky_delta")
			or phys.has("enemy_hp_delta")
			or phys.has("enemy_kill_delta")
			or phys.has("enemy_posture_delta")
		)
		if not has_weapon_proof:
			verdict["verdict"] = "dead_no_delta"
	# The ball falls on them without a key too, so only what the slam itself adds is proof.
	if inject_input and slot_name == "smash" and String(verdict["verdict"]) == "pass":
		var phys: Dictionary = verdict["physical_deltas"]
		if not (phys.has("event_slammed_delta") and (phys.has("enemy_hp_delta") or phys.has("enemy_kill_delta"))):
			verdict["verdict"] = "dead_no_delta"
	if inject_input and slot_name == "line" and String(verdict["verdict"]) == "pass":
		var phys: Dictionary = verdict["physical_deltas"]
		if not phys.has("event_line_skill_fired_delta"):
			verdict["verdict"] = "dead_no_delta"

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
		var strike_events := {"ctrl": 0, "trt": 0}
		for mode in ["ctrl", "trt"]:
			await reset_trial_arena(tree, game, origin, pilot, Vector3(0.0, 0.0, -6.0))
			game.run.hp = maxf(10.0, game.run.max_hp - 25.0)
			var dpos := [
				Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 6.0)) + 1.0, origin.z - 6.0),
				Vector3(origin.x + 2.5, float(game.ctx.terrain.height(origin.x + 2.5, origin.z - 9.0)) + 1.0, origin.z - 9.0),
			]
			var dummies := await spawn_dummies(tree, game, dpos, "chaser")
			var count_box := {"fired": 0, "field": 0, "struck": 0}
			var cb_act := func(_id, _at, cnt): count_box["fired"] = int(count_box["fired"]) + maxi(1, int(cnt))
			var cb_field := func(_res): count_box["field"] = int(count_box["field"]) + 1
			var cb_strike := func(_e, _k, _f): count_box["struck"] = int(count_box["struck"]) + 1
			game.events.active_fired.connect(cb_act)
			game.events.enemy_struck.connect(cb_strike)
			if game.build != null and game.build.field != null:
				game.build.field.resolved.connect(cb_field)

			rack.rack(String(aid), true)
			if mode == "trt":
				rack.press()
			var peak_bolts := 0
			var peak_sticky := 0
			var windup_s := float(ActiveDefs.ROWS[aid].get("windup", 0.0))
			var active_ticks := maxi(36, int(ceil((windup_s + 0.65) * float(Engine.physics_ticks_per_second))))
			for _t in active_ticks:
				await Util.step_physics(tree, 1)
				peak_bolts = maxi(peak_bolts, count_active_bolts(game.combat))
				peak_sticky = maxi(peak_sticky, count_active_sticky(game.combat))

			game.events.active_fired.disconnect(cb_act)
			game.events.enemy_struck.disconnect(cb_strike)
			if game.build != null and game.build.field != null and game.build.field.resolved.is_connected(cb_field):
				game.build.field.resolved.disconnect(cb_field)

			var snap := capture_state(game, dummies)
			snap["peak_bolts"] = peak_bolts
			snap["peak_sticky"] = peak_sticky
			snaps[mode] = snap
			fired_counts[mode] = int(count_box["fired"])
			field_events[mode] = int(count_box["field"])
			strike_events[mode] = int(count_box["struck"])
			clear_dummies(dummies)
			await Util.step_physics(tree, 1)

		var extra_phys := {}
		if int(fired_counts["trt"]) > int(fired_counts["ctrl"]):
			extra_phys["active_fired_delta"] = int(fired_counts["trt"]) - int(fired_counts["ctrl"])
		if int(strike_events["trt"]) > int(strike_events["ctrl"]):
			extra_phys["event_enemy_struck_delta"] = int(strike_events["trt"]) - int(strike_events["ctrl"])
		if int(field_events["trt"]) > int(field_events["ctrl"]):
			extra_phys["field_resolved_delta"] = int(field_events["trt"]) - int(field_events["ctrl"])
		if int(snaps["trt"]["peak_bolts"]) > int(snaps["ctrl"]["peak_bolts"]):
			extra_phys["peak_bolts_delta"] = int(snaps["trt"]["peak_bolts"]) - int(snaps["ctrl"]["peak_bolts"])
		if int(snaps["trt"]["peak_sticky"]) > int(snaps["ctrl"]["peak_sticky"]):
			extra_phys["peak_sticky_delta"] = int(snaps["trt"]["peak_sticky"]) - int(snaps["ctrl"]["peak_sticky"])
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

static func default_systems(tree: SceneTree, game: Node, plant: String) -> Dictionary:
	var tuning = game.tuning
	var redline = game.player.redline
	var locks = game.world.locks
	var overtime = locks.overtime
	var audio = game.presentation.audio
	var checks := {}
	checks.heat = tuning.option("heat") == "on" and redline.skim(redline.SKIM_MIN_TIER)
	overtime.offer(game.player.shown_position(), 0.0, locks.lock_row())
	checks.overtime = tuning.option("overtime") == "on" and overtime.is_active()
	overtime.clear()
	var bar: int = audio.set_director.bar
	checks.set_director = audio.set_director_on() and audio.set_director.read({}).bar == bar + 1
	audio.set_director.reset()
	var origin: Vector3 = game.player.shown_position()
	var rig = game.build.field_rig
	var chains: int = rig.jury_chains()
	game.events.boosted.emit(Vector3.FORWARD)
	game.events.shot_fired.emit("probe", origin, origin + Vector3.FORWARD * 6.0)
	checks.jury_rig = rig.jury_chains() > chains
	var posts: bool = not game.world.survey_posts.standing.is_empty()
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await Util.wait_stage_ready(tree, game, 2, 120, false)
	checks.posts = tuning.option("posts") == "on" and (posts or not game.world.survey_posts.standing.is_empty())
	checks.approach = tuning.option("approach") == "on" and not game.world.bowl_approach.racks.is_empty()
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await Util.wait_stage_ready(tree, game, 1, 120, false)
	if Util.plant_has(plant, "default_system_broken"):
		checks.heat = false
	return checks
