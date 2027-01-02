extends SceneTree
# smoke: timeout=180s

const Game := preload("res://src/game.gd")
const Parts := preload("res://src/build/parts.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Synergies := preload("res://src/build/synergies.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const DamageNumbers := preload("res://src/presentation/damage_numbers.gd")
const T := preload("res://tests/support/t.gd")

# World 1 items and progression (Codex world 1 review on main d561e6eb, 24 Oct; design #2, #3,
# #5, #6 and feel #2). On the park table, the one a launched game and --profile=sitting play:
# 1. Every part of the park list drops, and every maker set completes for every pilot from what the
#    table's sources offer (it was an eighteen-part list: 27 parts never dropped, three sets
#    could not complete).
#    Every evolution can be reached: four were not, because their parts were on the old maps' list only.
# PLANT --plant-forgotten -> [every evolution can be reached in the parks]
# 2. Spare Frame, the earned save, has a source: the relic tier, for every pilot.
# 3. Actives are on by default, and a run opens racked.
# 4. Punch Rivet panels add their flat damage to a weapon hit and a ball contact, not to procs.
# 5. The damage a hit's listeners read (the damage number, crit flash and hit-stop) is what
#    the hit removed, armour multiplier included.
# 6. The ram preview reads base cruise: a cruise up never drops it below CRUISE.

const RIVETS := 5
const PUNCH := 30.0

var _t := T.new("world1_loot_fixes_test")
var _game
var _ticks := 0


func _initialize() -> void:
	_check_parts()
	_check_offer_pools()
	_check_evolutions()
	_check_spare_frame()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _check_parts() -> void:
	var offered_parts: Array = (AlphaDefs.PARTS + AlphaDefs.EXPANSION_PARTS).filter(ParkDefs.part_in_play)
	_t.check("the park table offers 71 parts, no more", offered_parts.size() == 71, "%d parts" % offered_parts.size())
	var before = Synergies.table
	Synergies.table = ParkDefs
	var short: Array = []
	for def in ClassDef.all():
		var pool: Array = Parts.offer_pool(def.id, ItemGen.RARITIES)
		for maker in MakerSets.SETS:
			var offered: Array = pool.filter(func(id): return Parts.maker_of(id) == maker)
			if offered.size() < MakerSets.SETS[maker]["pieces"]:
				short.append("%s for %s (%s)" % [maker, def.id, offered])
	Synergies.table = before
	_t.check("every maker set completes for every pilot from park offers", short.is_empty(), "short: %s" % [short])


func _check_evolutions() -> void:
	var before: Variant = Synergies.table
	Synergies.table = ParkDefs
	var found := {}
	for def: ClassDef in ClassDef.all():
		for id: String in Parts.offer_pool(def.id, ItemGen.RARITIES):
			found[id] = true
	Synergies.table = before
	if T.plant_active("--plant-forgotten"):
		var _gone := found.erase("prism_splitter")
	var dead: Array = []
	for into: String in Synergies.all_evolutions_w52():
		var needs: Array = Synergies.all_evolutions_w52()[into]
		if not needs.all(func(id: String) -> bool: return found.has(id)):
			dead.append("%s needs %s" % [into, needs])
	var _reached := _t.check("every evolution can be reached in the parks", dead.is_empty(), "%s" % [dead])


func _check_offer_pools() -> void:
	var seen := {}
	var bad_alpha := []
	var rows := Parts.rows()
	var all_rows := Parts.all_rows()
	for id in AlphaDefs.PARTS:
		if seen.has(id) or not rows.has(id):
			bad_alpha.append(id)
			continue
		seen[id] = true
		var r: Dictionary = rows[id]
		if bool(r.get("milestone_only", false)) or bool(r.get("shop_only", false)) or Parts.is_burden(id) or String(r.get("rarity", "")) == "relic":
			bad_alpha.append(id)
	_t.check("AlphaDefs.PARTS has 71 valid unique non-burden non-relic non-special entries",
		seen.size() == 71 and bad_alpha.is_empty(), "size=%d bad=%s" % [seen.size(), bad_alpha])
	var before = Synergies.table
	var mismatch := []
	for table in [ParkDefs, AlphaDefs]:
		Synergies.table = table
		var allowed := {}
		for id in table.PARTS:
			allowed[id] = true
		if table == ParkDefs:
			for id: String in ParkDefs.EARNED_PARTS + ParkDefs.LATER_PARTS + ParkDefs.RULE_PARTS:
				allowed[id] = true
			for id: String in ParkDefs.LEFT_OUT:
				var _out := allowed.erase(id)
		else:
			for id in AlphaDefs.EXPANSION_PARTS:
				allowed[id] = true
		for stage in range(1, table.COUNT + 1):
			for def in ClassDef.all():
				var sources := []
				for src in ["fabricator", "vault", "milestone"]:
					sources.append(Parts.source_rarities(src, stage))
				for tier in 3:
					sources.append(Parts.gate_rarities(tier, stage))
				for rarities in sources:
					var resolved: Array = ItemGen.resolve_rarities(rarities)
					var got := Parts.offer_pool(def.id, rarities)
					var want := []
					for id in all_rows:
						if not allowed.has(id) or Parts.is_burden(id):
							continue
						var r: Dictionary = all_rows[id]
						if not (r["rarity"] in resolved) or bool(r.get("shop_only", false)):
							continue
						if not Parts.seam_met(String(r.get("needs", ""))):
							continue
						var only := String(r.get("class_id", ""))
						if only != "" and only != def.id:
							continue
						want.append(id)
					got.sort()
					want.sort()
					if got != want:
						mismatch.append("%s s%d %s %s" % [def.id, stage, rarities, got])
	Synergies.table = before
	_t.eq("offer_pool per stage and pilot matches curated whitelist", mismatch, [])


func _check_spare_frame() -> void:
	var before = Synergies.table
	Synergies.table = ParkDefs
	var without: Array = []
	var relics := {}
	for def in ClassDef.all():
		var pool: Array = Parts.offer_pool(def.id, ["relic"])
		relics[def.id] = pool
		if not "spare_frame" in pool:
			without.append(def.id)
	Synergies.table = before
	_t.check("Spare Frame drops at relic tier for every pilot", without.is_empty() and Parts.row("spare_frame")["rarity"] == "relic",
		"pilots without it: %s; relic pools %s" % [without, relics])


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_ticks += 1
	if _ticks == 1:
		_game.ctx.calm = true
		_t.eq("actives default on", _game.tuning.option("actives"), "on")
		_game.flow.press_start()
		_game.flow.choose_class(0)
	elif _ticks == 20:
		var rack = _game.combat.get("actives")
		_t.check("a run opens with an active racked", rack != null and rack.enabled() and rack.active_id != "",
			"racked %s" % (rack.active_id if rack != null else "no rack"))
		_check_punch_rivet()
		_check_shown_damage()
		_check_ram_preview()
		_game.free()
		quit(_t.verdict())
		return true
	return false


func _chaser(offset: float) -> Node3D:
	var terrain = _game.ctx.terrain
	var at: Vector3 = terrain.spawn_point(1) + Vector3(offset, 0.0, 14.0)
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", terrain.drop_point(at.x, at.z, 1.5))
	enemy.set_process(false)
	enemy.set_physics_process(false)
	enemy.plating = 0.0
	enemy.hp = 1000.0
	return enemy


func _loss(kind: String, force: float, source := "") -> float:
	var enemy := _chaser(0.0)
	var before: float = enemy.hp
	_game.combat.strike(enemy, kind, force, "", source)
	var lost := before - float(enemy.hp)
	enemy.queue_free()
	return lost


func _set_rivets(n: int) -> void:
	_game.ctx.run.panels.clear()
	for i in n:
		_game.ctx.run.panels.append("punch_rivet")
	_game.ctx.build.recompute()


func _check_punch_rivet() -> void:
	_set_rivets(0)
	var bolt := _loss("frost", PUNCH, "weapon")
	var ram := _loss("ram", 20.0)
	var proc := _loss("synergy", PUNCH)
	_set_rivets(RIVETS)
	_t.near("Punch Rivet panels read through the build", _game.ctx.build.panel_punch(), float(RIVETS))
	var bolt_r := _loss("frost", PUNCH, "weapon")
	var ram_r := _loss("ram", 20.0)
	var proc_r := _loss("synergy", PUNCH)
	_t.check("rivets add to a weapon hit", bolt_r - bolt >= RIVETS - 0.001, "%.2f -> %.2f" % [bolt, bolt_r])
	_t.check("rivets add to a ram", ram_r - ram >= RIVETS - 0.001, "%.2f -> %.2f" % [ram, ram_r])
	_t.near("rivets leave a proc alone", proc_r, proc, 0.001)
	# A special striking as "ram" keeps the panels' heft (their mass) but not their punch.
	var special_r := _loss("ram", 20.0, "special")
	_t.near("rivets leave a special's ram alone", special_r, ram_r - RIVETS, 0.001)
	_set_rivets(0)
	# would_crush asks the same punch the strike lands: a chaser between the bare ram and the
	# riveted ram is crushed, so the ball rolls through the kill instead of bouncing off it.
	_set_rivets(RIVETS)
	var enemy := _chaser(-8.0)
	enemy.hp = ram + RIVETS * 0.5
	var crush: bool = _game.combat.would_crush(enemy, "ram", 20.0)
	_game.combat.strike(enemy, "ram", 20.0)
	var killed: bool = not is_instance_valid(enemy) or enemy.is_dead()
	_t.check("would_crush matches a riveted ram's kill", crush and killed, "would_crush %s, killed %s" % [crush, killed])
	if is_instance_valid(enemy):
		enemy.queue_free()
	_set_rivets(0)


func _check_shown_damage() -> void:
	var shown := []
	var results := []
	var listen := func(enemy: Node3D, kind: String, force: float):
		var result: Dictionary = _game.combat.resolve(enemy, kind, force)
		results.append(result)
		shown.append(float(result["dealt"]))
	_game.ctx.events.enemy_struck.connect(listen)
	var enemy := _chaser(8.0)
	var before: float = enemy.hp
	_game.combat.strike(enemy, "arc", PUNCH)
	var lost := before - float(enemy.hp)
	_game.ctx.events.enemy_struck.disconnect(listen)
	_t.check("an arc hit on a wet chaser is raised by its armour", String(enemy.get_meta("armour_read", "")) == "weak" and is_equal_approx(lost, PUNCH * 1.25),
		"lost %.2f of %.1f, read %s" % [lost, PUNCH, enemy.get_meta("armour_read", "")])
	_t.check("the shown damage is the damage removed", shown.size() == 1 and absf(float(shown[0]) - lost) < 0.001,
		"shown %s, removed %.2f" % [shown, lost])
	_t.check("a weak armour read alone is no crit", results.size() == 1 and not DamageNumbers.is_crit(results[0], 0.0),
		"%s" % [results])
	enemy.queue_free()
	# A drill crew's plate takes the first breaking hit whole: the hit is marked absorbed, so no
	# number rises for the 0 it removes.
	results.clear()
	_game.ctx.events.enemy_struck.connect(listen)
	var terrain = _game.ctx.terrain
	var at: Vector3 = terrain.spawn_point(1) + Vector3(-16.0, 0.0, 14.0)
	var crew: Node3D = _game.ctx.spawner.spawn_enemy("drill_crew", terrain.drop_point(at.x, at.z, 1.5))
	crew.set_process(false)
	crew.set_physics_process(false)
	var hp_before: float = crew.hp
	_game.combat.strike(crew, "arc", 200.0)
	_game.ctx.events.enemy_struck.disconnect(listen)
	_t.check("a plate-absorbed hit is marked and removes nothing",
		results.size() == 1 and bool(results[0].get("absorbed", false)) and is_equal_approx(float(crew.hp), hp_before),
		"absorbed %s, hp %.1f -> %.1f" % [results[0].get("absorbed", false) if results.size() > 0 else "-", hp_before, crew.hp])
	crew.queue_free()


func _check_ram_preview() -> void:
	var player = _game.player
	var tuning = player.tuning
	var base: float = tuning.tier_cruise()
	player.state.velocity = Vector3(base * 0.6, 0.0, 0.0)
	tuning.set_mod("cruise", 1.5)
	var modded_tier: int = SpeedTier.of(player.state.velocity.length(), tuning.f("cruise"))
	var preview: float = _game.combat.ram_punch_now()
	tuning.set_mod("cruise", 1.0)
	player.state.velocity = Vector3.ZERO
	_t.check("a cruise up keeps the ram preview at CRUISE", modded_tier < SpeedTier.CRUISE and preview > 0.0,
		"modded tier %d, preview %.1f" % [modded_tier, preview])
