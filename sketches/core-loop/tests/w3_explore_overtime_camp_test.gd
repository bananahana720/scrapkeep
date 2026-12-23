extends SceneTree

const Harpoon := preload("res://src/movement/harpoon.gd")
const CrackedCache := preload("res://src/world/cracked_cache.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Push := preload("res://tests/workshop/push.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Interactables := preload("res://src/world/interactables.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const Overtime := preload("res://src/world/overtime.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Practice := preload("res://tools/support/camp_practice.gd")
const PilotLiveliness := preload("res://src/presentation/pilot_liveliness.gd")
const PocketDraw := preload("res://src/world/pockets/pocket_draw.gd")
const Profile := preload("res://src/core/profile.gd")
const RiskSites := preload("res://src/world/park/risk_sites.gd")
const RunState := preload("res://src/core/run_state.gd")
const Sandbox := preload("res://src/world/camp_sandbox.gd")
const Secrets := preload("res://src/core/secrets.gd")
const ShiftBoard := preload("res://src/core/shift_board.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const T := preload("res://tests/support/t.gd")

const PARK_IDS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]

var _t := T.new("w3_explore_overtime_camp_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_d10_risk_payloads()
	_d10_interactables_and_trade_contracts()
	_d10_exp07_promotion_and_vertical_caches()
	_d11_pre_win_secrets_and_world_finds()
	_d11_universal_overtime()
	await _live_game_stage_and_camp()
	ShiftVariants.clear_force()
	quit(_t.verdict())


func _d10_risk_payloads() -> void:
	_t.check("RiskSites.DETOUR_MAX_M >= 450 m", RiskSites.DETOUR_MAX_M >= 450.0, "%.0f" % RiskSites.DETOUR_MAX_M)
	var kinds_seen := {}
	for map_id in PARK_IDS:
		var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
		var g = ParkGraph.read("res://assets/park/%s/graph.bin" % map_id)
		var sites: Dictionary = RiskSites.read(map_id).get("data", {})
		_t.eq("%s RiskSites.validate clean" % map_id, RiskSites.validate(sites, map.park, g), [])
		_t.eq("%s each risk route resolves to one prize" % map_id, RiskSites.risk_payloads(map_id, map.park).size(), sites.risk_rows.size())
		var payloads := RiskSites.risk_payloads(map_id, map.park)
		_t.check("%s exposes >= 1 risk payload" % map_id, not payloads.is_empty(), str(payloads.size()))
		for p in payloads:
			kinds_seen[String(p["kind"])] = true
			_t.check("%s payload %s sits inside play_rect" % [map_id, p["id"]], map.play_rect.has_point(p["at"]), str(p["at"]))
	_t.check("all 3 real payload kinds covered across the 6 parks",
		kinds_seen.has("cursed_altar") and kinds_seen.has("relic_vault") and kinds_seen.has("double_core_cache"),
		str(kinds_seen.keys()))

	# Planted faults for risk payload validation.
	var dam_map := ParkMap.new("res://src/world/park/park_dam.json")
	var dam_sites: Dictionary = RiskSites.read("park_dam").get("data", {}).duplicate(true)
	var no_payload: Dictionary = dam_sites.duplicate(true)
	(no_payload["risk_rows"][0] as Dictionary).erase("payload")
	_t.check("a risk route needs a reward", not RiskSites.validate(no_payload, dam_map.park).is_empty())
	for bad_at in [[], [null, 0], [NAN, 2], [9000, 9000]]:
		var lost: Dictionary = dam_sites.duplicate(true)
		lost.risk_rows[0].payload.at = bad_at
		_t.check("missing or unreachable reward position is rejected", not RiskSites.validate(lost, dam_map.park).is_empty())
	var bad_kind: Dictionary = dam_sites.duplicate(true)
	bad_kind["risk_rows"][0]["payload"]["kind"] = "plain_terrain"
	_t.check("planted: invalid payload kind turns RiskSites.validate RED", not RiskSites.validate(bad_kind, dam_map.park, null).is_empty())


func _d10_interactables_and_trade_contracts() -> void:
	_t.eq("Interactables.PLACEMENTS keys unchanged (spillway only)", Interactables.PLACEMENTS.keys(), ["spillway"])
	for map_id in PARK_IDS:
		var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
		var g = ParkGraph.read("res://assets/park/%s/graph.bin" % map_id)
		var placements := Interactables.placements_for(map_id)
		_t.check("%s has >= 1 parked interactable placement (bet_crate)" % map_id,
			placements.any(func(p): return String(p.get("device", "")) == "bet_crate"), str(placements))
		for p in placements:
			var at: Vector2 = p["at"]
			var n: int = g.nearest(at)
			_t.check("%s placement %s inside play_rect & OPEN" % [map_id, p["id"]],
				map.play_rect.grow(-20.0).has_point(at) and (g.flags(n) & ParkGraph.OPEN) != 0)
		var relic := Interactables.relic_spot_for(map_id)
		_t.check("%s has guaranteed PARK_RELIC_SPOTS" % map_id,
			relic != Vector2.INF and map.play_rect.grow(-20.0).has_point(relic) and (g.flags(g.nearest(relic)) & ParkGraph.OPEN) != 0,
			str(relic))
		var prizes := _collect_prizes(map_id, map)
		var conflicts := _prize_spacing_conflicts(prizes, 8.0)
		_t.check("%s keeps all prizes at least 8 m apart across tables" % map_id, conflicts.is_empty(), str(conflicts))
	var planted := [{"id": "relic:park_islands", "at": Vector2(-344.0, 136.0)}, {"id": "find:islands_lookout_radio", "at": Vector2(-344.0, 136.0)}]
	_t.check("planted prize overlap at (-344, 136) fails 8 m spacing check", not _prize_spacing_conflicts(planted, 8.0).is_empty())

	# TradePockets contracts & RunState curse stack hook (single-count deduplication).
	var ev := GameEvents.new()
	var run := RunState.new(ev)
	run.begin(ClassDef.all()[0])
	run.run_seed = 12345
	run.stage = 2
	run.add_cogs(250)
	var mem := run.trade_memory
	var curse_offer := {"stage": 2, "family": "risk", "interior_id": "curse_counter", "curse": true, "sacrifice": false,
		"full_health_bump": true, "chance": 0.45, "recency": 1.0, "safe_share": 0.0, "refusal_weight": 1.0,
		"skip_time": 0.0, "sacrifice_chance": 0.39, "pool_floor": 0.2, "tier": 2}
	TradePockets.see(mem, curse_offer)
	var accepted := TradePockets.accept_offer(mem, curse_offer, run)
	_t.check("accept_offer marks curse on live RunState without double-counting",
		bool(accepted["accepted"]) and run.cursed() and int(accepted["curse_stacks"]) == 1 and mem.risk_taken,
		str(accepted))

	var signed := TradePockets.sign_overtime_contract(run)
	_t.check("TradePockets.sign_overtime_contract succeeds on live run", bool(signed.get("ok", false)), str(signed))
	var settled := TradePockets.settle_overtime_contract(run, 18.0, Vector3.ZERO)
	_t.check("TradePockets.settle_overtime_contract pays cogs + part on time",
		bool(settled.get("ok", false)) and bool(settled.get("won", false)) and int(settled.get("cogs_paid", 0)) >= int(TradePockets.CONTRACTS[TradePockets.OVERTIME_CONTRACT]["payout_cogs"]),
		str(settled))

	# Late settlement adds curse stack.
	run.stage = 3
	TradePockets.sign_overtime_contract(run)
	var late := TradePockets.settle_overtime_contract(run, 99.0, Vector3.ZERO)
	_t.check("late overtime contract records contract curse stack", bool(late.get("ok", false)) and not bool(late.get("won", true)) and int(late.get("curse_stacks", 0)) >= 1, str(late))

	var low_bid := TradePockets.bid_salvage_auction(run, 10)
	_t.eq("salvage auction rejects bid below min_bid", String(low_bid.get("reason", "")), "bid_too_low")
	var won_bid := TradePockets.bid_salvage_auction(run, 160)
	_t.check("salvage auction 160 cogs rolls high-impact relic/rare part",
		bool(won_bid.get("ok", false)) and bool(won_bid.get("high_impact", false)) and String(won_bid.get("part_id", "")) != "",
		str(won_bid))
	ev.free()


func _d10_exp07_promotion_and_vertical_caches() -> void:
	_t.eq("StageModifier.CAP promoted to EXP-07 winner 12", StageModifier.CAP, 12)
	_t.eq("StageModifier.MIN_DRAWN promoted to EXP-07 winner 4", StageModifier.MIN_DRAWN, 4)

	var map := ParkMap.new("res://src/world/park/park_dam.json")
	var graph = ParkGraph.read("res://assets/park/park_dam/graph.bin")
	var prepared := PocketDraw.prepare_world(graph, map)
	var run := RunState.new()
	run.begin(ClassDef.all()[0])
	run.run_seed = 999
	run.stage = 1
	var drawn := PocketDraw.stage_sites(graph, map, run, 42, {}, prepared, {}, true)
	var vcaches := PocketDraw.stage_vertical_caches(run, 1)
	_t.check("PocketDraw.stage_sites draws pockets within promoted MIN_DRAWN/CAP", drawn.size() >= 1 and drawn.size() <= StageModifier.CAP, str(drawn.size()))
	_t.check("Side routes have a hook above every cache, clear of the racing line",
		not vcaches.is_empty() and vcaches.all(func(v): return v.hook.is_equal_approx(v.at3 + Vector3.UP * PocketDraw.CACHE_HOOK_M) and v.from_line >= PocketDraw.VERTICAL_CACHE_MIN_FROM_LINE_M),
		str(vcaches.size()))
	_t.eq("PocketDraw.validate_doc remains green with stage_sites cache", PocketDraw.validate_doc(PocketDraw.to_doc(run.pocket_draw_cache), 1), "")


func _d11_pre_win_secrets_and_world_finds() -> void:
	var path := "user://w3-secrets-prewin-%d.json" % OS.get_process_id()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var fresh := Profile.new(path)
	fresh.load_profile()
	_t.check("fresh profile has not earned first_win", not fresh.earned("first_win"))
	for map_id in PARK_IDS:
		var stage_rooms := Secrets.stage_room_sites(map_id, fresh)
		_t.check("%s unlocks Run-1 stage cracked-wall Secret Room pre-first-win" % map_id, stage_rooms.size() == 1, str(stage_rooms))
	_t.check("meta tune remains gated post-first-win", not Secrets.tune_open(fresh))
	_t.check("meta prestige paints remain gated post-first-win", Secrets.held(fresh)["paints"].is_empty())
	_t.eq("meta timed prestige door stays gated on fresh profile", Secrets.door_sites("park_dam", fresh), [])

	# W2/W3 WORLD_FINDS validation + WARDS + PLATES.
	var finds_per_map := {}
	var codex_all := {}
	for id in Secrets.WORLD_FINDS:
		var f: Dictionary = Secrets.WORLD_FINDS[id]
		var map_id := String(f["map"])
		finds_per_map[map_id] = int(finds_per_map.get(map_id, 0)) + 1
		var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
		var g = ParkGraph.read("res://assets/park/%s/graph.bin" % map_id)
		codex_all[String(f["codex"]["id"])] = int(f["world"])
		for spot in f["spots"]:
			var at := Vector2(float(spot["at"][0]), float(spot["at"][1]))
			var n: int = g.nearest(at)
			_t.check("W%d find %s (%s) inside play_rect & OPEN | DOOR_OK" % [int(f["world"]), id, spot["site"]],
				map.play_rect.grow(-20.0).has_point(at) and (g.flags(n) & (ParkGraph.OPEN | ParkGraph.DOOR_OK)) == (ParkGraph.OPEN | ParkGraph.DOOR_OK) and is_finite(g.d_spawn_node(n)))
			_t.check("W%d find %s names real park_row" % [int(f["world"]), id],
				map.park["park_rows"].any(func(r): return String(r["id"]) == String(spot["site"])))
			for act in map.park["activity_rows"]:
				_t.check("find %s clears activity %s >= 60m" % [id, act["id"]],
					at.distance_to(Vector2(float(act["at"][0]), float(act["at"][1]))) >= 60.0)
	_t.eq("W2 & W3 each author 2 finds per map", finds_per_map, {"park_pit": 2, "park_sinkhole": 2, "park_islands": 2, "park_crown": 2})
	for w in [2, 3]:
		var list: Array = Secrets.STAGE_WORLD_CODEX.get(w, [])
		_t.eq("STAGE_WORLD_CODEX[%d] lists 4 finds" % w, list.size(), 4)
		for cid in list:
			_t.eq("STAGE_WORLD_CODEX[%d] id %s comes from world %d finds" % [w, cid, w], int(codex_all.get(cid, 0)), w)

	var lore_ids := {}
	for row in LoreRows.ROWS:
		lore_ids[String(row["id"])] = true
	for map_id in PARK_IDS:
		var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
		_t.check("%s has >= 1 ward_sites" % map_id, not Secrets.ward_sites(map.park).is_empty())
		var ps := Secrets.plate_sites(map.park)
		_t.check("%s has >= 3 resolved PLATES" % map_id, ps.size() >= 3, str(ps.size()))
		for p in ps:
			_t.check("%s plate note %s exists in LoreRows" % [map_id, p["note"]], lore_ids.has(String(p["note"])), String(p["note"]))


func _d11_universal_overtime() -> void:
	for i in PARK_IDS.size():
		var map_id: String = PARK_IDS[i]
		var world := ParkDefs.world_of(i + 1)
		var row: Dictionary = LockRows.row(map_id)
		var lock: Dictionary = row.get("lock", {})
		var ot: Dictionary = lock.get("overtime", {})
		_t.check("%s has universal overtime block in LockRows" % map_id, not ot.is_empty(), str(lock.keys()))
		var elite := Overtime.elite_kind_for(ot, world)
		if world == 1:
			_t.eq("%s overtime elite matches W1 plated_brute" % map_id, elite, "plated_brute")
		elif world == 2:
			_t.check("%s overtime elite is W2-aligned (pit_jaw or drill_crew)" % map_id, elite in ["pit_jaw", "drill_crew"], elite)
		else:
			_t.eq("%s overtime elite matches W3 ballast_heavy" % map_id, elite, "ballast_heavy")


func _check_cache(game, stage: int) -> void:
	var planned := PocketDraw.stage_vertical_caches(game.run, stage)
	var racks: Array = game.world.interact.devices.filter(func(d): return String(d.id).begins_with("vertical_"))
	_t.check("each drawn grapple cache has one live landing", not planned.is_empty() and racks.size() == planned.size())
	var live := true
	for site: Dictionary in planned:
		var found := racks.filter(func(r): return r.global_position.is_equal_approx(site.at3))
		if found.size() != 1 or not site.has("hook"):
			live = false
			continue
		var landmark: Node3D = found[0].get_node_or_null("AnchorFlareBalloon")
		live = live and landmark != null and landmark.global_position.is_equal_approx(site.hook)
	if not _t.check("the latch and loot land where the route promised", live and not planned.is_empty()):
		return
	var first: Dictionary = planned.front()
	var cache = racks.filter(func(r): return r.global_position.is_equal_approx(first.at3)).front()
	var balloon: Node3D = cache.get_node("AnchorFlareBalloon")
	var from: Vector3 = cache.global_position + cache.global_basis.z * 14.0 + Vector3.UP * 2.0
	game.player.reset_to(from)
	var space: PhysicsDirectSpaceState3D = game.player.body().get_world_3d().direct_space_state
	var aim := Harpoon.target(game.player.kit, game.player.tuning, space, [], from, from.direction_to(balloon.global_position), from)
	if not _t.check("the balloon is a real hook target", aim.get("body") == balloon, str(aim)):
		return
	_t.check("aiming does not open the case", cache.offers.is_empty())
	game.player.grapple_to(aim.point, aim.normal, aim.body)
	await physics_frame
	await physics_frame
	if not _t.check("one hook reveals three parts without choosing for you", cache.offers.size() == 3 and not cache.spent, str(cache.offers)):
		return
	var shown: Array = cache.offers.duplicate()
	game.player.release_grapple()
	game.player.grapple_to(aim.point, aim.normal, aim.body)
	await physics_frame
	_t.eq("a second grapple keeps the same offer", cache.offers, shown)
	game.player.release_grapple()
	var entry: Vector3 = cache.to_global(CrackedCache.PEDESTALS[0])
	entry.y = game.ctx.terrain.height(entry.x, entry.z) + 1.0
	game.player.reset_to(entry)
	for tick in 3:
		await physics_frame
	_t.check("rolling through the left stand claims the part", cache.spent and cache.taken == shown[0] and shown[0] in game.run.parts, str(shown))
	cache.take(1)
	_t.eq("a spent stand cannot pay twice", cache.taken, shown[0])


func _live_game_stage_and_camp() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	for _i in 6:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()

	# 1) Camp onboarding walk from title: ShiftBoard contracts, 4 biome pads, the crew at home.
	game.ctx.profile.unlock_pilot("runner_gunner")
	game.ctx.profile.unlock_pilot("tarn")
	_t.check("ShiftBoard has >= 3 contract offers", ShiftBoard.contract_offers().size() >= 3)
	_t.check("ShiftBoard.sign_contract activates overtime variant", bool(ShiftBoard.sign_contract("overtime_rush").get("ok", false)))
	game.screens.toggle_camp()
	await physics_frame
	await physics_frame
	var hub = game.camp_hub
	_t.check("Camp has one work board", hub != null and hub.built and hub.zone_ids().has("dispatch"))
	var board_at: Vector3 = hub.zone_position("dispatch")
	var approach: Vector3 = board_at.direction_to(hub.root.global_position)
	var stop := board_at + approach * 1.5
	stop.y = 1.3
	game.player.reset_to(stop)
	for tick in 5:
		await physics_frame
	_t.eq("one board gives one prompt", hub.prompt_words(), ["Work orders"])
	Push.key(root, KEY_E)
	for tick in 3:
		await process_frame
	var page = game.screens.work_orders_page()
	_t.check("interact opens next run on the board", game.screens.work_orders_open() and page.active_tab == "contracts" and not game.screens.walk_live())
	if game.screens.work_orders_open():
		var rush := page.find_child("overtime_rush", true, false) as Button
		var storm := page.find_child("monsoon_haul", true, false) as Button
		_t.check("three offers show who can sign", rush != null and storm != null and page.find_child("highdraft_eclipse", true, false) != null)
		if rush != null and storm != null:
			_t.check("the Dig job tells me what unlocks it", storm.disabled and "the Waking" in storm.text)
			var left := rush.get_node("Action") as Label
			var right := storm.get_node("Action") as Label
			_t.check("Locked and available actions line up", left.text == "Sign" and right.text == "Locked"
				and is_equal_approx(left.get_global_rect().end.x, right.get_global_rect().end.x))
			_t.check("The loan has to be earned", "Recover the Pump Striker" in rush.text)
			Push.click(root, storm)
			_t.eq("clicking locked work cannot sign it", ShiftBoard.next_contract(game.ctx.profile), {})
			rush.grab_focus()
			Push.key(root, KEY_ENTER)
			await process_frame
			_t.eq("Enter signs the order for the next departure", ShiftBoard.next_contract(game.ctx.profile).get("id"), "overtime_rush")
			_t.check("the signed order keeps focus and shows how to withdraw", rush.has_focus() and rush.get_node("Action").text == "Withdraw")
			Push.pad(root, JOY_BUTTON_A)
			await process_frame
			_t.eq("a pad can withdraw that order", ShiftBoard.next_contract(game.ctx.profile), {})
			Push.click(root, rush)
			_t.eq("one click signs exactly once", ShiftBoard.next_contract(game.ctx.profile).get("id"), "overtime_rush")
			Push.click(root, rush)
			_t.eq("the same click withdraws it", ShiftBoard.next_contract(game.ctx.profile), {})
	Push.key(root, KEY_ESCAPE)
	await process_frame
	_t.check("leaving the board gives back the ball", game.screens.walk_live())
	var sandbox: Sandbox = Practice.stand(hub)
	_t.check("CampSandbox built with all 4 biome practice pads",
		sandbox != null and Sandbox.biome_pad_ids() == ["water_sheet_ram", "bank_carve_lip", "verb_switch_shield", "chemistry_dummy"])
	if sandbox != null:
		var r1 := sandbox.trigger_pad("water_sheet_ram")
		var r2 := sandbox.trigger_pad("bank_carve_lip")
		var r3 := sandbox.trigger_pad("verb_switch_shield")
		var r4a := sandbox.trigger_pad("chemistry_dummy", "heat")
		var r4b := sandbox.trigger_pad("chemistry_dummy", "cold")
		_t.check("biome pads respond cleanly",
			bool(r1.get("wet", false)) and bool(r2.get("vault", false))
			and String(r3.get("shield", "")) == "exposed"
			and String(r4a.get("element", "")) == "heat" and String(r4b.get("fusion", "")) == "heat+cold",
			str([r1, r2, r3, r4a, r4b]))
		_t.eq("chemistry pad does not inflate enemy group count", get_nodes_in_group("enemy").size(), sandbox.live_count())
	# Whoever is home is alive: they breathe, blink and look about, each on a clock of their own (camp_living_test).
	var breathing := 0
	for cid in hub.crew_standing():
		var sitter = hub.crew_figure(cid).get_meta("sitter")
		breathing += int(sitter != null and sitter.alive and sitter.clock > 0.0)
	_t.check("everyone home in camp is alive", breathing == hub.crew_standing().size() and breathing > 0,
		"%d of %d" % [breathing, hub.crew_standing().size()])
	game.screens.toggle_camp()
	await physics_frame

	# 2) Enter W2 park_pit (stage 3) on fresh Run-1 profile & verify secret room + D10/D11 spawns.
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	game.flow.enter_stage(3, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	await physics_frame
	var rooms: Array = game.world.activities.sites.filter(func(s): return String(s.name).begins_with("Secret_"))
	_t.check("Run-1 fresh profile spawns W2 park_pit Secret Room", rooms.size() == 1, str(rooms.map(func(s): return s.name)))
	var owned_ids := []
	for d in game.world.interact.devices:
		if is_instance_valid(d):
			owned_ids.append(String(d.id))
	_t.check("W2 park_pit spawns bet_crate", "pit_bet_crate" in owned_ids, str(owned_ids))
	_t.check("W2 park_pit spawns relic_cache", "relic_cache" in owned_ids, str(owned_ids))
	_t.check("W2 park_pit spawns risk payloads", "risk_pit_floor_sump" in owned_ids and "risk_pit_barge_apron" in owned_ids, str(owned_ids))
	_t.check("W2 park_pit spawns W2 healing ward", "ward_pit_wash_ward" in owned_ids, str(owned_ids))
	var pit_finds: Array = game.world.activities.sites.filter(func(s): return s.has_meta("find")).map(func(s): return s.row_id)
	for find_id in ParkDefs.WORLD_FINDS:
		if ParkDefs.WORLD_FINDS[find_id]["map"] == game.ctx.stages.of(3)["map"]:
			_t.check("W2 park_pit spawns " + find_id, find_id in pit_finds, str(pit_finds))
	_t.check("W2 park_pit spawns vertical grapple caches", owned_ids.any(func(x): return x.begins_with("vertical_")), str(owned_ids))

	await _check_cache(game, 3)

	# 3) Enter W3 park_crown (stage 6) on fresh Run-1 profile & verify secret room + D10/D11 spawns + cursed altar hook.
	game.flow.enter_stage(6, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	await physics_frame
	var w3_rooms: Array = game.world.activities.sites.filter(func(s): return String(s.name).begins_with("Secret_"))
	_t.check("Run-1 fresh profile spawns W3 park_crown Secret Room", w3_rooms.size() == 1, str(w3_rooms.map(func(s): return s.name)))
	var finds: Array = game.world.activities.sites.filter(func(s): return s.has_meta("find"))
	var w3_ids := []
	var altar_dev = null
	for d in game.world.interact.devices:
		if is_instance_valid(d):
			w3_ids.append(String(d.id))
			if String(d.id) == "risk_crown_west_alcove":
				altar_dev = d
	_t.check("W3 park_crown spawns bet_crate, relic_cache, risk altar, ward, finds, vertical caches",
		"crown_bet_crate" in w3_ids and "relic_cache" in w3_ids and "risk_crown_west_alcove" in w3_ids
		and "ward_crown_bajada_ward" in w3_ids and finds.any(func(s): return s.row_id == "crown_meander_seep")
		and w3_ids.any(func(x): return x.begins_with("vertical_")),
		str(w3_ids))
	await _check_cache(game, 6)
	if altar_dev != null:
		var cores_before := int(game.run.bonus_cores)
		game.world.interact.fire(altar_dev)
		_t.check("firing risk_crown_west_alcove grants bonus cores", int(game.run.bonus_cores) > cores_before, "before=%d after=%d" % [cores_before, int(game.run.bonus_cores)])

	game.free()
	await process_frame


func _collect_prizes(map_id: String, map) -> Array:
	var out := []
	var relic := Interactables.relic_spot_for(map_id)
	if relic != Vector2.INF:
		out.append({"id": "relic:" + map_id, "at": relic})
	for p in Interactables.placements_for(map_id):
		if p.has("at"):
			out.append({"id": "placement:" + String(p.get("id", "")), "at": p["at"]})
	for find_id in ParkDefs.WORLD_FINDS:
		var row: Dictionary = ParkDefs.WORLD_FINDS[find_id]
		if String(row.get("map", "")) != map_id:
			continue
		for spot in row.get("spots", []):
			var xy: Array = spot.get("at", [])
			if xy.size() >= 2:
				out.append({"id": "find:%s:%s" % [find_id, String(spot.get("site", ""))], "at": Vector2(float(xy[0]), float(xy[1]))})
	for a in map.park.get("activity_rows", []):
		var xy: Array = a.get("at", [])
		if xy.size() >= 2:
			out.append({"id": "activity:" + String(a.get("id", "")), "at": Vector2(float(xy[0]), float(xy[1]))})
	for r in map.park.get("rescue_rows", []):
		var xy: Array = r.get("at", [])
		if xy.size() >= 2:
			out.append({"id": "rescue:" + String(r.get("id", "")), "at": Vector2(float(xy[0]), float(xy[1]))})
	for c in map.park.get("contraption_rows", []):
		if c.get("cache") is Dictionary and c["cache"].has("at"):
			var xy: Array = c["cache"]["at"]
			if xy.size() >= 2:
				out.append({"id": "cache:" + String(c.get("id", "")), "at": Vector2(float(xy[0]), float(xy[1]))})
	return out


static func _prize_spacing_conflicts(prizes: Array, min_m := 8.0) -> Array:
	var out := []
	for i in prizes.size():
		for j in range(i + 1, prizes.size()):
			var a: Dictionary = prizes[i]
			var b: Dictionary = prizes[j]
			var d: float = (a["at"] as Vector2).distance_to(b["at"] as Vector2)
			if d < min_m:
				out.append("%s <-> %s (%.2f m)" % [a["id"], b["id"], d])
	return out
