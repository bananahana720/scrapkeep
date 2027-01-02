extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Roster := preload("res://src/combat/roster.gd")
const Director := preload("res://src/world/director.gd")
const Activities := preload("res://src/world/activities.gd")
const AmbushAltar := preload("res://src/world/ambush_altar.gd")
const Worlds := preload("res://src/core/worlds.gd")
const CombatCodex := preload("res://src/combat/codex_entries.gd")
const BossCodex := preload("res://src/boss/codex_entries.gd")
const CodexWorld := preload("res://src/world/codex_world.gd")
const Codex := preload("res://src/core/codex.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")

# Every enemy kind that can spawn has a codex entry with a trick and a detector that can
# fire it, and every world codex row has a detector. Reachable kinds are collected from
# every stage table the game can pick (game.gd TABLES): each row's authored packs and
# elite (or, with no authored packs, the director's own packs and the row's ancient),
# its map's activity sites, its Warden and the Warden's guard, the vault when the table
# has one, the miniboss when the row has timed events, and the world bosses' summons. A
# detector reference is a DETECTORS row naming a script whose source fires the entry's id. An id in
# DETECTOR_PENDING is the reverse: nothing fires it, or it has to come off that list.
# Every combat page the codex lists is about a kind a park run can meet, with each park's
# stand-ins cast; a page about one it cannot meet is listed only for a save that holds it. So is a
# trick on DETECTOR_PENDING or RETIRED, whose machine a run does meet.
# The parks are read as a launch plays them (game.gd LAUNCH_BEYOND).
# PLANT --plant-silent-boss-trick -> [boss detector brindle_crane_drop]
# PLANT --plant-shown -> [page mat_slip can be met]
# PLANT --plant-hidden -> [page counter_ram is left out only if unmet]
# PLANT --plant-listed -> [page slag_hop is on a list and left out]

# Spawns written into code rather than a table, each cited where it happens.
const WARDEN_GUARD := "swarm_remnant"  # combat/warden.gd guard_kind(); brood's lamp_swarm is in its packs
const BOSS_SUMMONS := {
	"brindle": ["lobber"],  # boss/boss.gd: ctx.spawner.spawn_enemy("lobber", ...)
	"waking": [],
	"mind": ["mind_hand"],  # boss/mind.gd: ctx.spawner.spawn_enemy("mind_hand", ...)
}

const FIRED_BY_ATTACK := ["mind_lane"]  # boss/mind.gd: a dodged attack fires "mind_" and its family
# Pieces a boss makes that have no roster row but do have a codex page.
const BOSS_PIECES := {"waking": ["crew_fitter"]}  # boss/waking.gd: spawn_enemy("crew_fitter", ...)

# Roster kinds no table, site or summon reaches today. Each keeps its script and gets no
# new entry (ST4 ruling 1); the test fails if one becomes reachable, so its entry is written then.
# jolt_layer, swatter, catch_trap, linker and splitter have no home world: no park's packs name
# them, and a park would send a local stand-in if one did (combat/pack_muster.gd).
const NEVER_SPAWNS := ["miniboss", "vault", "netcaster", "bola_thrower", "gyro_jammer",
	"reactor_relic", "splitter_pod", "jolt_layer", "swatter", "catch_trap", "linker", "splitter"]


func _initialize() -> void:
	var t := T.new("codex_coverage_test")
	ParkDefs.reset(ParkDefs.PARKS, Game.LAUNCH_BEYOND)
	var reach := _reachable(t)
	_check_enemies(t, reach)
	_check_never(t, reach)
	_check_pages(t)
	_check_combat_detectors(t)
	_check_world(t)
	_check_bosses(t)
	ParkDefs.reset()
	quit(t.verdict())


# {kind: [variants]}: every kind some table can spawn, with the Warden's variants.
func _reachable(t) -> Dictionary:
	var reach := {}
	var park_sites := {}
	for id in Game.TABLES:
		var table = Game.TABLES[id]
		for row in table.DEFS:
			var packs: Array = row.get("packs", table.packs())
			for pack in packs:
				_add_all(reach, pack["kinds"])
			_add_all(reach, row.get("elite", table.elite()).get("kinds", []))
			if packs.is_empty():
				_add_all(reach, ["chaser", "lobber", String(row.get("ancient", ""))])
				for pack_id in Director.PACKS:
					_add_all(reach, [Director.PACKS[pack_id]["controller"], Director.PACKS[pack_id]["punisher"]])
			_add(reach, "warden", String(row.get("warden_variant", "")))
			if String(row.get("warden_family", "")) == Roster.SWARM:
				_add(reach, WARDEN_GUARD)
			if not row.get("event_mix", {}).is_empty():
				_add(reach, "miniboss")
			var map = Terrain.map_named(String(row["map"]), int(row["stage"]))
			_add_sites(reach, map)
			if String(row["map"]).begins_with("park_"):
				_add_sites(park_sites, map)
		if table.has_vault():
			_add(reach, "vault")
	for world in Worlds.ROWS:
		_add_all(reach, BOSS_SUMMONS.get(String(world["boss"]), []))
	_add_all(reach, AmbushAltar.PACK)
	t.check("park site kinds found", not park_sites.is_empty(), "%d kinds: %s" % [park_sites.size(), park_sites])
	return reach


func _add_sites(reach: Dictionary, map) -> void:
	for site in map.activity_sites:
		var rule: Dictionary = Activities.RULES.get(site["id"], {})
		_add_all(reach, site.get("pack", rule.get("pack", [])))
		if rule.has("kind"):
			_add(reach, String(rule["kind"]))


func _add_all(reach: Dictionary, kinds: Array) -> void:
	for kind in kinds:
		_add(reach, String(kind))


func _add(reach: Dictionary, kind: String, variant := "") -> void:
	if kind == "":
		return
	if not reach.has(kind):
		reach[kind] = []
	if variant != "" and not variant in reach[kind]:
		reach[kind].append(variant)


func _check_enemies(t, reach: Dictionary) -> void:
	t.check("reachable kinds found", reach.size() >= 10, "%d kinds: %s" % [reach.size(), reach])
	for kind in reach:
		t.check("roster row " + kind, Roster.has(kind))
		t.check("entry for " + kind, _covered(kind, ""), "an entry whose detector names %s" % kind)
		for variant in reach[kind]:
			t.check("entry for %s %s" % [kind, variant], _covered(kind, variant), "an entry for the %s variant" % variant)


# An entry for the kind and variant ("" is the shared entry) that is declared, has a trick,
# and whose detector script fires it.
func _covered(kind: String, variant: String) -> bool:
	for id in CombatCodex.DETECTORS:
		var row: Dictionary = CombatCodex.DETECTORS[id]
		if row["kind"] == kind and String(row.get("variant", "")) == variant and _fires(id, row["script"]):
			return true
	return false


func _fires(id: String, script: String) -> bool:
	var entry := {}
	for row in CombatCodex.all():
		if row["id"] == id:
			entry = row
	if entry.is_empty() or String(entry["text"]).strip_edges() == "" or String(entry["clue"]).strip_edges() == "":
		return false
	return script != "" and FileAccess.get_file_as_string(script).contains('discover("%s"' % id)


func _check_never(t, reach: Dictionary) -> void:
	for kind in NEVER_SPAWNS:
		t.check("never spawns " + kind, Roster.has(kind) and not reach.has(kind), "no table, site or summon reaches it")
	for kind in Roster.ROWS:
		t.check("accounted " + kind, reach.has(kind) or kind in NEVER_SPAWNS, "reachable, or listed as never spawning")


# {kind: true}: what a run through the parks can send, stand-ins and all.
func _met_in_parks() -> Dictionary:
	var met := {}
	for row in ParkDefs.DEFS:
		var stage := int(row["stage"])
		var world := ParkDefs.world_of(stage)
		var kinds: Array = []
		for pack in row.get("packs", ParkDefs.packs()):
			kinds.append_array(pack["kinds"])
		kinds.append_array(row.get("elite", ParkDefs.elite()).get("kinds", []))
		var map = Terrain.map_named(String(row["map"]), stage)
		var sites := {}
		_add_sites(sites, map)
		kinds.append_array(sites.keys())
		for site in map.activity_sites:
			for alt in site.get("alts", []):
				kinds.append_array(alt.get("pack", []))
		for home in map.park.home_rows:
			kinds.append(home["enemy"])
		kinds.append_array(Roster.THREAT_REINFORCEMENTS.get(String(row.get("ancient", "")), []))
		kinds.append_array(AmbushAltar.PACK)
		for boss in Worlds.ROWS:
			if int(boss["id"]) == world:
				kinds.append_array(BOSS_SUMMONS.get(String(boss["boss"]), []))
				for piece in BOSS_PIECES.get(String(boss["boss"]), []):
					met[piece] = true
		for kind in kinds:
			met[PackMuster.stand_in(String(kind), world, stage)] = true
		met["warden"] = true
		if String(row.get("warden_family", "")) == Roster.SWARM:
			met[WARDEN_GUARD] = true
	return met


func _check_pages(t) -> void:
	var met := _met_in_parks()
	var codex := Codex.new()
	codex.storage_dir = "user://codex_coverage"
	for entry in CombatCodex.all():
		if T.plant_active("--plant-shown"):
			entry.erase("unmet")
		if entry["id"] == "counter_ram" and T.plant_active("--plant-hidden"):
			entry["unmet"] = true
		if entry["id"] == "slag_hop" and T.plant_active("--plant-listed"):
			entry["unlisted"] = false
		codex.declare(entry)
	var listed: Array = codex.entries("enemy").map(func(e: Dictionary) -> String: return e["id"])
	var held := ""
	for id in CombatCodex.DETECTORS:
		var kind := String(CombatCodex.DETECTORS[id]["kind"])
		if kind == "":
			continue
		if id in CombatCodex.DETECTOR_PENDING or id in CombatCodex.RETIRED:
			t.check("page %s is on a list and left out" % id, not id in listed, kind)
		elif id in listed:
			t.check("page %s can be met" % id, met.has(kind), kind)
		else:
			t.check("page %s is left out only if unmet" % id, not met.has(kind), kind)
			held = id
	t.check("a page is left out", held != "")
	codex.mark_known(held)
	var after: Array = codex.entries("enemy").map(func(e: Dictionary) -> String: return e["id"])
	t.check("a save that holds such a page keeps it", held in after and after.size() == listed.size() + 1, held)
	codex.free()


func _check_combat_detectors(t) -> void:
	for id in CombatCodex.ids():
		var row: Dictionary = CombatCodex.DETECTORS.get(id, {})
		var pending: bool = id in CombatCodex.DETECTOR_PENDING
		t.check("combat detector " + id, not row.is_empty() and _fires(id, String(row.get("script", ""))) != pending,
			"DETECTORS row %s, pending %s" % [row, pending])
	for id in CombatCodex.DETECTORS:
		t.check("detector row declared " + id, id in CombatCodex.ids())


func _check_world(t) -> void:
	for row in CodexWorld.ENTRIES:
		var id: String = row["id"]
		var script := String(CodexWorld.DETECTORS.get(id, ""))
		var source := FileAccess.get_file_as_string(script) if script != "" else ""
		var fires: bool
		if script == "res://src/world/codex_world.gd":
			fires = source.contains('_fire("%s"' % id)
		else:
			fires = source.contains('"id": "%s"' % id) or source.contains('_mark("%s"' % id) or source.contains('entry("%s")' % id)
		t.check("world detector " + id, fires, "script '%s' fires it" % script)


func _check_bosses(t) -> void:
	var names: Dictionary = (BossCodex as Script).get_script_constant_map()
	for boss in Worlds.BOSSES:
		t.check("boss rows " + boss, not BossCodex.for_boss(boss).is_empty())
		var source := FileAccess.get_file_as_string(Worlds.BOSSES[boss]["script"])
		for row in BossCodex.for_boss(boss):
			var id: String = row["id"]
			var fires: bool = id in FIRED_BY_ATTACK or source.contains("_discover(CodexEntries.%s," % names.find_key(id))
			fires = fires and not (id == "brindle_crane_drop" and T.plant_active("--plant-silent-boss-trick"))
			var pending: bool = id in BossCodex.DETECTOR_PENDING
			t.check("boss detector " + id, fires != pending, "fires %s, pending %s" % [fires, pending])
