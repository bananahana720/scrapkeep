extends SceneTree
# smoke: solo timeout=420s (three 25-second drives on the actual park graph)

const ExperimentFiles := preload("res://tests/support/experiment_files.gd")

const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const PocketDraw := preload("res://src/world/pockets/pocket_draw.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")
const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")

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
		{"id": "variant_a", "label": "Twelve with grapple caches", "cap": 12, "min_drawn": 4, "vertical": true},
		{"id": "variant_b", "label": "Sixteen with grapple caches", "cap": 16, "min_drawn": 4, "vertical": true},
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
	for stats in [a_g, b_g]:
		_t.check("rooms and grapple caches share the cap and every cache has a raised target",
			stats.invalid_layouts == 0 and stats.vertical_caches_total > 0, str(stats.invalid_layouts))
		_t.check("extra destinations increase both visits and variety over the baseline",
			stats.mean_discovered_count > base_g.mean_discovered_count and stats.mean_distinct > base_g.mean_distinct)
	_t.check("Variant A & B increase off-spine sites over Baseline",
		float(a_g["mean_offspine_sites"]) > float(base_g["mean_offspine_sites"]) and float(b_g["mean_offspine_sites"]) > float(base_g["mean_offspine_sites"]),
		"base=%.2f A=%.2f B=%.2f" % [float(base_g["mean_offspine_sites"]), float(a_g["mean_offspine_sites"]), float(b_g["mean_offspine_sites"])])
	_t.check("StageModifier slots respects CAP=12/16 and MIN_DRAWN=4",
		StageModifier.slots({}, 1, 4, 12, 4) == 4 and StageModifier.slots({}, 6, 4, 12, 4) == 4
		and StageModifier.slots({}, 1, 4, 16, 4) == 4 and StageModifier.slots({}, 6, 4, 16, 4) == 4)

	var winner := _pick_winner(base_g, a_g, b_g)
	_t.check("StageModifier.CAP matches EXP-07 winner (%d)" % int(winner["cap"]),
		StageModifier.CAP == int(winner["cap"]),
		"code=%d winner=%d" % [StageModifier.CAP, int(winner["cap"])])

	_write_artifacts(graph_summary, bot_summary, winner)
	quit(_t.verdict())


func _measure_graph_variant(variant: Dictionary, parks: Dictionary) -> Dictionary:
	var trials := 0
	var slots := 0
	var rooms := 0
	var fails := 0
	var caches := 0
	var clutter := 0
	var visits := 0
	var distinct := 0
	var rate := 0.0
	var seconds := 0.0
	var detours := 0.0
	var bad := 0
	var by_park := {}
	for stage: int in parks:
		var park: Dictionary = parks[stage]
		var graph = park.graph
		var authored := StageModifier.authored(park.map)
		var drive := 0.0
		for n in graph.node_count():
			if graph.flags(n) & ParkGraph.LINE:
				drive += ParkGraph.STEP_M / CRUISE_MPS
		var count := 0
		var found := 0
		var types := 0
		for s in SEEDS:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([20260922, s, stage, "exp07"])
			var mod := {"cap": variant.cap, "min_drawn": variant.min_drawn, "vertical_caches": variant.vertical}
			if s % 2 == 0:
				mod.count_scale = 2.0
			var limit := StageModifier.slots(mod, stage, authored)
			var layout := PocketDraw.draw_for_world(park.prepared, park.map, stage, rng, {}, [], mod)
			var targets := []
			for room in layout.sites:
				targets.append({"kind": room.interior.id, "dwell": POCKET_DWELL_S, "distance": park.prepared.from_line[room.node]})
				if graph.flags(room.node) & ParkGraph.LINE:
					clutter += 1
			for cache in layout.vertical_caches:
				targets.append({"kind": "grapple", "dwell": CACHE_DWELL_S, "distance": cache.from_line})
				if graph.flags(cache.node) & ParkGraph.LINE or cache.from_line < 16.0:
					clutter += 1
				if not cache.has("hook") or cache.hook.y - cache.at3.y < PocketDraw.VERTICAL_CACHE_MIN_Y:
					bad += 1
			if targets.is_empty() or targets.size() > limit or targets.size() + authored > int(variant.cap):
				bad += 1
			slots += limit
			rooms += layout.sites.size()
			caches += layout.vertical_caches.size()
			fails += layout.metrics.failed_placements
			var seen := {}
			var elapsed := drive
			var reached := 0
			targets.sort_custom(func(a, b): return a.distance < b.distance)
			for goal in targets:
				detours += float(goal.distance)
				var cost: float = goal.distance * 2.0 / CRUISE_MPS + goal.dwell
				if elapsed + cost <= EXPLORE_WINDOW_S:
					seen[goal.kind] = true
					elapsed += cost
					reached += 1
			count += targets.size()
			found += reached
			types += seen.size()
			seconds += elapsed
			rate += float(reached) / maxi(targets.size(), 1)
			trials += 1
		visits += found
		distinct += types
		by_park[park.map_id] = {"destinations": count, "visited": found, "distinct": types}
	var n := float(trials)
	return {
		"id": variant.id, "label": variant.label, "cap": variant.cap, "min_drawn": variant.min_drawn,
		"trials": trials, "invalid_layouts": bad, "spine_clutter_total": clutter,
		"vertical_caches_total": caches, "failed_placements_total": fails, "per_stage": by_park,
		"mean_requested_slots": slots / n, "mean_drawn_pockets": rooms / n, "mean_vertical_caches": caches / n,
		"mean_offspine_sites": (rooms + caches) / n, "mean_discovery_rate": rate / n,
		"mean_discovered_count": visits / n, "mean_distinct": distinct / n,
		"mean_detour_m": detours / maxi(1, rooms + caches), "mean_traversal_time_s": seconds / n,
	}


func _measure_bot_stage(variant: Dictionary, bundle: Dictionary) -> Dictionary:
	var game = Game.new()
	game.table = "park"
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([20260922, 1, 1, "exp07_bot"])
	var mod := {"cap": variant.cap, "min_drawn": variant.min_drawn, "vertical_caches": variant.vertical}
	var layout := PocketDraw.draw_for_world(bundle.prepared, bundle.map, 1, rng, {}, [], mod)
	game.events.run_started.connect(func(_pilot: String):
		game.run.pocket_draw_cache["1"] = {"sites": layout.sites, "vertical_caches": layout.vertical_caches}
	, CONNECT_ONE_SHOT)
	var driver := BotDriver.new(game, "completionist", 1)
	var finished := []
	game.events.activity_done.connect(func(id: String, _at: Vector3): finished.append(id))
	driver.start()
	await physics_frame
	await physics_frame
	var sites: Array = game.world.activities.sites
	var rooms := sites.filter(func(s): return s.drawn)
	var devices: Array = game.world.interact.devices
	var caches := devices.filter(func(d): return String(d.id).begins_with("vertical_"))
	_t.check("%s loads the generated rooms in the playable park" % variant.id,
		not rooms.is_empty() and rooms.size() == layout.sites.size() and layout.sites.all(func(spec):
			return rooms.any(func(s): return s.interior.id == spec.interior.id)), str(rooms.size()))
	_t.check("%s spawns exactly the planned grapple caches" % variant.id,
		caches.size() == layout.vertical_caches.size() and layout.vertical_caches.all(func(vc):
			return caches.any(func(d): return d.global_position.is_equal_approx(vc.at3))), str(caches.size()))
	var step := 1.0 / Engine.physics_ticks_per_second
	var start: Vector3 = game.player.shown_position()
	var last := start
	var metres := 0.0
	var ticks := 0
	for i in roundi(BOT_SECONDS / step):
		if driver.tick(step):
			break
		await physics_frame
		var pos: Vector3 = game.player.shown_position()
		metres += last.distance_to(pos)
		last = pos
		ticks += 1
	_t.check("%s bot drove in the park" % variant.id, metres > 1.0 and ticks > 0, "%.1f m" % metres)
	var out := {
		"variant": variant.id,
		"bot_seconds": snappedf(ticks * step, 0.01),
		"total_sites_in_world": sites.size(),
		"drawn_pockets_in_world": rooms.size(),
		"vertical_caches_in_world": caches.size(),
		"activities_done": finished.size(),
		"distance_traveled_m": snappedf(metres, 0.1),
		"net_displacement_m": snappedf(last.distance_to(start), 0.1),
	}
	game.free()
	await process_frame
	return out


func _pick_winner(base: Dictionary, a: Dictionary, b: Dictionary) -> Dictionary:
	# Keep the original visit estimate visible. Repeating a balloon gives loot,
	# but only the first teaches the player a new way to get it.
	var a_score: float = a.mean_distinct * a.mean_discovery_rate
	var b_score: float = b.mean_distinct * b.mean_discovery_rate
	var pick := a if a_score >= b_score else b
	return {
		"winner_id": pick.id, "cap": pick.cap, "min_drawn": pick.min_drawn,
		"a_effective_yield": a.mean_discovered_count * a.mean_discovery_rate,
		"b_effective_yield": b.mean_discovered_count * b.mean_discovery_rate,
		"a_distinct_yield": a_score, "b_distinct_yield": b_score,
		"discovery_delta_vs_baseline": pick.mean_discovered_count - base.mean_discovered_count,
		"traversal_delta_s": pick.mean_traversal_time_s - base.mean_traversal_time_s,
	}


func _write_artifacts(graph_summary: Dictionary, bot_summary: Dictionary, winner: Dictionary) -> void:
	var dir := ExperimentFiles.directory("EXP-07")
	var doc := {"experiment": "EXP-07", "variants": graph_summary, "bot_stage1": bot_summary, "recommendation": winner}
	_t.check("write discovery metrics", ExperimentFiles.write(dir.path_join("results.json"), JSON.stringify(doc, "\t")), dir)
	var lines := [
		"# Exploration in the six parks",
		"",
		"Half the simulated shifts have extra supplies. Each follows the nearest detours that fit in 260 seconds. Every room design and the first grapple cache count toward variety. The bot column measures a separate drive in Spillway.",
		"",
		"| Cap | Rooms | Balloons | Visited | Different | Share visited | Seconds | On road | Bot distance |",
		"|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
	]
	for id in ["baseline", "variant_a", "variant_b"]:
		var r: Dictionary = graph_summary[id]
		lines.append("| %d | %.2f | %.2f | %.2f | %.2f | %.1f%% | %.1f | %d | %.1f m |" % [
			r.cap, r.mean_drawn_pockets, r.mean_vertical_caches, r.mean_discovered_count,
			r.mean_distinct, r.mean_discovery_rate * 100.0, r.mean_traversal_time_s, r.spine_clutter_total,
			bot_summary[id].distance_traveled_m])
	lines.append("")
	lines.append("The %d-site cap gives the higher variety score. Multiplying different discoveries by the share visited gives %.2f for 12 and %.2f for 16. Counting repeat visits gives %.2f and %.2f." % [
		winner.cap, winner.a_distinct_yield, winner.b_distinct_yield, winner.a_effective_yield, winner.b_effective_yield])
	_t.check("write discovery summary", ExperimentFiles.write(dir.path_join("summary.md"), "\n".join(lines) + "\n"), dir)
