extends SceneTree

const SourceScan := preload("res://tests/support/source_scan.gd")
const T := preload("res://tests/support/t.gd")

const ROOT := "res://src"
const HOMES := ["res://src/core/worlds.gd", "res://src/core/alpha_defs.gd", "res://src/core/park_defs.gd",
	"res://src/core/slice_defs.gd", "res://src/core/stage_defs.gd"]
const PATTERNS := {
	"world_cmp": "\\b_?world(_id|_index|_n)?\\s*((==|!=|<=|>)\\s*[1-9]|(>=|<)\\s*[2-9])\\b",
	"world_list": "in\\s*\\[\\s*1\\s*,\\s*2\\s*,\\s*3\\s*\\]",
	"world_match": "\\bmatch\\s+\\w*world\\w*\\s*:",
	"world_map": "\\b[1-9]\\s*:\\s*\"(spillway|reach|dig|highdraft)\"",
	"boss_cmp": "(==|!=)\\s*\"(mind|brindle|waking)\"|\"(mind|brindle|waking)\"\\s*(==|!=)",
	"map_id": "\"(park_dam|park_flume|park_pit|park_sinkhole|park_islands|park_crown|spillway|gorge)\"",
	"legacy_map_cmp": "(==|!=)\\s*\"(reach|dig|dig_deep|highdraft|highdraft_crown)\"|\"(reach|dig|dig_deep|highdraft|highdraft_crown)\"\\s*(==|!=|in\\b)|\\[\\s*\"(reach|dig|dig_deep|highdraft|highdraft_crown)\"\\s*,",
}
const PINS := {
	"res://src/build/parts.gd": 1,
	"res://src/combat/kest_kit.gd": 1,
	"res://src/core/ambient_kinds.gd": 22,
	"res://src/core/flow.gd": 2,
	"res://src/core/pilot_story_rows.gd": 5,
	"res://src/core/prologue_rows.gd": 1,
	"res://src/core/run_tier.gd": 1,
	"res://src/core/secrets.gd": 11,
	"res://src/core/shift_board.gd": 1,
	"res://src/core/shift_variants.gd": 10,
	"res://src/core/work_orders.gd": 3,
	"res://src/game.gd": 1,
	"res://src/presentation/dig_scenery.gd": 3,
	"res://src/presentation/harmony.gd": 1,
	"res://src/presentation/hero_assets.gd": 2,
	"res://src/presentation/machine_fx.gd": 3,
	"res://src/presentation/music_engine.gd": 1,
	"res://src/presentation/music_rows.gd": 2,
	"res://src/presentation/park_props.gd": 6,
	"res://src/presentation/phase_music.gd": 2,
	"res://src/presentation/title_intro_player.gd": 4,
	"res://src/presentation/title_intros.gd": 1,
	"res://src/presentation/warden_dress.gd": 1,
	"res://src/presentation/world_fx/world_fx_specs.gd": 5,
	"res://src/presentation/world_look.gd": 1,
	"res://src/ui/comic_page.gd": 1,
	"res://src/ui/ending_sequence.gd": 9,
	"res://src/ui/screens.gd": 1,
	"res://src/world/breather_rows.gd": 4,
	"res://src/world/director.gd": 1,
	"res://src/world/events/natural.gd": 2,
	"res://src/world/interactables.gd": 1,
	"res://src/world/lock_rows.gd": 6,
	"res://src/world/park/park_schema.gd": 6,
	"res://src/world/park/park_terrain.gd": 1,
	"res://src/world/pockets/pocket_draw.gd": 6,
	"res://src/world/pockets/pocket_library.gd": 2,
	"res://src/world/pylon_bite.gd": 1,
	"res://src/world/scatter.gd": 1,
	"res://src/world/terrain.gd": 2,
}

var _t := T.new("new_world_cost_test")


func _initialize() -> void:
	var counts := {}
	var kinds := {}
	var sources := SourceScan.sources(_t, [ROOT])
	for path in sources:
		if path in HOMES:
			continue
		var found := _count(sources[path])
		var n := 0
		for kind in found:
			n += int(found[kind])
			kinds[kind] = int(kinds.get(kind, 0)) + int(found[kind])
		if n > 0:
			counts[path] = n
	var total := 0
	for path in counts:
		total += int(counts[path])
	var pinned := 0
	for path in PINS:
		pinned += int(PINS[path])
	print("world sites: %d in %d files %s (pinned %d)" % [total, counts.size(), kinds, pinned])
	var grew: Array = []
	var shrank: Array = []
	for path in counts:
		var want := int(PINS.get(path, 0))
		if int(counts[path]) > want:
			grew.append("%s %d > %d" % [path, counts[path], want])
		elif int(counts[path]) < want:
			shrank.append("%s %d < %d" % [path, counts[path], want])
	for path in PINS:
		if not counts.has(path):
			shrank.append("%s 0 < %d" % [path, PINS[path]])
	_t.check("no new world site", grew.is_empty(),
		"a file names a world, map or boss outright more often than its pin: %s" % [grew])
	_t.check("every pin is current", shrank.is_empty(),
		"a file lost a site, so lower its pin: %s" % [shrank])
	_t.check("the scan finds the known sites", total > 0, "%d sites" % total)
	quit(_t.verdict())


func _count(text: String) -> Dictionary:
	var found := {}
	for line in text.split("\n"):
		var code := line
		if code.strip_edges().begins_with("#"):
			continue
		var hash_at := code.find("#")
		if hash_at >= 0:
			code = code.substr(0, hash_at)
		for kind in PATTERNS:
			var n := SourceScan.search(_t, code, PATTERNS[kind]).size()
			if n > 0:
				found[kind] = int(found.get(kind, 0)) + n
	return found
