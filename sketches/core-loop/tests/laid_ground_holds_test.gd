extends SceneTree
# smoke: timeout=360s (all six parks are entered, one after the other)

# Ground that a park lays holds the ball: wherever a piece of a park's own rows (ParkRows) or the sailcloth of the high
# decks (HighdraftCloth/Sheet_*) draws a flat top of at least 24 square metres close to a way, a body lies within 0.3 m
# under it. Rows made for the hook (verb "swing") are not asked, nor is scenery, props, trees or light:
# tools/qa/drawn_without_body.gd lists those. A roof over a floor hides that floor from this test.
# KNOWN names today's faults and the bare tops that are no ground. Anything else is red, and so is a line whose fault is
# cured: take it out with the repair.
# Planted: a laid piece lifted by 2 m is found by its name, and put back it is not; a known fault nobody finds is told.

const Game := preload("res://src/game.gd")
const GraphLoader := preload("res://src/world/park/park_graph.gd")
const Intent := preload("res://src/movement/intent.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Survey := preload("res://tools/qa/drawn_without_body.gd")
const T := preload("res://tests/support/t.gd")
const WonRun := preload("res://tests/support/won_run.gd")

# A way lies in the same square of this many metres or in the next one, and no further above or below.
const REACH_M := 6.0
const CLOTH := "HighdraftScenery/HighdraftCloth"
const LIFTED := "park_flume/Park_weir_deck/weir_apron_body"
const LIFT_M := 2.0

# Whose repair a fault is and since when, or why a bare top is nobody's ground. `*` stands for any text, so one line can
# hold one fault of many rows. A line covers every bare top of its piece.
const KNOWN := {
	"park_flume/Park_main_canal/*": "World 1, 23 December",
	"park_flume/Park_weir_chute/*": "World 1, 23 December",
	"park_flume/Park_butte_gap/*": "World 1, 23 December",
	"park_flume/Park_trestle_hollow/*": "World 1, 23 December",
	"park_flume/Park_wasteway_chute/*": "World 1, 23 December",
	"park_flume/Landmark_penstock_tower/*": "World 1, 23 December, repair due 26 December: the ball rolls into the tower's foot",
	"park_sinkhole/Landmark_sinkhole/landmark_sinkhole": "no ground: the stone courses on the face of the south wall",
	"park_sinkhole/Landmark_sinkhole/landmark_sinkhole_rock": "no ground: the back of the hole's side walls, whose body faces the hole. No way on the ground leads behind them; a ball that leaves a water tube halfway is not tested",
	"park_sinkhole/*/drift_wash_levee": "World 2, 23 December: loose stones, the ball sinks in",
	"park_sinkhole/*/gallery_wash_levee": "World 2, 23 December: loose stones, the ball sinks in",
	"park_sinkhole/*/lava_wash_levee": "World 2, 23 December: loose stones, the ball sinks in",
	"park_islands/Sheet_kite_apron": "World 3, 23 December",
	"park_islands/Sheet_loom_apron": "World 3, 23 December",
	"park_islands/Sheet_mooring_apron": "World 3, 23 December",
	"park_islands/Sheet_halt_apron": "World 3, 23 December",
	"park_islands/Sheet_net_bowl_deck_*": "World 3, 23 December",
	"park_dam/Landmark_spillway_dam/landmark_dam": "no ground: inside the gate towers, whose walls hold the ball out",
	"park_dam/Park_tailwater_window/*": "no ground: the arch over the way",
	"park_flume/Park_weir_gatehouse/*": "no ground: a roof",
	"park_flume/Park_heat_exchanger_annex/*": "no ground: a roof",
	"park_flume/Park_gap_table_kicker/*": "no ground: the base plate inside the ramp",
	"park_pit/Landmark_headframe/landmark_headframe": "no ground: the floor of the closed hoist house",
	"park_pit/Landmark_headframe/landmark_headframe_detail1": "no ground: steelwork of the tower",
	"park_crown/Park_crown_collector/*": "no ground: inside the thick wall",
}

var _t := T.new("laid_ground_holds_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_judging()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	if not _t.check("the game loads", await WonRun.until(_game, func(): return _game.flow != null and _game.gameplay_ready())):
		quit(_t.verdict())
		return
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var bare := {}
	var whole := true
	for def: Dictionary in Parks.DEFS:
		_game.run.set_max_hp(99999.0)
		if def["stage"] != 1:
			_game.flow.enter_stage(def["stage"], Vector3.ZERO, false)
		if not _t.check("%s is built" % def["map"], await Survey.whole(_game, def["stage"])):
			whole = false
			continue
		await WonRun.frames(_game, 30)
		var got := _asked(def)
		_t.check("%s: laid pieces were asked" % def["map"], got["looked"] > 0)
		print("%s: %d laid pieces asked, %d with a bare place, %d MultiMeshes this engine cannot read" % [def["map"], got["looked"], got["bare"].size(), got["unread"]])
		bare.merge(got["bare"])
		if LIFTED.begins_with(def["map"] + "/"):
			_lifted(def, got["bare"])
	for what: String in _fresh(bare, KNOWN):
		_t.check("%s holds the ball: %s" % [what, bare[what]], false)
	if whole:
		for fault: String in _cured(bare, KNOWN):
			_t.check("%s is cured, take its line out of KNOWN" % fault, false)
	_game.free()
	quit(_t.verdict())


func _judging() -> void:
	var known := {"map/Park_a/*": "", "map/Park_gone/*": ""}
	var bare := {"map/Park_a/top": "", "map/Park_b/top": ""}
	_t.check("a fault without a line is told, one with a line is not", _fresh(bare, known) == ["map/Park_b/top"])
	_t.check("a line without a fault is told", _cured(bare, known) == ["map/Park_gone/*"])


func _lifted(def: Dictionary, before: Dictionary) -> void:
	var piece: Node3D = _game.ctx.terrain.park_rows(def["stage"]).get_node_or_null(LIFTED.trim_prefix(def["map"] + "/"))
	if not _t.check("the piece to lift is laid", piece != null):
		return
	_t.check("it holds the ball where it lies", not before.has(LIFTED))
	piece.global_position.y += LIFT_M
	_t.check("lifted by %d m it is found by its name" % LIFT_M, _asked(def)["bare"].has(LIFTED))
	piece.global_position.y -= LIFT_M
	_t.check("put back it is not", not _asked(def)["bare"].has(LIFTED))


# {bare: {"map/Row/piece": its places}, looked: pieces with a flat top near a way, unread}
func _asked(def: Dictionary) -> Dictionary:
	var ways := Survey.ways_of(GraphLoader.read("res://assets/park/%s/graph.bin" % def["map"]), REACH_M)
	var rows: Node3D = _game.ctx.terrain.park_rows(def["stage"])
	var not_ground: Array[Node] = []
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % def["map"]))["park_rows"]:
		var laid := rows.get_node_or_null("Park_%s" % row["id"])
		if row["verb"] == "swing" and laid != null:
			not_ground.append(laid)
	var out := {"bare": {}, "looked": 0, "unread": 0}
	_ask(rows, not_ground, ways, def["map"], out)
	var cloth: Node3D = _game.ctx.terrain.geometry_root(def["stage"]).get_node_or_null(CLOTH)
	if cloth != null:
		not_ground.assign(cloth.get_children().filter(func(node: Node) -> bool: return not String(node.name).begins_with("Sheet_")))
		_ask(cloth, not_ground, ways, def["map"], out)
	return out


func _ask(laid: Node3D, not_ground: Array[Node], ways: Survey.Ways, map: String, out: Dictionary) -> void:
	var got := Survey.survey(laid, ways, not_ground, _game.ctx.terrain.height)
	out["looked"] += got["looked"].size()
	out["unread"] += got["unread"]
	for place: Dictionary in got["places"]:
		var what := "%s/%s" % [map, place["what"]]
		out["bare"][what] = "%s%.0f m2 at %s hang %s m over what is solid. " % [out["bare"].get(what, ""), place["area_m2"], place["at"], place["gap_m"]]


func _fresh(bare: Dictionary, known: Dictionary) -> Array:
	return bare.keys().filter(func(what: String) -> bool: return not _named(what, known))


func _cured(bare: Dictionary, known: Dictionary) -> Array:
	return known.keys().filter(func(fault: String) -> bool: return not bare.keys().any(func(what: String) -> bool: return what.match(fault)))


func _named(what: String, names: Dictionary) -> bool:
	return names.keys().any(func(pattern: String) -> bool: return what.match(pattern))
