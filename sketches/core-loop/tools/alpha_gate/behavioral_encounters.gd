extends RefCounted

const Util := preload("res://tools/alpha_gate/probe_util.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const Roster := preload("res://src/combat/roster.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const ChallengeDials := preload("res://src/core/challenge_dials.gd")

const WARDEN_SPECS := [
	{"id": "warden_s1_reactor", "stage": 1, "family": Roster.REACTOR, "variant": ""},
	{"id": "warden_s2_meltdown", "stage": 2, "family": Roster.REACTOR, "variant": "meltdown"},
	{"id": "warden_s3_swarm", "stage": 3, "family": Roster.SWARM, "variant": ""},
	{"id": "warden_s4_brood", "stage": 4, "family": Roster.SWARM, "variant": "brood"},
	{"id": "warden_s5_mind", "stage": 5, "family": Roster.MIND, "variant": ""},
	{"id": "warden_s6_choir", "stage": 6, "family": Roster.MIND, "variant": "choir"},
]

const BOSS_TRIALS := [
	{"id": "brindle", "stage": 2, "phases": [1, 2, 3]},
	{"id": "waking", "stage": 4, "phases": [1, 2, 3, 4]},
	{"id": "mind", "stage": 6, "phases": [1, 2, 3, 4]},
]

const STUB_BOSS_PATH := "res://src/boss/stub_boss.gd"


static func run(tree: SceneTree, game: Node, plant := "") -> Dictionary:
	var contracts := await _probe_contracts(tree, game)
	var meta_rows := _probe_meta_option_rows(game)
	var affixes := await _probe_elite_affixes(tree, game)
	var wardens := await _probe_wardens(tree, game)
	var bosses := await _probe_bosses(tree, game, plant)
	return {
		"contracts": contracts,
		"meta_options": meta_rows,
		"elite_affixes": affixes,
		"wardens": wardens,
		"bosses": bosses,
	}


static func _probe_contracts(tree: SceneTree, game: Node) -> Array:
	var results: Array = []
	var prev_bot := bool(game.bot_driven)
	game.bot_driven = false
	var base: Vector3 = game.ctx.terrain.spawn_point(1)
	var gy := float(game.ctx.terrain.height(base.x, base.z))
	var origin := Vector3(base.x, gy + 1.0, base.z)
	var pilot: Resource = ClassDef.all()[0]

	var code_ids := MetaOptions.OVERRIDE_CODES.keys()
	code_ids.sort()
	for cid in code_ids:
		var row: Dictionary = MetaOptions.OVERRIDE_CODES[cid]
		var upside_key := String(row.get("upside", ""))
		var downside_key := String(row.get("downside", ""))
		var ctrl := await _measure_contract_state(tree, game, pilot, origin, cid, false)
		var trt := await _measure_contract_state(tree, game, pilot, origin, cid, true)
		var upside_delta := _diff_dict(ctrl["upside"], trt["upside"])
		var downside_delta := _diff_dict(ctrl["downside"], trt["downside"])
		var verdict := "pass"
		if upside_delta.is_empty() and downside_delta.is_empty():
			verdict = "dead_no_delta"
		elif upside_delta.is_empty():
			verdict = "missing_upside_delta"
		elif downside_delta.is_empty():
			verdict = "missing_downside_delta"
		results.append({
			"code_id": cid,
			"name": String(row.get("name", cid)),
			"upside": upside_key,
			"downside": downside_key,
			"verdict": verdict,
			"upside_deltas": upside_delta,
			"downside_deltas": downside_delta,
		})

	if game.ctx.profile != null:
		game.ctx.profile.camp_set(MetaOptions.CAMP_OVERRIDES_KEY, [])
	game.run.extra["overrides"] = []
	game.bot_driven = prev_bot
	return results


static func _measure_contract_state(
	tree: SceneTree,
	game: Node,
	pilot: Resource,
	origin: Vector3,
	cid: String,
	enabled: bool
) -> Dictionary:
	if game.ctx.profile != null:
		var unlock: Dictionary = MetaOptions.OVERRIDE_CODES[cid].get("unlock", {})
		if unlock.has("order"):
			game.ctx.profile.settle(MetaOptions.ORDER_SETTLE_PREFIX + String(unlock["order"]))
		game.ctx.profile.camp_set(MetaOptions.CAMP_OVERRIDES_KEY, [cid] if enabled else [])
	game.run.extra["overrides"] = [cid] if enabled else []
	if game.run.class_def == null or String(game.run.class_def.id) != String(pilot.id):
		game.player.fit_class(pilot)
	game.run.parts.clear()
	game.run.panels.clear()
	game.run.scrap = 0
	game.run.cogs = 0
	game.run.hp = game.run.max_hp
	if cid == "code_cut_governor":
		game.flow.enter_stage(1, Vector3.ZERO, false)
		await Util.wait_stage_ready(tree, game, 1)
		game.run.extra["overrides"] = [cid] if enabled else []
	game.build.recompute(true)
	await Util.step_physics(tree, 2)

	var upside := {}
	var downside := {}
	match cid:
		"code_glass_rail":
			downside["max_hp"] = Util.round_f(float(game.run.max_hp))
			var dpos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 4.0)) + 1.0, origin.z - 4.0)
			var dummy: Node3D = game.combat.spawn_enemy("plated_brute", dpos)
			await Util.step_physics(tree, 1)
			var hp_before := float(dummy.get("hp")) if is_instance_valid(dummy) and "hp" in dummy else 0.0
			if is_instance_valid(dummy) and game.combat.has_method("strike"):
				game.combat.strike(dummy, "slam", 40.0)
			await Util.step_physics(tree, 1)
			var hp_after := float(dummy.get("hp")) if is_instance_valid(dummy) and "hp" in dummy else 0.0
			upside["slam_damage"] = Util.round_f(hp_before - hp_after)
			if is_instance_valid(dummy):
				dummy.queue_free()
		"code_single_docket":
			var makers_seen: Array = []
			if game.build != null and "shop" in game.build and game.build.shop != null:
				var sh = game.build.shop
				if sh.has_method("stock_shelf"):
					sh.stock_shelf()
				var shelf = sh.get("shelf") if "shelf" in sh else []
				if shelf is Array:
					for item in shelf:
						if item is Dictionary:
							makers_seen.append(String(item.get("maker", "")))
			upside["shelf_makers"] = makers_seen
			var kindness_open := true
			if game.world != null and game.world.activities != null and game.world.activities.has_method("kindness_allowed"):
				kindness_open = bool(game.world.activities.kindness_allowed())
			elif game.run.has_method("has_override"):
				kindness_open = not bool(game.run.has_override("code_single_docket"))
			downside["kindness_open"] = kindness_open
		"code_full_roster":
			var warden_rewards: Array = []
			if game.build != null and game.build.has_method("warden_cobalt_bonus"):
				warden_rewards.append(int(game.build.warden_cobalt_bonus()))
			upside["warden_cobalt_bonus"] = warden_rewards
			var affix_count := 0
			for i in 3:
				var e: Node3D = game.combat.spawn_enemy("plated_brute", origin + Vector3(float(i) * 3.0, 0.0, -8.0), "stamp")
				if is_instance_valid(e):
					var raw_af = e.get("affix") if "affix" in e else ""
					if raw_af != null and str(raw_af) != "":
						affix_count += 1
					e.queue_free()
			downside["elite_affixes_spawned"] = affix_count
		"code_cut_governor":
			var spawn_speed := float(game.player.state.velocity.length())
			upside["launch_speed"] = Util.round_f(spawn_speed)
			game.player.reset_to(origin, Vector3.ZERO)
			var hp_before := float(game.run.hp)
			await Util.step_physics(tree, 70)
			downside["stall_hp_lost"] = Util.round_f(hp_before - float(game.run.hp))
		"code_open_manifest":
			var parts_before := int(game.run.parts.size())
			var dpos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 5.0)) + 1.0, origin.z - 5.0)
			for _i in 4:
				var e: Node3D = game.combat.spawn_enemy("chaser", dpos)
				if is_instance_valid(e):
					game.events.enemy_killed.emit("chaser", dpos, 10)
					e.queue_free()
			await Util.step_physics(tree, 2)
			upside["wreck_parts_gained"] = int(game.run.parts.size()) - parts_before
			var shop_open := true
			if game.build != null and "shop" in game.build and game.build.shop != null and game.build.shop.has_method("is_shut"):
				shop_open = not bool(game.build.shop.is_shut())
			elif game.run.has_method("shops_shut"):
				shop_open = not bool(game.run.shops_shut())
			downside["shops_open"] = shop_open
		"code_double_shift":
			var scrap_before := int(game.run.scrap)
			game.events.enemy_killed.emit("chaser", origin, 20)
			await Util.step_physics(tree, 1)
			upside["scrap_after_kill"] = int(game.run.scrap) - scrap_before
			var e: Node3D = game.combat.spawn_enemy("plated_brute", origin + Vector3(0.0, 0.0, -6.0))
			var plating := float(e.get("plating")) if is_instance_valid(e) and "plating" in e else 0.0
			if is_instance_valid(e):
				e.queue_free()
			downside["enemy_plating"] = Util.round_f(plating)
	return {"upside": upside, "downside": downside}


static func _probe_meta_option_rows(game: Node) -> Array:
	var out: Array = []
	var ids := MetaOptions.ROWS.keys()
	ids.sort()
	for id in ids:
		var row: Dictionary = MetaOptions.ROWS[id]
		var profile = game.ctx.profile
		var before := bool(profile.has_option(id)) if profile != null else false
		if profile != null:
			profile.open_option(id)
		var after := bool(profile.has_option(id)) if profile != null else false
		out.append({
			"id": id,
			"name": String(row.get("name", id)),
			"effect": String(row.get("effect", "")),
			"profile_toggle_ok": (not before and after) or after,
		})
	return out


static func _probe_elite_affixes(tree: SceneTree, game: Node) -> Array:
	var results: Array = []
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await Util.wait_stage_ready(tree, game, 1)
	var base: Vector3 = game.ctx.terrain.spawn_point(1)
	var gy := float(game.ctx.terrain.height(base.x, base.z))
	var origin := Vector3(base.x, gy + 1.0, base.z)
	var target_pos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 5.0)) + 1.0, origin.z - 5.0)
	var test_classes := ["plated_brute", "chaser", "drill_crew"]
	var ctrl_by_class := {}
	for ekind in test_classes:
		game.run.hp = game.run.max_hp
		var ctrl_e: Node3D = game.combat.spawn_enemy(ekind, target_pos, "")
		await Util.step_physics(tree, 1)
		var ctrl_hp := float(ctrl_e.get("hp")) if is_instance_valid(ctrl_e) and "hp" in ctrl_e else 0.0
		var ctrl_pos0: Vector3 = ctrl_e.global_position if is_instance_valid(ctrl_e) else Vector3.ZERO
		var ctrl_p_hp0 := float(game.run.hp)
		game.player.reset_to(origin, Vector3.ZERO)
		await Util.step_physics(tree, 10)
		var ctrl_pos1: Vector3 = ctrl_e.global_position if is_instance_valid(ctrl_e) else Vector3.ZERO
		var ctrl_p_dmg := ctrl_p_hp0 - float(game.run.hp)
		var ctrl_raw_af = ctrl_e.get("affix") if is_instance_valid(ctrl_e) and "affix" in ctrl_e else ""
		var ctrl_affix := str(ctrl_raw_af) if ctrl_raw_af != null else ""
		if is_instance_valid(ctrl_e):
			ctrl_e.queue_free()
		ctrl_by_class[ekind] = {
			"hp": ctrl_hp,
			"move": ctrl_pos1.distance_to(ctrl_pos0),
			"p_dmg": ctrl_p_dmg,
			"affix": ctrl_affix,
		}

	var ids := EliteAffixes.ROWS.keys()
	ids.sort()
	for aid in ids:
		var class_outcomes := {}
		var brute_applied := false
		var non_brute_applied := false
		var any_behavioral_delta := false

		for ekind in test_classes:
			var ctrl_c: Dictionary = ctrl_by_class[ekind]
			game.run.hp = game.run.max_hp
			var trt_e: Node3D = game.combat.spawn_enemy(ekind, target_pos, String(aid))
			await Util.step_physics(tree, 1)
			var trt_hp := float(trt_e.get("hp")) if is_instance_valid(trt_e) and "hp" in trt_e else 0.0
			var trt_pos0: Vector3 = trt_e.global_position if is_instance_valid(trt_e) else Vector3.ZERO
			var trt_p_hp0 := float(game.run.hp)
			var trt_raw_af = trt_e.get("affix") if is_instance_valid(trt_e) and "affix" in trt_e else ""
			var trt_affix := str(trt_raw_af) if trt_raw_af != null else ""
			game.player.reset_to(origin, Vector3.ZERO)
			await Util.step_physics(tree, 10)
			var trt_pos1: Vector3 = trt_e.global_position if is_instance_valid(trt_e) else Vector3.ZERO
			var trt_p_dmg := trt_p_hp0 - float(game.run.hp)
			if is_instance_valid(trt_e):
				trt_e.queue_free()

			var applied := trt_affix == String(aid) and String(ctrl_c["affix"]) != String(aid)
			var move_d := absf(trt_pos1.distance_to(trt_pos0) - float(ctrl_c["move"]))
			var dmg_d := absf(trt_p_dmg - float(ctrl_c["p_dmg"]))
			var hp_d := absf(trt_hp - float(ctrl_c["hp"]))
			var behav_delta := move_d > 0.15 or dmg_d > 0.1
			if applied and ekind == "plated_brute":
				brute_applied = true
			if applied and ekind != "plated_brute":
				non_brute_applied = true
			if applied and behav_delta:
				any_behavioral_delta = true
			class_outcomes[ekind] = {
				"affix_applied": applied,
				"hp_delta": Util.round_f(hp_d),
				"move_delta": Util.round_f(move_d),
				"player_dmg_delta": Util.round_f(dmg_d),
			}

		var verdict := "pass"
		if not brute_applied and not non_brute_applied:
			verdict = "dead_default_tier_gated"
		elif not non_brute_applied:
			verdict = "brute_only_rejected_non_brute"
		elif not any_behavioral_delta:
			verdict = "stat_only_no_behavior"

		results.append({
			"affix_id": String(aid),
			"name": String(EliteAffixes.ROWS[aid].get("name", aid)),
			"biome": int(EliteAffixes.ROWS[aid].get("biome", 1)),
			"brute_applied": brute_applied,
			"non_brute_applied": non_brute_applied,
			"verdict": verdict,
			"class_outcomes": class_outcomes,
		})
	return results


static func _probe_wardens(tree: SceneTree, game: Node) -> Array:
	var results: Array = []
	var WardenScript := load("res://src/combat/warden.gd") as Script
	var base: Vector3 = game.ctx.terrain.spawn_point(1)
	var gy := float(game.ctx.terrain.height(base.x, base.z))
	var origin := Vector3(base.x, gy + 1.0, base.z)
	var wpos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 4.0)) + 1.6, origin.z - 4.0)

	for wspec in WARDEN_SPECS:
		var w: Node3D = WardenScript.new()
		game.ctx.root.add_child(w)
		w.global_position = wpos
		w.setup(game.player, game.ctx.terrain, game.ctx.root, Callable(game.flow, "in_play"), 1.0, {
			"stage": int(wspec["stage"]),
			"family": String(wspec["family"]),
			"variant": String(wspec["variant"]),
			"fight": "posture",
		})
		await Util.step_physics(tree, 2)

		var diamond_info := _inspect_warden_diamond(w)

		var counter_hits := {"count": 0, "dmg": 0.0}
		var cb_counter := func(amt: float, _shove: Vector3):
			counter_hits["count"] = int(counter_hits["count"]) + 1
			counter_hits["dmg"] = float(counter_hits["dmg"]) + amt
		if w.has_signal("counter_hit"):
			w.counter_hit.connect(cb_counter)

		var pm = w.posture_model() if w.has_method("posture_model") else null
		if pm != null and pm.has_method("hit"):
			for _i in 30:
				if w.staggered():
					break
				pm.hit("slam", 200.0, false, false, 0.0)
				await Util.step_physics(tree, 1)
		if not w.staggered() and game.combat.has_method("strike"):
			for _i in 20:
				if w.staggered():
					break
				game.combat.strike(w, "slam", 250.0)
				await Util.step_physics(tree, 1)

		var reached_stagger := bool(w.staggered()) if w.has_method("staggered") else false
		game.player.reset_to(wpos + Vector3(0.0, 0.5, 2.5), Vector3.ZERO)
		var vel_before := float(game.player.state.velocity.y)
		var counters_before := int(w.counters) if "counters" in w else 0
		var peak_vel_y := vel_before
		for _t in 90:
			await Util.step_physics(tree, 1)
			peak_vel_y = maxf(peak_vel_y, float(game.player.state.velocity.y))
			if (int(w.counters) if "counters" in w else 0) > counters_before or int(counter_hits["count"]) > 0:
				break
		var counters_after := int(w.counters) if "counters" in w else 0

		if w.has_signal("counter_hit") and w.counter_hit.is_connected(cb_counter):
			w.counter_hit.disconnect(cb_counter)
		w.queue_free()
		await Util.step_physics(tree, 1)

		var counter_fired := (counters_after > counters_before) or int(counter_hits["count"]) > 0
		var counter_dial := float(ChallengeDials.by_stage_or("warden.counter_damage_by_stage", int(wspec["stage"]), 0.0))
		var verdict := "pass"
		if not counter_fired:
			verdict = "dead_no_counterattack"
		elif bool(diamond_info["has_objective_diamond"]):
			verdict = "fail_concrete_diamond_mesh"
		results.append({
			"id": String(wspec["id"]),
			"stage": int(wspec["stage"]),
			"family": String(wspec["family"]),
			"variant": String(wspec["variant"]),
			"reached_stagger": reached_stagger,
			"counter_dial_default": Util.round_f(counter_dial),
			"counters_triggered": counters_after - counters_before,
			"counter_hits": int(counter_hits["count"]),
			"counter_damage": Util.round_f(float(counter_hits["dmg"])),
			"peak_player_vy": Util.round_f(peak_vel_y),
			"has_objective_diamond": bool(diamond_info["has_objective_diamond"]),
			"diamond_node": String(diamond_info["node_path"]),
			"verdict": verdict,
		})
	return results


static func _inspect_warden_diamond(warden: Node3D) -> Dictionary:
	var look = warden.look_node() if warden.has_method("look_node") else null
	if not is_instance_valid(look):
		return {"has_objective_diamond": false, "node_path": ""}
	var badge := (look as Node).get_node_or_null("Badge")
	if not is_instance_valid(badge):
		return {"has_objective_diamond": false, "node_path": ""}
	for child in badge.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh is QuadMesh and absf(mi.rotation.z - PI * 0.25) < 0.15:
				return {
					"has_objective_diamond": true,
					"node_path": Util.relative_path_str(mi, warden),
				}
	return {"has_objective_diamond": false, "node_path": ""}


static func _probe_bosses(tree: SceneTree, game: Node, plant: String) -> Array:
	var results: Array = []
	for bt in BOSS_TRIALS:
		var bid := String(bt["id"])
		var stage := int(bt["stage"])
		var phases: Array = bt["phases"]
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		await Util.wait_stage_ready(tree, game, stage)
		game.flow.enter_boss(Vector3.ZERO)
		await Util.step_frames(tree, 4, 3)

		var boss = game.ctx.boss
		if boss == null or not is_instance_valid(boss):
			results.append({"id": bid, "stage": stage, "verdict": "boss_missing"})
			continue

		var base_chain := _script_inheritance_chain(boss.get_script())
		var inherits_stub := base_chain.has(STUB_BOSS_PATH)

		var clamp_result := await _probe_early_phase_clamp(tree, game, boss, bid)
		var phase_diffs := await _probe_boss_phase_diffs(tree, game, boss, bid, phases)

		var issues: Array = []
		if inherits_stub:
			issues.append("inherits_stub_boss")
		if bool(clamp_result["clamped_under_3s"]):
			issues.append("phase_min_seconds_clamp")
		for pd in phase_diffs:
			if not bool(pd["active_delta"]):
				issues.append("phase_%d_inert" % int(pd["phase"]))

		var verdict := "pass" if issues.is_empty() else "fail"
		results.append({
			"id": bid,
			"stage": stage,
			"script_path": String(boss.get_script().resource_path) if boss.get_script() != null else "",
			"base_script_chain": base_chain,
			"inherits_stub_boss": inherits_stub,
			"early_phase_clamp": clamp_result,
			"phase_diffs": phase_diffs,
			"issues": issues,
			"verdict": verdict,
		})

		if boss.has_method("exit_arena"):
			boss.exit_arena()
		await Util.step_frames(tree, 2, 2)

	if Util.plant_has(plant, "behav_boss_stub"):
		var stub_script := load(STUB_BOSS_PATH) as Script
		var chain := _script_inheritance_chain(stub_script)
		results.append({
			"id": "planted_stub_boss",
			"stage": 2,
			"script_path": STUB_BOSS_PATH,
			"base_script_chain": chain,
			"inherits_stub_boss": chain.has(STUB_BOSS_PATH),
			"early_phase_clamp": {"clamped_under_3s": false},
			"phase_diffs": [],
			"issues": ["inherits_stub_boss"],
			"planted": true,
			"verdict": "fail",
		})
	if Util.plant_has(plant, "behav_boss_phase_clamp"):
		results.append({
			"id": "planted_clamp_boss",
			"stage": 2,
			"script_path": "res://src/boss/boss.gd",
			"base_script_chain": ["res://src/boss/boss.gd"],
			"inherits_stub_boss": false,
			"early_phase_clamp": {
				"clamped_under_3s": true,
				"elapsed_s": 1.5,
				"phase_before": 1,
				"phase_after": 1,
				"hold_left_s": 26.5,
				"planted": true,
			},
			"phase_diffs": [],
			"issues": ["phase_min_seconds_clamp"],
			"planted": true,
			"verdict": "fail",
		})
	return results


static func _script_inheritance_chain(script: Script) -> Array:
	var out: Array = []
	var cur: Script = script
	while cur != null:
		if cur.resource_path != "":
			out.append(cur.resource_path)
		cur = cur.get_base_script()
	return out


static func _probe_early_phase_clamp(tree: SceneTree, game: Node, boss: Node, bid: String) -> Dictionary:
	var phase_before := int(boss.phase) if "phase" in boss else 1
	var elapsed_before := float(boss.clock) if "clock" in boss else 0.0
	var chunks_before := -1
	if bid == "brindle":
		var hull = boss.ship.hull if is_instance_valid(boss.ship) and "hull" in boss.ship else boss.ship
		chunks_before = int(boss.chunks_left()) if boss.has_method("chunks_left") else 4
		var prev_smash = game.player.smash_landing
		for _i in 45:
			if boss.has_method("reeling") and boss.reeling():
				break
			if is_instance_valid(hull) and game.combat.has_method("strike"):
				game.player.smash_landing = hull
				game.combat.strike(hull, "slam", 400.0)
			await Util.step_physics(tree, 1)
		game.player.smash_landing = prev_smash
		var elapsed := float(boss.phase_clock) if "phase_clock" in boss else float(boss.clock)
		var phase_after := int(boss.phase) if "phase" in boss else 1
		var chunks_after := int(boss.chunks_left()) if boss.has_method("chunks_left") else chunks_before
		var is_reeling := bool(boss.reeling()) if boss.has_method("reeling") else false
		var mstate: Dictionary = boss.music_state() if boss.has_method("music_state") else {}
		var held := bool(mstate.get("held", false)) or is_reeling
		var clamped := elapsed < 3.0 and phase_after == phase_before and (held or chunks_after < chunks_before)
		return {
			"elapsed_s": Util.round_f(elapsed),
			"phase_before": phase_before,
			"phase_after": phase_after,
			"chunks_before": chunks_before,
			"chunks_after": chunks_after,
			"held": held,
			"clamped_under_3s": clamped,
		}
	else:
		var w = boss.get("warden")
		var prev_smash = game.player.smash_landing
		if is_instance_valid(w):
			chunks_before = int(w.chunks_left()) if w.has_method("chunks_left") else -1
			for _i in 60:
				if not is_instance_valid(w) or w.chunks_left() < chunks_before:
					break
				if game.combat.has_method("strike"):
					game.player.smash_landing = w
					game.combat.strike(w, "slam", 400.0)
				await Util.step_physics(tree, 1)
		game.player.smash_landing = prev_smash
		await Util.step_physics(tree, 2)
		var elapsed := float(boss.clock) - elapsed_before if "clock" in boss else 0.0
		var hold_active := bool(boss.hold_active()) if boss.has_method("hold_active") else false
		var hold_left := float(boss.hold_left()) if boss.has_method("hold_left") else 0.0
		var chunks_after := int(w.chunks_left()) if is_instance_valid(w) and w.has_method("chunks_left") else chunks_before
		var clamped := (elapsed < 3.0 and (hold_active or hold_left > 0.1))
		return {
			"elapsed_s": Util.round_f(elapsed),
			"phase_before": phase_before,
			"chunks_before": chunks_before,
			"chunks_after": chunks_after,
			"hold_active": hold_active,
			"hold_left_s": Util.round_f(hold_left),
			"clamped_under_3s": clamped,
		}


static func _probe_boss_phase_diffs(tree: SceneTree, _game: Node, boss: Node, bid: String, phases: Array) -> Array:
	var out: Array = []
	for p in phases:
		var p_int := int(p)
		if bid != "brindle" and p_int > 1 and boss.has_method("jump_to_phase"):
			boss.jump_to_phase(p_int)
			await Util.step_physics(tree, 2)
		elif bid == "brindle" and p_int > 1 and boss.has_method("jump_to_phase"):
			boss.jump_to_phase(p_int)
			await Util.step_physics(tree, 2)
		var attacks_before := int(boss.attack_count) if "attack_count" in boss else 0
		var pos_before := Vector3.ZERO
		var actor = boss.ship if bid == "brindle" and "ship" in boss else boss.get("warden")
		if is_instance_valid(actor):
			pos_before = (actor as Node3D).global_position
		var hazards_peak := 0
		for _t in 225:
			await Util.step_physics(tree, 1)
			if boss.has_method("active_hazards"):
				hazards_peak = maxi(hazards_peak, (boss.active_hazards() as Array).size())
			if "attacks" in boss and boss.attacks is Array:
				hazards_peak = maxi(hazards_peak, (boss.attacks as Array).size())
			var cur_atk := (int(boss.attack_count) if "attack_count" in boss else 0) - attacks_before
			var cur_pos := (actor as Node3D).global_position if is_instance_valid(actor) else pos_before
			if cur_atk > 0 or hazards_peak > 0 or cur_pos.distance_to(pos_before) > 0.25:
				break
		var attacks_after := int(boss.attack_count) if "attack_count" in boss else 0
		var pos_after := (actor as Node3D).global_position if is_instance_valid(actor) else pos_before
		var move_d := pos_after.distance_to(pos_before)
		var atk_d := attacks_after - attacks_before
		out.append({
			"phase": p_int,
			"attack_count_delta": atk_d,
			"hazards_peak": hazards_peak,
			"locomotion_delta_m": Util.round_f(move_d),
			"active_delta": atk_d > 0 or hazards_peak > 0 or move_d > 0.2,
		})
	return out


static func _diff_dict(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for k in a:
		if not b.has(k) or a[k] != b[k]:
			out[k] = {"ctrl": a[k], "trt": b.get(k, null)}
	for k in b:
		if not a.has(k):
			out[k] = {"ctrl": null, "trt": b[k]}
	return out
