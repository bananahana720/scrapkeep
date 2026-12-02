extends SceneTree

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const NeutralWorks := preload("res://src/world/neutral_works.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

var t := T.new("living_map_director_elevation_test")


class MiniCombat extends RefCounted:
	var strikes := 0

	func strike(enemy: Node3D, _kind: String, force: float, _part := "", source := "") -> void:
		strikes += 1
		if is_instance_valid(enemy) and enemy.has_method("take_damage"):
			enemy.set("last_damage_source", source)
			enemy.take_damage(force * 10.0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ChallengeDials.reset()
	HazardHits.reset_for_tests()
	_check_cross_faction_dials()
	await _check_baited_kill_attribution()
	await _check_neutral_works()
	await _check_normal_behavioral_elites()
	HazardHits.reset_for_tests()
	ChallengeDials.reset()
	quit(t.verdict())


func _check_cross_faction_dials() -> void:
	t.eq("hazard.hits_enemies_by_stage enabled across stages 1-6",
		ChallengeDials.value("hazard.hits_enemies_by_stage"), [1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
	var all_on := true
	for stage in range(1, 7):
		all_on = all_on and HazardHits.applies(stage)
	t.check("HazardHits.applies returns true for all 6 stages", all_on)


func _spawn_dummy_enemy(parent: Node3D, at: Vector3, hp_val := 20.0) -> Enemy:
	var e := Enemy.new()
	e.kind = "chaser"
	e.scrap_value = 3
	e.hp = hp_val
	e.max_hp = hp_val
	parent.add_child(e)
	e.add_to_group("enemy")
	e.global_position = at
	return e


func _check_baited_kill_attribution() -> void:
	HazardHits.reset_for_tests()
	var stage_root := Node3D.new()
	root.add_child(stage_root)
	var callbacks: Array[Dictionary] = []
	HazardHits.set_baited_kill_handler(func(info: Dictionary): callbacks.append(info))

	var ambient := _spawn_dummy_enemy(stage_root, Vector3(10.0, 1.5, 0.0), 10.0)
	HazardHits.strike(self, func(_p: Vector3) -> bool: return true, "lightning", 25.0, 5.0, {})
	t.eq("un-baited hazard kill grants zero baited kills", HazardHits.baited_kills, 0)
	t.eq("un-baited hazard kill increments ambient kills", HazardHits.ambient_kills, 1)
	t.eq("un-baited hazard kill invokes zero callbacks", callbacks.size(), 0)
	await process_frame
	if is_instance_valid(ambient):
		ambient.free()

	var baited := _spawn_dummy_enemy(stage_root, Vector3(12.0, 1.5, 0.0), 10.0)
	baited.note_player_bait("ram")
	baited.advance_bait_clock(2.5)
	t.check("enemy remains player-baited inside 4.0 s window", baited.is_player_baited())
	HazardHits.strike(self, func(_p: Vector3) -> bool: return true, "lightning", 25.0, 5.0, {})
	t.eq("baited hazard kill increments baited_kills", HazardHits.baited_kills, 1)
	t.eq("baited hazard kill invokes injected callback once", callbacks.size(), 1)
	t.eq("baited callback captures source and bait_cause",
		[callbacks[0].get("source", ""), callbacks[0].get("bait_cause", "")], ["lightning", "ram"])
	await process_frame
	if is_instance_valid(baited):
		baited.free()

	var expired := _spawn_dummy_enemy(stage_root, Vector3(14.0, 1.5, 0.0), 10.0)
	expired.note_player_bait("bite")
	expired.advance_bait_clock(4.2)
	t.check("enemy bait expires past 4.0 s window", not expired.is_player_baited())
	HazardHits.strike(self, func(_p: Vector3) -> bool: return true, "flood", 25.0, 5.0, {})
	t.eq("expired-bait hazard kill does not count as baited", HazardHits.baited_kills, 1)
	t.eq("expired-bait hazard kill invokes no extra callback", callbacks.size(), 1)
	await process_frame
	if is_instance_valid(expired):
		expired.free()

	var combat := MiniCombat.new()
	var props := Destructibles.new()
	props.build([
		{"id": "p_ambient", "tier": 1, "at": [20.0, 1.0, 0.0], "size": [1.5, 1.5, 1.5]},
		{"id": "p_baited", "tier": 1, "at": [30.0, 1.0, 0.0], "size": [1.5, 1.5, 1.5]},
		{"id": "p_survive", "tier": 1, "at": [40.0, 1.0, 0.0], "size": [1.5, 1.5, 1.5]},
	], {"root": stage_root, "combat": combat, "no_visuals": true, "cruise": 14.0})
	var shrap_ambient := _spawn_dummy_enemy(stage_root, Vector3(21.5, 1.0, 0.0), 10.0)
	props.on_blast(Vector3(20.0, 1.0, 0.0), 2.0, "brute_charge", 1, 3)
	t.eq("ambient brute_charge shrapnel kill leaves baited_kills unchanged", HazardHits.baited_kills, 1)
	t.eq("ambient brute_charge shrapnel kill invokes zero extra callbacks", callbacks.size(), 1)

	var shrap_baited := _spawn_dummy_enemy(stage_root, Vector3(31.5, 1.0, 0.0), 10.0)
	shrap_baited.note_player_bait("fling")
	props.on_blast(Vector3(30.0, 1.0, 0.0), 2.0, "ram", 1, 3)
	t.eq("baited shrapnel kill increments baited_kills", HazardHits.baited_kills, 2)
	t.eq("baited shrapnel kill invokes injected callback", callbacks.size(), 2)
	t.eq("baited shrapnel callback captures debris source and fling cause",
		[callbacks[1].get("source", ""), callbacks[1].get("bait_cause", "")], ["debris:p_baited", "fling"])

	var shrap_survive := _spawn_dummy_enemy(stage_root, Vector3(41.5, 1.0, 0.0), 500.0)
	props.on_blast(Vector3(40.0, 1.0, 0.0), 2.0, "ram", 1, 3)
	t.check("player shrapnel survivor is marked player-baited", shrap_survive.is_player_baited() and shrap_survive.player_bait_cause() == "debris")

	props.teardown()
	props.free()
	await process_frame
	for node in [shrap_ambient, shrap_baited, shrap_survive]:
		if is_instance_valid(node):
			node.free()
	stage_root.free()
	HazardHits.clear_baited_kill_handler()


func _count_areas(node: Node) -> int:
	var n := 1 if node is Area3D else 0
	for child in node.get_children():
		n += _count_areas(child)
	return n


func _check_neutral_works() -> void:
	var raw := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../scripts/challenge/fairness.json"))
	var parsed = JSON.parse_string(raw)
	t.check("fairness.json lists works_surge in worldCauses",
		parsed is Dictionary and NeutralWorks.SURGE_SOURCE in (parsed as Dictionary).get("worldCauses", []))

	var park := ParkMap.new("res://src/world/park/park_dam.json")
	var host := Node3D.new()
	root.add_child(host)
	var works := NeutralWorks.new()
	host.add_child(works)
	var built := works.build(12345, 1, park, {"height": func(_x: float, _z: float) -> float: return 0.0, "cruise": 14.0})
	t.check("park stage spawns 2-3 neutral Old Works haulers", built >= NeutralWorks.MIN_COUNT and built <= NeutralWorks.MAX_COUNT, str(built))
	t.eq("exactly one sparse Area3D per hauler", works.sensor_count(), built)
	t.eq("Area3D tree count matches sparse bound", _count_areas(works), built)
	var all_neutral := true
	for h in works.hauler_nodes():
		var ok: bool = String(h.get_meta("allegiance", "")) == "neutral" \
			and String(h.get_meta("machine_kind", "")) == NeutralWorks.MACHINE_KIND \
			and not h.is_in_group("enemy") and not h.is_in_group("spectator")
		all_neutral = all_neutral and ok
	t.check("all haulers carry neutral machine canon metadata and non-enemy groups", all_neutral)

	var positions_a: Array[Vector3] = []
	for i in built:
		positions_a.append(works.hauler_position(i))
	var works_b := NeutralWorks.new()
	host.add_child(works_b)
	var built_b := works_b.build(12345, 1, park, {"height": func(_x: float, _z: float) -> float: return 0.0, "cruise": 14.0})
	var deterministic := built == built_b
	for i in mini(built, built_b):
		deterministic = deterministic and positions_a[i].is_equal_approx(works_b.hauler_position(i))
	t.check("hauler placement is deterministic from isolated sub-RNG", deterministic)
	works_b.teardown()
	works_b.free()

	var harvests: Array[Dictionary] = []
	var player_hits: Array[Dictionary] = []
	works.build(99, 1, null, {
		"spots": [Vector3(0.0, 0.0, 0.0), Vector3(30.0, 0.0, 0.0), Vector3(60.0, 0.0, 0.0)],
		"height": func(_x: float, _z: float) -> float: return 0.0,
		"cruise": 14.0,
		"on_harvest": func(pay: Dictionary): harvests.append(pay),
		"on_player_hit": func(dmg: float, vel: Vector3, src: String): player_hits.append({"dmg": dmg, "vel": vel, "src": src}),
	})
	t.eq("explicit 3 haulers built with 3 sparse sensors", [works.hauler_count(), works.sensor_count()], [3, 3])
	var p0 := works.hauler_position(0)
	works.step(0.016, p0, Vector3(5.0, 0.0, 0.0), 14.0)
	t.eq("slow roll under 0.85 cruise does not harvest", works.hauler_state(0), "patrol")
	works.step(0.016, works.hauler_position(0), Vector3(12.5, 0.0, 0.0), 14.0)
	t.eq("ram at >= 0.85 cruise harvests hauler 0", works.hauler_state(0), "harvested")
	works.note_slam(works.hauler_position(1))
	works.step(0.016, Vector3(99.0, 0.0, 99.0), Vector3.ZERO, 14.0)
	t.eq("slam harvests hauler 1", works.hauler_state(1), "harvested")
	works.step(0.016, works.hauler_position(2), Vector3(13.0, 0.0, 0.0), 14.0)
	t.eq("harvesting all 3 haulers pays <= 6 cogs plus scrap",
		[works.loot_paid().cogs, works.loot_paid().cogs <= NeutralWorks.COG_CAP, works.loot_paid().scrap > 0, harvests.size()],
		[6, true, true, 3])

	HazardHits.reset_for_tests()
	var bait_callbacks: Array[Dictionary] = []
	HazardHits.set_baited_kill_handler(func(info: Dictionary): bait_callbacks.append(info))
	player_hits.clear()
	works.build(101, 2, null, {
		"spots": [Vector3(0.0, 0.0, 0.0), Vector3(40.0, 0.0, 0.0)],
		"height": func(_x: float, _z: float) -> float: return 0.0,
		"cruise": 14.0,
		"on_player_hit": func(dmg: float, vel: Vector3, src: String): player_hits.append({"dmg": dmg, "vel": vel, "src": src}),
	})
	var h0_pos := works.hauler_position(0)
	var baited_enemy := _spawn_dummy_enemy(host, h0_pos + Vector3(2.0, 1.5, 0.0), 15.0)
	baited_enemy.note_player_bait("harpoon_fling")
	var unbaited_enemy := _spawn_dummy_enemy(host, h0_pos + Vector3(-2.5, 1.5, 0.0), 15.0)
	var armed := works.note_harpoon_fling(h0_pos + Vector3(1.0, 0.0, 0.0), "harpoon_fling")
	t.eq("harpoon fling provokes nearby neutral hauler", armed, 1)
	t.eq("provoked hauler enters warning state", works.hauler_state(0), "warning")
	var tele := works.hauler_telegraph(0)
	t.check("provoked hauler emits 0.75 s striped ground telegraph",
		tele != null and is_equal_approx(tele.warn_seconds, NeutralWorks.SURGE_WARN_S) and bool(tele.get_meta("striped_ground", false)))

	works.step(0.40, h0_pos, Vector3(16.0, 0.0, 0.0), 14.0)
	t.eq("no discharge before 0.75 s telegraph finishes", works.discharge_stats().discharges, 0)
	t.eq("sparse Area3D count unchanged during stepping", _count_areas(works), 2)

	works.step(0.40, h0_pos, Vector3(16.0, 0.0, 0.0), 14.0)
	var stats := works.discharge_stats()
	t.eq("hauler discharges after 0.75 s with works_surge source", [stats.discharges, stats.source], [1, "works_surge"])
	t.eq("discharge strikes both nearby enemies via HazardHits", stats.enemies_struck, 2)
	t.eq("rolling ball at cruise inside surge ring takes zero hits", player_hits.size(), 0)
	t.eq("discharge credits baited enemy kill and ignores un-baited kill", [HazardHits.baited_kills, HazardHits.ambient_kills, bait_callbacks.size()], [1, 1, 1])
	t.eq("telegraph freed after discharge", works.active_telegraph_count(), 0)

	var h1_pos := works.hauler_position(1)
	t.check("direct hostile provoke arms second hauler", works.provoke(1, "hostile_fire"))
	works.step(0.80, h1_pos + Vector3(1.0, 1.0, 0.0), Vector3(1.0, 0.0, 0.0), 14.0)
	t.eq("stalled ball inside surge ring is punished with works_surge",
		[player_hits.size(), player_hits[0].src if not player_hits.is_empty() else ""], [1, "works_surge"])

	works.teardown()
	t.eq("teardown clears all haulers, sensors, and telegraphs",
		[works.hauler_count(), works.sensor_count(), works.active_telegraph_count()], [0, 0, 0])
	await process_frame
	t.eq("zero Area3D leaks after teardown", _count_areas(works), 0)
	t.eq("zero neutral_works group nodes left after teardown", get_nodes_in_group(NeutralWorks.GROUP_NAME).size(), 0)
	for node in [baited_enemy, unbaited_enemy]:
		if is_instance_valid(node):
			node.free()
	works.free()
	host.free()
	HazardHits.clear_baited_kill_handler()


func _check_normal_behavioral_elites() -> void:
	for id in ["stamp", "rail", "rearblast", "arc_fence", "slag_wake"]:
		var row: Dictionary = EliteAffixes.row(id)
		t.check("affix %s exists with warn >= 0.7 s" % id, not row.is_empty() and float(row.warn_seconds) >= 0.7)
		t.check("affix %s has zero HP stat scaling" % id, not row.stats.has("hp") and not row.stats.has("max_hp"))
		t.check("affix %s has valid SfxBank mechanic_tag" % id, SfxBank.has_recipe(String(row.mechanic_tag)))
	t.check("arc_fence and slag_wake marked spatial", EliteAffixes.is_spatial("arc_fence") and EliteAffixes.is_spatial("slag_wake"))

	var d1 := Director.new(42)
	d1.set_run_tier_reader(func(): return 0)
	d1.dial_stage = 1
	d1.threat = 1.0
	d1.stage_time = 10.0
	t.check("Normal stage 1 before 45 s keeps behavioral affixes off", not d1.normal_affix_active())
	d1._place_pack(Vector2(30.0, 0.0), ["plated_brute", "winch_drone"], Vector2.ZERO, true)
	t.check("Normal stage 1 < 45 s elite brute gets no arrival affix", not d1.arrivals[0].has("affix"))
	t.eq("Normal stage 1 < 45 s normal_affix_for_spawn returns empty", d1.normal_affix_for_spawn(d1.arrivals[0]), "")

	d1.arrivals.clear()
	d1.stage_time = Director.TIER_SECONDS
	t.check("Normal stage 1 at >= 45 s enables behavioral affixes", d1.normal_affix_active())
	var seen_t0: Array[String] = []
	for _i in 5:
		var start := d1.arrivals.size()
		d1._place_pack(Vector2(30.0, 0.0), ["plated_brute", "winch_drone"], Vector2.ZERO, true)
		t.check("Tier-0 arrival dict stays bit-identical without affix key", not d1.arrivals[start].has("affix"))
		seen_t0.append(d1.normal_affix_for_spawn(d1.arrivals[start]))
		t.eq("partner winch_drone gets no normal behavioral affix", d1.normal_affix_for_spawn(d1.arrivals[start + 1]), "")
	t.eq("Normal stage 1 >= 45 s rotates all 5 behavioral affixes", seen_t0, ["stamp", "rail", "rearblast", "arc_fence", "slag_wake"])

	var d2 := Director.new(43)
	d2.set_run_tier_reader(func(): return 0)
	d2.dial_stage = 2
	d2.threat = 1.25
	d2.stage_time = 0.0
	t.check("Normal stage >= 2 enables behavioral affixes at t=0", d2.normal_affix_active())
	d2._place_pack(Vector2(30.0, 0.0), ["plated_brute", "winch_drone"], Vector2.ZERO, true)
	t.check("Tier-0 stage 2 arrival dict stays bit-identical", not d2.arrivals[0].has("affix"))
	t.eq("Normal stage 2 elite brute receives behavioral affix via normal_affix_for_spawn",
		d2.normal_affix_for_spawn(d2.arrivals[0]), "stamp")
	t.near("Normal director hp_scale equals stage threat", d2.hp_scale(), 1.25)
	d2.set_run_tier_reader(func(): return 1)
	t.near("HARD director hp_scale still equals stage threat (ruling al)", d2.hp_scale(), 1.25)

	var game := Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	game.run.run_tier = 0
	var ball: Vector3 = game.player.ball_position()
	var at: Vector3 = game.ctx.terrain.drop_point(ball.x + 8.0, ball.z, 1.8)
	var plain = game.combat.spawn_enemy("plated_brute", at)
	var arc = game.combat.spawn_enemy("plated_brute", at + Vector3(4.0, 0.0, 0.0))
	var slag = game.combat.spawn_enemy("plated_brute", at + Vector3(8.0, 0.0, 0.0))
	t.check("apply_elite_affix attaches arc_fence on Normal brute", arc.apply_elite_affix("arc_fence", 1))
	t.check("apply_elite_affix attaches slag_wake on Normal brute", slag.apply_elite_affix("slag_wake", 1))
	t.eq("arc_fence Normal brute keeps exact base max_hp (0 HP inflation)", [arc.max_hp, arc.hp], [plain.max_hp, plain.hp])
	t.eq("slag_wake Normal brute keeps exact base max_hp (0 HP inflation)", [slag.max_hp, slag.hp], [plain.max_hp, plain.hp])
	t.check("arc_fence brute shows distinct visual cue",
		arc.elite_cue() != null and String(arc.elite_cue().get_meta("affix_cue_id", "")) == "arc_fence")
	t.check("slag_wake brute shows distinct visual cue",
		slag.elite_cue() != null and String(slag.elite_cue().get_meta("affix_cue_id", "")) == "slag_wake")

	var arc_tele = arc._commit(Vector3(0.0, 0.0, 6.0))
	t.check("arc_fence commits LANE telegraph with warn >= 0.7 s",
		arc_tele != null and arc_tele.shape == Telegraph.Shape.LANE and arc.warn_seconds >= 0.7)
	var slag_tele = slag._commit(Vector3(0.0, 0.0, 6.0))
	t.check("slag_wake commits RING telegraph with warn >= 0.7 s",
		slag_tele != null and slag_tele.shape == Telegraph.Shape.RING and slag.warn_seconds >= 0.7)

	var world_callbacks: Array[Dictionary] = []
	var baited_signals: Array[Dictionary] = []
	game.world.set_baited_kill_handler(func(info: Dictionary): world_callbacks.append(info))
	game.ctx.events.environment_baited_kill.connect(func(enemy_pos: Vector3, cause: String):
		baited_signals.append({"at": enemy_pos, "cause": cause}))
	game.player.redline.set_mode("on")
	game.player.redline.value = 0.0
	game.player.redline.reset_counts()
	game.combat.reset_w52_telemetry()
	var world_baited = game.combat.spawn_enemy("chaser", at + Vector3(12.0, 0.0, 0.0))
	var world_neighbor = game.combat.spawn_enemy("chaser", at + Vector3(15.5, 0.0, 0.0))
	var neighbor_hp0: float = world_neighbor.hp
	world_baited.hp = 10.0
	world_baited.note_player_bait("ram")
	HazardHits.strike(self, func(p: Vector3) -> bool:
		return Vector2(p.x - world_baited.global_position.x, p.z - world_baited.global_position.z).length() < 1.5,
		"lightning", 25.0, 5.0, {})
	game.combat._step_deferred_procs()
	t.eq("world baited kill handler receives callback", [game.world.baited_kills, world_callbacks.size()], [1, 1])
	t.check("world baited kill emits environment_baited_kill with source",
		baited_signals.size() == 1 and baited_signals[0].cause == "lightning", str(baited_signals))
	t.check("combat credits Redline skim and Depth-1 synergy spark on baited kill",
		game.player.redline.skims == 1 and game.player.redline.value > 0.0
		and game.combat.w52_proc_count("environment_baited_kill") == 1
		and game.combat.max_w52_proc_depth <= 1 and world_neighbor.hp < neighbor_hp0,
		"skims=%d heat=%.1f procs=%d depth=%d hp=%.1f->%.1f" % [
			game.player.redline.skims, game.player.redline.value,
			game.combat.w52_proc_count("environment_baited_kill"), game.combat.max_w52_proc_depth,
			neighbor_hp0, world_neighbor.hp])

	plain.free()
	arc.free()
	slag.free()
	if is_instance_valid(world_baited):
		world_baited.free()
	if is_instance_valid(world_neighbor):
		world_neighbor.free()
	game.free()
	await process_frame
