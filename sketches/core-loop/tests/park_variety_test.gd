extends SceneTree

const T := preload("res://tests/support/t.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const PocketDraw := preload("res://src/world/pockets/pocket_draw.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")
const RunState := preload("res://src/core/run_state.gd")

const STAGES := {"park_dam": 1, "park_flume": 2}
const WORLD := 1
const RUNS := 50
const SETS_MIN := 10
const PART_MIN := 2
const LAYOUT_SEED := 20260926
const NONE := "none"

var t := T.new("park_variety_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for map_id in STAGES:
		_stage(map_id, int(STAGES[map_id]))
	quit(t.verdict())


static func draw_set(g, map, map_id: String, stage: int, run_seed: int, prepared: Dictionary, pool, sites_doc: Dictionary, plant := false) -> Dictionary:
	var run = RunState.new()
	run.stage = stage
	run.run_seed = run_seed
	var modifier := {} if plant else StageModifier.pick(run_seed, stage, StageModifier.authored(map))
	var trade := TradePockets.stage_site(g, map, run, LAYOUT_SEED, pool)
	var pockets := []
	for spec in PocketDraw.stage_sites(g, map, run, LAYOUT_SEED, trade, prepared, modifier):
		pockets.append("%s@%d" % [spec.interior.id, int(spec.node)])
	pockets.sort()
	var rogue := RogueDirector.plan(stage_seed(run_seed, stage) ^ 0x706e, WORLD, sites_doc)
	var out := {"pockets": ",".join(pockets), "rogue": String(rogue.get("site", NONE)), "modifier": String(modifier.get("id", NONE))}
	out["key"] = "%s|%s|%s" % [out["pockets"], out["rogue"], out["modifier"]]
	return out


static func stage_seed(run_seed: int, stage: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED
	var mixed := RandomNumberGenerator.new()
	mixed.seed = hash([LAYOUT_SEED, run_seed, stage, "stage"])
	rng.state = mixed.state
	return rng.randi()


func _stage(map_id: String, stage: int) -> void:
	var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
	var g = ParkGraph.read("res://assets/park/%s/graph.bin" % map_id)
	var sites_doc := RogueDirector.read_sites(map_id)
	if not t.check("%s inputs load" % map_id, map.ok and g != null and not sites_doc.is_empty(), "map, graph, sites.json"):
		return
	var prepared: Dictionary = PocketDraw.prepare(g, map)
	var pool := TradePockets.candidates(g, map)
	var keys := {}
	var parts := {"pockets": {}, "rogue": {}, "modifier": {}}
	for s in RUNS:
		var d := draw_set(g, map, map_id, stage, s + 1, prepared, pool, sites_doc)
		keys[d["key"]] = true
		for p in parts:
			if d[p] != NONE:
				parts[p][d[p]] = int(parts[p].get(d[p], 0)) + 1
	var again := draw_set(g, map, map_id, stage, 1, prepared, pool, sites_doc)
	var first := draw_set(g, map, map_id, stage, 1, prepared, pool, sites_doc)
	t.check("%s: the same seed draws the same set" % map_id, again["key"] == first["key"], again["key"])
	var n := keys.size()
	print("MAPCHECK %s layout_sets %d pass>=%d %s" % [map_id, n, SETS_MIN, "PASS" if n >= SETS_MIN else "FAIL"])
	for part in [["rogue", "rogue_sites_drawn"], ["modifier", "modifiers_drawn"]]:
		var k: int = parts[part[0]].size()
		print("MAPCHECK %s %s %d pass>=%d %s" % [map_id, part[1], k, PART_MIN, "PASS" if k >= PART_MIN else "FAIL"])
		t.check("%s: %s >= %d" % [map_id, part[1], PART_MIN], k >= PART_MIN, "%d" % k)
	print("MAPCHECK %s variety_parts pockets=%d (exact interior and node) report INFO" % [map_id, parts["pockets"].size()])
	t.check("%s: %d run seeds draw >= %d distinct (pockets, rogue site, modifier) sets" % [map_id, RUNS, SETS_MIN], n >= SETS_MIN, "%d sets" % n)
	if stage == 1:
		_planted(g, map, map_id, stage, prepared, pool, sites_doc)


func _planted(g, map, map_id: String, stage: int, prepared: Dictionary, pool, sites_doc: Dictionary) -> void:
	var one := sites_doc.duplicate(true)
	one["miniboss_sites"] = [sites_doc["miniboss_sites"][0]]
	var keys := {}
	var modifiers := {}
	for s in RUNS:
		var d := draw_set(g, map, map_id, stage, 1, prepared, pool, one, true)
		keys[d["key"]] = true
		if d["modifier"] != NONE:
			modifiers[d["modifier"]] = true
	print("PLANTED every_run_no_modifier modifiers_drawn %d pass>=%d %s" % [modifiers.size(), PART_MIN, "PASS" if modifiers.size() >= PART_MIN else "FAIL"])
	t.check("planted: every run drawing no modifier fails modifiers_drawn", modifiers.size() < PART_MIN, "%d drawn" % modifiers.size())
	var n := keys.size()
	print("PLANTED one_site_no_modifier_fixed_pockets layout_sets %d pass>=%d %s" % [n, SETS_MIN, "PASS" if n >= SETS_MIN else "FAIL"])
	t.check("planted: no modifier, one rogue site and a fixed pocket draw give one set and fail", n == 1 and n < SETS_MIN, "%d sets" % n)
