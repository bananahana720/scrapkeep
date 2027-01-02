extends RefCounted

const WardenBody := preload("res://src/combat/warden.gd")
const Util := preload("res://tools/alpha_gate/probe_util.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const Roster := preload("res://src/combat/roster.gd")
const ChallengeDials := preload("res://src/core/challenge_dials.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Parts := preload("res://src/build/parts.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Director := preload("res://src/world/director.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")

const WARDEN_SPECS := [
	{"id": "warden_s1_reactor", "stage": 1, "family": Roster.REACTOR, "variant": ""},
	{"id": "warden_s2_meltdown", "stage": 2, "family": Roster.REACTOR, "variant": "meltdown"},
	{"id": "warden_s3_swarm", "stage": 3, "family": Roster.SWARM, "variant": ""},
	{"id": "warden_s4_brood", "stage": 4, "family": Roster.SWARM, "variant": "brood"},
	{"id": "warden_s5_mind", "stage": 5, "family": Roster.MIND, "variant": ""},
	{"id": "warden_s6_choir", "stage": 6, "family": Roster.MIND, "variant": "choir"},
]

const BOSS_TRIALS := [
	{"id": "brindle", "stage": 2, "phases": [1, 2, 3, 4]},
	{"id": "waking", "stage": 4, "phases": [1, 2, 3, 4]},
	{"id": "mind", "stage": 6, "phases": [1, 2, 3, 4]},
]

# A part that moves less than this is a tremble, not something a player sees at the size of a boss.
const PART_MOVES_M := 0.5
const THREAT_S := 6.0
const CALM_MOST_S := 10.0
const STUB_BOSS_FILE := "stub_boss.gd"
const AFFIX_SIM_TICKS := 360


class PlantedClamp extends "res://src/boss/boss.gd":
	func _maybe_turn_phase() -> void:
		if phase_clock >= 20.0:
			super()


# A park with one place for a selling rack.
class OneSpot:
	var ring_spots: Array[Dictionary] = []

	func _init(at: Vector3) -> void:
		ring_spots.append({"kind": HookRacks.LINE, "at": Vector2(at.x, at.z), "facing": Vector3.BACK})

	func map_for(_stage: int) -> OneSpot:
		return self


static func run(tree: SceneTree, game: Node, plant := "") -> Dictionary:
	game.ctx.calm = false
	var contracts := await _probe_contracts(tree, game)
	var meta_rows := _probe_meta_option_rows(game)
	game.ctx.calm = true
	var affixes_pack := await _probe_elite_affixes(tree, game)
	var wardens := await _probe_wardens(tree, game)
	game.ctx.calm = false
	var bosses := await _probe_bosses(tree, game, plant)
	return {
		"contracts": contracts,
		"meta_options": meta_rows,
		"elite_affixes": affixes_pack["affixes"],
		"elite_affixes_director_default_tier": affixes_pack["director_default_tier"],
		"wardens": wardens,
		"bosses": bosses,
	}


static func _probe_contracts(tree: SceneTree, game: Node) -> Array:
	var results: Array = []
	var prev_bot := bool(game.bot_driven)
	game.bot_driven = false
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await Util.wait_stage_ready(tree, game, 1, 120, false)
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
		game.ctx.profile.camp_set(MetaOptions.CAMP_OVERRIDES_KEY, {"active": []})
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
	var Probe := load("res://tools/alpha_gate/behavioral_probe.gd")
	assert(game.build != null and game.build.racks != null, "contract probe requires game.build.racks")
	assert(game.build.gates != null, "contract probe requires game.build.gates")
	assert(game.world != null and game.world.director != null, "contract probe requires game.world.director")

	if game.ctx.profile != null:
		var unlock: Dictionary = MetaOptions.OVERRIDE_CODES[cid].get("unlock", {})
		if unlock.has("order"):
			game.ctx.profile.settle(MetaOptions.ORDER_SETTLE_PREFIX + String(unlock["order"]))
		game.ctx.profile.camp_set(MetaOptions.CAMP_OVERRIDES_KEY, {"active": [cid]} if enabled else {"active": []})
	game.run.extra["overrides"] = [cid] if enabled else []
	await Probe.reset_trial_arena(tree, game, origin, pilot)
	if game.flow.get("start_card") != null:
		game.flow.start_card.visible = false
	game.build.recompute(true)
	await Util.step_physics(tree, 2)

	var upside := {}
	var downside := {}
	match cid:
		"code_glass_rail":
			downside["base_max_hp"] = Util.round_f(float(game.run.base_max_hp()))
			var dpos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 4.0)) + 1.0, origin.z - 4.0)
			var dummy: Node3D = game.combat.spawn_enemy("chaser", dpos)
			await Util.step_physics(tree, 1)
			var hp_before := float(dummy.get("hp")) if is_instance_valid(dummy) and "hp" in dummy else 0.0
			assert(is_instance_valid(dummy) and game.combat.has_method("strike"), "combat.strike missing")
			game.combat.strike(dummy, "slam", 20.0)
			await Util.step_physics(tree, 1)
			var hp_after := float(dummy.get("hp")) if is_instance_valid(dummy) and "hp" in dummy else 0.0
			upside["slam_damage"] = Util.round_f(hp_before - hp_after)
			if is_instance_valid(dummy):
				dummy.queue_free()
		"code_single_docket":
			var seed_part := ""
			var target_maker := ""
			for pid in Parts.CATALOGUE:
				var mk := String(MakerSets.maker_of(pid))
				if mk != "":
					seed_part = String(pid)
					target_maker = mk
					break
			if seed_part != "":
				game.run.parts.append(seed_part)
				game.build.recompute(true)
			var makers_seen: Array = []
			var focused_hits := 0
			var racks: HookRacks = game.build.racks
			for hook: HookRacks.Hook in racks.hang_shop(origin, Vector3.BACK, 1).hooks.slice(0, 2):
				var mk := String(MakerSets.maker_of(String(hook.row["id"])))
				makers_seen.append(mk)
				if mk == target_maker and target_maker != "":
					focused_hits += 1
			racks.clear()
			upside["focused_maker_hits"] = focused_hits
			upside["rack_makers"] = makers_seen

			var map = game.ctx.terrain.map_for(1)
			var graph = ParkGraph.read("res://assets/park/park_dam/graph.bin")
			assert(map != null and graph != null, "park_dam map/graph required for TradePockets.stage_site")
			var pool := TradePockets.candidates(graph, map)
			assert(not pool.is_empty(), "TradePockets.candidates returned empty pool")
			var prev_mem: Dictionary = game.run.trade_memory.duplicate(true)
			var safe_count := 0
			for s in 30:
				game.run.trade_memory = TradePockets.memory()
				var spec := TradePockets.stage_site(graph, map, game.run, 700 + s, pool)
				if not spec.is_empty() and String(spec.get("trade", {}).get("family", "")) == "safe":
					safe_count += 1
			game.run.trade_memory = prev_mem
			downside["safe_kindness_draws"] = safe_count
		"code_full_roster":
			if game.build.gates.is_open():
				game.build.gates.close()
			var offer_box := {"count": 0}
			var cb_offer := func(offers: Array): offer_box["count"] = offers.size()
			game.events.reward_offered.connect(cb_offer)
			game.events.flow_changed.emit("gates")
			await Util.step_physics(tree, 1)
			game.events.reward_offered.disconnect(cb_offer)
			upside["warden_gate_offers"] = int(offer_box["count"])
			if game.build.gates.is_open():
				game.build.gates.close()
			game.events.flow_changed.emit("play")
			await Util.step_physics(tree, 1)

			var dir = game.world.director
			dir.arrivals.clear()
			await Util.step_physics(tree, 1)
			var ball_v2 := Vector2(origin.x, origin.z)
			var elite_arrivals := 0
			var total_arrivals := 0
			var affixed_arrivals := 0
			for _step in 24:
				dir.advance(1.5, 0, ball_v2, Vector2.ZERO, Vector2(0.0, -1.0))
				if not dir.arrivals.is_empty():
					for arr in dir.arrivals:
						total_arrivals += 1
						if bool(arr.get("elite", false)):
							elite_arrivals += 1
						if String(arr.get("affix", "")) != "":
							affixed_arrivals += 1
					break
			dir.arrivals.clear()
			downside["elite_arrivals"] = elite_arrivals
			downside["affixed_arrivals"] = affixed_arrivals
			downside["all_packs_elite_flag"] = bool(dir.all_packs_elite)
		"code_cut_governor":
			var cruise: float = float(game.tuning.f("cruise"))
			var gy0 := float(game.ctx.terrain.height(origin.x, origin.z))
			var settled_origin := Vector3(origin.x, gy0 + 0.56, origin.z)
			game.player.reset_to(settled_origin, Vector3.ZERO)
			for _s in 30:
				await Util.step_physics(tree, 1)
				if bool(game.player.state.grounded):
					break
			var air_pos := settled_origin + Vector3(0.0, 6.0, 0.0)
			game.player.reset_to(air_pos, Vector3(0.0, 1.0, -(cruise + 6.0)))
			game.player.state.grounded = false
			game.player.state.air_actions = 0
			await Util.step_physics(tree, 3)
			upside["air_actions_refilled"] = int(game.player.state.air_actions)

			var prev_src = game.player.source
			var brake_script := preload("res://src/movement/intent.gd").Scripted.new()
			brake_script.hold["brake_held"] = true
			game.player.source = brake_script
			game.player.reset_to(settled_origin, Vector3.ZERO)
			for _s in 40:
				await Util.step_physics(tree, 1)
				if bool(game.player.state.grounded) and Vector2(game.player.state.velocity.x, game.player.state.velocity.z).length() < cruise * 0.2:
					break
			var hp_before := float(game.run.hp)
			for _t in 60:
				await Util.step_physics(tree, 1)
			downside["stall_hp_lost"] = Util.round_f(hp_before - float(game.run.hp))
			game.player.source = prev_src
		"code_open_manifest":
			game.build.loot_rng.seed = 40317
			var parts_before := int(game.run.parts.size())
			for _i in 25:
				game.events.enemy_killed.emit("chaser", origin, 10)
			for _j in 20:
				game.events.world_fact.emit("wall_crumbled", origin)
			await Util.step_physics(tree, 2)
			upside["wreck_parts_gained"] = int(game.run.parts.size()) - parts_before

			var racks: HookRacks = game.build.racks
			racks.lay_out(OneSpot.new(origin), 1)
			racks.step(origin + Vector3(0.0, 40.0, 0.0), Vector3.ZERO, 0.0)
			# The run's first rack gives a pick, then turns over and sells.
			downside["racks_selling"] = racks.racks.filter(func(rack: HookRacks.Rack) -> bool: return rack.kind == HookRacks.PART or rack.sells_next).size()
			racks.clear()
		"code_double_shift":
			game.build.scrap_rng.seed = 40317
			game.build.scrap.clear()
			var scrap_before := int(game.build.scrap.count())
			var cogs_before := int(game.build.scrap.cog_value())
			game.events.enemy_killed.emit("chaser", origin, 20)
			await Util.step_physics(tree, 1)
			upside["per_kill_scrap_pieces"] = int(game.build.scrap.count()) - scrap_before
			upside["per_kill_cog_value"] = int(game.build.scrap.cog_value()) - cogs_before
			game.build.scrap.clear()

			var dir = game.world.director
			var test_pack := 98765
			var before_enemies := tree.get_nodes_in_group("enemy")
			var before_ids := {}
			for e in before_enemies:
				if is_instance_valid(e):
					before_ids[e.get_instance_id()] = true
			var target_v2 := Vector2(origin.x, origin.z - 28.0)
			dir.arrivals.append({
				"kind": Director.KIND_NAMES.find("chaser"),
				"at": target_v2,
				"left": 0.001,
				"pack": test_pack,
				"requested": true,
			})
			await Util.step_physics(tree, 3)
			var spawned_count := 0
			var avg_hp := 0.0
			for e in tree.get_nodes_in_group("enemy"):
				if is_instance_valid(e) and not before_ids.has(e.get_instance_id()) and int(e.get_meta("pack_seq", -1)) == test_pack:
					spawned_count += 1
					avg_hp += float(e.get("hp")) if "hp" in e else 0.0
					e.queue_free()
			if spawned_count > 0:
				avg_hp /= float(spawned_count)
			await Util.step_physics(tree, 1)
			downside["wave_spawned_count"] = spawned_count
			downside["spawned_enemy_hp"] = Util.round_f(avg_hp)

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


static func _probe_director_default_tier_affixes(game: Node) -> Dictionary:
	var tier_zero := func() -> int: return 0
	var out := {}
	for entry in [["stage1_t0", 1, 1], ["world2_stage3", 3, 2]]:
		var label := String(entry[0])
		var stg := int(entry[1])
		var dir := Director.new()
		dir.set_run_tier_reader(tier_zero)
		dir.author(game.ctx.stages.of(stg), game.ctx.stages)
		dir.world = int(game.ctx.stages.world_of(stg))
		dir.dial_stage = stg
		var found_affixed := false
		var found_elite := false
		for _step in 60:
			dir.advance(1.0, 0, Vector2.ZERO, Vector2.ZERO, Vector2(0.0, -1.0))
			for arr in dir.arrivals:
				if bool(arr.get("elite", false)):
					found_elite = true
				if String(arr.get("affix", "")) != "":
					found_affixed = true
			if found_affixed:
				break
		out[label + "_affixed"] = found_affixed
		out[label + "_elite_seen"] = found_elite
	out["normal_eligible_stage1_t0"] = EliteAffixes.normal_eligible(1, 0.0)
	out["normal_eligible_stage2_t0"] = EliteAffixes.normal_eligible(2, 0.0)
	return out


static func _affix_is_attached(enemy: Node3D, aid: String) -> bool:
	if not is_instance_valid(enemy):
		return false
	if enemy.has_meta("elite_affix") and String(enemy.get_meta("elite_affix")) == aid:
		return true
	if "affix" in enemy and enemy.affix is Dictionary:
		var af: Dictionary = enemy.affix
		if not af.is_empty():
			var row: Dictionary = EliteAffixes.row(aid)
			return String(af.get("behaviour", "")) == String(row.get("behaviour", ""))
	return false


static func _simulate_enemy_affix_group(
	tree: SceneTree,
	game: Node,
	specs: Array,
	origin: Vector3,
	aid: String,
	biome: int
) -> Dictionary:
	var Probe := load("res://tools/alpha_gate/behavioral_probe.gd")
	var pilot: Resource = ClassDef.all()[0]
	await Probe.reset_trial_arena(tree, game, origin, pilot)

	var actors := {}
	var per_class := {}
	var connections: Array = []
	for spec in specs:
		var ekind := String(spec["kind"])
		var off: Vector3 = spec["offset"]
		var pos := Vector3(origin.x + off.x, float(game.ctx.terrain.height(origin.x + off.x, origin.z + off.z)) + 1.0, origin.z + off.z)
		var e: Node3D = game.combat.spawn_enemy(ekind, pos, "")
		if not is_instance_valid(e):
			per_class[ekind] = {"attached": false, "error": "spawn_failed"}
			continue
		var applied := EliteAffixes.apply_to_enemy(e, aid, biome) if aid != "" else false
		actors[ekind] = e
		var rec := {
			"applied": applied,
			"attached": false,
			"has_cue_rig": false,
			"hit_count": 0,
			"hit_dmg": 0.0,
			"landed_seen": {},
			"tele_tags": {},
			"affix_attacks": 0,
			"peak_shots": 0,
			"peak_zones": 0,
			"reactive_delta": 0,
			"death_delta": 0,
		}
		var cb_hit := func(amt: float, _shove: Vector3):
			rec["hit_count"] = int(rec["hit_count"]) + 1
			rec["hit_dmg"] = float(rec["hit_dmg"]) + amt
		if e.has_signal("hit_player"):
			e.hit_player.connect(cb_hit)
			connections.append([e, cb_hit])
		per_class[ekind] = rec

	await Util.step_physics(tree, 1)
	for ekind in actors:
		var raw_e = actors[ekind]
		if is_instance_valid(raw_e):
			var e := raw_e as Node3D
			per_class[ekind]["attached"] = _affix_is_attached(e, aid) if aid != "" else false
			per_class[ekind]["has_cue_rig"] = e.find_child("EliteAffixRig", true, false) != null

	var field = game.build.field if game.build != null else null
	var peak_shots := 0
	var peak_zones := 0

	for tick in AFFIX_SIM_TICKS:
		game.run.hp = game.run.max_hp
		if tick % 45 == 0:
			var anchor_pt := origin
			if actors.size() == 1:
				var raw_sole = actors.values()[0]
				if is_instance_valid(raw_sole):
					anchor_pt = (raw_sole as Node3D).global_position + Vector3(0.0, 0.0, 4.2)
			var p_at := Vector3(anchor_pt.x, float(game.ctx.terrain.height(anchor_pt.x, anchor_pt.z)) + 1.0, anchor_pt.z)
			game.player.reset_to(p_at, Vector3.ZERO)
		await Util.step_physics(tree, 1)
		for ekind in actors:
			var raw_e = actors[ekind]
			if not is_instance_valid(raw_e):
				continue
			var e := raw_e as Node3D
			var rec: Dictionary = per_class[ekind]
			if "landed_attack" in e and String(e.landed_attack) != "":
				(rec["landed_seen"] as Dictionary)[String(e.landed_attack)] = true
			if e.has_method("telegraph"):
				var tele = e.telegraph()
				if is_instance_valid(tele) and "mechanic_tag" in tele and String(tele.mechanic_tag) != "":
					(rec["tele_tags"] as Dictionary)[String(tele.mechanic_tag)] = true
		peak_shots = maxi(peak_shots, tree.get_nodes_in_group("enemy_shot").size())
		if field != null and field.has_method("zone_count"):
			peak_zones = maxi(peak_zones, int(field.zone_count()))

	for ekind in actors:
		var raw_e = actors[ekind]
		var rec: Dictionary = per_class[ekind]
		rec["peak_shots"] = peak_shots
		rec["peak_zones"] = peak_zones
		if is_instance_valid(raw_e):
			var e := raw_e as Node3D
			var hits_r := int(rec["hit_count"])
			var shots_r := tree.get_nodes_in_group("enemy_shot").size()
			var zones_r := int(field.zone_count()) if field != null and field.has_method("zone_count") else 0
			if game.combat.has_method("strike"):
				game.combat.strike(e, "weapon", 10.0)
			await Util.step_physics(tree, 4)
			rec["reactive_delta"] = (
				(int(rec["hit_count"]) - hits_r)
				+ maxi(0, tree.get_nodes_in_group("enemy_shot").size() - shots_r)
				+ maxi(0, (int(field.zone_count()) if field != null and field.has_method("zone_count") else 0) - zones_r)
			)
			var hits_d := int(rec["hit_count"])
			var shots_d := tree.get_nodes_in_group("enemy_shot").size()
			var zones_d := int(field.zone_count()) if field != null and field.has_method("zone_count") else 0
			if is_instance_valid(raw_e) and game.combat.has_method("strike"):
				game.combat.strike(raw_e as Node3D, "slam", 9999.0)
			await Util.step_physics(tree, 4)
			rec["death_delta"] = (
				(int(rec["hit_count"]) - hits_d)
				+ maxi(0, tree.get_nodes_in_group("enemy_shot").size() - shots_d)
				+ maxi(0, (int(field.zone_count()) if field != null and field.has_method("zone_count") else 0) - zones_d)
			)
			if is_instance_valid(raw_e) and "affix_attacks" in (raw_e as Node3D):
				rec["affix_attacks"] = int((raw_e as Node3D).get("affix_attacks"))

	for pair in connections:
		var raw_ce = pair[0]
		var cb: Callable = pair[1]
		if is_instance_valid(raw_ce) and (raw_ce as Node).has_signal("hit_player") and (raw_ce as Node).hit_player.is_connected(cb):
			(raw_ce as Node).hit_player.disconnect(cb)
	for ekind in actors:
		var raw_fe = actors[ekind]
		if is_instance_valid(raw_fe):
			(raw_fe as Node).queue_free()
	for shot in tree.get_nodes_in_group("enemy_shot"):
		if is_instance_valid(shot):
			shot.queue_free()
	await Util.step_physics(tree, 1)

	var out := {}
	for ekind in per_class:
		var rec: Dictionary = per_class[ekind]
		out[ekind] = {
			"applied": bool(rec.get("applied", false)),
			"attached": bool(rec.get("attached", false)),
			"has_cue_rig": bool(rec.get("has_cue_rig", false)),
			"affix_attacks": int(rec.get("affix_attacks", 0)),
			"landed_attacks": (rec.get("landed_seen", {}) as Dictionary).keys(),
			"telegraph_tags": (rec.get("tele_tags", {}) as Dictionary).keys(),
			"hit_count": int(rec.get("hit_count", 0)),
			"hit_dmg": Util.round_f(float(rec.get("hit_dmg", 0.0))),
			"peak_shots": int(rec.get("peak_shots", 0)),
			"peak_zones": int(rec.get("peak_zones", 0)),
			"reactive_delta": int(rec.get("reactive_delta", 0)),
			"death_delta": int(rec.get("death_delta", 0)),
		}
	return out


static func _probe_elite_affixes(tree: SceneTree, game: Node) -> Dictionary:
	var results: Array = []
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await Util.wait_stage_ready(tree, game, 1, 120, false)
	var director_summary := _probe_director_default_tier_affixes(game)
	var base: Vector3 = game.ctx.terrain.spawn_point(1)
	var gy := float(game.ctx.terrain.height(base.x, base.z))
	var origin := Vector3(base.x, gy + 1.0, base.z)
	var brute_specs := [{"kind": "plated_brute", "offset": Vector3(0.0, 0.0, -4.5)}]
	var non_brute_specs := [
		{"kind": "chaser", "offset": Vector3(0.0, 0.0, -4.5)},
		{"kind": "drill_crew", "offset": Vector3(4.5, 0.0, 0.0)},
		{"kind": "lobber", "offset": Vector3(-8.0, 0.0, -4.5)},
	]
	var test_classes := ["plated_brute", "chaser", "drill_crew", "lobber"]

	var ctrl_by_class := {}
	ctrl_by_class.merge(await _simulate_enemy_affix_group(tree, game, brute_specs, origin, "", 1), true)
	ctrl_by_class.merge(await _simulate_enemy_affix_group(tree, game, non_brute_specs, origin, "", 1), true)

	var ids := EliteAffixes.ROWS.keys()
	ids.sort()
	for aid in ids:
		var row: Dictionary = EliteAffixes.ROWS[aid]
		var biome := int(row.get("biome", 1))
		var expected_behav := String(row.get("behaviour", ""))
		var expected_tag := String(row.get("mechanic_tag", ""))
		var trt_by_class := {}
		trt_by_class.merge(await _simulate_enemy_affix_group(tree, game, brute_specs, origin, String(aid), biome), true)
		trt_by_class.merge(await _simulate_enemy_affix_group(tree, game, non_brute_specs, origin, String(aid), biome), true)

		var class_outcomes := {}
		var brute_attached := false
		var brute_behavior := false
		var non_brute_attached := false
		var non_brute_behavior := false

		for ekind in test_classes:
			var ctrl_c: Dictionary = ctrl_by_class[ekind]
			var trt_c: Dictionary = trt_by_class[ekind]
			var attached := bool(trt_c.get("attached", false))
			var trt_landed: Array = trt_c.get("landed_attacks", [])
			var ctrl_landed: Array = ctrl_c.get("landed_attacks", [])
			var trt_tags: Array = trt_c.get("telegraph_tags", [])
			var ctrl_tags: Array = ctrl_c.get("telegraph_tags", [])
			var new_attack_pattern := (
				int(trt_c.get("affix_attacks", 0)) > int(ctrl_c.get("affix_attacks", 0))
				or (expected_behav != "" and trt_landed.has(expected_behav) and not ctrl_landed.has(expected_behav))
				or (expected_tag != "" and trt_tags.has(expected_tag) and not ctrl_tags.has(expected_tag))
				or int(trt_c.get("peak_zones", 0)) > int(ctrl_c.get("peak_zones", 0))
				or int(trt_c.get("reactive_delta", 0)) > int(ctrl_c.get("reactive_delta", 0))
				or int(trt_c.get("death_delta", 0)) > int(ctrl_c.get("death_delta", 0))
			)
			if ekind == "plated_brute":
				brute_attached = attached
				brute_behavior = attached and new_attack_pattern
			else:
				if attached:
					non_brute_attached = true
				if attached and new_attack_pattern:
					non_brute_behavior = true
			class_outcomes[ekind] = {
				"affix_attached": attached,
				"has_cue_rig": bool(trt_c.get("has_cue_rig", false)),
				"affix_attacks": int(trt_c.get("affix_attacks", 0)),
				"landed_attacks": trt_landed,
				"telegraph_tags": trt_tags,
				"behavioral_delta": new_attack_pattern,
			}

		var verdict := "pass"
		if not brute_attached and not non_brute_attached:
			verdict = "fail_not_applied"
		elif brute_behavior and not non_brute_behavior:
			verdict = "fail_brute_only_no_non_brute_behavior"
		elif not brute_behavior and not non_brute_behavior:
			verdict = "stat_only_no_behavior"
		elif not brute_behavior:
			verdict = "fail_missing_brute_behavior"

		results.append({
			"affix_id": String(aid),
			"name": String(row.get("name", aid)),
			"biome": biome,
			"brute_attached": brute_attached,
			"brute_behavior": brute_behavior,
			"non_brute_attached": non_brute_attached,
			"non_brute_behavior": non_brute_behavior,
			"verdict": verdict,
			"class_outcomes": class_outcomes,
		})
	return {
		"affixes": results,
		"director_default_tier": director_summary,
	}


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

		var body: WardenBody = w
		var counter_hits := {"count": 0, "dmg": 0.0}
		var cb_counter := func(amt: float, _shove: Vector3):
			if body.big_name != "warden_counter":
				return
			counter_hits["count"] = int(counter_hits["count"]) + 1
			counter_hits["dmg"] = float(counter_hits["dmg"]) + amt
		var _joined := body.hit_player.connect(cb_counter)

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

		body.hit_player.disconnect(cb_counter)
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


static func _grade_boss_record(
	bid: String,
	stage: int,
	script_path: String,
	base_chain: Array,
	clamp_result: Dictionary,
	phase_diffs: Array
) -> Dictionary:
	var inherits_stub := base_chain.any(func(path): return String(path).get_file() == STUB_BOSS_FILE)
	var issues: Array = []
	if inherits_stub:
		issues.append("inherits_stub_boss")
	if bool(clamp_result.get("clamped_under_3s", false)):
		issues.append("phase_min_seconds_clamp")
	for pd in phase_diffs:
		if not bool(pd["active_delta"]):
			issues.append("phase_%d_inert" % int(pd["phase"]))
	return {
		"id": bid,
		"stage": stage,
		"script_path": script_path,
		"base_script_chain": base_chain,
		"inherits_stub_boss": inherits_stub,
		"early_phase_clamp": clamp_result,
		"phase_diffs": phase_diffs,
		"issues": issues,
		"verdict": "pass" if issues.is_empty() else "fail",
	}


static func _probe_bosses(tree: SceneTree, game: Node, plant: String) -> Array:
	var results: Array = []
	for bt in BOSS_TRIALS:
		var bid := String(bt["id"])
		var stage := int(bt["stage"])
		var phases: Array = bt["phases"]
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		await Util.wait_stage_ready(tree, game, stage, 120, false)
		game.flow.enter_boss(Vector3.ZERO)
		await Util.step_frames(tree, 4, 3)

		var boss = game.ctx.boss
		if boss == null or not is_instance_valid(boss):
			results.append({"id": bid, "stage": stage, "verdict": "boss_missing"})
			continue

		var base_chain := _script_inheritance_chain(boss.get_script())
		var clamp_result := await _probe_early_phase_clamp(tree, game, boss, bid)
		boss.exit_arena()
		await Util.step_physics(tree, 2)
		boss.enter_arena(Vector3.ZERO)
		var phase_diffs := await _probe_boss_phase_diffs(tree, game, boss, bid, phases)
		var script_path := String(boss.get_script().resource_path) if boss.get_script() != null else ""
		results.append(_grade_boss_record(bid, stage, script_path, base_chain, clamp_result, phase_diffs))

		if boss.has_method("exit_arena"):
			boss.exit_arena()
		await Util.step_frames(tree, 2, 2)

	if Util.plant_has(plant, "behav_boss_stub"):
		var path := "user://" + STUB_BOSS_FILE
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string("extends Node\n")
		file.close()
		var dyn := GDScript.new()
		dyn.source_code = "extends \"%s\"\n" % path
		var err := dyn.reload()
		assert(err == OK, "planted stub boss GDScript failed to compile: %d" % err)
		var chain := _script_inheritance_chain(dyn)
		DirAccess.remove_absolute(path)
		results.append(_grade_boss_record("planted_stub_boss", 2, "<dynamic>", chain, {"clamped_under_3s": false}, []))

	if Util.plant_has(plant, "behav_boss_dead_phase"):
		# One phase of a boss who moves about, and one of a boss who keeps his place.
		for row in [["planted_frozen_boss", "brindle", 2, 3, "frozen"], ["planted_unseen_boss", "mind", 6, 2, "hidden"],
				["planted_frozen_finale", "mind", 6, 4, "frozen"], ["planted_unseen_opening", "waking", 4, 1, "hidden"]]:
			game.flow.enter_stage(row[2], Vector3.ZERO, false)
			await Util.wait_stage_ready(tree, game, row[2], 120, false)
			game.flow.enter_boss(Vector3.ZERO)
			await Util.step_frames(tree, 4, 3)
			var dead := await _probe_boss_phase_diffs(tree, game, game.ctx.boss, row[1], [row[3]], row[4])
			game.ctx.boss.exit_arena()
			await Util.step_frames(tree, 2, 2)
			results.append(_grade_boss_record(row[0], row[2], "res://src/boss/boss.gd", [], {"clamped_under_3s": false}, dead))

	if Util.plant_has(plant, "behav_boss_phase_clamp"):
		game.flow.enter_stage(2, Vector3.ZERO, false)
		await Util.wait_stage_ready(tree, game, 2, 120, false)
		game.flow.enter_boss(Vector3.ZERO)
		await Util.step_frames(tree, 4, 3)
		var live = game.ctx.boss
		live.exit_arena()
		var planted := PlantedClamp.new()
		game.ctx.root.add_child(planted)
		planted.setup(game.ctx)
		planted.enter_arena(Vector3.ZERO)
		var clamped_run := await _probe_early_phase_clamp(tree, game, planted, "brindle")
		planted.exit_arena()
		await Util.step_frames(tree, 2, 2)
		planted.enter_arena(Vector3.ZERO)
		planted.phase_clock = 99.0
		var bypassed_run := await _probe_early_phase_clamp(tree, game, planted, "brindle")
		planted.exit_arena()
		game.ctx.boss = live
		planted.queue_free()
		await Util.step_frames(tree, 2, 2)

		var combined_clamp := clamped_run.duplicate(true)
		combined_clamp["bypassed_clamped_under_3s"] = bool(bypassed_run.get("clamped_under_3s", true))
		combined_clamp["bypassed_phase_after"] = int(bypassed_run.get("phase_after", 1))
		results.append(_grade_boss_record("planted_clamp_boss", 2, "res://src/boss/boss.gd", ["res://src/boss/boss.gd"], combined_clamp, []))
	return results


static func _script_inheritance_chain(script: Script) -> Array:
	var out: Array = []
	var cur: Script = script
	while cur != null:
		if cur.resource_path != "":
			out.append(cur.resource_path)
		cur = cur.get_base_script()
	return out


# Takes the boss's first piece the way his own rules do, and asks that the next phase starts at once. A phase that does
# not start counts as held back, whatever the pieces say, so a boss who loses nothing here never passes unseen.
static func _probe_early_phase_clamp(tree: SceneTree, game: Node, boss: Node, bid: String) -> Dictionary:
	var phase_before := int(boss.phase)
	var chunks_before := int(boss.chunks_left() if bid == "brindle" else boss.warden.chunks_left())
	var start := Engine.get_physics_frames()
	match bid:
		"brindle":
			for _i in 45:
				if boss.reeling() or int(boss.phase) > phase_before:
					break
				boss.works.score(phase_before, boss.ship.global_position)
				await Util.step_physics(tree, 1)
		"waking":
			boss.floors.opening = 0
			game.player.reset_to(boss.arena_center() + Vector3.UP * (boss.floors.floor_height(1) - 4.0), Vector3.ZERO)
		"mind":
			boss.warden.posture_model().chunks = chunks_before - 1
	await Util.step_physics(tree, 2)
	return {
		"elapsed_s": Util.round_f(float(Engine.get_physics_frames() - start) / Engine.physics_ticks_per_second),
		"phase_before": phase_before,
		"phase_after": int(boss.phase),
		"chunks_before": chunks_before,
		"chunks_after": int(boss.chunks_left() if bid == "brindle" else boss.warden.chunks_left()),
		"clamped_under_3s": int(boss.phase) == phase_before,
	}


# Each phase has six seconds to threaten the ball and to move, before a player who looks at the boss. A phase that keeps
# its place by design names, in the boss's row, the drawn part that moves instead. One that opens calmly names its own
# seconds, and the drawn part that has to move before the six are over. "frozen" and "hidden" are planted: a boss who
# does nothing, and one whose named part cannot be seen.
static func _probe_boss_phase_diffs(tree: SceneTree, game: Node, boss: Node, bid: String, phases: Array, planted := "") -> Array:
	var out: Array = []
	var stands: Dictionary = Worlds.BOSSES[bid].get("stands", {})
	var opens: Dictionary = Worlds.BOSSES[bid].get("opens", {})
	for p in phases:
		game.run.hp = game.run.max_hp
		if p > 1:
			boss.jump_to_phase(p)
			await Util.step_physics(tree, 2)
		var actor: Node3D = boss.warden if bid != "brindle" else (boss.scooter if p == 4 else boss.ship)
		var start := actor.global_position
		var before := int(boss.get("attack_count")) if "attack_count" in boss else 0
		var hazards_peak := 0
		var travel := 0.0
		var part_travel := 0.0
		var part_from := {}
		var opening: Dictionary = opens.get(p, {})
		var limit_s := minf(float(opening.get("s", THREAT_S)), CALM_MOST_S)
		var shown := 0.0
		var shown_from := {}
		var threat_at := -1.0
		var active := false
		if planted == "frozen":
			boss.process_mode = Node.PROCESS_MODE_DISABLED
		# Allow for the arena intro and the full warning before a charge moves.
		for t in int(limit_s * Engine.physics_ticks_per_second):
			var look := actor.global_position - (game.player.shown_position() as Vector3)
			if look.length() > 1.0:
				game.ctx.camera.snap(look.normalized())
			await Util.step_physics(tree, 1)
			if not is_instance_valid(actor) or not boss.active() or boss.phase != p:
				break
			travel = maxf(travel, actor.global_position.distance_to(start))
			hazards_peak = maxi(hazards_peak, boss.active_hazards().size())
			var at_s := float(t + 1) / Engine.physics_ticks_per_second
			if hazards_peak > 0 and threat_at < 0.0:
				threat_at = at_s
			if not opening.is_empty() and t % 10 == 0 and at_s <= THREAT_S and threat_at < 0.0:
				shown = maxf(shown, _part_moved(tree, String(opening.shows), shown_from, planted == "hidden"))
			if stands.has(p):
				if t % 10 == 0:
					part_travel = maxf(part_travel, _part_moved(tree, String(stands[p]), part_from, planted == "hidden"))
				active = part_travel > PART_MOVES_M and hazards_peak > 0
			else:
				var chasing: bool = boss.scooter_landed() if bid == "brindle" else boss.warden.chunks_left() == 1
				active = hazards_peak > 0 and ((travel > 6.0 and chasing) if p == 4 else travel > 0.2)
			if active and not opening.is_empty() and shown <= PART_MOVES_M:
				active = false
			if active:
				break
		boss.process_mode = Node.PROCESS_MODE_INHERIT
		var after := int(boss.get("attack_count")) if "attack_count" in boss else 0
		out.append({
			"phase": p,
			"attack_count_delta": after - before,
			"hazards_peak": hazards_peak,
			"locomotion_delta_m": Util.round_f(travel),
			"threat_at_s": Util.round_f(threat_at),
			"opens_calmly": not opening.is_empty(),
			"shown_delta_m": Util.round_f(shown),
			"stands": stands.has(p),
			"part_delta_m": Util.round_f(part_travel),
			"active_delta": active,
		})
	return out


# How far the farthest corner of the named part, or of anything drawn under it, has moved since it was first seen.
static func _part_moved(tree: SceneTree, part: String, from: Dictionary, hide: bool) -> float:
	var most := 0.0
	for node in tree.root.find_children(part + "*", "Node3D", true, false):
		if hide:
			node.visible = false
		var drawn: Array = node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D:
			drawn.append(node)
		for mesh: MeshInstance3D in drawn:
			if mesh.mesh == null or not mesh.is_visible_in_tree():
				continue
			var box := mesh.get_aabb()
			var corners: Array = range(8).map(func(k): return mesh.global_transform * box.get_endpoint(k))
			var was: Array = from.get_or_add(mesh.get_instance_id(), corners)
			for k in 8:
				most = maxf(most, corners[k].distance_to(was[k]))
	return most


static func _diff_dict(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for k in a:
		if not b.has(k) or a[k] != b[k]:
			out[k] = {"ctrl": a[k], "trt": b.get(k, null)}
	for k in b:
		if not a.has(k):
			out[k] = {"ctrl": null, "trt": b[k]}
	return out
