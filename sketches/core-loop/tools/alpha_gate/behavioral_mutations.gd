extends RefCounted

const Util := preload("res://tools/alpha_gate/probe_util.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Parts := preload("res://src/build/parts.gd")
const Items := preload("res://src/build/items.gd")
const Panels := preload("res://src/build/panels.gd")
const Attachments := preload("res://src/build/attachments.gd")
const Relics := preload("res://src/build/relics.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Triggers := preload("res://src/build/triggers.gd")
const Intent := preload("res://src/movement/intent.gd")
const Palette := preload("res://src/core/palette.gd")


static func run(tree: SceneTree, game: Node, plant := "") -> Dictionary:
	var base: Vector3 = game.ctx.terrain.spawn_point(1)
	var gy := float(game.ctx.terrain.height(base.x, base.z))
	var origin := Vector3(base.x, gy + 1.0, base.z)
	var pilot: Resource = ClassDef.all()[0]

	var water_owner := "alpha_gate_water"
	var field = game.build.field if game.build != null else null
	if field != null and field.has_method("register_dynamic_material"):
		field.register_dynamic_material("water", water_owner, func(pt: Vector3) -> Dictionary:
			if pt.distance_to(origin) < 40.0:
				return {"material": "water", "point": pt, "radius": 40.0}
			return {})

	var micro_results: Array = []
	for pid in _sorted_keys(Parts.MICRO_MUTATIONS):
		var row: Dictionary = Parts.MICRO_MUTATIONS[pid]
		micro_results.append(await _probe_parts_micro(tree, game, pilot, origin, pid, row))

	for pid in _sorted_keys(Parts.FLAT_MICRO_MUTATIONS):
		var row: Dictionary = Parts.FLAT_MICRO_MUTATIONS[pid]
		micro_results.append(await _probe_flat_micro(tree, game, pilot, origin, pid, row))

	for pid in _sorted_keys(Parts.LENTICULAR_MUTATIONS):
		var row: Dictionary = Parts.LENTICULAR_MUTATIONS[pid]
		micro_results.append(await _probe_reaction_micro(tree, game, pilot, origin, "parts_lenticular", pid, pid, "part", row))

	for pid in _sorted_keys(Items.MICRO_MUTATIONS):
		var row: Dictionary = Items.MICRO_MUTATIONS[pid]
		micro_results.append(await _probe_reaction_micro(tree, game, pilot, origin, "items", pid, pid, "part", row))

	for pid in _sorted_keys(Panels.MICRO_MUTATIONS):
		var row: Dictionary = Panels.MICRO_MUTATIONS[pid]
		micro_results.append(await _probe_reaction_micro(tree, game, pilot, origin, "panels", pid, pid, "panel", row))

	for pid in _sorted_keys(Attachments.MICRO_MUTATIONS):
		var row: Dictionary = Attachments.MICRO_MUTATIONS[pid]
		micro_results.append(await _probe_reaction_micro(tree, game, pilot, origin, "attachments", pid, pid, "attachment", row))

	for rid in _sorted_keys(Relics.MICRO_MUTATIONS):
		var row: Dictionary = Relics.MICRO_MUTATIONS[rid]
		var equip_id := Relics.part_of(rid)
		if equip_id == "":
			equip_id = Relics.PREFIX + rid
		micro_results.append(await _probe_reaction_micro(tree, game, pilot, origin, "relics", rid, equip_id, "part", row))

	if Util.plant_has(plant, "behav_placebo_flash"):
		micro_results.append(await _probe_planted_placebo(tree, game, pilot, origin))
	if Util.plant_has(plant, "behav_dead_mutation"):
		micro_results.append(await _probe_planted_dead(tree, game, pilot, origin))

	var grapple_results := await _probe_grapple_mutations(tree, game, pilot, origin)
	var pair_bond_results := await _probe_pair_bonds(tree, game, pilot, origin)

	if field != null and field.has_method("unregister_material"):
		field.unregister_material("water", water_owner)

	return {
		"micro_mutations": micro_results,
		"grapple_mutations": grapple_results,
		"pair_bonds": pair_bond_results,
	}


static func _sorted_keys(dict: Dictionary) -> Array:
	var keys := dict.keys()
	keys.sort()
	return keys


static func _reset_fast(tree: SceneTree, game: Node, origin: Vector3, pilot: Resource) -> void:
	if game.run.class_def == null or String(game.run.class_def.id) != String(pilot.id):
		game.player.fit_class(pilot)
	game.run.parts.clear()
	game.run.panels.clear()
	if "attachments" in game.run and game.run.attachments is Dictionary:
		game.run.attachments.clear()
	game.run.scrap = 0
	game.run.cogs = 0
	game.run.hp = game.run.max_hp
	game.build.recompute(true)
	if game.build != null and game.build.field != null and game.build.field.has_method("clear"):
		game.build.field.clear()
	if game.ctx.buffs != null and game.ctx.buffs.has_method("clear"):
		game.ctx.buffs.clear()
	if game.player.abilities != null:
		game.player.abilities.refill()
	game.player.state.boost_cooldown = 0.0
	game.player.state.carving = false
	if game.player.kit.hooked:
		game.player.release_grapple()
	game.player.reset_to(origin, Vector3.ZERO)
	await Util.step_physics(tree, 1)


static func _probe_parts_micro(
	tree: SceneTree,
	game: Node,
	pilot: Resource,
	origin: Vector3,
	part_id: String,
	row: Dictionary
) -> Dictionary:
	var Probe := load("res://tools/alpha_gate/behavioral_probe.gd")
	var snaps := {}
	var extra_metrics := {"ctrl": {}, "trt": {}}
	var prev_src = game.player.source
	var scripted := Intent.Scripted.new()
	game.player.source = scripted

	for mode in ["ctrl", "trt"]:
		await _reset_fast(tree, game, origin, pilot)
		if mode == "trt":
			game.run.parts.append(part_id)
			game.build.recompute(true)

		var dummy_dist := 25.0 if part_id == "long_barrel" else 4.0
		var dpos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - dummy_dist)) + 1.0, origin.z - dummy_dist)
		var dummy: Node3D = game.combat.spawn_enemy("chaser", dpos)
		var dummies := [dummy] if is_instance_valid(dummy) else []
		await Util.step_physics(tree, 1)

		var metric := {}
		match part_id:
			"tread_plating":
				game.player.state.carving = true
				game.player.state.boost_cooldown = 2.0
				await Util.step_physics(tree, 12)
				metric["boost_cd"] = float(game.player.state.boost_cooldown)
			"long_spool":
				game.player.reset_to(origin + Vector3(0.0, 5.0, 0.0), Vector3(0.0, 2.0, -8.0))
				game.player.state.grounded = false
				game.events.grapple_released.emit()
				scripted.hold["move"] = Vector2(1.0, 0.0)
				await Util.step_physics(tree, 12)
				scripted.hold.clear()
			"dash_vane":
				game.player.reset_to(origin + Vector3(0.0, 4.0, 0.0), Vector3(0.0, 0.0, -8.0))
				game.player.state.grounded = false
				game.events.dashed.emit(Vector3.FORWARD)
				if game.combat.has_method("spawn_shell"):
					game.combat.spawn_shell(origin + Vector3(0.0, 4.0, -1.0), Vector3(0.0, 0.0, 10.0), 10.0)
				await Util.step_physics(tree, 8)
				var micro_notes = game.combat.get("last_micro") if "last_micro" in game.combat else {}
				if micro_notes is Dictionary and String(micro_notes.get("part_id", "")) == "dash_vane":
					metric["micro_note"] = 1
			"loose_trigger":
				var before_win := Vector2.ZERO
				if "weapon_driver" in game.combat and game.combat.weapon_driver != null:
					var wsnap: Dictionary = game.combat.weapon_driver.state_snapshot()
					before_win = Vector2(float(wsnap.get("window_start", 0.0)), float(wsnap.get("window_end", 0.0)))
				for t in 12:
					scripted.press["fire_pressed"] = (t % 3 == 0)
					scripted.hold["fire_held"] = true
					await Util.step_physics(tree, 1)
				scripted.hold.clear()
				if "weapon_driver" in game.combat and game.combat.weapon_driver != null:
					var after_snap: Dictionary = game.combat.weapon_driver.state_snapshot()
					metric["window_end"] = float(after_snap.get("window_end", before_win.y))
			"long_barrel":
				if game.ctx.camera != null and game.ctx.camera.has_method("snap"):
					game.ctx.camera.snap(Vector3.FORWARD)
				for t in 18:
					if t == 0:
						scripted.press["fire_pressed"] = true
					scripted.hold["fire_held"] = (t < 6)
					await Util.step_physics(tree, 1)
				scripted.hold.clear()
			"boost_coil":
				game.player.state.boost_cooldown = 3.0
				game.events.boosted.emit(Vector3.FORWARD)
				game.events.world_fact.emit("piece_shattered", origin)
				await Util.step_physics(tree, 4)
				metric["boost_cd"] = float(game.player.state.boost_cooldown)

		snaps[mode] = Probe.capture_state(game, dummies)
		extra_metrics[mode] = metric
		Probe.clear_dummies(dummies)
		await Util.step_physics(tree, 1)

	game.player.source = prev_src
	var extra_phys := {}
	if extra_metrics["ctrl"] != extra_metrics["trt"]:
		extra_phys["metric_delta"] = {"ctrl": extra_metrics["ctrl"], "trt": extra_metrics["trt"]}
	var allow_cd := part_id in ["tread_plating", "boost_coil"]
	var verdict: Dictionary = Probe.classify_diff(snaps["ctrl"], snaps["trt"], extra_phys, {}, allow_cd)
	return {
		"source": "parts_micro",
		"part_id": part_id,
		"mutation_id": String(row.get("id", part_id)),
		"name": String(row.get("name", part_id)),
		"hook": "combat_micro",
		"trigger": part_id,
		"verdict": verdict["verdict"],
		"physical_deltas": verdict["physical_deltas"],
		"ui_only_deltas": verdict["ui_only_deltas"],
	}


static func _probe_flat_micro(
	tree: SceneTree,
	game: Node,
	pilot: Resource,
	origin: Vector3,
	part_id: String,
	row: Dictionary
) -> Dictionary:
	var Probe := load("res://tools/alpha_gate/behavioral_probe.gd")
	var snaps := {}
	var prev_src = game.player.source
	var scripted := Intent.Scripted.new()
	game.player.source = scripted

	for mode in ["ctrl", "trt"]:
		await _reset_fast(tree, game, origin, pilot)
		if mode == "trt":
			game.run.parts.append(part_id)
			game.build.recompute(true)

		var dist := 24.0 if part_id == "horizon_optic" else 3.2
		var dpos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - dist)) + 1.0, origin.z - dist)
		var dummy: Node3D = game.combat.spawn_enemy("chaser", dpos)
		var dummies := [dummy] if is_instance_valid(dummy) else []
		await Util.step_physics(tree, 1)

		match part_id:
			"rivet_plating":
				game.events.player_hit.emit(10.0, "chaser")
				await Util.step_physics(tree, 6)
			"magnet_spool":
				for i in 6:
					game.events.scrap_collected.emit(1, origin, i + 1)
				await Util.step_physics(tree, 6)
			"grip_tread":
				game.events.carved.emit(origin, 0.6, 20.0)
				await Util.step_physics(tree, 6)
			"live_line":
				if is_instance_valid(dummy):
					game.events.harpoon_bit.emit(dummy, dpos)
				await Util.step_physics(tree, 6)
			"vent_baffle":
				game.events.boosted.emit(Vector3.FORWARD)
				await Util.step_physics(tree, 6)
			"winch_pawl":
				if is_instance_valid(dummy):
					game.events.harpoon_smashed.emit(dummy, dpos, 26.0)
				await Util.step_physics(tree, 6)
			"spring_shims":
				game.events.jumped.emit(false)
				await Util.step_physics(tree, 6)
			"gatling_heart":
				if game.ctx.camera != null and game.ctx.camera.has_method("snap"):
					game.ctx.camera.snap(Vector3.FORWARD)
				for t in 36:
					scripted.press["fire_pressed"] = true
					scripted.hold["fire_held"] = true
					await Util.step_physics(tree, 1)
				scripted.hold.clear()
			"horizon_optic":
				if game.ctx.camera != null and game.ctx.camera.has_method("snap"):
					game.ctx.camera.snap(Vector3.FORWARD)
				for t in 20:
					if t == 0:
						scripted.press["fire_pressed"] = true
					scripted.hold["fire_held"] = (t < 8)
					await Util.step_physics(tree, 1)
				scripted.hold.clear()
			"ram_plow":
				game.player.reset_to(origin, Vector3(0.0, 0.0, -34.0))
				await Util.step_physics(tree, 1)
				if is_instance_valid(dummy):
					game.events.enemy_struck.emit(dummy, "ram", 45.0)
				await Util.step_physics(tree, 6)

		snaps[mode] = Probe.capture_state(game, dummies)
		Probe.clear_dummies(dummies)
		await Util.step_physics(tree, 1)

	game.player.source = prev_src
	var verdict: Dictionary = Probe.classify_diff(snaps["ctrl"], snaps["trt"], {}, {}, false)
	return {
		"source": "parts_flat_micro",
		"part_id": part_id,
		"mutation_id": String(row.get("id", part_id)),
		"name": String(row.get("name", part_id)),
		"hook": "orbital_satellites",
		"trigger": part_id,
		"verdict": verdict["verdict"],
		"physical_deltas": verdict["physical_deltas"],
		"ui_only_deltas": verdict["ui_only_deltas"],
	}


static func _probe_reaction_micro(
	tree: SceneTree,
	game: Node,
	pilot: Resource,
	origin: Vector3,
	source_name: String,
	item_id: String,
	equip_id: String,
	slot_kind: String,
	row: Dictionary
) -> Dictionary:
	var Probe := load("res://tools/alpha_gate/behavioral_probe.gd")
	var trigger_name := String(row.get("trigger", ""))
	var trigger_kind := Triggers.kind_of(trigger_name)
	var every := maxi(1, int(row.get("every", 1)))
	var deltas := {}
	var field_hits := {"ctrl": 0, "trt": 0}

	for mode in ["ctrl", "trt"]:
		await _reset_fast(tree, game, origin, pilot)
		game.run.hp = maxf(10.0, game.run.max_hp - 20.0)
		if mode == "trt":
			if slot_kind == "panel":
				game.run.panels.append(equip_id)
			elif slot_kind == "attachment":
				if "attachments" in game.run and game.run.attachments is Dictionary:
					game.run.attachments["weapon"] = equip_id
			else:
				game.run.parts.append(equip_id)
			game.build.recompute(true)

		var dpos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 4.0)) + 1.0, origin.z - 4.0)
		var dummy: Node3D = game.combat.spawn_enemy("chaser", dpos)
		var dummies := [dummy] if is_instance_valid(dummy) else []
		await Util.step_physics(tree, 1)
		if game.ctx.buffs != null and game.ctx.buffs.has_method("clear"):
			game.ctx.buffs.clear()
		var before: Dictionary = Probe.capture_state(game, dummies)

		var box := {"resolved": 0}
		var cb_res := func(_r): box["resolved"] = int(box["resolved"]) + 1
		if game.build != null and game.build.field != null:
			game.build.field.resolved.connect(cb_res)

		if trigger_kind >= 0:
			var reps := clampi(every, 1, 6)
			if item_id == "rivet_seam":
				game.events.scrap_collected.emit(50, origin, 50)
				game.build.post_trigger(trigger_kind, "pickup", 1.0, dpos, dummy, 50.0)
			else:
				for _k in reps:
					game.build.post_trigger(trigger_kind, "weapon", 1.0, dpos, dummy, 20.0)
		else:
			for tk in [Triggers.Kind.ON_HIT, Triggers.Kind.ON_SMASH, Triggers.Kind.ON_CHARGE_RELEASE, Triggers.Kind.ON_SPEED_TIER_UP]:
				game.build.post_trigger(tk, "weapon", 1.0, dpos, dummy, 20.0)

		await Util.step_physics(tree, 1)

		if game.build != null and game.build.field != null and game.build.field.resolved.is_connected(cb_res):
			game.build.field.resolved.disconnect(cb_res)

		var after: Dictionary = Probe.capture_state(game, dummies)
		deltas[mode] = _triggered_delta(before, after, int(box["resolved"]))
		field_hits[mode] = int(box["resolved"])
		Probe.clear_dummies(dummies)

	var verdict := _classify_did(deltas["ctrl"], deltas["trt"])
	return {
		"source": source_name,
		"part_id": item_id,
		"mutation_id": String(row.get("id", item_id)),
		"name": String(row.get("name", row.get("id", item_id))),
		"hook": String(row.get("hook", "")),
		"trigger": trigger_name,
		"verdict": verdict["verdict"],
		"physical_deltas": verdict["physical_deltas"],
		"ui_only_deltas": verdict["ui_only_deltas"],
	}


static func _triggered_delta(before: Dictionary, after: Dictionary, field_resolved: int) -> Dictionary:
	var enemy_hp_drop := 0.0
	var enemy_kills := 0
	var enemy_posture_gain := 0.0
	var be_list: Array = before["enemies"]
	var ae_list: Array = after["enemies"]
	for i in mini(be_list.size(), ae_list.size()):
		var be: Dictionary = be_list[i]
		var ae: Dictionary = ae_list[i]
		enemy_hp_drop += maxf(0.0, float(be["hp"]) - float(ae["hp"]))
		if bool(be["alive"]) and not bool(ae["alive"]):
			enemy_kills += 1
		enemy_posture_gain += maxf(0.0, float(ae["posture"]) - float(be["posture"]))
	var before_flashes: Array = before["flash_ids"]
	var new_flashes: Array = []
	for fid in after["flash_ids"]:
		if not before_flashes.has(fid):
			new_flashes.append(fid)
	return {
		"enemy_hp_drop": enemy_hp_drop,
		"enemy_kills": enemy_kills,
		"enemy_posture_gain": enemy_posture_gain,
		"player_hp_delta": float(after["player_hp"]) - float(before["player_hp"]),
		"player_shield_delta": float(after["player_shield"]) - float(before["player_shield"]),
		"player_scrap_delta": int(after["player_scrap"]) - int(before["player_scrap"]),
		"field_resolved": field_resolved,
		"field_slabs": int(after["field_slabs"]) - int(before["field_slabs"]),
		"field_zones": int(after["field_zones"]) - int(before["field_zones"]),
		"field_steam": int(after["field_steam"]) - int(before["field_steam"]),
		"new_flashes": new_flashes,
	}


static func _classify_did(ctrl: Dictionary, trt: Dictionary) -> Dictionary:
	var phys := {}
	if float(trt["enemy_hp_drop"]) - float(ctrl["enemy_hp_drop"]) > 0.05:
		phys["enemy_hp_delta"] = Util.round_f(float(trt["enemy_hp_drop"]) - float(ctrl["enemy_hp_drop"]))
	if int(trt["enemy_kills"]) > int(ctrl["enemy_kills"]):
		phys["enemy_kill_delta"] = int(trt["enemy_kills"]) - int(ctrl["enemy_kills"])
	if float(trt["enemy_posture_gain"]) - float(ctrl["enemy_posture_gain"]) > 0.05:
		phys["enemy_posture_delta"] = Util.round_f(float(trt["enemy_posture_gain"]) - float(ctrl["enemy_posture_gain"]))
	if absf(float(trt["player_hp_delta"]) - float(ctrl["player_hp_delta"])) > 0.05:
		phys["player_hp_delta"] = Util.round_f(float(trt["player_hp_delta"]) - float(ctrl["player_hp_delta"]))
	if absf(float(trt["player_shield_delta"]) - float(ctrl["player_shield_delta"])) > 0.05:
		phys["player_shield_delta"] = Util.round_f(float(trt["player_shield_delta"]) - float(ctrl["player_shield_delta"]))
	if int(trt["player_scrap_delta"]) != int(ctrl["player_scrap_delta"]):
		phys["player_scrap_delta"] = int(trt["player_scrap_delta"]) - int(ctrl["player_scrap_delta"])
	if int(trt["field_resolved"]) > int(ctrl["field_resolved"]):
		phys["field_resolved_delta"] = int(trt["field_resolved"]) - int(ctrl["field_resolved"])
	if int(trt["field_slabs"]) > int(ctrl["field_slabs"]):
		phys["field_slabs_delta"] = int(trt["field_slabs"]) - int(ctrl["field_slabs"])
	if int(trt["field_zones"]) > int(ctrl["field_zones"]):
		phys["field_zones_delta"] = int(trt["field_zones"]) - int(ctrl["field_zones"])
	if int(trt["field_steam"]) > int(ctrl["field_steam"]):
		phys["field_steam_delta"] = int(trt["field_steam"]) - int(ctrl["field_steam"])
	var ui_flashes: Array = []
	var c_flashes: Array = ctrl["new_flashes"]
	for fid in trt["new_flashes"]:
		if not c_flashes.has(fid):
			ui_flashes.append(fid)
	var ui := {}
	if not ui_flashes.is_empty():
		ui["hud_flashes"] = ui_flashes
	var verdict := "dead_no_delta"
	if not phys.is_empty():
		verdict = "pass"
	elif not ui.is_empty():
		verdict = "hud_flash_placebo"
	return {"verdict": verdict, "physical_deltas": phys, "ui_only_deltas": ui}


static func _probe_planted_placebo(tree: SceneTree, game: Node, pilot: Resource, origin: Vector3) -> Dictionary:
	return await _probe_planted_reaction(tree, game, pilot, origin, true, "planted_placebo_mutation", "planted_placebo_flash", "Planted Placebo Flash")


static func _probe_planted_dead(tree: SceneTree, game: Node, pilot: Resource, origin: Vector3) -> Dictionary:
	return await _probe_planted_reaction(tree, game, pilot, origin, false, "planted_dead_mutation", "planted_dead_mutation", "Planted Dead Mutation")


static func _probe_planted_reaction(
	tree: SceneTree,
	game: Node,
	pilot: Resource,
	origin: Vector3,
	post_flash: bool,
	part_id: String,
	mut_id: String,
	label: String
) -> Dictionary:
	var Probe := load("res://tools/alpha_gate/behavioral_probe.gd")
	var deltas := {}
	for mode in ["ctrl", "trt"]:
		await _reset_fast(tree, game, origin, pilot)
		var dpos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 4.0)) + 1.0, origin.z - 4.0)
		var dummy: Node3D = game.combat.spawn_enemy("chaser", dpos)
		var dummies := [dummy] if is_instance_valid(dummy) else []
		await Util.step_physics(tree, 1)
		if game.ctx.buffs != null and game.ctx.buffs.has_method("clear"):
			game.ctx.buffs.clear()
		var before: Dictionary = Probe.capture_state(game, dummies)
		if mode == "trt" and post_flash and game.ctx.buffs != null:
			game.ctx.buffs.post_short_flash(mut_id, "cat_offense", Palette.AMBER, 1.5, "", label, true)
		await Util.step_physics(tree, 1)
		var after: Dictionary = Probe.capture_state(game, dummies)
		deltas[mode] = _triggered_delta(before, after, 0)
		Probe.clear_dummies(dummies)
	var verdict := _classify_did(deltas["ctrl"], deltas["trt"])
	return {
		"source": "planted",
		"part_id": part_id,
		"mutation_id": mut_id,
		"name": label,
		"hook": "trigger_bus",
		"trigger": "on_hit",
		"planted": true,
		"verdict": verdict["verdict"],
		"physical_deltas": verdict["physical_deltas"],
		"ui_only_deltas": verdict["ui_only_deltas"],
	}


static func _probe_grapple_mutations(tree: SceneTree, game: Node, pilot: Resource, origin: Vector3) -> Array:
	var Probe := load("res://tools/alpha_gate/behavioral_probe.gd")
	var results: Array = []
	var maker_keys := _sorted_keys(MakerSets.GRAPPLE_MUTATIONS)

	for maker in maker_keys:
		var mut_id := String(MakerSets.GRAPPLE_MUTATIONS[maker])
		var equip_parts: Array = []
		for pid in Items.GRAPPLE_MUTATION_MAP:
			if String(Items.GRAPPLE_MUTATION_MAP[pid]) == mut_id:
				equip_parts.append(pid)
				break
		if equip_parts.is_empty():
			for pid in Parts.CATALOGUE:
				if String(Parts.CATALOGUE[pid].get("maker", "")) == maker:
					equip_parts.append(pid)
					if equip_parts.size() >= int(MakerSets.SETS.get(maker, {}).get("pieces", 2)):
						break

		var snaps := {}
		var mut_fired := {"ctrl": false, "trt": false}
		for mode in ["ctrl", "trt"]:
			await _reset_fast(tree, game, origin, pilot)
			if mode == "trt":
				for ep in equip_parts:
					game.run.parts.append(ep)
				game.build.recompute(true)

			var mid_pos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 6.0)) + 1.0, origin.z - 6.0)
			var anchor_pos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 12.0)) + 1.5, origin.z - 12.0)
			var dummy: Node3D = game.combat.spawn_enemy("chaser", mid_pos)
			var anchor_enemy: Node3D = game.combat.spawn_enemy("chaser", anchor_pos)
			var dummies: Array = []
			if is_instance_valid(dummy):
				dummies.append(dummy)
			if is_instance_valid(anchor_enemy):
				dummies.append(anchor_enemy)
			await Util.step_physics(tree, 1)

			game.player.kit.hooked = true
			game.player.kit.anchor = anchor_pos
			game.player.kit.rope = 10.0
			game.player.reset_to(origin, Vector3(0.0, 0.0, 12.0))
			await Util.step_physics(tree, 8)
			if is_instance_valid(dummy):
				game.events.harpoon_smashed.emit(dummy, mid_pos, 24.0)
			game.player.release_grapple()
			await Util.step_physics(tree, 4)

			if game.combat.has_method("has_grapple_mutation") and game.combat.has_grapple_mutation(mut_id):
				var last_g = game.combat.get("last_grapple_mut") if "last_grapple_mut" in game.combat else {}
				if last_g is Dictionary and String(last_g.get("id", "")) == mut_id:
					mut_fired[mode] = true
			snaps[mode] = Probe.capture_state(game, dummies)
			Probe.clear_dummies(dummies)
			await Util.step_physics(tree, 1)

		var extra_phys := {}
		if bool(mut_fired["trt"]) and not bool(mut_fired["ctrl"]):
			extra_phys["grapple_mut_active"] = mut_id
		var verdict: Dictionary = Probe.classify_diff(snaps["ctrl"], snaps["trt"], extra_phys, {}, false)
		results.append({
			"maker": maker,
			"mutation_id": mut_id,
			"equipped_parts": equip_parts,
			"verdict": verdict["verdict"],
			"physical_deltas": verdict["physical_deltas"],
			"ui_only_deltas": verdict["ui_only_deltas"],
		})
	return results


static func _probe_pair_bonds(tree: SceneTree, game: Node, pilot: Resource, origin: Vector3) -> Array:
	var Probe := load("res://tools/alpha_gate/behavioral_probe.gd")
	var results: Array = []
	for bond_id in _sorted_keys(Parts.REDUNDANT_PAIR_BONDS):
		var bond: Dictionary = Parts.REDUNDANT_PAIR_BONDS[bond_id]
		var pair: Array = bond.get("pair", [])
		var trigger_name := String(bond.get("trigger", "on_hit"))
		var trigger_kind := Triggers.kind_of(trigger_name)

		var deltas := {}
		var bond_field_sources := {"ctrl_a": 0, "ctrl_b": 0, "trt": 0}
		var configs := {
			"ctrl_a": [String(pair[0])] if pair.size() > 0 else [],
			"ctrl_b": [String(pair[1])] if pair.size() > 1 else [],
			"trt": pair.duplicate(),
		}
		for mode in ["ctrl_a", "ctrl_b", "trt"]:
			await _reset_fast(tree, game, origin, pilot)
			game.run.hp = maxf(10.0, game.run.max_hp - 20.0)
			for pid in configs[mode]:
				game.run.parts.append(String(pid))
			game.build.recompute(true)

			var dpos := Vector3(origin.x, float(game.ctx.terrain.height(origin.x, origin.z - 4.0)) + 1.0, origin.z - 4.0)
			var dummy: Node3D = game.combat.spawn_enemy("chaser", dpos)
			var dummies := [dummy] if is_instance_valid(dummy) else []
			await Util.step_physics(tree, 1)
			if game.ctx.buffs != null and game.ctx.buffs.has_method("clear"):
				game.ctx.buffs.clear()
			var before: Dictionary = Probe.capture_state(game, dummies)

			var box := {"bond_field": 0, "resolved": 0}
			var cb_res := func(res: Dictionary):
				box["resolved"] = int(box["resolved"]) + 1
				if String(res.get("source", "")) == "lenticular_bond":
					box["bond_field"] = int(box["bond_field"]) + 1
			if game.build != null and game.build.field != null:
				game.build.field.resolved.connect(cb_res)

			if trigger_kind >= 0:
				for _k in 5:
					game.build.post_trigger(trigger_kind, "weapon", 1.0, dpos, dummy, 20.0)
			await Util.step_physics(tree, 1)

			if game.build != null and game.build.field != null and game.build.field.resolved.is_connected(cb_res):
				game.build.field.resolved.disconnect(cb_res)

			var after: Dictionary = Probe.capture_state(game, dummies)
			deltas[mode] = _triggered_delta(before, after, int(box["resolved"]))
			bond_field_sources[mode] = int(box["bond_field"])
			Probe.clear_dummies(dummies)

		var extra_phys := {}
		if int(bond_field_sources["trt"]) > 0:
			extra_phys["lenticular_bond_field"] = int(bond_field_sources["trt"])
		var solo_drop := float(deltas["ctrl_a"]["enemy_hp_drop"]) + float(deltas["ctrl_b"]["enemy_hp_drop"])
		var pair_drop := float(deltas["trt"]["enemy_hp_drop"])
		if pair_drop > solo_drop + 0.1:
			extra_phys["bond_extra_damage"] = Util.round_f(pair_drop - solo_drop)
		var solo_field := int(deltas["ctrl_a"]["field_resolved"]) + int(deltas["ctrl_b"]["field_resolved"])
		if int(deltas["trt"]["field_resolved"]) > solo_field:
			extra_phys["bond_extra_field"] = int(deltas["trt"]["field_resolved"]) - solo_field

		var bond_flash_id := "lenticular_" + String(bond_id)
		var extra_ui := {}
		if (deltas["trt"]["new_flashes"] as Array).has(bond_flash_id):
			extra_ui["bond_hud_flash"] = bond_flash_id

		var verdict := "dead_no_delta"
		if not extra_phys.is_empty():
			verdict = "pass"
		elif not extra_ui.is_empty():
			verdict = "hud_flash_placebo"
		results.append({
			"bond_id": bond_id,
			"name": String(bond.get("name", bond_id)),
			"pair": pair,
			"hook": String(bond.get("hook", "")),
			"trigger": trigger_name,
			"verdict": verdict,
			"physical_deltas": extra_phys,
			"ui_only_deltas": extra_ui,
		})
	return results
