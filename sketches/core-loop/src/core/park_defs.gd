extends "res://src/core/stage_table.gd"

const AlphaDefs := preload("res://src/core/alpha_defs.gd")

const MINIBOSSES := {1: "miniboss", 2: "rogue_skip", 3: "rogue_tender"}
const BOSS := AlphaDefs.BOSS
const COUNT := AlphaDefs.COUNT
const SYNERGIES := AlphaDefs.SYNERGIES
const PARTS := AlphaDefs.PARTS
const BURDEN_PARTS := AlphaDefs.BURDEN_PARTS
const EARNED_PARTS := ["spare_frame"]
const PACKS := AlphaDefs.PACKS
const PACKS_DAM := AlphaDefs.PACKS_DAM
const PACKS_FLUME := AlphaDefs.PACKS_FLUME
const PACKS_DIG_BASE := [
	{"id": "dig_shallow", "kinds": ["burrower", "burrower", "lamp_swarm"]},
	{"id": "dig_bore", "kinds": ["drill_crew", "burrower", "prop_crew"]},
	{"id": "dig_lamps", "kinds": ["lamp_swarm", "lamp_swarm", "drill_crew"]},
	{"id": "dig_split", "kinds": ["prop_crew", "pit_jaw", "burrower"]},
	{"id": "dig_linked", "kinds": ["drill_crew", "burrower", "burrower"]},
	{"id": "dig_shift", "kinds": ["drill_crew", "prop_crew", "lamp_swarm"]},
	{"id": "dig_guard", "kinds": ["pit_jaw", "lamp_swarm", "burrower"]},
	{"id": "dig_dispatch", "kinds": ["lamp_swarm", "lamp_swarm", "burrower"]},
]
const PACKS_DEEP_BASE := [
	{"id": "deep_bore", "kinds": ["drill_crew", "burrower", "burrower"]},
	{"id": "deep_lamps", "kinds": ["lamp_swarm", "lamp_swarm", "burrower"]},
	{"id": "deep_linked", "kinds": ["drill_crew", "lamp_swarm", "lamp_swarm"]},
	{"id": "deep_crew", "kinds": ["drill_crew", "drill_crew", "lamp_swarm", "prop_crew"]},
	{"id": "deep_shift", "kinds": ["prop_crew", "drill_crew", "drill_crew", "burrower"]},
	{"id": "deep_jaws", "kinds": ["pit_jaw", "pit_jaw", "drill_crew", "burrower"]},
	{"id": "deep_guard", "kinds": ["pit_jaw", "lamp_swarm", "burrower"]},
	{"id": "deep_haul", "kinds": ["prop_crew", "lamp_swarm", "lamp_swarm"]},
]
const PACKS_DRAFT_BASE := [
	{"id": "draft_cut", "kinds": ["line_cutter", "line_cutter", "kite_drone"]},
	{"id": "draft_anchor", "kinds": ["anchor_crew", "line_cutter", "line_cutter"]},
	{"id": "draft_kites", "kinds": ["kite_drone", "kite_drone", "gap_net"]},
	{"id": "draft_linked", "kinds": ["ballast_heavy", "kite_drone", "line_cutter"]},
	{"id": "draft_guard", "kinds": ["gap_net", "anchor_crew", "kite_drone"]},
	{"id": "draft_dispatch", "kinds": ["ballast_heavy", "gap_net", "line_cutter"]},
	{"id": "draft_shift", "kinds": ["gap_net", "anchor_crew", "line_cutter"]},
]
const PACKS_CROWN_BASE := [
	{"id": "crown_cut", "kinds": ["line_cutter", "kite_drone", "gap_net"]},
	{"id": "crown_anchor", "kinds": ["anchor_crew", "ballast_heavy", "line_cutter"]},
	{"id": "crown_kites", "kinds": ["kite_drone", "kite_drone", "gap_net", "ballast_heavy"]},
	{"id": "crown_linked", "kinds": ["ballast_heavy", "line_cutter", "line_cutter", "kite_drone"]},
	{"id": "crown_guard", "kinds": ["anchor_crew", "kite_drone", "kite_drone"]},
	{"id": "crown_shift", "kinds": ["gap_net", "anchor_crew", "ballast_heavy"]},
	{"id": "crown_sweep", "kinds": ["anchor_crew", "kite_drone", "line_cutter"]},
	{"id": "crown_wall", "kinds": ["ballast_heavy", "gap_net", "kite_drone"]},
]
const ELITE_SPILLWAY := AlphaDefs.ELITE_SPILLWAY
const DIG_ELITE := AlphaDefs.DIG_ELITE
const ELITE_HIGHDRAFT := AlphaDefs.ELITE_HIGHDRAFT
const PRESSURE := [
	{"pack_scale": 0.84, "interval_scale": 0.95, "elite_rate": 0.60, "posture_curve": 1.00, "boss_phase_scale": 1.00},
	{"pack_scale": 0.86, "interval_scale": 0.92, "elite_rate": 0.80, "posture_curve": 1.00, "boss_phase_scale": 1.10},
	{"pack_scale": 0.92, "interval_scale": 0.90, "elite_rate": 1.00, "posture_curve": 1.05, "boss_phase_scale": 1.15},
	{"pack_scale": 0.96, "interval_scale": 0.88, "elite_rate": 1.20, "posture_curve": 1.05, "boss_phase_scale": 1.20},
	{"pack_scale": 1.00, "interval_scale": 0.85, "elite_rate": 1.40, "posture_curve": 1.10, "boss_phase_scale": 1.25},
	{"pack_scale": 1.06, "interval_scale": 0.80, "elite_rate": 1.60, "posture_curve": 1.10, "boss_phase_scale": 1.30},
]

const COPPER_GALLERY := {"model": "pit", "speed": 23.0, "cars": 14, "dust": .0042, "lift_m": 58.0,
	"lode": Color("4ccfff"), "vent": Color("6dcfff"), "cage": Color("61ceff"), "dry_rock": 0.0}
# Cold blue belongs to the water here, so the dry rock and its lamps stay warm.
const BASALT_GALLERY := {"model": "sinkhole", "speed": 26.0, "cars": 18, "dust": .0056, "lift_m": 4.0,
	"lode": Color("d88438"), "vent": Color("f2e4c4"), "cage": Color("e8a654"), "dry_rock": 1.0}
const QUARRY_GROUND := {"maps": ["w2_cinder_slag", "w2_basalt_strata"], "metres": [10.0, 8.0], "tint": Color(1.0, 0.89, 0.78), "basalt": Color(0.45, 0.47, 0.51)}
const SINKHOLE_GROUND := {"maps": QUARRY_GROUND.maps, "metres": QUARRY_GROUND.metres, "tint": Color(1.0, 0.94, 0.88), "basalt": Color(0.45, 0.50, 0.58)}
# Heights are surface offsets. The raised channel skin gives way to bare rock at the bend.
const SINKHOLE_CARTWAY := {
	"foot": Vector2(-520, -606), "yaw_deg": -78.0,
	"bends": [
		Vector3(-583, 0.26, -668), Vector3(-569, 0.26, -649), Vector3(-553, 0.26, -623),
		Vector3(-543, 0.26, -606), Vector3(-534, 0.26, -596), Vector3(-525, 0.26, -593),
		Vector3(-516, 0.26, -596), Vector3(-505, 0.12, -603), Vector3(-492, 0.12, -605),
		Vector3(-476, 0.12, -603), Vector3(-462, 0.12, -598),
	],
}
# The Sinkhole's roof, see src/presentation/cave_vault.gd. A hole stands over the start, over each room and over
# the bends, and the widest over the shaft at the end, so daylight marks the way.
const SINKHOLE_VAULT := {
	"bed": [Vector2(-640, -74), Vector2(395, -102)], "seed": Vector2(0, -20), "box": Rect2(-404, -664, 712, 1088),
	"low": 27.0, "high": 43.0, "top": 66.0,
	"domes": [{"at": Vector2(0, -10), "r": 150.0, "high": 60.0}, {"at": Vector2(0, 350), "r": 150.0, "high": 58.0},
		{"at": Vector2(-235, -590), "r": 120.0, "high": 56.0}],
	"holes": [{"at": Vector2(-256, -582), "r": 50.0}, {"at": Vector2(-188, -440), "r": 11.0}, {"at": Vector2(-7, -336), "r": 17.0},
		{"at": Vector2(-318, -190), "r": 20.0}, {"at": Vector2(205, -180), "r": 14.0}, {"at": Vector2(-12, 34), "r": 25.0},
		{"at": Vector2(68, -8), "r": 13.0}, {"at": Vector2(172, 62), "r": 12.0}, {"at": Vector2(-226, 6), "r": 13.0},
		{"at": Vector2(-84, 128), "r": 13.0}, {"at": Vector2(74, 236), "r": 15.0}, {"at": Vector2(-4, 368), "r": 54.0}],
}
const SKY_GROUND := {"deck_lanes": true, "mesh_size": 12, "maps": ["w3_aerial_deck", "w3_cloud_stone"], "metres": [24.0, 12.0], "tint": Color(0.88, 0.94, 1.0)}
# Broad, straight plates at the lookout, tapering into the haul ruts by the lip.
const LOOKOUT_DECK := [
	{"points": [[0, -728], [0, -606]], "width_m": 16.0, "plated": true},
	{"points": [[0, -690], [-95, -590]], "width_m": 10.0, "plated": true},
]
# highdraft_scenery reads this per-map park dressing outside the stage rows so park and alpha keep the same keys.
const LOOKOUT_LAMP := {"post": "hoodoo_post_23", "mount": Vector3(-0.85, 4.5, -2.1), "scale": 4.0}
const FLOOR_PATCHES := {
	"park_dam": {"slickrock": true, "scour": Color(0.72, 0.64, 0.57), "stain": Color(0.88, 0.76, 0.64), "scour_scale": 0.05, "stain_scale": 0.11},
	"park_flume": {"slickrock": true, "banks": preload("res://assets/park/flume_canyon.gdshaderinc"), "scour": Color(0.74, 0.66, 0.58), "stain": Color(0.89, 0.78, 0.66), "scour_scale": 0.05, "stain_scale": 0.10},
	"park_pit": {"ground": QUARRY_GROUND, "banks": preload("res://assets/park/pit_strata.gdshaderinc"),
		"scour": Color(0.52, 0.60, 0.69), "stain": Color(0.71, 0.76, 0.83), "scour_scale": 0.045, "stain_scale": 0.095},
	"park_sinkhole": {"ground": SINKHOLE_GROUND, "gallery": BASALT_GALLERY, "cartway": SINKHOLE_CARTWAY, "vault": SINKHOLE_VAULT,
		"banks": preload("res://assets/park/sinkhole_strata.gdshaderinc"), "scour": Color(0.61, 0.62, 0.66), "stain": Color(0.82, 0.80, 0.76), "scour_scale": 0.048, "stain_scale": 0.10},
	"park_islands": {"ground": SKY_GROUND, "aprons": LOOKOUT_DECK, "lookout_lamp": LOOKOUT_LAMP, "scour": Color(0.61, 0.71, 0.78), "stain": Color(0.81, 0.87, 0.96), "scour_scale": 0.05, "stain_scale": 0.11},
	"park_crown": {"ground": SKY_GROUND, "scour": Color(0.61, 0.71, 0.78), "stain": Color(0.81, 0.87, 0.96), "scour_scale": 0.052, "stain_scale": 0.115},
}

const PARK_PLACEMENTS := {
	"park_dam": [
		{"id": "dam_bet_crate", "device": "bet_crate", "at": Vector2(-40.0, -328.0), "face": Vector2(0.0, -1.0)},
	],
	"park_flume": [
		{"id": "penstock_salvage", "device": "salvage_lock", "at": Vector2(332.0, 618.0), "face": Vector2(-0.5, -0.8660254)},
		{"id": "flume_bet_crate", "device": "bet_crate", "at": Vector2(-288.0, -496.0), "face": Vector2(0.0, -1.0)},
	],
	"park_pit": [
		{"id": "pit_bet_crate", "device": "bet_crate", "at": Vector2(-120.0, -230.0), "face": Vector2(0.0, -1.0)},
	],
	"park_sinkhole": [
		{"id": "sinkhole_bet_crate", "device": "bet_crate", "at": Vector2(-150.0, -460.0), "face": Vector2(0.0, -1.0)},
	],
	"park_islands": [
		{"id": "islands_bet_crate", "device": "bet_crate", "at": Vector2(-64.0, -488.0), "face": Vector2(0.0, -1.0)},
	],
	"park_crown": [
		{"id": "crown_bet_crate", "device": "bet_crate", "at": Vector2(-200.0, -496.0), "face": Vector2(0.0, -1.0)},
	],
}

const PARK_RELIC_SPOTS := {
	"park_dam": Vector2(88.0, -400.0),
	"park_flume": Vector2(-325.0, -485.0),
	"park_pit": Vector2(200.0, -160.0),
	"park_sinkhole": Vector2(-75.0, -395.0),
	"park_islands": Vector2(-320.0, 112.0),
	"park_crown": Vector2(112.0, -496.0),
}

const WORLD_FINDS := {
	"pit_drill_seep": {
		"world": 2, "map": "park_pit", "kind": "crack",
		"spots": [{"site": "pit_bench_4", "at": [-138, -12], "face": [1, 0]}, {"site": "pit_bench_3", "at": [-215, -92], "face": [1, 0]}],
		"name": "Cut Bench Seep",
		"log": "Pit survey: ground water found the bench cut before the pumps did. Bricked shut; mortar still wet.",
		"codex": {"id": "dig_pit_seep", "category": "world", "name": "Bench Seep",
			"hint": "A wet seam along the pit wall.",
			"clue": "A seeping cracked wall off the pit haul bench + a ram at speed",
			"text": "Seepage maps every old cut behind the open benches."},
	},
	"pit_hoist_radio": {
		"world": 2, "map": "park_pit", "kind": "radio",
		"spots": [{"site": "pit_bench_3", "at": [236, -98], "face": [-1, 0]}, {"site": "pit_bench_2", "at": [258, -148], "face": [-1, 0]}],
		"name": "Hoist Shift Wireless",
		"log": "Hoist house note: spare wireless left humming behind the timber lagging. Crew counted seven knocks and stopped knocking.",
		"codex": {"id": "dig_hoist_radio", "category": "world", "name": "Seven Knocks",
			"hint": "Music ticking under spoil timber.",
			"clue": "A tune through cracked timber near the leach pads or spoil heap + a ram at speed",
			"text": "The hoist crews left a live set in the closed drift."},
	},
	"sinkhole_cenote_seep": {
		"world": 2, "map": "park_sinkhole", "kind": "crack",
		"spots": [{"site": "main_tube_lower_4", "at": [-112, 126], "face": [1, 0]}, {"site": "west_cenote", "at": [-328, -176], "face": [0, -1]}],
		"name": "Caisson Backwash",
		"log": "Pump crew chalk: caisson bled sideways into the rock room. Door wedged from inside.",
		"codex": {"id": "dig_cenote_seep", "category": "world", "name": "Backwash Wall",
			"hint": "Cave water dripping through sealed basalt.",
			"clue": "A dripping face off the lower bend or west cenote shelf + a ram at speed",
			"text": "Where the pump caisson lost pressure, the rock opens behind a thin seal."},
	},
	"sinkhole_caisson_radio": {
		"world": 2, "map": "park_sinkhole", "kind": "radio",
		"spots": [{"site": "bore_apron", "at": [135, 165], "face": [-1, 0]}, {"site": "great_room", "at": [-50, -68], "face": [1, 0]}],
		"name": "Deep Tube Signal",
		"log": "Radio check: test carrier repeats every forty seconds inside the sealed bore apron. Signal stronger underground.",
		"codex": {"id": "dig_tube_radio", "category": "world", "name": "Forty-Second Carrier",
			"hint": "A steady signal bouncing up from the propped room.",
			"clue": "A radio pulse behind a cracked face near the bore apron or propped room + a ram at speed",
			"text": "Relay technicians walled an emergency repeater behind the lower tube rock."},
	},
	"islands_truss_seep": {
		"world": 3, "map": "park_islands", "kind": "crack",
		"spots": [{"site": "carve_step_1", "at": [-528, 136], "face": [1, 0]}, {"site": "east_wing", "at": [240, 136], "face": [-1, 0]}],
		"name": "Cloud Condensation Pocket",
		"log": "Lookout note: net mist pools behind the carve step masonry. Warm grease tin left beside the valve.",
		"codex": {"id": "highdraft_truss_seep", "category": "world", "name": "Mist Pocket",
			"hint": "Wet stone above the cloud deck.",
			"clue": "A damp cracked face off the carve step or east wing + a ram at speed",
			"text": "Highdraft rigging shelters collect cloud drip behind loose sandstone."},
	},
	"islands_lookout_radio": {
		"world": 3, "map": "park_islands", "kind": "radio",
		"spots": [{"site": "carve_step_1", "at": [-344, 136], "face": [1, 0]}, {"site": "net_post_run", "at": [56, 136], "face": [0, -1]}],
		"name": "Roost Signal Box",
		"log": "Tower diary: anemometer radio keeps ticking winds long after the vane snapped off.",
		"codex": {"id": "highdraft_roost_radio", "category": "world", "name": "Lost Anemometer",
			"hint": "Clicking wind gauges from inside the island rock.",
			"clue": "A radio hum off the island fins or catch net + a ram at speed",
			"text": "The roost watch bricked their spare storm wireless into the mooring anchorage."},
	},
	"crown_meander_seep": {
		"world": 3, "map": "park_crown", "kind": "crack",
		"spots": [{"site": "meander_bend", "at": [48, 16], "face": [0, -1]}, {"site": "gauntlet_shelf", "at": [192, 368], "face": [-1, 0]}],
		"name": "Silt Sluice Locker",
		"log": "Line log: flash runoff carved a crawlway under the meander bend. Crew hung spare shackles dry.",
		"codex": {"id": "highdraft_meander_seep", "category": "world", "name": "Runoff Crawlway",
			"hint": "A slick fissure under the crown meander.",
			"clue": "A wet cracked face off the meander bend or gauntlet shelf + a ram at speed",
			"text": "Before the wind dried the Crown, storm runoff hollowed lockers beside the line."},
	},
	"crown_apron_radio": {
		"world": 3, "map": "park_crown", "kind": "radio",
		"spots": [{"site": "bajada_head", "at": [-568, -496], "face": [1, 0]}, {"site": "bajada_head", "at": [480, -496], "face": [-1, 0]}],
		"name": "Crown Beacon Relay",
		"log": "Rigging log: storm beacon hums from a sealed bajada bunker. Power draw unchanged since shutdown.",
		"codex": {"id": "highdraft_crown_radio", "category": "world", "name": "Sealed Repeater",
			"hint": "A low beacon tone beneath the bajada rim.",
			"clue": "A radio wall on the bajada flank + a ram at speed",
			"text": "Highdraft line riggers buried a backup relay before abandoning the Crown."},
	},
}

# A park's opening warning and the time between ordinary threats, in seconds.
const EVENT_RHYTHMS := {
	"park_dam": {"opening": "plunge_pool_flood", "alternate": "east_bench_dropship", "first_s": Vector2i(21, 26), "gap_s": Vector2i(10, 14)},
	"park_flume": {"opening": "wasteway_flash_flood", "alternate": "wasteway_flash_flood", "first_s": Vector2i(16, 21), "gap_s": Vector2i(7, 10)},
	"park_pit": {"opening": "tailings_slump", "alternate": "bench3_drill_barge", "first_s": Vector2i(20, 25), "gap_s": Vector2i(10, 13)},
	"park_sinkhole": {"opening": "cenote_drain", "alternate": "west_roof_cave_in", "first_s": Vector2i(17, 22), "gap_s": Vector2i(8, 11)},
	"park_islands": {"opening": "fin_rim_collapse", "alternate": "mooring_dropship", "first_s": Vector2i(19, 24), "gap_s": Vector2i(9, 13)},
	"park_crown": {"opening": "needle_strikes", "alternate": "meander_flash_flood", "first_s": Vector2i(15, 20), "gap_s": Vector2i(7, 10)},
}

const PARKS := [
	{"map": "park_dam"},
	{"map": "park_flume", "name": "The Flume"},
	{"map": "park_pit", "packs": PACKS_DIG_BASE},
	{"map": "park_sinkhole", "packs": PACKS_DEEP_BASE},
	{"map": "park_islands", "packs": PACKS_DRAFT_BASE},
	{"map": "park_crown", "packs": PACKS_CROWN_BASE},
]

static var DEFS: Array


static func _static_init() -> void:
	reset()


static func reset(parks: Array = PARKS) -> void:
	var stages := []
	for i in AlphaDefs.DEFS.size():
		var stage: Dictionary = AlphaDefs.DEFS[i].merged(parks[i], true)
		stage.pressure = PRESSURE[i]
		stage.make_read_only()
		stages.append(stage)
	stages.make_read_only()
	DEFS = stages


# Only the crew route and the first warning share this beat. A fresh random
# run can flip it without disturbing the layout, loot or combat streams.
static func rotation_seed(run) -> int:
	return int(run.run_seed) ^ int(bool(run.extra.get("flip_park_beat", false)))


static func rotate_opening(run, previous: int) -> void:
	if run.run_seed_override == null and run.route_seed <= 0 and previous == posmod(run.run_seed, 2):
		run.extra["flip_park_beat"] = true


static func of(stage: int) -> Dictionary:
	return _of_defs(DEFS, stage)


static func is_last(stage: int) -> bool:
	return _is_last_in(DEFS, stage)


static func world_of(stage: int) -> int:
	return Worlds.world_of(DEFS, stage)


static func local(stage: int) -> int:
	return Worlds.local(DEFS, stage)


static func first_of(world: int) -> int:
	return Worlds.first_of(DEFS, world)


static func last_of(world: int) -> int:
	return Worlds.last_of(DEFS, world)


static func worlds() -> Array:
	return Worlds.worlds(DEFS)


static func is_world_last(stage: int) -> bool:
	return Worlds.is_world_last(DEFS, stage)


static func is_run_last(stage: int) -> bool:
	return Worlds.is_run_last(DEFS, stage)


static func synergy_in_play(synergy_id: String) -> bool:
	return _in_lists(synergy_id, [SYNERGIES])


static func part_in_play(part_id: String) -> bool:
	return _in_lists(part_id, [PARTS, BURDEN_PARTS, EARNED_PARTS])


static func packs() -> Array:
	return PACKS
