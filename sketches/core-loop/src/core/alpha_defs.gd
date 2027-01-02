extends "res://src/core/stage_table.gd"


const BOSS := "brindle"

const COUNT := 6
const ACTIVITY_KITS := {
	1: {"finish": "sluice", "relay_height": 11.0},
	2: {"finish": "bore", "relay_height": 5.0},
	3: {"finish": "wind", "relay_height": 11.0},
}
# Per-finish relay post dressing. Unlisted finishes keep the existing braced steel tower.
const RELAY_STYLES := {
	"wind": {
		"timber": Color("bfa883"),
		"iron": Color("323438"),
		"cord": Color("2a221b"),
		"linen": Color("dfd4b8"),
		"unlit_dark": true,
	},
}
const STATION_NAMES := {
	"spillway": "Top Shelf",
	"reach": "The Cable Reach",
	"dig": "Upper Bench",
	"dig_deep": "Deep Works",
	"highdraft": "Hanging Isles",
	"highdraft_crown": "The Crown",
}


const SYNERGIES := ["wrecking_ball", "tesla_pylon", "pinwheel", "shrapnel_bloom", "lightning_rod",
	"ballast_rig", "shatter_crew", "live_wire", "hair_trigger", "storm_front",
	"glacier_hull", "storm_lattice", "thermal_shock", "linked_spiral",
	"slag_vent", "pack_relay"]

# Curated 71-part drop-pool whitelist (`alpha_defs.gd` sits in `src/core/`, so `L11b` forbids importing
# `src/build/parts.gd`). Excludes `BURDEN_PARTS`, `EXPANSION_PARTS`, `ParkDefs.EARNED_PARTS`,
# `milestone_only` relics, `shop_only` cells, `ShiftBoard`/`WorkOrders` earned unlocks, and
# `RETIRED_PARTS` (legacy/parked items). `ContentRegistry` cross-validates every `Parts.rows()` key
# against `PARTS` and these explicit exclusion sets.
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


static func _static_init() -> void:
	assert(PARTS.size() == 71, "AlphaDefs.PARTS must stay pinned at 71")

const BURDEN_PARTS := ["cracked_plating", "thin_pickings", "slack_coil"]

const EXPANSION_PARTS := [
	"boomerang_spool",
	"orbital_flywheel",
	"prism_splitter",
	"debt_collector",
	"slag_furnace",
	"patch_tether",
	"basalt_ram",
	"storm_capacitor",
]

const RETIRED_PARTS := [
	"anchor_spring",
	"beacon_lamp",
	"boost_coil",
	"cache_key",
	"dash_vane",
	"feedback_loop",
	"frost_vane",
	"long_spool",
	"relay_convergence",
	"tread_plating",
	"vault_battery",
]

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
	{"id": "dig_shift", "kinds": ["prop_crew", "drill_crew", "drill_crew", "burrower"]},
	{"id": "dig_jaws", "kinds": ["pit_jaw", "pit_jaw", "burrower"]},
	{"id": "dig_rig", "kinds": ["drill_crew", "lamp_swarm", "burrower"]},
	{"id": "dig_dispatch", "kinds": ["lamp_swarm", "lamp_swarm", "burrower"]},
	{"id": "dig_powder", "kinds": ["powder_car", "burrower", "drill_crew"]},
	{"id": "dig_blast", "kinds": ["powder_car", "lamp_swarm", "burrower"]},
	{"id": "dig_belt", "kinds": ["tail_loader", "burrower", "burrower"]},
	{"id": "dig_muck", "kinds": ["drill_crew", "tail_loader", "lamp_swarm"]},
]
const PACKS_DEEP_BASE := [
	{"id": "deep_bore", "kinds": ["drill_crew", "burrower", "burrower"]},
	{"id": "deep_lamps", "kinds": ["lamp_swarm", "lamp_swarm", "burrower"]},
	{"id": "deep_crew", "kinds": ["drill_crew", "drill_crew", "lamp_swarm", "prop_crew"]},
	{"id": "deep_shift", "kinds": ["prop_crew", "drill_crew", "drill_crew", "burrower"]},
	{"id": "deep_jaws", "kinds": ["pit_jaw", "pit_jaw", "drill_crew", "burrower"]},
	{"id": "deep_guard", "kinds": ["pit_jaw", "lamp_swarm", "burrower"]},
	{"id": "deep_haul", "kinds": ["prop_crew", "lamp_swarm", "lamp_swarm"]},
	{"id": "deep_powder", "kinds": ["powder_car", "tail_loader", "burrower"]},
	{"id": "deep_blast", "kinds": ["powder_car", "powder_car", "prop_crew"]},
	{"id": "deep_belt", "kinds": ["tail_loader", "tail_loader", "burrower"]},
	{"id": "deep_muck", "kinds": ["prop_crew", "tail_loader", "drill_crew"]},
]
const PACKS_DRAFT_BASE := [
	{"id": "draft_cut", "kinds": ["line_cutter", "line_cutter", "kite_drone"]},
	{"id": "draft_anchor", "kinds": ["ballast_heavy", "line_cutter", "line_cutter"]},
	{"id": "draft_kites", "kinds": ["kite_drone", "kite_drone", "gap_net"]},
	{"id": "draft_plate", "kinds": ["gap_net", "anchor_crew", "kite_drone"]},
	{"id": "draft_dispatch", "kinds": ["ballast_heavy", "gap_net", "line_cutter"]},
	{"id": "plate_press_draft", "kinds": ["anchor_crew", "line_cutter", "line_cutter"]},
]
const PACKS_CROWN_BASE := [
	{"id": "crown_cut", "kinds": ["line_cutter", "kite_drone", "gap_net"]},
	{"id": "crown_anchor", "kinds": ["ballast_heavy", "ballast_heavy", "line_cutter"]},
	{"id": "crown_kites", "kinds": ["kite_drone", "kite_drone", "gap_net", "ballast_heavy"]},
	{"id": "crown_guard", "kinds": ["anchor_crew", "kite_drone", "kite_drone"]},
	{"id": "crown_trap", "kinds": ["ballast_heavy", "gap_net", "kite_drone"]},
	{"id": "plate_press_crown", "kinds": ["ballast_heavy", "line_cutter", "line_cutter"]},
	{"id": "crown_toll", "kinds": ["toller", "line_cutter", "line_cutter"]},
	{"id": "crown_peal", "kinds": ["toller", "toller", "kite_drone"]},
]
const ELITE_SPILLWAY := {"id": "elite", "kinds": ["plated_brute", "hooker", "boom_tender"]}
const DIG_ELITE := {"id": "dig_elite", "kinds": ["drill_crew", "drill_crew", "pit_jaw"]}
const ELITE_HIGHDRAFT := {"id": "elite_highdraft", "kinds": ["ballast_heavy", "kite_drone", "kite_drone"]}
const PRESSURE := [
	{"pack_scale": 0.84, "interval_scale": 0.95, "elite_rate": 0.60, "posture_curve": 1.00, "boss_phase_scale": 1.00},
	{"pack_scale": 0.86, "interval_scale": 0.92, "elite_rate": 0.80, "posture_curve": 1.00, "boss_phase_scale": 1.10},
	{"pack_scale": 0.92, "interval_scale": 0.90, "elite_rate": 1.00, "posture_curve": 1.05, "boss_phase_scale": 1.15},
	{"pack_scale": 0.96, "interval_scale": 0.88, "elite_rate": 1.20, "posture_curve": 1.05, "boss_phase_scale": 1.20},
	{"pack_scale": 1.00, "interval_scale": 0.85, "elite_rate": 1.50, "posture_curve": 1.10, "boss_phase_scale": 1.25},
	{"pack_scale": 1.06, "interval_scale": 0.80, "elite_rate": 1.70, "posture_curve": 1.10, "boss_phase_scale": 1.30},
]

# `big_hit` is the usual full health of a player at that stage over 100: what a
# big marked hit is multiplied by (core/damage_rule.gd). Bosses: core/worlds.gd.
# `warden_hit` multiplies that for the stage's Warden alone, 1.0 without it.
# `warden_lies_s` is how long he lies there once beaten. The Lamp Warden's last clip is over after 4.0 s.
const DEFS := [
	{"stage": 1, "big_hit": 1.0, "world": 1, "music": {"theme": 0, "ace": "spillway"}, "warden_family": "reactor", "name": STATION_NAMES.spillway, "map": "spillway", "threat": 1.0,
		"unlock_base": 2, "ancient": "reactor_relic",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.0, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true, "throw_s": 0.0,
		"warden_plating": 105.0, "warden_hp": 650.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[0]["posture_curve"], "ram_shatters": false}, "pressure": PRESSURE[0], "warden_hint": "Break its guard, then smash the core.",
		"packs": PACKS_DAM, "elite": ELITE_SPILLWAY, "warden_variant": ""},
	{"stage": 2, "big_hit": 1.35, "warden_hit": 1.63, "world": 1, "music": {"theme": 1, "ace": "cable_reach"}, "warden_family": "reactor", "name": STATION_NAMES.reach, "map": "reach", "threat": 1.0,
		"unlock_base": 4, "ancient": "reactor_relic",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.0, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true, "throw_s": 0.0,
		"warden_plating": 110.0, "warden_hp": 800.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[1]["posture_curve"], "ram_shatters": false}, "pressure": PRESSURE[1], "warden_hint": "Break its guard, then smash the core.",
		"packs": PACKS_FLUME, "elite": ELITE_SPILLWAY, "warden_variant": "meltdown"},
	{"stage": 3, "big_hit": 1.4, "world": 2, "music": {"theme": 1, "ace": "dig_upper"}, "warden_family": "swarm", "name": STATION_NAMES.dig, "map": "dig", "threat": 1.1,
		"unlock_base": 2, "ancient": "swarm_remnant",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.5, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true, "throw_s": 0.0,
		"warden_plating": 130.0, "warden_hp": 950.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[2]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "heavy_ratio": HIVE_HEAVY_RATIO, "loads": true}, "pressure": PRESSURE[2], "warden_hint": "Slam a skip to haul it up, then ram it.",
		"packs": [
			PACKS_DIG_BASE[0], PACKS_DIG_BASE[1], PACKS_DIG_BASE[2],
			{"id": "dig_linked", "kinds": ["drill_crew", "burrower", "burrower"]},
			PACKS_DIG_BASE[3], PACKS_DIG_BASE[4], PACKS_DIG_BASE[5], PACKS_DIG_BASE[6],
			PACKS_DIG_BASE[7], PACKS_DIG_BASE[8], PACKS_DIG_BASE[9], PACKS_DIG_BASE[10],
		], "elite": DIG_ELITE, "warden_variant": ""},
	{"stage": 4, "big_hit": 1.6, "warden_lies_s": 4.5, "world": 2, "music": {"theme": 1, "ace": "dig_deep"}, "warden_family": "swarm", "name": STATION_NAMES.dig_deep, "map": "dig_deep", "threat": 1.2,
		"unlock_base": 4, "ancient": "swarm_remnant",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 4.5, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true, "throw_s": 0.0,
		"warden_plating": 150.0, "warden_hp": 1100.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[3]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "loads": true}, "pressure": PRESSURE[3], "warden_hint": "Bowl through its guard rack, then smash the core.",
		"packs": [
			PACKS_DEEP_BASE[0], PACKS_DEEP_BASE[1], PACKS_DEEP_BASE[2],
			{"id": "deep_linked", "kinds": ["drill_crew", "lamp_swarm", "lamp_swarm"]},
			PACKS_DEEP_BASE[3], PACKS_DEEP_BASE[4], PACKS_DEEP_BASE[5], PACKS_DEEP_BASE[6],
			PACKS_DEEP_BASE[7], PACKS_DEEP_BASE[8], PACKS_DEEP_BASE[9], PACKS_DEEP_BASE[10],
		], "elite": DIG_ELITE, "warden_variant": "brood"},
	{"stage": 5, "big_hit": 1.6, "world": 3, "music": {"theme": 2, "ace": "highdraft"}, "warden_family": "mind", "name": STATION_NAMES.highdraft, "map": "highdraft", "threat": 1.3, "tick": {"ends_with": "warden"},
		"unlock_base": 2, "ancient": "mind_hand",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 5.0, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true, "throw_s": 0.0,
		"warden_plating": 170.0, "warden_hp": 1250.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[4]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "full_contact_ratio": 0.75, "drain_rate": 10.5, "ranged_heft_scale": 1.95, "ranged_speed_floor": 0.15, "drain_engaged_pause": true}, "pressure": PRESSURE[4], "warden_hint": "Break its guard, then smash the core.",
		"packs": [
			PACKS_DRAFT_BASE[0], PACKS_DRAFT_BASE[1], PACKS_DRAFT_BASE[2],
			{"id": "draft_linked", "kinds": ["ballast_heavy", "kite_drone", "line_cutter"]},
			PACKS_DRAFT_BASE[3], PACKS_DRAFT_BASE[4], PACKS_DRAFT_BASE[5],
		], "elite": ELITE_HIGHDRAFT, "warden_variant": ""},
	{"stage": 6, "big_hit": 1.6, "world": 3, "music": {"theme": 2, "ace": "highdraft_crown"}, "warden_family": "mind", "name": STATION_NAMES.highdraft_crown, "map": "highdraft_crown", "threat": 1.4, "tick": {},
		"unlock_base": 4, "ancient": "mind_hand",
		"event_mix": {}, "scrap_density": 1.0, "kill_scrap": 5.0, "beacon_seconds": 25.0, "beacon_radius": 30.0, "readiness_ring": true, "throw_s": 0.0,
		"warden_plating": 190.0, "warden_hp": 1400.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE * PRESSURE[5]["posture_curve"], "ram_shatters": false, "contact_gain_scale": 150.0, "contact_gain_floor": 0.55, "drain_rate": 10.5, "ranged_heft_scale": 2.5, "ranged_speed_floor": 0.15, "drain_engaged_pause": true}, "pressure": PRESSURE[5], "warden_hint": "Break its guard, then smash the core.",
		"packs": [
			PACKS_CROWN_BASE[0], PACKS_CROWN_BASE[1], PACKS_CROWN_BASE[2],
			{"id": "crown_linked", "kinds": ["ballast_heavy", "line_cutter", "line_cutter", "kite_drone"]},
			PACKS_CROWN_BASE[3], PACKS_CROWN_BASE[4], PACKS_CROWN_BASE[5],
			PACKS_CROWN_BASE[6], PACKS_CROWN_BASE[7],
		], "elite": ELITE_HIGHDRAFT, "warden_variant": "choir"},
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
	return _in_lists(part_id, [PARTS, BURDEN_PARTS, EXPANSION_PARTS])


static func packs() -> Array:
	return PACKS
