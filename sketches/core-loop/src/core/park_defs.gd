extends "res://src/core/stage_table.gd"

const RockBeds := preload("res://src/core/rock_beds.gd")

const MINIBOSSES := {1: "miniboss", 2: "rogue_skip", 3: "rogue_tender"}
const BOSS := "brindle"
const SYNERGIES := ["wrecking_ball", "tesla_pylon", "pinwheel", "shrapnel_bloom", "lightning_rod",
	"ballast_rig", "shatter_crew", "live_wire", "hair_trigger", "storm_front",
	"glacier_hull", "storm_lattice", "thermal_shock", "linked_spiral",
	"slag_vent", "pack_relay"]
const PARTS := [
	"double_feed", "focus_lens", "spiral_wave", "cross_split", "arc_coil",
	"hot_rivets", "loose_trigger", "rivet_plating",
	"pylon_capacitor", "runner_overclock",
	"sunforged_core", "gatling_heart",
	"grip_tread", "live_line", "vent_baffle", "spare_cell", "spring_shims", "drop_weight",
	"load_dividend",
	"long_barrel", "rivet_seam", "magnet_spool", "fast_hands",
	"cap_relay", "echo_locator", "grapple_coil",
	"sprint_cell",
	"static_burr", "frost_barb", "chain_arc", "glide_vane",
	"pin_setter", "hairline_fracture", "impact_driver", "slag_rounds", "brace_frame",
	"barrage_spring", "deflect_plate", "ballast_drum", "scrap_armor", "winch_pawl",
	"overpressure", "re_rack",
	"horizon_optic", "ram_plow", "rime_rounds", "galvanic_rounds",
	"fan_spread", "helix_drill", "domino_wire", "echo_charge", "overcharge_coil", "ten_pin",
	"synergy_lens", "crush_guard", "last_word", "par_chip",
	"cloak_flask", "jet_vent", "quick_spool", "tracer_round", "magnet_coil",
	"slag_pike", "halo_rig",
	"backwash", "barbed_reel", "faultline_cap", "second_bell", "long_leash",
	"cushion_rail", "yo_yo_reel",
]
const BURDEN_PARTS := ["cracked_plating", "thin_pickings", "slack_coil"]
const EARNED_PARTS := ["spare_frame"]
# Six later parts that ask for aim, speed or a landing. They took the places of the first six of LEFT_OUT, so the parks
# still offer 71 parts and those that anybody can use without doing anything for it are fewer.
const LATER_PARTS := ["boomerang_spool", "orbital_flywheel", "prism_splitter", "slag_furnace", "basalt_ram",
	"storm_capacitor"]
# Finished parts that the parks do not offer on purpose: each only moves a number, or pays for what happens anyway.
const LEFT_OUT := ["crush_guard", "quick_spool", "fast_hands", "scrap_armor", "par_chip", "synergy_lens",
	"patch_tether", "debt_collector"]
# Items that break one rule of the game: src/build/rule_breakers.
const RULE_PARTS := ["wrong_way_down", "no_floor", "the_pot", "ramrod"]
# What rock a park is cut from, a row of cliff_shape.gd ROCKS. The rest are sandstone. Bake its walls anew after a change.
const ROCK_OF := {"park_pit": "bench", "park_sinkhole": "basalt", "park_islands": "granite", "park_crown": "granite"}
const PACKS := COMMON_PACKS
const PACKS_DAM := [
	{"id": "run_down", "kinds": ["lobber", "chaser", "chaser", "chaser"]},
	{"id": "grounded", "kinds": ["mag_trapper", "chaser", "chaser"]},
	{"id": "float_line", "kinds": ["boom_tender", "chaser", "chaser"]},
	{"id": "sluice_line", "kinds": ["hooker", "chaser", "chaser"]},
	{"id": "flap_run", "kinds": ["lobber", "ramp_flipper", "chaser"]},
]
const PACKS_FLUME := [
	{"id": "run_down", "kinds": ["lobber", "chaser", "chaser", "chaser"]},
	{"id": "grounded", "kinds": ["mag_trapper", "chaser", "chaser"]},
	{"id": "shift_crew", "kinds": ["foreman", "plated_brute", "chaser", "chaser"]},
	{"id": "log_jam", "kinds": ["boom_tender", "ramp_flipper", "chaser"]},
	{"id": "weir_strung", "kinds": ["dispatcher", "hooker", "chaser"]},
	{"id": "flap_line", "kinds": ["lobber", "ramp_flipper", "ramp_flipper"]},
]
const PACKS_DIG_BASE := [
	{"id": "dig_shallow", "kinds": ["burrower", "burrower", "lamp_swarm"]},
	{"id": "dig_bore", "kinds": ["drill_crew", "burrower", "prop_crew"]},
	{"id": "dig_lamps", "kinds": ["lamp_swarm", "lamp_swarm", "drill_crew"]},
	{"id": "dig_split", "kinds": ["prop_crew", "pit_jaw", "burrower"]},
	{"id": "dig_linked", "kinds": ["drill_crew", "burrower", "burrower"]},
	{"id": "dig_shift", "kinds": ["drill_crew", "prop_crew", "lamp_swarm"]},
	{"id": "dig_guard", "kinds": ["pit_jaw", "lamp_swarm", "burrower"]},
	{"id": "dig_powder", "kinds": ["powder_car", "burrower", "drill_crew"]},
	{"id": "dig_blast", "kinds": ["powder_car", "lamp_swarm", "burrower"]},
	{"id": "dig_belt", "kinds": ["tail_loader", "burrower", "burrower"]},
	{"id": "dig_muck", "kinds": ["drill_crew", "tail_loader", "lamp_swarm"]},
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
	{"id": "deep_powder", "kinds": ["powder_car", "tail_loader", "burrower"]},
	{"id": "deep_blast", "kinds": ["powder_car", "powder_car", "prop_crew"]},
	{"id": "deep_belt", "kinds": ["tail_loader", "tail_loader", "burrower"]},
	{"id": "deep_muck", "kinds": ["prop_crew", "tail_loader", "drill_crew"]},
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
	{"id": "crown_toll", "kinds": ["toller", "line_cutter", "line_cutter"]},
	{"id": "crown_peal", "kinds": ["toller", "toller", "kite_drone"]},
	{"id": "crown_kites", "kinds": ["kite_drone", "kite_drone", "gap_net", "ballast_heavy"]},
	{"id": "crown_linked", "kinds": ["ballast_heavy", "line_cutter", "line_cutter", "kite_drone"]},
	{"id": "crown_guard", "kinds": ["anchor_crew", "kite_drone", "kite_drone"]},
	{"id": "crown_shift", "kinds": ["gap_net", "anchor_crew", "ballast_heavy"]},
	{"id": "crown_sweep", "kinds": ["anchor_crew", "kite_drone", "line_cutter"]},
	{"id": "crown_wall", "kinds": ["ballast_heavy", "gap_net", "kite_drone"]},
]
const ELITE_SPILLWAY := {"id": "elite", "kinds": ["plated_brute", "hooker", "boom_tender"]}
const DIG_ELITE := {"id": "dig_elite", "kinds": ["drill_crew", "drill_crew", "pit_jaw"]}
const ELITE_HIGHDRAFT := {"id": "elite_highdraft", "kinds": ["ballast_heavy", "kite_drone", "kite_drone"]}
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
const KILNS_GROUND := {"maps": QUARRY_GROUND.maps, "metres": QUARRY_GROUND.metres, "tint": Color(1.0, 0.95, 0.92)}
const SKY_GROUND := {"deck_lanes": true, "mesh_size": 12, "maps": ["w3_aerial_deck", "w3_cloud_stone"], "metres": [24.0, 12.0], "tint": Color(0.88, 0.94, 1.0)}
# The decks over open sky are cut from the red sandstone of the mesas around them.
const DECK_GROUND := {"deck_lanes": true, "mesh_size": 12, "maps": SKY_GROUND.maps, "metres": SKY_GROUND.metres, "tint": Color(1.0, 0.90, 0.80)}
const CROWN_GROUND := {"deck_lanes": true, "cloth_load": true, "mesh_size": 12, "maps": ["w3_braided_net", "w3_sailcloth_canopy"], "metres": [5.0, 22.0], "tint": Color(0.96, 0.92, 0.86)}
# Broad, straight plates at the lookout, tapering into the haul ruts by the lip.
const LOOKOUT_DECK := [
	{"points": [[0, -728], [0, -612]], "width_m": 16.0, "plated": true},
]
# highdraft_scenery reads this per-map park dressing outside the stage rows so park and alpha keep the same keys.
const FLOOR_PATCHES := {
	"park_dam": {"slickrock": true, "scour": Color(0.72, 0.64, 0.57), "stain": Color(0.88, 0.76, 0.64), "scour_scale": 0.05, "stain_scale": 0.11},
	"park_flume": {"slickrock": true, "banks": preload("res://assets/park/flume_canyon.gdshaderinc"), "scour": Color(0.74, 0.66, 0.58), "stain": Color(0.89, 0.78, 0.66), "scour_scale": 0.05, "stain_scale": 0.10},
	"park_pit": {"ground": QUARRY_GROUND, "banks": preload("res://assets/park/pit_strata.gdshaderinc"),
		"scour": Color(0.52, 0.60, 0.69), "stain": Color(0.71, 0.76, 0.83), "scour_scale": 0.045, "stain_scale": 0.095},
	"park_sinkhole": {"ground": SINKHOLE_GROUND, "gallery": BASALT_GALLERY, "cartway": SINKHOLE_CARTWAY,
		"banks": preload("res://assets/park/sinkhole_strata.gdshaderinc"), "scour": Color(0.61, 0.62, 0.66), "stain": Color(0.82, 0.80, 0.76), "scour_scale": 0.048, "stain_scale": 0.10},
	"park_islands": {"ground": DECK_GROUND, "aprons": LOOKOUT_DECK,
		"banks": preload("res://assets/park/highdraft_ground.gdshaderinc"), "scour": Color(0.84, 0.70, 0.58), "stain": Color(0.98, 0.88, 0.76), "scour_scale": 0.05, "stain_scale": 0.11},
	"park_crown": {"ground": CROWN_GROUND, "banks": preload("res://assets/park/highdraft_ground.gdshaderinc"),
		"scour": Color(0.68, 0.65, 0.72), "stain": Color(0.86, 0.82, 0.78), "scour_scale": 0.048, "stain_scale": 0.11},
	"park_kilns": {"ground": KILNS_GROUND, "banks": preload("res://assets/park/kilns_floor.gdshaderinc"),
		"scour": Color(0.70, 0.68, 0.68), "stain": Color(0.86, 0.82, 0.78), "scour_scale": 0.048, "stain_scale": 0.11},
	"park_track": {"ground": KILNS_GROUND, "banks": preload("res://assets/park/track_floor.gdshaderinc"),
		"scour": Color(0.70, 0.68, 0.68), "stain": Color(0.86, 0.82, 0.78), "scour_scale": 0.048, "stain_scale": 0.11},
}

# Layer indices in assets/textures/surfaces/surfaces.json.
# Beds hold period in metres, base rock, hard rock and varnish.
# Floor holds soil, packed road, gravel and mud. Slab is layer 3 throughout.
const CANYON := Vector4(RockBeds.PERIOD, 0, 1, 2)
const SPILLWAY := Vector4(4, 5, 7, 6)
const HIGHDRAFT := Vector4(6, 5, 7, 4)
const GRANITE_TOPS := "res://assets/textures/surfaces/granite_tops.webp"
# What world_surface.gd lays on the rock and the ground of a place.
const SURFACES := {
	"park_dam": {"stack": "world_one", "beds": CANYON, "floor": SPILLWAY},
	"park_flume": {"stack": "world_one", "beds": CANYON, "floor": SPILLWAY},
	"camp": {"stack": "world_one", "beds": CANYON, "floor": SPILLWAY},
	"park_pit": {
		"stack": "world_two", "beds": Vector4(12, 0, 1, 2), "floor": Vector4(7, 4, 3, 2),
		"rock_shader": "res://assets/park/spillway_wall.gdshader",
		"excavation": Vector3(-100, 50, 20), # Floor, rim and bench lift in metres.
	},
	"park_sinkhole": {
		"stack": "world_two", "beds": Vector4(7, 6, 5, 1), "floor": Vector4(7, 4, 3, 5),
		"rock_shader": "res://assets/park/basalt_wall.gdshader", "column_m": 1.43,
	},
	"park_islands": {
		"stack": "world_three", "beds": Vector4(14, 0, 1, 2), "floor": HIGHDRAFT,
		"rock_shader": "res://assets/park/highdraft_wall.gdshader", "tops": GRANITE_TOPS,
		# Yards where people worked, laid with dry stone.
		"paved": ["loom_yard", "loom_net_pad", "loom_bench", "mooring_pad", "quay_winch_pad", "kite_winch_pad", "lookout_shoulder"],
	},
	"park_crown": {
		"stack": "world_three", "beds": Vector4(10, 0, 1, 2), "floor": HIGHDRAFT,
		"rock_shader": "res://assets/park/highdraft_wall.gdshader", "tops": GRANITE_TOPS,
		"canvas": ["yard", "drum", "storm_raft_ramp", "drum_raft_ramp", "kite_raft_ramp"],
		# Every storm strikes the spire, and what strikes it runs out over this rock.
		"burnt": "crown_bowl_rim",
	},
	"park_kilns": {"stack": "world_two", "beds": Vector4(12, 0, 1, 2), "floor": Vector4(7, 4, 3, 5)},
	"park_track": {"stack": "world_two", "beds": Vector4(9, 5, 2, 5), "floor": Vector4(4, 4, 3, 4)},
	# The very old hole. It has no baked ground maps: its own shader says where the gravel lies.
	"hole": {"stack": "world_one", "beds": CANYON, "floor": SPILLWAY, "deposits": false},
}
# Whose loose stones lie at the feet of the walls, see rubble.gd. Those of World 1 where nothing is said.
const RUBBLE := {"park_pit": "w2", "park_sinkhole": "w2", "park_islands": "w3", "park_crown": "w3"}
# The open cut keeps the park's standing dust. Aim across the benches from
# behind the player's left shoulder on the +Z approach.
const LIGHT := {
	"park_pit": {"sky": "hdri", "ambient": Color("c2c7d0"), "energy": 0.28, "exposure": 1.08,
		"sun_rotation": Vector3(-48.0, 135.0, 0.0), "sun_color": Color("ffeac6"), "sun_energy": 2.0,
		"fill_color": Color("b5c8dd"), "horizon_fill": 0.06, "ground_fill": 0.25,
		"fog_tint": Color("dfd3bc"), "fog_sky_affect": 0.18, "bounce": {"adjustment_contrast": 1.02},
		"grade": {"top": Color("80b6e4"), "horizon": Color("f8dfbd"), "recolor": 0.2, "highlight": 4.0,
			"glow": Color("50361a"), "energy": 1.0},
		"lamps": {"count": 6, "energy": 0.18, "range": 4.0, "attenuation": 1.4, "every": 0.25}},
	# Under a rock roof the sun only comes in by the holes, so its shadow has to reach across the cave.
	# What fills the rest is brown rock throwing light back, and a weak pale light that falls steeply from the openings, so the
	# floor stands out from the walls and the lamps stay the warm thing. Never blue: the ground does not mirror a sky it cannot see.
	"park_sinkhole": {"sky": "hdri", "ambient": Color("9a7c5e"), "energy": 1.15, "exposure": 1.12, "saturation": 1.15,
		"sun_rotation": Vector3(-58.0, -15.0, 0.0), "sun_color": Color("f2f4f6"), "sun_energy": 3.4, "shadow_reach": 420.0,
		"fill": 0.85, "fill_pitch": -80.0, "fill_color": Color("d0cfc8"), "horizon_fill": 0.0, "ground_fill": 0.16,
		"fog_tint": Color("6b5d4e"), "fog_sky_affect": 0.10,
		"bounce": {"adjustment_contrast": 1.02, "reflected_light_source": Environment.REFLECTION_SOURCE_DISABLED},
		"lamps": {"count": 6, "energy": 8.0, "range": 38.0, "attenuation": 0.90, "every": 0.25,
			"specular": 0.03, "colour": Color("ffe3bf")},
		"grade": {"top": Color("8fb4d8"), "horizon": Color("e8d8c0"), "recolor": 0.2, "highlight": 4.0,
			"glow": Color("50361a"), "energy": 1.1}},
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
		{"id": "islands_bet_crate", "device": "bet_crate", "at": Vector2(-50.0, -440.0), "face": Vector2(1.0, 0.0)},
	],
	"park_crown": [
		{"id": "crown_bet_crate", "device": "bet_crate", "at": Vector2(-35.0, -620.0), "face": Vector2(0.0, -1.0)},
	],
}

const HOUSING_PROPS := {
	"park_pit": [{"housing": "w2_adit", "at": [0.0, -688.0], "face_yaw_deg": 0.0}],
}

const PARK_RELIC_SPOTS := {
	"park_dam": Vector2(88.0, -400.0),
	"park_flume": Vector2(-325.0, -485.0),
	"park_pit": Vector2(200.0, -160.0),
	"park_sinkhole": Vector2(-75.0, -395.0),
	"park_islands": Vector2(-246.0, 86.0),
	"park_crown": Vector2(38.0, -560.0),
}

const WORLD_FINDS := {
	"pit_drill_seep": {
		"world": 2, "map": "park_pit", "kind": "crack", "front": "crust_wall", "housing": "w2_adit",
		"spots": [{"site": "pit_bench_4", "at": [-138, -12], "face": [1, 0]}, {"site": "pit_bench_3", "at": [-215, -92], "face": [1, 0]}],
		"name": "Cut Bench Seep",
		"log": "Pit survey: ground water found the bench cut before the pumps did. Bricked shut; mortar still wet.",
		"codex": {"id": "dig_pit_seep", "category": "world", "name": "Bench Seep",
			"hint": "A wet seam along the pit wall.",
			"clue": "A seeping cracked wall off the pit haul bench + a ram at speed",
			"text": "Seepage maps every old cut behind the open benches."},
	},
	"pit_hoist_radio": {
		"world": 2, "map": "park_pit", "kind": "radio", "front": "caisson_plate", "housing": "w2_column_nook",
		"spots": [{"site": "pit_bench_3", "at": [236, -98], "face": [-1, 0]}, {"site": "pit_bench_2", "at": [258, -148], "face": [-1, 0]}],
		"name": "Hoist Shift Wireless",
		"log": "Hoist house note: spare wireless left humming behind the timber lagging. Crew counted seven knocks and stopped knocking.",
		"codex": {"id": "dig_hoist_radio", "category": "world", "name": "Seven Knocks",
			"hint": "Music ticking under spoil timber.",
			"clue": "A tune through cracked timber near the leach pads or spoil heap + a ram at speed",
			"text": "The hoist crews left a live set in the closed drift."},
	},
	"sinkhole_cenote_seep": {
		"world": 2, "map": "park_sinkhole", "kind": "crack", "front": "crust_wall", "housing": "w2_adit",
		"spots": [{"site": "main_tube_lower_4", "at": [-112, 111], "face": [1, 0]}, {"site": "west_cenote", "at": [-328, -176], "face": [0, -1]}],
		"name": "Caisson Backwash",
		"log": "Pump crew chalk: caisson bled sideways into the rock room. Door wedged from inside.",
		"codex": {"id": "dig_cenote_seep", "category": "world", "name": "Backwash Wall",
			"hint": "Cave water dripping through sealed basalt.",
			"clue": "A dripping face off the lower bend or west cenote shelf + a ram at speed",
			"text": "Where the pump caisson lost pressure, the rock opens behind a thin seal."},
	},
	"sinkhole_caisson_radio": {
		"world": 2, "map": "park_sinkhole", "kind": "radio", "front": "caisson_plate", "housing": "w2_column_nook",
		"spots": [{"site": "bore_apron", "at": [132, 165], "face": [-1, 0]}, {"site": "great_room", "at": [-50, -68], "face": [1, 0]}],
		"name": "Deep Tube Signal",
		"log": "Radio check: test carrier repeats every forty seconds inside the sealed bore apron. Signal stronger underground.",
		"codex": {"id": "dig_tube_radio", "category": "world", "name": "Forty-Second Carrier",
			"hint": "A steady signal bouncing up from the propped room.",
			"clue": "A radio pulse behind a cracked face near the bore apron or propped room + a ram at speed",
			"text": "Relay technicians walled an emergency repeater behind the lower tube rock."},
	},
	"islands_truss_seep": {
		"world": 3, "map": "park_islands", "kind": "crack", "front": "iron_hatch", "housing": "w3_hollow_stone",
		"spots": [{"site": "net_bowl_deck", "at": [-52, 674], "face": [1, -1]}],
		"name": "Cloud Condensation Pocket",
		"log": "Lookout note: net mist pools under the south lip of the bowl. Warm grease tin left beside the valve.",
		"codex": {"id": "highdraft_truss_seep", "category": "world", "name": "Mist Pocket",
			"hint": "Wet stone above the cloud deck.",
			"clue": "A damp cracked face on the south lip of the bowl + a ram at speed",
			"text": "Highdraft rigging shelters collect cloud drip behind loose sandstone."},
	},
	"islands_lookout_radio": {
		"world": 3, "map": "park_islands", "kind": "radio",
		"spots": [{"site": "kite_roost", "at": [310, 1], "face": [-1, 0]}],
		"name": "Roost Signal Box",
		"log": "Tower diary: anemometer radio keeps ticking winds long after the vane snapped off.",
		"codex": {"id": "highdraft_roost_radio", "category": "world", "name": "Lost Anemometer",
			"hint": "Clicking wind gauges from inside the island rock.",
			"clue": "A radio hum from the kite deck + a ram at speed",
			"text": "The roost watch bricked their spare storm wireless into the mooring anchorage."},
	},
	"crown_meander_seep": {
		"front": "own", "size": [6, 12, 6],
		"world": 3, "map": "park_crown", "kind": "crack",
		"spots": [{"site": "landing", "at": [34, -524], "face": [-1, -2]}],
		"name": "The Deaf Needle",
		"log": "Line log: every needle hums as you pass except this hollow one on the Landing. Crew left spare shackles dry inside.",
		"codex": {"id": "highdraft_meander_seep", "category": "world", "name": "The Deaf Needle",
			"hint": "Every needle hums as you pass except one.",
			"clue": "A hollow silent needle on the Landing's east wing + a ram at speed",
			"text": "Before the wind dried the Crown, storm crews cached spare rigging inside a hollow needle that never hums."},
	},
	"crown_apron_radio": {
		"front": "own", "size": [6, 4.5, 4],
		"world": 3, "map": "park_crown", "kind": "radio",
		"spots": [{"site": "yard", "at": [-40, -326], "face": [1, 0]}],
		"name": "Ledge Under the Edge",
		"log": "Rigging log: a blinking radio lamp hangs beneath the Yard's north edge. Power draw unchanged since shutdown.",
		"codex": {"id": "highdraft_crown_radio", "category": "world", "name": "Ledge Under the Edge",
			"hint": "A blinking radio lamp right below the first throw.",
			"clue": "Roll back off the Yard's lip above the blinking lamp + ram at speed",
			"text": "Highdraft line riggers hung a backup relay just under the Yard lip, blinking straight into the first throw's arc."},
	},
}

# A park's opening warning and the time between ordinary threats, in seconds.
const EVENT_RHYTHMS := {
	"park_dam": {"opening": "plunge_pool_flood", "alternate": "east_bench_dropship", "first_s": Vector2i(21, 26), "gap_s": Vector2i(10, 14)},
	"park_flume": {"opening": "wasteway_flash_flood", "alternate": "wasteway_flash_flood", "first_s": Vector2i(16, 21), "gap_s": Vector2i(7, 10)},
	"park_pit": {"opening": "tailings_slump", "alternate": "bench3_drill_barge", "first_s": Vector2i(20, 25), "gap_s": Vector2i(10, 13)},
	"park_sinkhole": {"opening": "cenote_drain", "alternate": "west_roof_cave_in", "first_s": Vector2i(17, 22), "gap_s": Vector2i(8, 11)},
	"park_islands": {"opening": "fin_rim_collapse", "alternate": "mooring_dropship", "first_s": Vector2i(19, 24), "gap_s": Vector2i(9, 13)},
	"park_crown": {"opening": "needle_strikes", "alternate": "gauntlet_dropship", "first_s": Vector2i(15, 20), "gap_s": Vector2i(7, 10)},
}

const PACKS_KILNS := [
	{"id": "kilns_stokers", "kinds": ["chaser", "chaser", "lobber"]},
	{"id": "kilns_rakers", "kinds": ["prop_crew", "chaser", "chaser"]},
	{"id": "kilns_lamps", "kinds": ["lamp_swarm", "lamp_swarm", "chaser"]},
	{"id": "kilns_porters", "kinds": ["prop_crew", "lamp_swarm", "lobber"]},
	{"id": "kilns_diggers", "kinds": ["drill_crew", "lobber", "lobber"]},
	{"id": "kilns_jaws", "kinds": ["pit_jaw", "pit_jaw", "chaser"]},
	{"id": "kilns_pour", "kinds": ["pourer", "chaser", "chaser"]},
]

const STAGE_BASE := [
	{"stage": 1, "big_hit": 1.0, "world": 1, "music": {"theme": 0, "ace": "spillway"}, "warden_family": "reactor", "name": "Top Shelf", "threat": 1.0,
		"unlock_base": 2, "ancient": "reactor_relic",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.0, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true,
		"warden_plating": 105.0, "warden_hp": 650.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[0]["posture_curve"], "ram_shatters": false}, "pressure": PRESSURE[0], "warden_hint": "Break its guard, then smash the core.",
		"packs": PACKS_DAM, "elite": ELITE_SPILLWAY, "warden_variant": ""},
	{"stage": 2, "big_hit": 1.35, "world": 1, "music": {"theme": 1, "ace": "cable_reach"}, "warden_family": "reactor", "name": "The Flume", "threat": 1.0,
		"unlock_base": 4, "ancient": "reactor_relic",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.0, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true,
		"warden_plating": 110.0, "warden_hp": 800.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[1]["posture_curve"], "ram_shatters": false}, "pressure": PRESSURE[1], "warden_hint": "Break its guard, then smash the core.",
		"packs": PACKS_FLUME, "elite": ELITE_SPILLWAY, "warden_variant": "meltdown"},
	{"stage": 3, "big_hit": 1.4, "world": 2, "music": {"theme": 1, "ace": "dig_upper"}, "warden_family": "swarm", "name": "Upper Bench", "threat": 1.1,
		"unlock_base": 2, "ancient": "swarm_remnant",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.5, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true,
		"warden_plating": 130.0, "warden_hp": 950.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[2]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "heavy_ratio": HIVE_HEAVY_RATIO, "loads": true}, "pressure": PRESSURE[2], "warden_hint": "Slam a skip to haul it up, then ram it.",
		"packs": PACKS_DIG_BASE, "elite": DIG_ELITE, "warden_variant": ""},
	{"stage": 4, "big_hit": 1.6, "warden_lies_s": 4.5, "world": 2, "music": {"theme": 1, "ace": "dig_deep"}, "warden_family": "swarm", "name": "Deep Works", "threat": 1.2,
		"unlock_base": 4, "ancient": "swarm_remnant",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.5, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true,
		"warden_plating": 150.0, "warden_hp": 1100.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[3]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "loads": true}, "pressure": PRESSURE[3], "warden_hint": "Bowl through its guard rack, then smash the core.",
		"packs": PACKS_DEEP_BASE, "elite": DIG_ELITE, "warden_variant": "brood"},
	{"stage": 5, "big_hit": 1.6, "world": 3, "music": {"theme": 2, "ace": "highdraft"}, "warden_family": "mind", "name": "Hanging Isles", "threat": 1.3, "tick": {"ends_with": "warden"},
		"unlock_base": 2, "ancient": "mind_hand",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 5.0, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true,
		"warden_plating": 170.0, "warden_hp": 1250.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[4]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "full_contact_ratio": 0.75, "drain_rate": 10.5, "ranged_heft_scale": 1.95, "ranged_speed_floor": 0.15, "drain_engaged_pause": true}, "pressure": PRESSURE[4], "warden_hint": "Break its guard, then smash the core.",
		"packs": PACKS_DRAFT_BASE, "elite": ELITE_HIGHDRAFT, "warden_variant": ""},
	{"stage": 6, "big_hit": 1.6, "world": 3, "music": {"theme": 2, "ace": "highdraft_crown"}, "warden_family": "mind", "name": "The Crown", "threat": 1.4, "tick": {},
		"unlock_base": 4, "ancient": "mind_hand",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 5.0, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true,
		"warden_plating": 190.0, "warden_hp": 1400.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[5]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "drain_rate": 10.5, "ranged_heft_scale": 2.5, "ranged_speed_floor": 0.15, "drain_engaged_pause": true}, "pressure": PRESSURE[5], "warden_hint": "Break its guard, then smash the core.",
		"packs": PACKS_CROWN_BASE, "elite": ELITE_HIGHDRAFT, "warden_variant": "choir"},
]

const PARKS := [
	{"map": "park_dam", "readiness_ring": false},
	{"map": "park_flume", "name": "The Flume"},
	{"map": "park_pit", "packs": PACKS_DIG_BASE, "readiness_ring": false},
	{"map": "park_sinkhole", "packs": PACKS_DEEP_BASE},
	{"map": "park_islands", "packs": PACKS_DRAFT_BASE},
	{"map": "park_crown", "packs": PACKS_CROWN_BASE, "readiness_ring": false},
]

# Stages that are being built. `in_run` keeps a row out of every run, of the title and of all that loads for them: only
# ALL has it. `--table=beyond` puts them behind the last stage to try them. A finished stage loses the field.
const BEYOND_BASE := {"world": 4, "threat": 1.4, "big_hit": 1.6, "in_run": false, "music": {"theme": 2, "ace": "highdraft_crown"},
	"warden_family": "mind", "unlock_base": 4, "ancient": "mind_hand", "event_mix": {}, "scrap_density": 1.0, "kill_scrap": 5.0,
	"beacon_seconds": 25.0, "beacon_radius": 30.0, "warden_plating": 190.0, "warden_hp": 1400.0, "warden_lesson": "",
	"warden_hint": "Break its guard, then smash the core.", "packs": PACKS_CROWN_BASE, "elite": ELITE_HIGHDRAFT, "warden_variant": "choir"}
const BEYOND := [
	{"stage": 7, "name": "The Kilns", "map": "park_kilns", "music": {"ace": "secret_highdraft_rain"}, "warden_family": "glaze", "warden_variant": "",
		"ancient": "", "packs": PACKS_KILNS, "elite": DIG_ELITE, "beacon_seconds": 12.0},
	{"stage": 8, "name": "The Great Track", "map": "park_track", "music": {"theme": 2, "ace": "secret_highdraft_rain"}},
]

static var DEFS: Array
# How many stages a run has.
static var COUNT: int
# Every stage there is, the ones no run reaches too.
static var ALL: Array


static func _static_init() -> void:
	assert(PARTS.size() == 71, "ParkDefs.PARTS must stay pinned at 71")
	reset()


static func reset(parks: Array = PARKS, beyond := false) -> void:
	var stages := []
	for i in STAGE_BASE.size():
		var stage: Dictionary = STAGE_BASE[i].merged(parks[i], true)
		stage.pressure = PRESSURE[i]
		stage.make_read_only()
		stages.append(stage)
	var all := stages.duplicate()
	for row: Dictionary in BEYOND:
		var stage: Dictionary = BEYOND_BASE.merged(row, true)
		var last: Dictionary = STAGE_BASE[-1]
		stage.posture = last.posture
		stage.pressure = PRESSURE[-1]
		stage.make_read_only()
		all.append(stage)
	all.make_read_only()
	stages.make_read_only()
	ALL = all
	DEFS = all if beyond else stages
	COUNT = DEFS.size()


# Only the crew route and the first warning share this beat. A fresh random
# run can flip it without disturbing the layout, loot or combat streams.
static func rotation_seed(run: Variant) -> int:
	return int(run.run_seed) ^ int(bool(run.extra.get("flip_park_beat", false)))


static func rotate_opening(run: Variant, previous: int) -> void:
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
	return not part_id in LEFT_OUT and _in_lists(part_id, [PARTS, BURDEN_PARTS, EARNED_PARTS, LATER_PARTS, RULE_PARTS])


static func packs() -> Array:
	return PACKS
