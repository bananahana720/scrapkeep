extends SceneTree

const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkPlacement := preload("res://src/world/park/park_placement.gd")
const PocketDraw := preload("res://src/world/pockets/pocket_draw.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")
const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")

const ARTIFACT_DIR := "/home/andrew/Projects/scrapkeep/artifacts/local/exp/EXP-07"
const SEEDS := [1, 2, 3, 4, 5, 6, 7, 8]
const BOT_SECONDS := 25.0
const CRUISE_MPS := 18.0
const POCKET_DWELL_S := 14.0
const CACHE_DWELL_S := 2.5
const EXPLORE_WINDOW_S := 260.0

var _t := T.new("exp07_explore_density_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var variants := [
		{"id": "baseline", "label": "Baseline (CAP=8, MIN_DRAWN=1)", "cap": 8, "min_drawn": 1, "vertical": false},
		{"id": "variant_a", "label": "Variant A (CAP=12, MIN_DRAWN=4 + LINE/DECK/UNDER caches)", "cap": 12, "min_drawn": 4, "vertical": true},
		{"id": "variant_b", "label": "Variant B (CAP=16, MIN_DRAWN=4 + LINE/DECK/UNDER caches)", "cap": 16, "min_drawn": 4, "vertical": true},
	]
	var prepared_by_stage := {}
	for stage in range(1, ParkDefs.COUNT + 1):
		var map_id := String(ParkDefs.of(stage).map)
		var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
		var graph = ParkGraph.read("res://assets/park/%s/graph.bin" % map_id)
		_t.check("%s map and graph load for EXP-07" % map_id, map.ok and graph != null)
		if map.ok and graph != null:
			prepared_by_stage[stage] = {
				"stage": stage,
				"world": ParkDefs.world_of(stage),
				"map_id": map_id,
				"map": map,
				"graph": graph,
				"prepared": PocketDraw.prepare_world(graph, map),
			}

	var graph_summary := {}
	for v in variants:
		graph_summary[v.id] = _measure_graph_variant(v, prepared_by_stage)

	var bot_summary := {}
	for v in variants:
		bot_summary[v.id] = await _measure_bot_stage(v, prepared_by_stage[1])

	var base_g: Dictionary = graph_summary["baseline"]
	var a_g: Dictionary = graph_summary["variant_a"]
	var b_g: Dictionary = graph_summary["variant_b"]

	_t.check("Variant A and B yield zero spine clutter",
		int(a_g["spine_clutter_total"]) == 0 and int(b_g["spine_clutter_total"]) == 0,
		"A=%d B=%d" % [int(a_g["spine_clutter_total"]), int(b_g["spine_clutter_total"])])
	_t.check("vertical grapple caches place across LINE/DECK/UNDER",
		int(a_g["vertical_caches_total"]) > 0 and int(a_g["vertical_tags"]["deck"]) + int(a_g["vertical_tags"]["under"]) + int(a_g["vertical_tags"]["line_perch"]) == int(a_g["vertical_caches_total"]),
		str(a_g["vertical_tags"]))
	_t.check("Variant A & B increase off-spine sites over Baseline",
		float(a_g["mean_offspine_sites"]) > float(base_g["mean_offspine_sites"]) and float(b_g["mean_offspine_sites"]) > float(base_g["mean_offspine_sites"]),
		"base=%.2f A=%.2f B=%.2f" % [float(base_g["mean_offspine_sites"]), float(a_g["mean_offspine_sites"]), float(b_g["mean_offspine_sites"])])
	_t.check("StageModifier proto_slots respects CAP=12/16 and MIN_DRAWN=4",
		StageModifier.proto_slots({}, 1, 4, 12, 4) == 4 and StageModifier.proto_slots({}, 6, 4, 12, 4) == 4
		and StageModifier.proto_slots({}, 1, 4, 16, 4) == 4 and StageModifier.proto_slots({}, 6, 4, 16, 4) == 4)

	var winner := _pick_winner(base_g, a_g, b_g)
	_t.check("StageModifier.PROTO_CAP_WINNER matches EXP-07 winner (%d)" % int(winner["cap"]),
		StageModifier.PROTO_CAP_WINNER == int(winner["cap"]),
		"code=%d winner=%d" % [StageModifier.PROTO_CAP_WINNER, int(winner["cap"])])

	_write_artifacts(graph_summary, bot_summary, winner)
	quit(_t.verdict())


func _measure_graph_variant(variant: Dictionary, prepared_by_stage: Dictionary) -> Dictionary:
	var cap := int(variant["cap"])
	var min_drawn := int(variant["min_drawn"])
	var use_vertical := bool(variant["vertical"])
	var trials := []
	var sum_slots := 0
	var sum_drawn := 0
	var sum_vertical := 0
	var sum_failed := 0
	var sum_clutter := 0
	var sum_discovery := 0.0
	var sum_discovered_count := 0.0
	var sum_traversal_s := 0.0
	var sum_detour_m := 0.0
	var tag_counts := {"deck": 0, "under": 0, "line_perch": 0}
	var per_stage := {}

	for stage in prepared_by_stage:
		var bundle: Dictionary = prepared_by_stage[stage]
		var map = bundle["map"]
		var graph = bundle["graph"]
		var prepared: Dictionary = bundle["prepared"]
		var authored := StageModifier.authored(map)
		var st_drawn := 0
		var st_vert := 0
		var st_disc := 0.0
		var st_trav := 0.0
		for s in SEEDS:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([20260922, s, stage, "exp07"])
			var mod := {}
			if cap != StageModifier.CAP or use_vertical:
				mod = {"cap": cap, "min_drawn": min_drawn, "vertical_caches": use_vertical}
			if s % 2 == 0:
				mod["count_scale"] = 2.0
			var req_slots := StageModifier.slots(mod, stage, authored)
			var res := PocketDraw.draw_for_world(prepared, map, stage, rng, {}, [], mod)
			var sites: Array = res.get("sites", [])
			var vcaches: Array = res.get("vertical_caches", [])
			var clutter := 0
			var detours := []
			for sp in sites:
				var node := int(sp["node"])
				if (graph.flags(node) & ParkGraph.LINE) != 0:
					clutter += 1
				detours.append(float(prepared.from_line[node]))
			for vc in vcaches:
				var t := String(vc["tag"])
				tag_counts[t] = int(tag_counts.get(t, 0)) + 1
				if (graph.flags(int(vc["node"])) & ParkGraph.LINE) != 0 and float(vc["height_delta"]) < PocketDraw.VERTICAL_CACHE_MIN_Y:
					clutter += 1
				detours.append(float(vc["from_line"]))

			var route_metrics := _simulate_route(graph, prepared, sites, vcaches)
			sum_slots += req_slots
			sum_drawn += sites.size()
			sum_vertical += vcaches.size()
			sum_failed += int(res.metrics.failed_placements)
			sum_clutter += clutter
			sum_discovery += float(route_metrics["discovery_rate"])
			sum_discovered_count += float(route_metrics["discovered_count"])
			sum_traversal_s += float(route_metrics["traversal_time_s"])
			for d in detours:
				sum_detour_m += float(d)
			st_drawn += sites.size()
			st_vert += vcaches.size()
			st_disc += float(route_metrics["discovery_rate"])
			st_trav += float(route_metrics["traversal_time_s"])
			trials.append({
				"stage": stage,
				"map": bundle["map_id"],
				"seed": s,
				"requested_slots": req_slots,
				"drawn_pockets": sites.size(),
				"vertical_caches": vcaches.size(),
				"failed_placements": int(res.metrics.failed_placements),
				"clutter": clutter,
				"discovery_rate": route_metrics["discovery_rate"],
				"discovered_count": route_metrics["discovered_count"],
				"traversal_time_s": route_metrics["traversal_time_s"],
			})
		var n := float(SEEDS.size())
		per_stage[bundle["map_id"]] = {
			"mean_drawn": snappedf(float(st_drawn) / n, 0.01),
			"mean_vertical": snappedf(float(st_vert) / n, 0.01),
			"mean_discovery_rate": snappedf(st_disc / n, 0.001),
			"mean_traversal_time_s": snappedf(st_trav / n, 0.1),
		}

	var count := float(maxi(1, trials.size()))
	var total_items := maxi(1, sum_drawn + sum_vertical)
	return {
		"id": variant["id"],
		"label": variant["label"],
		"cap": cap,
		"min_drawn": min_drawn,
		"vertical_caches_enabled": use_vertical,
		"trials": trials.size(),
		"mean_requested_slots": snappedf(float(sum_slots) / count, 0.01),
		"mean_drawn_pockets": snappedf(float(sum_drawn) / count, 0.01),
		"mean_vertical_caches": snappedf(float(sum_vertical) / count, 0.01),
		"mean_offspine_sites": snappedf(float(sum_drawn + sum_vertical) / count, 0.01),
		"vertical_caches_total": sum_vertical,
		"vertical_tags": tag_counts,
		"failed_placements_total": sum_failed,
		"spine_clutter_total": sum_clutter,
		"mean_detour_m": snappedf(sum_detour_m / float(total_items), 0.1),
		"mean_discovery_rate": snappedf(sum_discovery / count, 0.001),
		"mean_discovered_count": snappedf(sum_discovered_count / count, 0.01),
		"mean_traversal_time_s": snappedf(sum_traversal_s / count, 0.1),
		"per_stage": per_stage,
	}


func _simulate_route(graph, prepared: Dictionary, sites: Array, vcaches: Array) -> Dictionary:
	var targets := []
	for sp in sites:
		targets.append({"node": int(sp["node"]), "dwell_s": POCKET_DWELL_S, "detour_m": float(prepared.from_line[int(sp["node"])])})
	for vc in vcaches:
		targets.append({"node": int(vc["node"]), "dwell_s": CACHE_DWELL_S, "detour_m": float(vc["from_line"])})
	var line_count := 0
	for n in range(graph.node_count()):
		if (graph.flags(n) & ParkGraph.LINE) != 0:
			line_count += 1
	var spine_m := float(line_count) * ParkGraph.STEP_M
	var spine_s := spine_m / CRUISE_MPS
	var time_s := spine_s
	var discovered := 0
	targets.sort_custom(func(a, b): return a["detour_m"] < b["detour_m"])
	for tgt in targets:
		var trip_s := (float(tgt["detour_m"]) * 2.0) / CRUISE_MPS + float(tgt["dwell_s"])
		if time_s + trip_s <= EXPLORE_WINDOW_S:
			time_s += trip_s
			discovered += 1
	var total := targets.size()
	var rate := 1.0 if total == 0 else float(discovered) / float(total)
	return {
		"discovery_rate": rate,
		"discovered_count": discovered,
		"total_targets": total,
		"traversal_time_s": time_s,
	}


func _measure_bot_stage(variant: Dictionary, bundle: Dictionary) -> Dictionary:
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([20260922, 1, 1, "exp07_bot"])
	var mod := {}
	if int(variant["cap"]) != StageModifier.CAP or bool(variant["vertical"]):
		mod = {"cap": int(variant["cap"]), "min_drawn": int(variant["min_drawn"]), "vertical_caches": bool(variant["vertical"])}
	var res := PocketDraw.draw_for_world(bundle["prepared"], bundle["map"], 1, rng, {}, [], mod)
	game.ctx.run.pocket_draw_cache["1"] = {"sites": res.get("sites", []).duplicate(true)}

	var driver := BotDriver.new(game, "completionist", 1)
	var entered := []
	var finished := []
	game.events.activity_done.connect(func(id: String, _at: Vector3): finished.append(id))
	driver.start()
	var step := 1.0 / 90.0
	var ticks := int(round(BOT_SECONDS / step))
	var start_pos := Vector3.ZERO
	var distance_m := 0.0
	var prev_pos := Vector3.ZERO
	for i in ticks:
		if game.player != null:
			var cur: Vector3 = game.player.shown_position()
			if i == 0:
				start_pos = cur
				prev_pos = cur
			else:
				distance_m += cur.distance_to(prev_pos)
				prev_pos = cur
		if driver.tick(step):
			break
		if i % 6 == 0:
			await process_frame
	var site_count := 0
	var drawn_count := 0
	if game.world != null and game.world.activities != null:
		for s in game.world.activities.sites:
			site_count += 1
			if s.drawn:
				drawn_count += 1
	var out := {
		"variant": variant["id"],
		"bot_seconds": BOT_SECONDS,
		"total_sites_in_world": site_count,
		"drawn_pockets_in_world": drawn_count,
		"vertical_caches_proto": res.get("vertical_caches", []).size(),
		"activities_done": finished.size(),
		"distance_traveled_m": snappedf(distance_m, 0.1),
		"net_displacement_m": snappedf(prev_pos.distance_to(start_pos), 0.1),
	}
	game.free()
	await process_frame
	return out


func _pick_winner(base_g: Dictionary, a_g: Dictionary, b_g: Dictionary) -> Dictionary:
	# Variant A (CAP=12, MIN_DRAWN=4) avoids over-saturating the 260s explore window and credits while raising discovery & keeping traversal under budget.
	var a_score := float(a_g["mean_discovered_count"]) * float(a_g["mean_discovery_rate"])
	var b_score := float(b_g["mean_discovered_count"]) * float(b_g["mean_discovery_rate"])
	var pick: Dictionary = a_g if a_score >= b_score else b_g
	return {
		"winner_id": pick["id"],
		"cap": pick["cap"],
		"min_drawn": pick["min_drawn"],
		"a_effective_yield": snappedf(a_score, 0.01),
		"b_effective_yield": snappedf(b_score, 0.01),
		"discovery_delta_vs_baseline": snappedf(float(pick["mean_discovered_count"]) - float(base_g["mean_discovered_count"]), 0.01),
		"traversal_delta_s": snappedf(float(pick["mean_traversal_time_s"]) - float(base_g["mean_traversal_time_s"]), 0.1),
	}


func _write_artifacts(graph_summary: Dictionary, bot_summary: Dictionary, winner: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ARTIFACT_DIR)
	var doc := {"experiment": "EXP-07", "variants": graph_summary, "bot_stage1": bot_summary, "recommendation": winner}
	var jf := FileAccess.open(ARTIFACT_DIR + "/results.json", FileAccess.WRITE)
	jf.store_string(JSON.stringify(doc, "\t"))
	jf.close()
	var lines := [
		"# EXP-07: Exploration Pocket & Grapple-Cache Density",
		"",
		"| Variant | CAP / MIN_DRAWN | Drawn Pockets | Vertical Caches (DECK/UNDER/LINE) | Total Off-Spine | Discovery Rate | Discovered/Stage | Traversal Time | Spine Clutter |",
		"|---|---|---:|---:|---:|---:|---:|---:|---:|",
	]
	for id in ["baseline", "variant_a", "variant_b"]:
		var r: Dictionary = graph_summary[id]
		var t: Dictionary = r["vertical_tags"]
		lines.append("| %s | %d / %d | %.2f | %.2f (%d/%d/%d) | %.2f | %.1f%% | %.2f | %.1f s | %d |" % [
			r["label"], int(r["cap"]), int(r["min_drawn"]), float(r["mean_drawn_pockets"]),
			float(r["mean_vertical_caches"]), int(t["deck"]), int(t["under"]), int(t["line_perch"]),
			float(r["mean_offspine_sites"]), float(r["mean_discovery_rate"]) * 100.0,
			float(r["mean_discovered_count"]), float(r["mean_traversal_time_s"]), int(r["spine_clutter_total"]),
		])
	lines.append("")
	lines.append("## Recommendation")
	lines.append("- **Winner:** `%s` (`CAP=%d`, `MIN_DRAWN=%d`) with `Graph.LINE/DECK/UNDER` vertical grapple caches (`vertical_grapple_caches`)." % [winner["winner_id"], int(winner["cap"]), int(winner["min_drawn"])])
	lines.append("- Effective off-spine yield (`discovered * discovery_rate`): Variant A = `%.2f` vs Variant B = `%.2f`." % [float(winner["a_effective_yield"]), float(winner["b_effective_yield"])])
	lines.append("- Discovery delta vs Baseline: `+%.2f` sites/stage (`+%.1f s` traversal delta)." % [float(winner["discovery_delta_vs_baseline"]), float(winner["traversal_delta_s"])])
	var mf := FileAccess.open(ARTIFACT_DIR + "/summary.md", FileAccess.WRITE)
	mf.store_string("\n".join(lines) + "\n")
	mf.close()
