extends "res://src/core/stage_table.gd"

const AlphaDefs := preload("res://src/core/alpha_defs.gd")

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
	{"id": "dig_split", "kinds": ["pit_jaw", "splitter", "prop_crew"]},
	{"id": "dig_linked", "kinds": ["linker", "drill_crew", "burrower"]},
	{"id": "dig_shift", "kinds": ["foreman", "drill_crew", "splitter"]},
	{"id": "dig_guard", "kinds": ["deflector", "pit_jaw", "burrower"]},
	{"id": "dig_dispatch", "kinds": ["dispatcher", "winch_drone", "burrower"]},
]
const PACKS_DEEP_BASE := [
	{"id": "deep_bore", "kinds": ["drill_crew", "burrower", "burrower"]},
	{"id": "deep_lamps", "kinds": ["lamp_swarm", "lamp_swarm", "burrower"]},
	{"id": "deep_linked", "kinds": ["linker", "drill_crew", "lamp_swarm"]},
	{"id": "deep_crew", "kinds": ["drill_crew", "drill_crew", "lamp_swarm", "prop_crew"]},
	{"id": "deep_shift", "kinds": ["foreman", "drill_crew", "drill_crew", "burrower"]},
	{"id": "deep_jaws", "kinds": ["pit_jaw", "pit_jaw", "drill_crew", "burrower"]},
	{"id": "deep_guard", "kinds": ["deflector", "pit_jaw", "dispatcher"]},
	{"id": "deep_haul", "kinds": ["winch_drone", "splitter", "lamp_swarm"]},
]
const PACKS_DRAFT_BASE := [
	{"id": "draft_cut", "kinds": ["line_cutter", "line_cutter", "kite_drone"]},
	{"id": "draft_anchor", "kinds": ["anchor_crew", "line_cutter", "ballast_heavy"]},
	{"id": "draft_kites", "kinds": ["kite_drone", "kite_drone", "gap_net"]},
	{"id": "draft_linked", "kinds": ["linker", "ballast_heavy", "kite_drone"]},
	{"id": "draft_guard", "kinds": ["deflector", "anchor_crew", "gap_net"]},
	{"id": "draft_dispatch", "kinds": ["dispatcher", "gap_net", "ballast_heavy"]},
	{"id": "draft_shift", "kinds": ["foreman", "anchor_crew", "line_cutter"]},
]
const PACKS_CROWN_BASE := [
	{"id": "crown_cut", "kinds": ["line_cutter", "kite_drone", "gap_net"]},
	{"id": "crown_anchor", "kinds": ["anchor_crew", "ballast_heavy", "line_cutter"]},
	{"id": "crown_kites", "kinds": ["kite_drone", "kite_drone", "gap_net", "ballast_heavy"]},
	{"id": "crown_linked", "kinds": ["linker", "ballast_heavy", "line_cutter", "kite_drone"]},
	{"id": "crown_guard", "kinds": ["dispatcher", "deflector", "gap_net"]},
	{"id": "crown_shift", "kinds": ["foreman", "anchor_crew", "ballast_heavy"]},
	{"id": "crown_sweep", "kinds": ["dispatcher", "kite_drone", "line_cutter"]},
	{"id": "crown_wall", "kinds": ["deflector", "ballast_heavy", "gap_net"]},
]
const ELITE_SPILLWAY := AlphaDefs.ELITE_SPILLWAY
const DIG_ELITE := AlphaDefs.DIG_ELITE
const ELITE_HIGHDRAFT := AlphaDefs.ELITE_HIGHDRAFT
const PRESSURE := [
	{"pack_scale": 1.03, "interval_scale": 0.95, "elite_rate": 0.60, "posture_curve": 1.00, "boss_phase_scale": 1.00},
	{"pack_scale": 1.04, "interval_scale": 0.92, "elite_rate": 0.80, "posture_curve": 1.00, "boss_phase_scale": 1.10},
	{"pack_scale": 1.20, "interval_scale": 0.90, "elite_rate": 1.00, "posture_curve": 1.05, "boss_phase_scale": 1.15},
	{"pack_scale": 1.25, "interval_scale": 0.88, "elite_rate": 1.20, "posture_curve": 1.05, "boss_phase_scale": 1.20},
	{"pack_scale": 1.30, "interval_scale": 0.85, "elite_rate": 1.40, "posture_curve": 1.10, "boss_phase_scale": 1.25},
	{"pack_scale": 1.40, "interval_scale": 0.80, "elite_rate": 1.60, "posture_curve": 1.10, "boss_phase_scale": 1.30},
]

const FLOOR_PATCHES := {
	"park_dam": {"scour": Color(0.72, 0.64, 0.57), "stain": Color(0.88, 0.76, 0.64), "scour_scale": 0.05, "stain_scale": 0.11},
	"park_flume": {"scour": Color(0.74, 0.66, 0.58), "stain": Color(0.89, 0.78, 0.66), "scour_scale": 0.05, "stain_scale": 0.10},
	"park_pit": {"scour": Color(0.70, 0.61, 0.54), "stain": Color(0.86, 0.74, 0.61), "scour_scale": 0.045, "stain_scale": 0.095},
	"park_sinkhole": {"scour": Color(0.68, 0.60, 0.54), "stain": Color(0.84, 0.73, 0.62), "scour_scale": 0.048, "stain_scale": 0.10},
	"park_islands": {"scour": Color(0.73, 0.65, 0.58), "stain": Color(0.90, 0.79, 0.68), "scour_scale": 0.05, "stain_scale": 0.11},
	"park_crown": {"scour": Color(0.75, 0.68, 0.62), "stain": Color(0.91, 0.82, 0.72), "scour_scale": 0.052, "stain_scale": 0.115},
}

const PARK_PLACEMENTS := {
	"park_dam": [
		{"id": "dam_bet_crate", "device": "bet_crate", "at": Vector2(-360.0, -496.0), "face": Vector2(0.0, -1.0)},
	],
	"park_flume": [
		{"id": "flume_bet_crate", "device": "bet_crate", "at": Vector2(-288.0, -496.0), "face": Vector2(0.0, -1.0)},
	],
	"park_pit": [
		{"id": "pit_bet_crate", "device": "bet_crate", "at": Vector2(-280.0, -496.0), "face": Vector2(0.0, -1.0)},
	],
	"park_sinkhole": [
		{"id": "sinkhole_bet_crate", "device": "bet_crate", "at": Vector2(-320.0, -496.0), "face": Vector2(0.0, -1.0)},
	],
	"park_islands": [
		{"id": "islands_bet_crate", "device": "bet_crate", "at": Vector2(-64.0, -488.0), "face": Vector2(0.0, -1.0)},
	],
	"park_crown": [
		{"id": "crown_bet_crate", "device": "bet_crate", "at": Vector2(-200.0, -496.0), "face": Vector2(0.0, -1.0)},
	],
}

const PARK_RELIC_SPOTS := {
	"park_dam": Vector2(168.0, -496.0),
	"park_flume": Vector2(88.0, -496.0),
	"park_pit": Vector2(88.0, -496.0),
	"park_sinkhole": Vector2(48.0, -496.0),
	"park_islands": Vector2(-344.0, 136.0),
	"park_crown": Vector2(112.0, -496.0),
}

const WORLD_FINDS := {
	"pit_drill_seep": {
		"world": 2, "map": "park_pit", "kind": "crack",
		"spots": [{"site": "slickrock_4", "at": [-176, -720], "face": [-1, 0]}, {"site": "south_wash", "at": [-304, 720], "face": [-1, 0]}],
		"name": "Cut Bench Seep",
		"log": "Pit survey: ground water found the bench cut before the pumps did. Bricked shut; mortar still wet.",
		"codex": {"id": "dig_pit_seep", "category": "world", "name": "Bench Seep",
			"hint": "A wet seam along the pit wall.",
			"clue": "A seeping cracked wall off the pit haul bench + a ram at speed",
			"text": "Seepage maps every old cut behind the open benches."},
	},
	"pit_hoist_radio": {
		"world": 2, "map": "park_pit", "kind": "radio",
		"spots": [{"site": "leach_pads", "at": [-16, -680], "face": [-1, 0]}, {"site": "spoil_heap_14", "at": [224, -304], "face": [-1, 0]}],
		"name": "Hoist Shift Wireless",
		"log": "Hoist house note: spare wireless left humming behind the timber lagging. Crew counted seven knocks and stopped knocking.",
		"codex": {"id": "dig_hoist_radio", "category": "world", "name": "Seven Knocks",
			"hint": "Music ticking under spoil timber.",
			"clue": "A tune through cracked timber near the leach pads or spoil heap + a ram at speed",
			"text": "The hoist crews left a live set in the closed drift."},
	},
	"sinkhole_cenote_seep": {
		"world": 2, "map": "park_sinkhole", "kind": "crack",
		"spots": [{"site": "east_mesa", "at": [376, 104], "face": [-1, 0]}, {"site": "west_cenote", "at": [-328, -176], "face": [0, -1]}],
		"name": "Caisson Backwash",
		"log": "Pump crew chalk: caisson bled sideways into the rock room. Door wedged from inside.",
		"codex": {"id": "dig_cenote_seep", "category": "world", "name": "Backwash Wall",
			"hint": "Cave water dripping through sealed basalt.",
			"clue": "A dripping face off the east mesa or west cenote shelf + a ram at speed",
			"text": "Where the pump caisson lost pressure, the rock opens behind a thin seal."},
	},
	"sinkhole_caisson_radio": {
		"world": 2, "map": "park_sinkhole", "kind": "radio",
		"spots": [{"site": "bore_apron", "at": [240, 120], "face": [-1, 0]}, {"site": "cinder_cone", "at": [-448, -368], "face": [1, 0]}],
		"name": "Deep Tube Signal",
		"log": "Radio check: test carrier repeats every forty seconds inside the sealed bore apron. Signal stronger underground.",
		"codex": {"id": "dig_tube_radio", "category": "world", "name": "Forty-Second Carrier",
			"hint": "A steady signal bouncing up from the bore apron.",
			"clue": "A radio pulse behind a cracked face near the bore apron or cinder cone + a ram at speed",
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

const DEFS := [
	{"stage": 1, "world": 1, "music": {"theme": 0, "ace": "spillway"}, "warden_family": "reactor", "name": "Spillway, the top shelf", "map": "park_dam", "threat": 1.0,
		"unlock_base": 2, "ancient": "reactor_relic",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.0, "beacon_seconds": 25.0, "beacon_radius": 30.0,
		"warden_plating": 105.0, "warden_hp": 650.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[0]["posture_curve"], "ram_shatters": false}, "pressure": PRESSURE[0], "warden_hint": "Break its guard, then smash the core.",
		"packs": PACKS_DAM, "elite": ELITE_SPILLWAY, "warden_variant": ""},
	{"stage": 2, "world": 1, "music": {"theme": 1, "ace": "cable_reach"}, "warden_family": "reactor", "name": "Spillway, the flume", "map": "park_flume", "threat": 1.0,
		"unlock_base": 4, "ancient": "reactor_relic",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.0, "beacon_seconds": 25.0, "beacon_radius": 30.0,
		"warden_plating": 110.0, "warden_hp": 800.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[1]["posture_curve"], "ram_shatters": false}, "pressure": PRESSURE[1], "warden_hint": "Break its guard, then smash the core.",
		"packs": PACKS_FLUME, "elite": ELITE_SPILLWAY, "warden_variant": "meltdown"},
	{"stage": 3, "world": 2, "music": {"theme": 1, "ace": "dig_upper"}, "warden_family": "swarm", "name": "Dig, the upper bench", "map": "park_pit", "threat": 1.1,
		"unlock_base": 2, "ancient": "swarm_remnant",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.5, "beacon_seconds": 25.0, "beacon_radius": 30.0,
		"warden_plating": 130.0, "warden_hp": 950.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[2]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "heavy_ratio": HIVE_HEAVY_RATIO}, "pressure": PRESSURE[2], "warden_hint": "Bowl through its guard rack, then smash the core.",
		"packs": PACKS_DIG_BASE, "elite": DIG_ELITE, "warden_variant": ""},
	{"stage": 4, "world": 2, "music": {"theme": 1, "ace": "dig_deep"}, "warden_family": "swarm", "name": "Dig, the deep works", "map": "park_sinkhole", "threat": 1.2,
		"unlock_base": 4, "ancient": "swarm_remnant",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.5, "beacon_seconds": 25.0, "beacon_radius": 30.0,
		"warden_plating": 150.0, "warden_hp": 1100.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[3]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55}, "pressure": PRESSURE[3], "warden_hint": "Bowl through its guard rack, then smash the core.",
		"packs": PACKS_DEEP_BASE, "elite": DIG_ELITE, "warden_variant": "brood"},
	{"stage": 5, "world": 3, "music": {"theme": 2, "ace": "highdraft"}, "warden_family": "mind", "name": "Highdraft", "map": "park_islands", "threat": 1.3,
		"unlock_base": 2, "ancient": "mind_hand",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 5.0, "beacon_seconds": 25.0, "beacon_radius": 30.0,
		"warden_plating": 170.0, "warden_hp": 1250.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[4]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "drain_rate": 10.5, "ranged_heft_scale": 2.5, "ranged_speed_floor": 0.15, "drain_engaged_pause": true}, "pressure": PRESSURE[4], "warden_hint": "Break its guard, then smash the core.",
		"packs": PACKS_DRAFT_BASE, "elite": ELITE_HIGHDRAFT, "warden_variant": ""},
	{"stage": 6, "world": 3, "music": {"theme": 2, "ace": "highdraft_crown"}, "warden_family": "mind", "name": "Highdraft, the crown", "map": "park_crown", "threat": 1.4,
		"unlock_base": 4, "ancient": "mind_hand",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 5.0, "beacon_seconds": 25.0, "beacon_radius": 30.0,
		"warden_plating": 190.0, "warden_hp": 1400.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[5]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "drain_rate": 10.5, "ranged_heft_scale": 2.5, "ranged_speed_floor": 0.15, "drain_engaged_pause": true}, "pressure": PRESSURE[5], "warden_hint": "Break its guard, then smash the core.",
		"packs": PACKS_CROWN_BASE, "elite": ELITE_HIGHDRAFT, "warden_variant": "choir"},
]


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
