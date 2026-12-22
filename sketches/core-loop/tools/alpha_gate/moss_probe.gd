extends RefCounted

const Util := preload("res://tools/alpha_gate/probe_util.gd")
const Profile := preload("res://src/core/profile.gd")
const RunStore := preload("res://src/core/run_store.gd")
const Parts := preload("res://src/build/parts.gd")
const Companion := preload("res://src/core/companion.gd")


static func run(tree: SceneTree, plant := "") -> Dictionary:
	var game := await Util.boot_default_game(tree)
	var camp := await _camp(tree, game)
	await Util.enter_play(tree, game, 0)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await Util.wait_stage_ready(tree, game, 1, 120, false)

	var bubble_res := await _probe_moss_bubble(tree, game, plant)
	var workshop_res := await _probe_workshop(tree, game, plant)
	workshop_res.checks.merge(camp)
	if camp.values().has(false):
		workshop_res.failures.append("Camp bench interaction or ground contact failed")
		workshop_res.ok = false
	var save_res := _probe_legacy_saves(plant)
	var doc: Dictionary = game.run.to_entrance_doc()
	doc.erase("earned_cogs")
	doc.erase("spent_cogs")
	doc["bay"] = {"opened": true}
	doc["moss_scale"] = 1.5
	var restored := preload("res://src/core/run_state.gd").new()
	var loaded := restored.from_entrance_doc(JSON.parse_string(JSON.stringify(doc)))
	save_res.checks.entrance = loaded and restored.cogs == game.run.cogs and restored.earned_cogs == restored.cogs
	if not save_res.checks.entrance:
		save_res.ok = false
		save_res.failures.append("Legacy stage entrance failed")
	var hybrid := await _hybrid(tree, game, plant)

	game.free()
	await tree.process_frame

	return {
		"hybrid_economy_wired": hybrid,
		"preservation_checks": {
			"workshop_treepick_and_companion": workshop_res,
			"moss_bubble_radio": bubble_res,
			"legacy_save_deserialization": save_res,
		},
		"all_preserved": bool(workshop_res["ok"]) and bool(bubble_res["ok"]) and bool(save_res["ok"]),
		"plant": plant,
	}


static func _probe_workshop(tree: SceneTree, game: Node, plant: String) -> Dictionary:
	var checks := {}
	var failures: Array = []
	var ws = game.workshop() if game.has_method("workshop") else game.get("workshop")
	if ws == null or not is_instance_valid(ws):
		return {"ok": false, "checks": {}, "failures": ["game.workshop missing"]}

	var prev_armed := bool(ws.armed)
	ws.armed = true

	var t = ws.tree()
	if t == null:
		failures.append("player upgrade tree missing")
	else:
		var depth_before := (t.path() as Array).size()
		if not bool(t.pending()):
			t.open_checkpoint()
			await Util.step_frames(tree, 2, 2)
		var pending := bool(t.pending())
		checks["tree_pending"] = pending
		if not pending:
			failures.append("open_checkpoint did not mark tree pending")
		ws.open_pick()
		await Util.step_frames(tree, 2, 2)
		var pick_opened := ws.pick != null and bool(ws.pick.is_open())
		checks["treepick_opened"] = pick_opened
		if not pick_opened:
			failures.append("TreePick failed to open for pending offer")
		var disconnected := false
		if Util.plant_has(plant, "moss_treepick_broken") and ws.pick != null and ws.pick.chosen.is_connected(ws.choose):
			ws.pick.chosen.disconnect(ws.choose)
			disconnected = true
		if ws.pick != null:
			ws.pick.chosen.emit(0)
		await Util.step_frames(tree, 12, 4)
		var depth_after := (t.path() as Array).size()
		var picked_ok := depth_after == depth_before + 1
		checks["treepick_picked"] = picked_ok
		checks["treepick_closed_after"] = ws.pick != null and not bool(ws.pick.is_open())
		if not picked_ok:
			failures.append("TreePick chosen signal did not advance tree path (%d -> %d)" % [depth_before, depth_after])
		if disconnected and ws.pick != null and not ws.pick.chosen.is_connected(ws.choose):
			ws.pick.chosen.connect(ws.choose)
		if ws.pick != null and ws.pick.is_open():
			ws.close_pick()
		if game.flow != null and game.flow.get("start_card") != null:
			game.flow.start_card.visible = false

	var panel = ws.companion_panel
	if panel == null or not is_instance_valid(panel):
		failures.append("Workshop CompanionPanel missing")
	else:
		var comp := Companion.new()
		comp.owned = ["primer_coil", "ram_prow", "escape_vent", "cog_scoop"]
		comp.unassemble()
		game.run.companion = comp.to_dict()
		game.world.activities.finish_build()
		var sites: Array = game.world.activities.sites
		if sites.is_empty():
			return {"ok": false, "checks": checks, "failures": ["No pocket Salvage sites"]}
		game.player.reset_to(sites[0].global_position + Vector3.UP)
		game.build.economy.step()
		var opened := bool(ws.station_key(_key(KEY_M)))
		await Util.step_frames(tree, 2, 1)
		checks["companion_panel_opened"] = opened and bool(panel.is_open())
		if not opened or not panel.is_open():
			failures.append("CompanionPanel failed to open")
		else:
			panel.pick(0)
			panel.pick(1)
			await Util.step_frames(tree, 2, 1)
			var seated: Array = game.run.companion.get("sockets", [])
			checks["companion_sockets_seated"] = seated.duplicate()
			if seated.size() != 2 or not seated.has("primer_coil") or not seated.has("ram_prow"):
				failures.append("CompanionPanel failed to seat SPIL-9 pieces (got %s)" % str(seated))
			game.player.reset_to(sites[0].global_position + Vector3.UP * 20.0)
			await Util.step_frames(tree, 3, 3)
			checks["companion_panel_closed"] = not bool(panel.is_open())
			if panel.is_open():
				failures.append("Panel stayed open out of range")
				panel.close()

	ws.armed = prev_armed
	return {
		"ok": failures.is_empty(),
		"checks": checks,
		"failures": failures,
	}


static func _probe_moss_bubble(tree: SceneTree, game: Node, plant: String) -> Dictionary:
	var checks := {}
	var failures: Array = []
	var ws = game.workshop() if game.has_method("workshop") else game.get("workshop")
	var bubble = ws.bubble if ws != null else null
	if bubble == null or not is_instance_valid(bubble):
		return {"ok": false, "checks": {}, "failures": ["Workshop MossBubble missing"]}
	if ws != null and ws.has_method("close_all"):
		ws.close_all()
	if game.flow != null and game.flow.get("start_card") != null:
		game.flow.start_card.visible = false
	if ws != null and ws.has_method("sync_briefing"):
		ws.sync_briefing()
	for _w in 120:
		if game.hud == null or not game.hud.has_method("holding_dialogue") or not bool(game.hud.holding_dialogue()):
			break
		await tree.process_frame
	await Util.step_frames(tree, 2, 2)

	bubble.beat({"text": "Spillway valve holds steady.", "exasperation": 1})
	var beat_immediate: bool = bool(bubble.visible) and String(bubble.text) == "Spillway valve holds steady."
	await Util.step_frames(tree, 2, 10)
	var beat_showing: bool = true
	if bubble.has_method("showing"):
		beat_showing = bool(bubble.showing())
	var beat_ok: bool = beat_immediate and bool(bubble.visible) and String(bubble.text) == "Spillway valve holds steady." and beat_showing
	checks["beat_rendered"] = beat_ok
	if not beat_ok:
		failures.append("MossBubble.beat did not render text cleanly (visible=%s text=%s alpha=%.2f)" % [str(bubble.visible), String(bubble.text), float(bubble.modulate.a)])

	bubble.bark({"text": "Line clear at the gate."}, "radio_line")
	if Util.plant_has(plant, "moss_bubble_broken"):
		bubble.visible = false
		bubble.text = ""
	var bark_immediate: bool = bool(bubble.visible) and String(bubble.text) == "Line clear at the gate."
	await Util.step_frames(tree, 2, 10)
	var bark_showing: bool = true
	if bubble.has_method("showing"):
		bark_showing = bool(bubble.showing())
	var bark_ok: bool = bark_immediate and bool(bubble.visible) and String(bubble.text) == "Line clear at the gate." and bark_showing
	checks["bark_rendered"] = bark_ok
	if not bark_ok:
		failures.append("MossBubble.bark did not render radio line cleanly (visible=%s text=%s alpha=%.2f)" % [str(bubble.visible), String(bubble.text), float(bubble.modulate.a)])

	var has_call_api: bool = bool(bubble.has_method("call_caused"))
	var call_row: Dictionary = bubble.call_caused("stage_entered", [1, false]) if has_call_api else {}
	var call_ok: bool = has_call_api and call_row is Dictionary
	checks["call_queue_checked"] = call_ok
	checks["call_row_keys"] = call_row.keys().size()
	if not call_ok:
		failures.append("MossBubble.call_caused API missing or returned non-Dictionary")

	bubble.hush()
	await Util.step_frames(tree, 4, 24)
	var still_showing: bool = false
	if bubble.has_method("showing"):
		still_showing = bool(bubble.showing())
	var hush_ok: bool = not bool(bubble.visible) and not still_showing
	checks["hush_ok"] = hush_ok
	if not hush_ok:
		failures.append("MossBubble.hush did not hide bubble after fade (visible=%s alpha=%.2f)" % [str(bubble.visible), float(bubble.modulate.a)])

	return {
		"ok": failures.is_empty(),
		"checks": checks,
		"failures": failures,
	}


static func _probe_legacy_saves(plant: String) -> Dictionary:
	var checks := {}
	var failures: Array = []
	var stamp := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var base_dir := "user://alpha_gate_save_probe_%s" % stamp
	var abs_dir := ProjectSettings.globalize_path(base_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var profile_path := base_dir + "/profile.json"
	var run_path := base_dir + "/run.json"

	var legacy_profile := {
		"schema": 3,
		"generation": 4,
		"pilots": ["pylon_engineer", "runner_gunner", "demolitions_caster"],
		"worlds": ["world_one"],
		"cosmetics": ["paint_sable_default"],
		"achievements": {"ach_first_clear": 120.0},
		"equipped": {"pylon_engineer": "paint_sable_default"},
		"stats": {"runs": 3, "kills": 42, "moss_visits": 5, "shop_buys": 7},
		"settled": ["order:wo_sable_1", "moss_intro", "bay_tutorial"],
		"companion": {
			"owned": ["primer_coil", "ram_prow", "escape_vent"],
			"sockets": ["primer_coil", "ram_prow"],
		},
		"seen": ["bay_first_visit", "shop_counter"],
		"options": ["spare_reroll"],
		"tunes": ["spillway_jukebox_01"],
		"radio": {"heard": ["moss_hello_1"], "moss_scale": 1.25},
		"camp": {
			"moss_scale": 1.25,
			"bay_unlocked": true,
			"shop_visits": 4,
			"meta_overrides": [],
		},
	}

	var legacy_run := {
		"schema": 1,
		"generation": 2,
		"run": {
			"run_id": "legacy_run_001",
			"class_id": "pylon_engineer",
			"stage": 2,
			"hp": 85.0,
			"max_hp": 100.0,
			"scrap": 240,
			"cogs": 2,
			"parts": ["hot_rivets", "slag_rounds"],
			"panels": ["punch_rivet"],
			"companion": {
				"owned": ["primer_coil", "ram_prow"],
				"sockets": ["primer_coil", "ram_prow"],
			},
			"moss_scale": 1.5,
			"shop": {"visited": true, "rerolls": 2, "stock": ["long_spool"]},
			"bay": {"opened": true, "talked": 3},
			"work_orders": ["wo_sable_1"],
		},
	}

	var pf := FileAccess.open(profile_path, FileAccess.WRITE)
	if pf != null:
		if Util.plant_has(plant, "moss_save_corrupt"):
			pf.store_string("{corrupt_legacy_profile_json!!!")
		else:
			pf.store_string(JSON.stringify(legacy_profile, "  "))
		pf.close()

	var rf := FileAccess.open(run_path, FileAccess.WRITE)
	if rf != null:
		if Util.plant_has(plant, "moss_save_corrupt"):
			rf.store_string("{corrupt_legacy_run_json!!!")
		else:
			rf.store_string(JSON.stringify(legacy_run, "  "))
		rf.close()

	var prof := Profile.new(profile_path)
	var prof_ok := prof.load_profile()
	checks["profile_loaded"] = prof_ok
	checks["profile_error"] = prof.last_error
	checks["profile_can_save"] = prof.can_save
	if not prof_ok or prof.last_error != "":
		failures.append("legacy profile load failed: %s" % prof.last_error)
	else:
		var pilots_ok := prof.has_pilot("pylon_engineer") and prof.has_pilot("runner_gunner")
		var comp_doc: Dictionary = prof.companion()
		var comp_sockets: Array = comp_doc.get("sockets", [])
		var comp_ok := comp_sockets.has("primer_coil") and comp_sockets.has("ram_prow")
		var order_ok := prof.is_settled("order:wo_sable_1")
		checks["profile_pilots_intact"] = pilots_ok
		checks["profile_companion_intact"] = comp_ok
		checks["profile_work_orders_intact"] = order_ok
		if not pilots_ok:
			failures.append("legacy profile lost unlocked pilots")
		if not comp_ok:
			failures.append("legacy profile lost companion sockets: %s" % str(comp_doc))
		if not order_ok:
			failures.append("legacy profile lost settled work order order:wo_sable_1")

	var store := RunStore.new(run_path)
	var loaded_run: Dictionary = store.load()
	checks["run_loaded"] = not loaded_run.is_empty()
	checks["run_error"] = store.last_error
	checks["run_refusal"] = store.refusal
	if loaded_run.is_empty() or store.last_error != "" or store.refusal != "":
		failures.append("legacy run load failed: err=%s refusal=%s" % [store.last_error, store.refusal])
	else:
		var run_pilot_ok := String(loaded_run.get("class_id", "")) == "pylon_engineer"
		var run_parts: Array = loaded_run.get("parts", [])
		var run_comp: Dictionary = loaded_run.get("companion", {})
		checks["run_pilot_intact"] = run_pilot_ok
		checks["run_parts_intact"] = run_parts.has("hot_rivets") and run_parts.has("slag_rounds")
		checks["run_companion_intact"] = (run_comp.get("sockets", []) as Array).has("primer_coil")
		if not run_pilot_ok or not bool(checks["run_parts_intact"]) or not bool(checks["run_companion_intact"]):
			failures.append("legacy run payload corrupted fields after load")

	_rm_dir_recursive(abs_dir)
	return {
		"ok": failures.is_empty(),
		"checks": checks,
		"failures": failures,
	}


static func _rm_dir_recursive(abs_dir: String) -> void:
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var full := abs_dir.path_join(fn)
			if d.current_is_dir():
				_rm_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		fn = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_dir)

static func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = code
	return event


static func _camp(tree: SceneTree, game: Node) -> Dictionary:
	var comp := Companion.new()
	comp.owned = ["primer_coil", "ram_prow"]
	game.ctx.profile.set_companion(comp.to_dict())
	game.screen_key(KEY_K)
	await Util.step_frames(tree, 4, 3)
	var hub = game.camp_hub
	var bench: Node3D = hub.piece("spil9")
	var checks := {"camp_grounded": false, "camp_seating": false}
	if bench != null and hub.zone_ids().has("spil9"):
		var bottom := INF
		for mesh: MeshInstance3D in bench.find_children("*", "MeshInstance3D", true, false):
			bottom = minf(bottom, (mesh.global_transform * mesh.get_aabb()).position.y)
		var at := bench.global_position
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2, at - Vector3.UP * 2)
		query.exclude = [bench.get_node("Collider").get_rid()]
		var hit := bench.get_world_3d().direct_space_state.intersect_ray(query)
		checks.camp_grounded = not hit.is_empty() and absf(hit.position.y - bottom) < 0.02
		var approach: Vector3 = at.direction_to(hub.root.global_position)
		game.player.reset_to(at + approach * 1.5 + Vector3.UP * 1.3)
		await Util.step_frames(tree, 6, 3)
		var panel = game.workshop().companion_panel
		checks.camp_seating = hub.press_station("spil9") and panel.is_open()
		panel.close()
	game.screens.toggle_camp()
	await Util.step_frames(tree)
	return checks


static func _hybrid(tree: SceneTree, game: Node, plant: String) -> Dictionary:
	var checks := {}
	var terminal = game.build.economy
	var ws = game.workshop()
	var run = game.run
	var sites: Array = game.world.activities.sites
	if sites.is_empty():
		return {"ok": false, "checks": checks}
	game.progress.settle("ledger.found.1", false)
	game.player.reset_to(sites[0].global_position + Vector3.UP)
	terminal.step()
	checks.leaves = game.progress.leaves_returned() > 0
	run.add_cogs(2000)
	run.add_part("hot_rivets", "station")
	run.add_part("hot_rivets", "station")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_LEFT_SHOULDER
	pad.pressed = true
	checks.spil9 = ws.station_key(pad) and ws.companion_panel.is_open()
	ws.companion_panel.close()
	var fuel: String = terminal.fuel()
	var held: int = run.parts.count(fuel)
	var part: String = terminal.pick
	var size: int = run.parts.size()
	for i in 16:
		if Parts.stacked_out(part, run.parts):
			break
		run.parts.append(part)
	checks.stacked = Parts.stacked_out(part, run.parts) and not terminal.take("scrap") and run.parts.count(fuel) == held
	run.parts.resize(size)
	var scrapped: bool = terminal.take("scrap") and run.parts.count(fuel) == held - 1
	game.player.reset_to(sites[0].global_position + Vector3.UP * 13.5)
	terminal.step()
	checks.hysteresis = ws.at_station()
	game.player.reset_to(sites[0].global_position + Vector3.UP * 14.5)
	terminal.step()
	checks.hysteresis = checks.hysteresis and not ws.at_station()
	if sites.size() > 1:
		game.player.reset_to(sites[1].global_position + Vector3.UP)
		terminal.step()
		checks.scoped = ws.at_station() and not terminal.take("part")
	game.player.reset_to(sites[0].global_position + Vector3.UP)
	terminal.step()
	var recast_cost: int = terminal.recast_price()
	checks.recast = scrapped and terminal.price() == recast_cost and terminal.take("part") and run.parts.has(part)
	var cell: Dictionary = terminal.cell()
	checks.cell = not cell.is_empty() and terminal.take("cell") and run.parts.has(cell.part_id)
	game.player.reset_to(game.flow.beacon.global_position + Vector3.UP)
	run.hp = run.max_hp * 0.5
	terminal.step()
	var before: int = run.cogs
	var repair_cost: int = terminal.repair_price()
	checks.repair = terminal.take("repair") and is_equal_approx(run.hp, run.max_hp * 0.85) and run.cogs == before - repair_cost and not terminal.draft_done
	game.flow.unseal()
	await Util.step_frames(tree)
	var gates = game.build.gates
	if gates.offers.is_empty():
		return {"ok": false, "checks": checks}
	before = run.cogs
	game.player.reset_to(gates.offers[0].at + Vector3.UP * 6.0, Vector3.RIGHT * 8.0)
	terminal.step()
	var cost: int = terminal.reroll_price()
	var velocity: Vector3 = game.player.state.velocity
	pad.button_index = JOY_BUTTON_DPAD_DOWN
	checks.no_auto_debit = not ws.station_key(pad) and run.cogs == before
	checks.reroll = run.cogs == before and ws.station_key(_key(KEY_7)) and run.cogs == before - cost and terminal.reroll_price() > cost and velocity == game.player.state.velocity
	checks.draft = not terminal.cell().is_empty() and ws.station_key(_key(KEY_4)) and terminal.draft_done and not terminal.take("cell") and gates.is_open()
	if Util.plant_has(plant, "hybrid_broken"):
		checks.reroll = false
	return {"ok": not checks.values().has(false), "checks": checks}
