extends RefCounted

const PartDef := preload("res://src/build/part_def.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Items := preload("res://src/build/items.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Nemesis := preload("res://src/combat/nemesis.gd")
const Relics := preload("res://src/build/relics.gd")
const HotwireRules := preload("res://src/build/hotwire_rules.gd")
const Palette := preload("res://src/core/palette.gd")
const Worlds := preload("res://src/core/worlds.gd")
const ElementField := preload("res://src/build/element_field.gd")
const EnvTags := preload("res://src/build/env_tags.gd")
const PartResource := preload("res://src/build/part_resource.gd")
const JuryRigSynergies := preload("res://src/build/jury_rig_synergies.gd")
const Panels := preload("res://src/build/panels.gd")
const Attachments := preload("res://src/build/attachments.gd")
const Triggers := preload("res://src/build/triggers.gd")


const BURDEN_PAYOUT_CAP := 0.75
const BURDEN_PAYOUT_SLOPE := 0.25

const CATALOGUE := {
	"load_dividend": {"maker": "redjaw", "touches": "fire", "name": "Load Dividend", "verb": "Burdens add extra hit damage", "text": "Each burden adds hit damage, up to +%d%%" % roundi(BURDEN_PAYOUT_CAP * 100.0),
		"rarity": "rare", "tier": 2, "family": "weapon", "tags": ["mass"], "icon": "damage",
		"trigger": "on_hit", "stack": "hyperbolic", "cap": BURDEN_PAYOUT_CAP,
		"effect": {"do": "burden_payout", "per": BURDEN_PAYOUT_SLOPE}},
	"hot_rivets": {"maker": "fleet_surplus", "touches": "fire", "name": "Hot Rivets", "verb": "Hit harder", "text": "+4 punch, +12% weapon damage",
		"rarity": "common", "tier": 1, "family": "weapon", "tags": ["kinetic"], "punch": 4.0,
		"mods": {"weapon_damage": 1.12}, "stack": "capped", "cap": 3, "levels": [
			{"punch": 4.0, "mods": {"weapon_damage": 1.12}, "text": "+4 punch, +12% weapon damage"},
			{"punch": 8.0, "mods": {"weapon_damage": 1.25}, "text": "+8 punch, +25% weapon damage"},
			{"punch": 13.0, "mods": {"weapon_damage": 1.42}, "text": "+13 punch, +42% weapon damage"}]},
	"loose_trigger": {"maker": "highdraft_roosts", "touches": "fire", "name": "Loose Trigger", "verb": "Fire faster", "text": "+10% fire rate",
		"rarity": "common", "tier": 1, "family": "weapon", "tags": ["speed"],
		"mods": {"weapon_rate": 1.1}},
	"long_barrel": {"maker": "highdraft_roosts", "touches": "fire", "name": "Long Barrel", "verb": "Shoot farther", "text": "+12% weapon range",
		"rarity": "common", "tier": 1, "family": "weapon", "tags": ["anchor"],
		"mods": {"weapon_range": 1.12}},
	"long_spool": {"name": "Long Spool", "verb": "Harpoon reaches farther", "text": "+30% harpoon range",
		"rarity": "common", "tier": 1, "family": "mobility", "tags": ["anchor"],
		"mods": {"rope_range": 1.3}},
	"tread_plating": {"name": "Tread Plating", "verb": "Roll faster", "text": "+8% cruise speed",
		"rarity": "common", "tier": 1, "family": "mobility", "tags": ["speed"],
		"mods": {"cruise": 1.08}},
	"boost_coil": {"name": "Boost Coil", "verb": "Boost and dash refill sooner", "text": "Boost and dash refill 15% sooner",
		"rarity": "common", "tier": 1, "family": "mobility", "tags": ["speed"],
		"cooldown_scale": 0.85},
	"dash_vane": {"name": "Dash Vane", "verb": "Dash harder", "text": "+15% air dash",
		"rarity": "common", "tier": 1, "family": "mobility", "tags": ["speed"],
		"mods": {"dash_impulse": 1.15}},
	"rivet_plating": {"maker": "fleet_surplus", "touches": "roll", "name": "Rivet Hull", "verb": "Raise your max health", "text": "+15 max health",
		"rarity": "common", "tier": 1, "family": "stat", "tags": ["mass"],
		"max_hp_bonus": 15.0, "stack": "capped", "cap": 3, "levels": [
			{"max_hp_bonus": 15.0, "text": "+15 max health"},
			{"max_hp_bonus": 30.0, "text": "+30 max health"},
			{"max_hp_bonus": 48.0, "text": "+48 max health"}]},
	"magnet_spool": {"maker": "spillway_works", "touches": "roll", "name": "Magnet Spool", "verb": "Pull scrap from farther", "text": "scrap magnet reaches 50% further",
		"icon": "utility", "rarity": "common", "tier": 1, "family": "stat", "tags": ["mass"],
		"magnet": 1.5, "stack": "capped", "cap": 3, "levels": [
			{"magnet": 1.5, "text": "scrap magnet reaches 50% further"},
			{"magnet": 2.25, "text": "scrap magnet reaches 125% further"},
			{"magnet": 3.4, "text": "scrap magnet reaches 240% further"}]},
	"relay_convergence": {"name": "Relay Convergence", "verb": "Relay ring shrinks, charges faster", "pitch": "Ring pulls in, charge quickens",
		"text": "Tighter relay ring, faster charge", "icon": "utility",
		"rarity": "common", "tier": 1, "family": "stat", "tags": ["arc"], "needs": "relay.convergence",
		"stack": "capped", "cap": 3, "relay": {"radius_div": 2.0, "charge_per": 0.3}},
	"grip_tread": {"maker": "highdraft_roosts", "name": "Grip Tread", "verb": "Accelerate faster", "pitch": "Tread bites harder", "touches": "roll",
		"text": "+15% drive acceleration", "icon": "mobility",
		"rarity": "common", "tier": 1, "family": "mobility", "class_id": "runner_gunner", "tags": ["anchor"],
		"mods": {"drive_accel": 1.15}},
	"live_line": {"maker": "mind_glass", "name": "Live Line", "verb": "Harpoon locks on wider", "pitch": "Harpoon grabs wider", "touches": "harpoon",
		"text": "+25% harpoon lock cone", "icon": "mobility",
		"rarity": "common", "tier": 2, "family": "mobility", "tags": ["arc"],
		"mods": {"harpoon_lock_deg": 1.25}},
	"vent_baffle": {"maker": "spillway_works", "name": "Vent Baffle", "verb": "Boost again sooner", "pitch": "Boost breathes quicker", "touches": "boost",
		"text": "Boost refills 12% sooner", "icon": "mobility",
		"rarity": "common", "tier": 1, "family": "mobility", "class_id": "tally", "tags": ["speed"],
		"cooldown_scale": 0.88},
	"winch_pawl": {"maker": "redjaw", "name": "Winch Pawl", "verb": "Reel in faster", "pitch": "Winch hauls quicker", "touches": "harpoon",
		"text": "+25% winch top speed", "icon": "mobility",
		"rarity": "common", "tier": 1, "family": "mobility", "class_id": "tally", "tags": ["anchor"],
		"mods": {"reel_speed": 1.25}},
	"spring_shims": {"maker": "redjaw", "name": "Spring Shims", "verb": "Jump higher", "pitch": "Hop clears rails", "touches": "jump",
		"text": "+10% jump speed", "icon": "mobility",
		"rarity": "common", "tier": 1, "family": "mobility", "class_id": "pylon_engineer", "tags": ["spiral"],
		"mods": {"jump_speed": 1.1}},
	"drop_weight": {"maker": "moss", "name": "Drop Weight", "verb": "Post-smash, knocked machines hit 25% harder", "pitch": "Knocks hit harder", "touches": "haul",
		"text": "After a smash, knocked machines hit 25% harder", "icon": "mobility",
		"rarity": "common", "tier": 1, "family": "mobility", "tags": ["mass"],
		"trigger": "on_smash", "stack": "linear", "cap": 3,
		"effect": {"do": "pin_bonus", "bonus": 0.25, "window": 1.5}},

	"slag_rounds": {"maker": "fleet_surplus", "touches": "fire", "name": "Slag Rounds", "verb": "Hit much harder", "text": "+10 punch, +25% weapon damage",
		"rarity": "common", "tier": 2, "family": "weapon", "tags": ["kinetic", "mass"], "punch": 10.0,
		"mods": {"weapon_damage": 1.25}},
	"double_feed": {"maker": "fleet_surplus", "touches": "fire", "name": "Double Feed", "verb": "Fire much faster", "text": "+3 punch, +25% fire rate",
		"rarity": "common", "tier": 2, "family": "weapon", "tags": ["speed", "split"], "punch": 3.0,
		"mods": {"weapon_rate": 1.25}},
	"focus_lens": {"maker": "mind_glass", "touches": "fire", "name": "Focus Lens", "verb": "Shoot much farther", "text": "+6 punch, +25% weapon range",
		"rarity": "common", "tier": 2, "family": "weapon", "tags": ["anchor"], "punch": 6.0,
		"mods": {"weapon_range": 1.25}},
	"cross_split": {"maker": "redjaw", "touches": "fire", "name": "Cross Split", "verb": "Split shots into a cross", "text": "shots split four ways on impact",
		"rarity": "common", "tier": 2, "family": "pattern", "tags": ["split"],
		"patterns": {"cross_split": 1}, "mods": {"weapon_damage": 0.6}},
	"spiral_wave": {"maker": "waking", "touches": "fire", "name": "Spiral Wave", "verb": "Spiral shots out in a wave", "text": "shots corkscrew outward",
		"rarity": "common", "tier": 2, "family": "pattern", "tags": ["spiral"],
		"patterns": {"spiral_wave": 1}},
	"chain_arc": {"maker": "mind_glass", "touches": "fire", "name": "Chain Arc", "verb": "Chain hits to a neighbour", "text": "a hit jumps to the nearest machine",
		"rarity": "common", "tier": 2, "family": "pattern", "tags": ["chain", "arc"],
		"patterns": {"chain_arc": 1}},
	"frost_vane": {"name": "Frost Vane", "verb": "Dash trails frost", "text": "air dash freezes water into road",
		"element": "frost", "rarity": "common", "tier": 2, "family": "mobility", "tags": ["frost", "speed"],
		"elements": {"dash": "frost"}, "mods": {"dash_impulse": 1.1}},
	"arc_coil": {"maker": "moss", "touches": "haul", "name": "Arc Coil", "verb": "Slams burst arcs nearby", "text": "Slams burst arcs at everything near",
		"element": "arc", "rarity": "common", "tier": 2, "family": "mobility", "tags": ["arc"],
		"elements": {"slam": "arc"}},
	"pylon_capacitor": {"maker": "spillway_works", "touches": "jump", "name": "Pylon Capacitor", "verb": "Launch harder off pylons", "text": "+8 punch, slingshot +50% boost",
		"icon": "mobility", "rarity": "common", "tier": 2, "family": "class", "class_id": "pylon_engineer", "tags": ["anchor", "arc"],
		"punch": 8.0, "mods": {"slingshot_boost": 1.5, "slingshot_keep": 1.1, "turret_damage": 1.4}},
	"runner_overclock": {"maker": "highdraft_roosts", "touches": "fire", "name": "Runner Overclock", "verb": "Fire faster, boost refills sooner", "text": "+35% fire rate, boost refills 20% sooner",
		"icon": "damage", "rarity": "common", "tier": 2, "family": "class", "class_id": "runner_gunner", "tags": ["speed"],
		"punch": 4.0, "mods": {"weapon_rate": 1.35}, "cooldown_scale": 0.8},

	"sunforged_core": {"maker": "waking", "touches": "fire", "name": "Sunforged Core", "verb": "Hit harder, power hit every 6s", "text": "+22 punch, +50% weapon damage, 6s power hit",
		"rarity": "rare", "tier": 3, "family": "weapon", "tags": ["kinetic", "mass"], "punch": 22.0,
		"mods": {"weapon_damage": 1.5}, "trigger": "timed",
		"effect": {"do": "arm_hit", "every": 6.0, "bonus": 1.0}},
	"gatling_heart": {"maker": "fleet_surplus", "touches": "fire", "name": "Gatling Heart", "verb": "Fire far faster", "text": "+5 punch, +50% fire rate",
		"rarity": "rare", "tier": 3, "family": "weapon", "tags": ["spiral", "speed"], "punch": 5.0,
		"mods": {"weapon_rate": 1.5}},
	"horizon_optic": {"maker": "highdraft_roosts", "touches": "fire", "name": "Horizon Optic", "verb": "Hit harder from much farther", "text": "+12 punch, +50% range, +15% weapon damage",
		"rarity": "rare", "tier": 3, "family": "weapon", "tags": ["anchor", "kinetic"], "punch": 12.0,
		"mods": {"weapon_range": 1.5, "weapon_damage": 1.15}},
	"rime_rounds": {"maker": "spillway_works", "touches": "fire", "name": "Rime Rounds", "verb": "Shots freeze water", "text": "+6 punch. Shots freeze water.",
		"element": "frost", "rarity": "rare", "tier": 3, "family": "weapon", "tags": ["frost", "kinetic"], "punch": 6.0,
		"elements": {"shot": "frost"}},
	"galvanic_rounds": {"maker": "mind_glass", "touches": "fire", "name": "Galvanic Rounds", "verb": "Shots electrify water", "text": "+6 punch. Shots electrify water.",
		"element": "arc", "rarity": "rare", "tier": 3, "family": "weapon", "tags": ["arc", "chain"], "punch": 6.0,
		"elements": {"shot": "arc"}},
	"ram_plow": {"maker": "fleet_surplus", "touches": "roll", "name": "Ram Plow", "verb": "Hit harder, gain 15 max health", "text": "+18 punch, +15 max health",
		"icon": "damage", "rarity": "rare", "tier": 3, "family": "stat", "tags": ["kinetic", "mass"], "punch": 18.0,
		"max_hp_bonus": 15.0},
	"spare_cell": {"maker": "moss", "name": "Spare Cell", "verb": "Kills refill your special", "touches": "special",
		"text": "+1 special charge. Kills refill it, 12s apart.", "icon": "charge",
		"rarity": "rare", "tier": 3, "family": "stat", "tags": ["mass"],
		"charges": {"special": 1}, "trigger": "on_kill",
		"effect": {"do": "grant_charge", "slot": "special", "every": 12.0}},

	"tempest_core": {"name": "Tempest Core", "verb": "Levels up spiral and chain shots", "text": "spiral +2, chain +1, +30% fire rate",
		"rarity": "relic", "tier": 3, "family": "milestone", "milestone_only": true, "tags": ["spiral", "chain"],
		"patterns": {"spiral_wave": 2, "chain_arc": 1}, "mods": {"weapon_rate": 1.3}},
	"rime_heart": {"name": "Rime Heart", "verb": "Freeze the water you roll on", "text": "Water under you freezes, +10% cruise speed",
		"icon": "mobility", "element": "frost", "rarity": "relic", "tier": 3, "family": "milestone", "milestone_only": true, "tags": ["frost", "mass"],
		"elements": {"roll_on_water": "frost"}, "mods": {"cruise": 1.1}},
	"scrap_gravity": {"name": "Scrap Gravity", "verb": "Pull scrap in, kills drop double", "text": "+8 punch, magnet x2.5, kills drop double scrap",
		"icon": "utility", "rarity": "relic", "tier": 3, "family": "milestone", "milestone_only": true, "tags": ["mass"],
		"punch": 8.0, "magnet": 2.5, "kill_scrap": 2.0},
}

const SOURCE_RARITIES := {
	"fabricator": ["common"],
	"vault": ["rare"],
	"milestone": ["relic"],
}

const WORLD_ESCALATION_STAGE_W2 := 3
const WORLD_ESCALATION_STAGE_W3 := 5

const SOURCE_RARITIES_BY_WORLD := {
	1: {"fabricator": ["common"], "vault": ["rare"], "milestone": ["relic"]},
	2: {"fabricator": ["common", "rare"], "vault": ["rare", "relic"], "milestone": ["relic"]},
	3: {"fabricator": ["common", "rare"], "vault": ["rare", "relic"], "milestone": ["relic"]},
}

const GATE_RARITIES_BY_WORLD := {
	1: [["common"], ["common", "rare"], ["rare", "relic"]],
	2: [["common", "rare"], ["rare"], ["rare", "relic"]],
	3: [["common", "rare"], ["rare", "relic"], ["rare", "relic"]],
}

const STAGE_RARE_MULT := {1: 1.0, 2: 2.8, 3: 5.5}

const VERB_EFFECTS := [
	"pike_fuse", "dash_wake", "reel_chain", "slam_crack", "second_bell", "line_leash",
	"boomerang_return", "orbital_satellites", "prism_refract", "coin_shot",
	"slag_zone", "pocket_aura", "seismic_cone", "air_static",
]

const WORLD_VERB_PARTS := [
	"slag_pike", "halo_rig", "backwash", "barbed_reel", "faultline_cap", "second_bell",
	"long_leash", "fan_spread", "helix_drill", "basalt_ram", "storm_capacitor",
	"boomerang_spool", "orbital_flywheel", "prism_splitter", "slag_furnace",
]

const MAKER_SET_PIECES := {
	"spillway_works": 3, "fleet_surplus": 3, "redjaw": 3, "highdraft_roosts": 3,
	"waking": 3, "mind_glass": 3, "moss": 2,
}

const ARCHETYPES := {
	"heavy_melee": {
		"makers": ["fleet_surplus", "waking", "moss"],
		"anchors": ["ram_plow", "basalt_ram", "drop_weight", "ballast_drum", "faultline_cap",
			"barbed_reel", "impact_driver", "winch_pawl", "ten_pin", "pin_setter",
			"warhead_slug", "orbital_flywheel", "brace_frame", "re_rack"],
		"grapple_muts": ["wrecking_flail", "tether_slam", "dragnet_siphon"],
	},
	"run_n_gun": {
		"makers": ["redjaw", "fleet_surplus", "highdraft_roosts"],
		"anchors": ["gatling_heart", "fan_spread", "helix_drill", "double_feed", "slag_pike",
			"halo_rig", "brass_drum", "heavy_breech", "cross_split", "spiral_wave",
			"chain_arc", "boomerang_spool", "prism_splitter", "slag_furnace", "runner_overclock"],
		"grapple_muts": ["det_cord", "sonic_snap_sling"],
	},
	"spell_cast": {
		"makers": ["spillway_works", "highdraft_roosts", "mind_glass"],
		"anchors": ["spare_cell", "storm_capacitor", "second_bell", "overcharge_coil",
			"echo_charge", "cap_relay", "quick_spool", "reserve_tank", "backwash",
			"long_leash", "galvanic_rounds", "rime_rounds", "arc_coil", "pylon_capacitor"],
		"grapple_muts": ["hot_wire", "live_bus"],
	},
}

const MILESTONE_FOR_EVENT := {
	"surge_run": "rime_heart",
	"hold_the_relay": "tempest_core",
}
const MILESTONE_ORDER := ["scrap_gravity", "tempest_core", "rime_heart"]

const SYNERGY_BAIT := 0.35
const HIGH_IMPACT_SYNERGY_BAIT := 0.50

const MAKER_NUDGE_AT := 2
const MAKER_NUDGE := 1.1
const ARCHETYPE_NUDGE_AT := 2
const ARCHETYPE_NUDGE := 1.45
const WORLD_VERB_NUDGE := 1.35
const WORLD_SIGNATURE_NUDGE := 1.6
static var maker_nudge_on := true
static var archetype_nudge_on := true

const ANSWERS := {
	"long_barrel": ["range"], "focus_lens": ["range"], "horizon_optic": ["range"],
	"tracer_round": ["range", "fuse"],
	"cross_split": ["spread"], "spiral_wave": ["spread"], "chain_arc": ["spread"], "fan_spread": ["spread"],
	"helix_drill": ["spread"], "ring_wave": ["spread"], "tempest_core": ["spread"], "arc_coil": ["spread"],
	"static_burr": ["spread"],
	"loose_trigger": ["fuse"], "double_feed": ["fuse"], "gatling_heart": ["fuse"],
	"brace_frame": ["cc"],
	"hot_rivets": ["plating"], "slag_rounds": ["plating"], "sunforged_core": ["plating"], "ram_plow": ["plating"],
	"overpressure": ["plating"], "warhead_slug": ["plating"], "clean_break": ["plating"], "ballast_drum": ["plating"],
}
static var answer_nudge_on := true

const MICRO_MUTATIONS := {
	"tread_plating": {
		"id": "wall_carve_move_refill",
		"part_id": "tread_plating",
		"name": "Wall-Carve Refill",
		"text": "Wall-carving refills movement 25% faster.",
		"rate_bonus": 0.25,
	},
	"long_spool": {
		"id": "grapple_air_steer_surge",
		"part_id": "long_spool",
		"name": "Release Air Surge",
		"text": "Harpoon release grants 0.4 s air-steer surge.",
		"duration_s": 0.4,
		"steer_mult": 1.65,
	},
	"dash_vane": {
		"id": "air_dash_shell_bat",
		"part_id": "dash_vane",
		"name": "Shell-Bat Dash",
		"text": "Air-dashing through a shell bats it back.",
		"window_s": 0.28,
		"reach_bonus": 0.6,
	},
	"loose_trigger": {
		"id": "cadence_window_extend",
		"part_id": "loose_trigger",
		"name": "Cadence Carry",
		"text": "Landing a skilled window extends the next +25%.",
		"window_extend": 0.25,
	},
	"long_barrel": {
		"id": "long_range_stagger",
		"part_id": "long_barrel",
		"name": "Long-Range Stagger",
		"text": "Hits past 20 m add +15% knockback stagger.",
		"min_range_m": 20.0,
		"knock_bonus": 0.15,
	},
	"boost_coil": {
		"id": "heft_break_cd_refresh",
		"part_id": "boost_coil",
		"name": "Smash Cooldown Cut",
		"text": "Boosting through heft props cuts cooldown 50%.",
		"window_s": 0.5,
		"cd_refresh": 0.5,
	},
}


const FLAT_MICRO_MUTATIONS := {
	"rivet_plating": {
		"id": "hull_shatter_pulse",
		"part_id": "rivet_plating",
		"name": "Rivet Shrapnel",
		"text": "Taking hull damage pulses 4.5 m steel shrapnel.",
		"radius_m": 4.5,
		"damage_base": 14.0,
		"knock": 7.0,
		"cooldown_s": 1.0,
	},
	"magnet_spool": {
		"id": "scrap_whip_arc",
		"part_id": "magnet_spool",
		"name": "Scrap Whip",
		"text": "Every 5th scrap whips an arc spark.",
		"every_scrap": 5,
		"reach_m": 10.0,
		"damage_base": 12.0,
	},
	"grip_tread": {
		"id": "brake_skid_flare",
		"part_id": "grip_tread",
		"name": "Skid Flare",
		"text": "Wall-carving sheds a 2.8 m friction flare.",
		"radius_m": 2.8,
		"damage_base": 12.0,
		"knock": 5.0,
		"cooldown_s": 0.6,
	},
	"live_line": {
		"id": "latch_arc_snap",
		"part_id": "live_line",
		"name": "Latch Snap",
		"text": "Harpoon bites snap a 7 m arc jump.",
		"reach_m": 7.0,
		"damage_base": 16.0,
		"cooldown_s": 0.5,
	},
	"vent_baffle": {
		"id": "boost_exhaust_gust",
		"part_id": "vent_baffle",
		"name": "Exhaust Gust",
		"text": "Boosting vents a 5 m rear steam gust.",
		"radius_m": 5.0,
		"damage_base": 12.0,
		"knock": 9.0,
	},
	"winch_pawl": {
		"id": "winch_haul_jolt",
		"part_id": "winch_pawl",
		"name": "Winch Jolt",
		"text": "Harpoon smashes shock machines within 4.5 m.",
		"radius_m": 4.5,
		"damage_base": 16.0,
		"knock": 7.0,
	},
	"spring_shims": {
		"id": "jump_pad_ripple",
		"part_id": "spring_shims",
		"name": "Spring Ripple",
		"text": "Ground jumps ripple a 4 m shock ring.",
		"radius_m": 4.0,
		"damage_base": 10.0,
		"knock": 6.0,
		"cooldown_s": 0.5,
	},
	"gatling_heart": {
		"id": "spool_overheat_vent",
		"part_id": "gatling_heart",
		"name": "Spool Vent",
		"text": "Every 12th shot vents a 5.5 m blast.",
		"every_shots": 12,
		"radius_m": 5.5,
		"damage_base": 18.0,
		"knock": 6.0,
	},
	"horizon_optic": {
		"id": "far_sight_ping",
		"part_id": "horizon_optic",
		"name": "Far-Sight Ping",
		"text": "Hits past 22 m add a 20% piercing ping.",
		"min_range_m": 22.0,
		"bonus_share": 0.20,
		"cooldown_s": 0.6,
	},
	"ram_plow": {
		"id": "plow_wake_cleave",
		"part_id": "ram_plow",
		"name": "Plow Cleave",
		"text": "Fast rams cleave a 4.5 m steel wake.",
		"radius_m": 4.5,
		"damage_base": 20.0,
		"knock": 9.0,
		"min_tier": 2,
		"cooldown_s": 0.4,
	},
}


static func micro_mutation_read(part_id: String) -> Dictionary:
	if MICRO_MUTATIONS.has(part_id):
		return MICRO_MUTATIONS[part_id] as Dictionary
	if FLAT_MICRO_MUTATIONS.has(part_id):
		return FLAT_MICRO_MUTATIONS[part_id] as Dictionary
	return {}


static func micro_mutation(part_id: String) -> Dictionary:
	var row := micro_mutation_read(part_id)
	return row.duplicate(true) if not row.is_empty() else {}


static func micro_mutation_ids() -> Array:
	return MICRO_MUTATIONS.keys()


static func all_micro_mutation_ids() -> Array:
	return MICRO_MUTATIONS.keys() + FLAT_MICRO_MUTATIONS.keys()


static func has_micro_mutation(held: Array, part_id: String) -> bool:
	return (MICRO_MUTATIONS.has(part_id) or FLAT_MICRO_MUTATIONS.has(part_id)) and part_id in held


static func active_micro_mutations(held: Array) -> Array:
	var out: Array = []
	for part_id in MICRO_MUTATIONS:
		if part_id in held:
			out.append((MICRO_MUTATIONS[part_id] as Dictionary).duplicate(true))
	for part_id in FLAT_MICRO_MUTATIONS:
		if part_id in held:
			out.append((FLAT_MICRO_MUTATIONS[part_id] as Dictionary).duplicate(true))
	return out


static func micro_mutation_problems() -> Array:
	var found: Array = []
	for part_id in MICRO_MUTATIONS:
		if not CATALOGUE.has(part_id):
			found.append("%s is not in CATALOGUE" % part_id)
			continue
		var cat: Dictionary = CATALOGUE[part_id]
		if String(cat.get("rarity", "")) != "common" or int(cat.get("tier", 0)) != 1:
			found.append("%s must stay a Tier-1 common part" % part_id)
		var row: Dictionary = MICRO_MUTATIONS[part_id]
		for key in ["id", "part_id", "name", "text"]:
			if String(row.get(key, "")).strip_edges().is_empty():
				found.append("%s micro-mutation missing %s" % [part_id, key])
		if String(row.get("part_id", "")) != part_id:
			found.append("%s micro-mutation part_id mismatch" % part_id)
	return found


static func all_micro_mutation_problems() -> Array:
	var found := micro_mutation_problems()
	var seen_ids := {}
	for pid in MICRO_MUTATIONS:
		seen_ids[String(MICRO_MUTATIONS[pid]["id"])] = pid
	for part_id in FLAT_MICRO_MUTATIONS:
		if not CATALOGUE.has(part_id):
			found.append("%s is not in CATALOGUE" % part_id)
			continue
		var row: Dictionary = FLAT_MICRO_MUTATIONS[part_id]
		for key in ["id", "part_id", "name", "text"]:
			if String(row.get(key, "")).strip_edges().is_empty():
				found.append("%s flat micro-mutation missing %s" % [part_id, key])
		if String(row.get("part_id", "")) != part_id:
			found.append("%s flat micro-mutation part_id mismatch" % part_id)
		var mid := String(row.get("id", ""))
		if seen_ids.has(mid):
			found.append("%s duplicate micro-mutation id %s" % [part_id, mid])
		seen_ids[mid] = part_id
	return found


const LENTICULAR_MUTATIONS := {
	"load_dividend": {
		"id": "curse_dividend_link", "part_id": "load_dividend", "name": "Cursed Ledger",
		"hook": "trigger_bus", "trigger": "on_hit", "verb_tag": "curse_synergy",
		"text": "Curse stacks count beside burdens for extra hit damage and scrap.",
		"curse_bonus_per": 0.08, "cap": BURDEN_PAYOUT_CAP,
	},
	"hot_rivets": {
		"id": "rivet_burr_shot", "part_id": "hot_rivets", "name": "Rivet Burr",
		"hook": "trigger_bus", "trigger": "on_hit", "verb_tag": "hot_punch_spark",
		"text": "Close rivet strikes chip +2 stagger off armored frames.",
		"stagger": 2.0,
	},
	"slag_rounds": {
		"id": "slag_sear_shot", "part_id": "slag_rounds", "name": "Slag Sear",
		"hook": "element_field", "trigger": "on_hit", "element": "heat", "verb_tag": "slag_sear",
		"text": "Heavy slag shells warm the hit point for follow-up blasts.",
		"radius_m": 2.0,
	},
	"double_feed": {
		"id": "twin_chute_snap", "part_id": "double_feed", "name": "Twin Chute",
		"hook": "trigger_bus", "trigger": "on_hit", "verb_tag": "double_chute",
		"text": "Every third volley kicks a small speed surge on impact.",
		"every": 3, "bonus": 0.06,
	},
	"focus_lens": {
		"id": "prism_mark", "part_id": "focus_lens", "name": "Prism Mark",
		"hook": "element_field", "trigger": "on_hit", "element": "arc", "verb_tag": "prism_arc",
		"text": "Focused bolts flick a narrow arc glint off struck plating.",
		"reach_m": 4.0, "damage": 4.0,
	},
	"scrap_gravity": {
		"id": "lode_vortex", "part_id": "scrap_gravity", "name": "Lode Vortex",
		"hook": "grapple_verb", "trigger": "on_kill", "verb_tag": "kill_vortex",
		"text": "Kills pull nearby filings inward in a tight scrap vortex.",
		"radius_m": 6.0, "pull_speed": 14.0,
	},
	"pylon_capacitor": {
		"id": "pylon_surge", "part_id": "pylon_capacitor", "name": "Pylon Surge",
		"hook": "grapple_verb", "trigger": "on_vault", "element": "arc", "verb_tag": "slingshot_arc",
		"text": "Pylon slingshots crack a 5m arc ring at landing.",
		"radius_m": 5.0, "damage": 10.0,
	},
	"runner_overclock": {
		"id": "overclock_bleed", "part_id": "runner_overclock", "name": "Overclock Bleed",
		"hook": "trigger_bus", "trigger": "on_hit", "element": "arc", "verb_tag": "fourth_shot_sting",
		"text": "Every fourth hit snaps an extra arc sting.",
		"every": 4, "damage": 8.0, "reach_m": 6.0,
	},
	"vent_baffle": {
		"id": "baffle_vent", "part_id": "vent_baffle", "name": "Baffle Vent",
		"hook": "element_field", "trigger": "on_dash", "element": "heat", "verb_tag": "vent_puff",
		"text": "Boost ignition clears frost beneath and warms the track.",
		"radius_m": 3.5, "duration_s": 2.0,
	},
	"winch_pawl": {
		"id": "pawl_bite", "part_id": "winch_pawl", "name": "Pawl Bite",
		"hook": "grapple_verb", "trigger": "on_smash", "verb_tag": "ratchet_tug",
		"text": "Reel impacts lock a short tug that keeps targets bunched.",
		"pull_speed": 10.0, "duration_s": 0.8,
	},
	"spring_shims": {
		"id": "shim_hop", "part_id": "spring_shims", "name": "Shim Hop",
		"hook": "grapple_verb", "trigger": "on_land", "verb_tag": "apex_magnet",
		"text": "Peak jumps pulse a 4m scrap draw under the hull.",
		"radius_m": 4.0, "pull_bonus": 1.35,
	},
	"live_line": {
		"id": "live_tracer", "part_id": "live_line", "name": "Live Tracer",
		"hook": "grapple_verb", "trigger": "on_hit", "element": "arc", "verb_tag": "line_mark",
		"text": "Line-locked targets spark +12% arc damage on first contact.",
		"bonus": 0.12, "duration_s": 2.0,
	},
	"relay_convergence": {
		"id": "ring_spark", "part_id": "relay_convergence", "name": "Ring Spark",
		"hook": "element_field", "trigger": "on_charge_release", "element": "arc", "verb_tag": "relay_arc",
		"text": "Full relay rings discharge an arc strip across nearby puddles.",
		"radius_m": 5.5, "damage": 9.0,
	},
	"cap_relay": {
		"id": "cap_discharge", "part_id": "cap_relay", "name": "Cap Discharge",
		"hook": "trigger_bus", "trigger": "on_charge_release", "element": "arc", "verb_tag": "special_arc",
		"text": "Banking a special charge vents a 4.5m static spark.",
		"radius_m": 4.5, "damage": 6.0,
	},
	"vault_battery": {
		"id": "vault_ring", "part_id": "vault_battery", "name": "Vault Ring",
		"hook": "grapple_verb", "trigger": "on_vault", "verb_tag": "vault_shock",
		"text": "Vault kicks kick up a 4m knock ring at launch.",
		"radius_m": 4.0, "knock": 8.0,
	},
	"sprint_cell": {
		"id": "sprint_draft", "part_id": "sprint_cell", "name": "Sprint Draft",
		"hook": "trigger_bus", "trigger": "on_speed_tier_up", "verb_tag": "slip_wake",
		"text": "Spending sprint leaves a narrow slip draft behind.",
		"bonus": 0.08, "duration_s": 1.6,
	},
	"cloak_flask": {
		"id": "mist_seam", "part_id": "cloak_flask", "name": "Mist Seam",
		"hook": "element_field", "trigger": "on_cloak_break", "element": "frost", "verb_tag": "cloak_frost",
		"text": "Leaving cloak lays a 3.5m frost patch behind you.",
		"radius_m": 3.5, "duration_s": 2.5,
	},
	"quick_spool": {
		"id": "fast_wind", "part_id": "quick_spool", "name": "Fast Wind",
		"hook": "trigger_bus", "trigger": "on_speed_tier_up", "verb_tag": "speed_rewind",
		"text": "Top speed ticks shave 0.3s off special cooldown.",
		"shave_s": 0.3,
	},
	"reserve_tank": {
		"id": "reserve_vent", "part_id": "reserve_tank", "name": "Reserve Vent",
		"hook": "trigger_bus", "trigger": "on_charge_release", "verb_tag": "empty_spark",
		"text": "Draining the last charge drops an emergency knock puff.",
		"radius_m": 4.0, "knock": 7.0,
	},
	"tracer_round": {
		"id": "hot_trace_round", "part_id": "tracer_round", "name": "Hot Trace",
		"hook": "element_field", "trigger": "on_hit", "element": "heat", "verb_tag": "range_sear",
		"text": "Far hits sear a brief heat dot onto the floor.",
		"radius_m": 2.2, "duration_s": 1.5,
	},
	"light_frame": {
		"id": "bank_shave", "part_id": "light_frame", "name": "Bank Shave",
		"hook": "grapple_verb", "trigger": "on_rebound", "verb_tag": "corner_trim",
		"text": "Sharp wall kicks trim 0.25s off boost cooldown.",
		"shave_s": 0.25,
	},
	"glide_vane": {
		"id": "rime_glide", "part_id": "glide_vane", "name": "Rime Glide",
		"hook": "element_field", "trigger": "on_land", "element": "frost", "verb_tag": "glide_chill",
		"text": "Long glides drop a chilled ring where you touch down.",
		"radius_m": 3.5, "duration_s": 2.0,
	},
	"grapple_coil": {
		"id": "coil_sweep", "part_id": "grapple_coil", "name": "Coil Sweep",
		"hook": "grapple_verb", "trigger": "on_smash", "verb_tag": "line_rake",
		"text": "Long tether pulls sweep loose scrap along the cord.",
		"reach_m": 5.0,
	},
	"anchor_spring": {
		"id": "anchor_thump", "part_id": "anchor_spring", "name": "Anchor Thump",
		"hook": "grapple_verb", "trigger": "on_vault", "verb_tag": "vault_slam",
		"text": "Vault release plants an anchor thump at your takeoff point.",
		"radius_m": 4.5, "knock": 9.0,
	},
	"low_rider": {
		"id": "slope_hug", "part_id": "low_rider", "name": "Slope Hug",
		"hook": "trigger_bus", "trigger": "on_land", "verb_tag": "heavy_drop",
		"text": "Low roll weight turns steep landings into +12% impact shock.",
		"bonus": 0.12, "radius_m": 4.0,
	},
	"rivet_seam": {
		"id": "seam_patch", "part_id": "rivet_seam", "name": "Seam Patch",
		"hook": "trigger_bus", "trigger": "on_pickup", "verb_tag": "scrap_mend",
		"text": "Every fiftieth scrap piece pops a 2 HP weld spark.",
		"every": 50, "heal": 2.0,
	},
	"crush_guard": {
		"id": "guard_push", "part_id": "crush_guard", "name": "Guard Push",
		"hook": "trigger_bus", "trigger": "on_damage_taken", "verb_tag": "crush_vent",
		"text": "Blunted hits push nearby machines back 3m.",
		"radius_m": 3.5, "knock": 8.0,
	},
	"magnet_coil": {
		"id": "coil_sting", "part_id": "magnet_coil", "name": "Coil Sting",
		"hook": "grapple_verb", "trigger": "on_pickup", "element": "arc", "verb_tag": "scrap_arc",
		"text": "Fast scrap pulls crackle a tiny static pop on pickup.",
		"chance": 0.12, "damage": 4.0,
	},
	"fast_hands": {
		"id": "quick_rig", "part_id": "fast_hands", "name": "Quick Rig",
		"hook": "trigger_bus", "trigger": "on_pickup", "verb_tag": "rig_haste",
		"text": "Fresh pickups grant a 1.5s roll-speed flick.",
		"bonus": 0.08, "duration_s": 1.5,
	},
	"cell_weapon": {
		"id": "weapon_spark_cell", "part_id": "cell_weapon", "name": "Spark Primer",
		"hook": "element_field", "trigger": "on_hit", "element": "heat", "verb_tag": "slot_heat",
		"text": "First bolt from each cell leaves a brief heat scorch.",
		"radius_m": 2.5, "damage": 5.0,
	},
	"cell_movement": {
		"id": "movement_gust_cell", "part_id": "cell_movement", "name": "Draft Primer",
		"hook": "trigger_bus", "trigger": "on_speed_tier_up", "verb_tag": "slot_gust",
		"text": "Spent movement cells kick a quick tailwind burst.",
		"bonus": 0.1, "duration_s": 1.2,
	},
	"cell_special": {
		"id": "special_arc_cell", "part_id": "cell_special", "name": "Arc Primer",
		"hook": "element_field", "trigger": "on_charge_release", "element": "arc", "verb_tag": "slot_arc",
		"text": "Charged special releases ping the closest machine with arc.",
		"reach_m": 7.0, "damage": 7.0,
	},
	"cell_smash": {
		"id": "smash_frost_cell", "part_id": "cell_smash", "name": "Rime Primer",
		"hook": "element_field", "trigger": "on_smash", "element": "frost", "verb_tag": "slot_frost",
		"text": "Smash cells chill the floor ring around each impact.",
		"radius_m": 4.0, "duration_s": 2.0,
	},
}

const REDUNDANT_PAIR_BONDS := {
	"slag_rivet_weld": {
		"id": "slag_rivet_weld", "pair": ["hot_rivets", "slag_rounds"],
		"name": "Slag Weld", "hook": "element_field", "element": "heat", "trigger": "on_hit",
		"text": "Heavy rivet hits sear a small molten spot under targets.",
	},
	"stutter_feed": {
		"id": "stutter_feed", "pair": ["loose_trigger", "double_feed"],
		"name": "Stutter Feed", "hook": "trigger_bus", "trigger": "on_hit",
		"text": "Every fifth rapid shot kicks 25% extra knock.",
	},
	"bore_lock": {
		"id": "bore_lock", "pair": ["focus_lens", "horizon_optic"],
		"name": "Bore Lock", "hook": "trigger_bus", "trigger": "on_hit",
		"text": "Long sightline hits tag targets with +15% follow-up arc.",
	},
	"hot_trace_bond": {
		"id": "hot_trace_bond", "pair": ["long_barrel", "tracer_round"],
		"name": "Hot Trace Line", "hook": "element_field", "element": "heat", "trigger": "on_hit",
		"text": "Long shots lay a narrow heat seam toward impact.",
	},
	"long_winch": {
		"id": "long_winch", "pair": ["long_spool", "grapple_coil"],
		"name": "Long Winch", "hook": "grapple_verb", "trigger": "on_smash",
		"text": "Extended line yanks targets together harder at midpoint.",
	},
	"vent_snap": {
		"id": "vent_snap", "pair": ["boost_coil", "vent_baffle"],
		"name": "Vent Snap", "hook": "element_field", "element": "arc", "trigger": "on_speed_tier_up",
		"text": "Boost vents snap a static ring as cooldown clears.",
	},
	"double_seam": {
		"id": "double_seam", "pair": ["rivet_plating", "rivet_seam"],
		"name": "Double Seam", "hook": "trigger_bus", "trigger": "on_damage_taken",
		"text": "Layered plates blunt hard hits by +1 flat armor.",
	},
	"lode_pull": {
		"id": "lode_pull", "pair": ["magnet_spool", "magnet_coil"],
		"name": "Lode Pull", "hook": "grapple_verb", "trigger": "on_pickup",
		"text": "Magnetized scrap jolts nearby bots on arrival.",
	},
	"skim_rail": {
		"id": "skim_rail", "pair": ["light_frame", "low_rider"],
		"name": "Skim Rail", "hook": "grapple_verb", "trigger": "on_land",
		"text": "Light low frames convert landing speed into wider slams.",
	},
}

const MAKER_STORIES := {
	"load_dividend": "Stamped by Redjaw clerks to price every debt in cold iron.",
	"hot_rivets": "Pulled warm from Fleet boiler drums before the ink dried.",
	"loose_trigger": "Highdraft gunsmiths file the sear until the bolt sings.",
	"long_barrel": "Bored at Roost Foundry for bridge guards who hate walking.",
	"long_spool": "Braided from dockyard hawser that outlasted three cranes.",
	"tread_plating": "Scored mill scrap laid down by yard runners for wet ramps.",
	"boost_coil": "Wound tight in Spillway bays where vents never stay cool.",
	"dash_vane": "Clipped from a roof cowl that caught too much crosswind.",
	"rivet_plating": "Fleet surplus hull patch stamped twice by the night shift.",
	"magnet_spool": "Pulled off an ore barge winch still humming with brine.",
	"relay_convergence": "Tuned at the tower ring when the yard signals went dark.",
	"grip_tread": "Roost track lugs cut deep for soot-slick concrete turns.",
	"live_line": "Mind Glass copper braid that remembers where a target stood.",
	"vent_baffle": "Spillway louver cut wide so hot air dumps in one breath.",
	"winch_pawl": "Redjaw ratchet tooth milled from cracked crusher jaws.",
	"spring_shims": "Foundry leaf springs stacked by jumpers under night rails.",
	"drop_weight": "Moss yard ballast cast heavy to settle unruly cranes.",
	"slag_rounds": "Poured straight from Fleet slag troughs, rough and loud.",
	"double_feed": "Twin belt chute hammered together for nonstop rail clearers.",
	"focus_lens": "Mind Glass ground thick enough to bend yard floodlights.",
	"cross_split": "Redjaw four-way die forged to clear crowded chutes.",
	"spiral_wave": "Waking coil housing that spins every bolt down a thread.",
	"chain_arc": "Glass-wound jumper built to skip between wet hulls.",
	"frost_vane": "Brine-cooled fin that frosts the concrete behind a jump.",
	"arc_coil": "Moss ground-strap wound from torn substation copper.",
	"pylon_capacitor": "Spillway condenser salvaged off the old lock gate.",
	"runner_overclock": "Highdraft governor pin pulled out and wired straight.",
	"sunforged_core": "Waking furnace slug sealed while the core still glowed.",
	"gatling_heart": "Fleet rotary hub built to burn brass faster than ink.",
	"horizon_optic": "Roost tower glass meant for spotting ferries across fog.",
	"rime_rounds": "Spillway chill shells packed with condenser frost.",
	"galvanic_rounds": "Mind Glass salt-cells wired hot into every casing.",
	"ram_plow": "Fleet icebreaker prow bolted flat across the nose.",
	"spare_cell": "Moss spare bank kept charged under the operator seat.",
	"tempest_core": "Three-coil storm hub never signed off by yard safety.",
	"rime_heart": "Sealed freeze vessel dragged out of Deep Lock Four.",
	"scrap_gravity": "Heavy lode core that turns loose filings into shrapnel.",
	"cap_relay": "Spillway bank cap wired to hold one extra surge.",
	"vault_battery": "Moss jump pack kept dry in oiled canvas.",
	"sprint_cell": "Cut from Moss yard sprinters after shift bell.",
	"cloak_flask": "Chilled soot bottle sealed with Moss copper foil.",
	"quick_spool": "Spillway return spring greased for short bays.",
	"overcharge_coil": "Glass-wrapped spillway choke that dumps spare arc.",
	"reserve_tank": "Twin Spillway flask strapped behind the valve seat.",
	"flywheel": "Balanced by Highdraft riggers on a quiet Sunday.",
	"pin_setter": "Redjaw Alley reset arm bolted onto live steel.",
	"spring_hull": "Spillway dock fender that kicks back twice as hard.",
	"long_lane": "Roost gantry rail polished smooth by freight skids.",
	"gutter_guard": "Highdraft bumper rail bent inward for clean rebounds.",
	"ten_pin": "Redjaw alley rig tuned to sweep a whole row.",
	"ballast_drum": "Fleet barge weight welded shut with dry sand.",
	"strike_pocket": "Redjaw three-count cam built for corner impacts.",
	"re_rack": "Waking floor plate that resets chaos on landing.",
	"fan_spread": "Highdraft scatter choke stamped for hangar sweeps.",
	"ring_wave": "Waking bell housing that rings every hull strike.",
	"helix_drill": "Waking auger bit cut to thread two targets at once.",
	"halo_rig": "Roost perimeter mount bolted on by turret crews.",
	"brass_drum": "Fleet rotary feed pan hammered from boiler plate.",
	"heavy_breech": "Redjaw siege lock too thick for standard racks.",
	"scrap_geyser": "Spillway relief valve tied right into the hopper.",
	"echo_charge": "Mind Glass feedback loop that repeats loud commands.",
	"feedback_loop": "Optic trigger tuned to hold smoke after a takedown.",
	"momentum_thief": "Moss shock ratchet that turns hits into forward roll.",
	"domino_wire": "Redjaw trip cable meant for cascading railyards.",
	"hairline_fracture": "Stress-cracked Redjaw hammer that strikes twice.",
	"barrage_spring": "Redjaw feed spring pulled tight for fast reloads.",
	"slag_pike": "Fleet six-count lance built to fuse a full volley.",
	"warhead_slug": "Fleet bunker round cast fat for close drops.",
	"static_burr": "Mind Glass wire brush spitting spark off every contact.",
	"frost_barb": "Spillway brine barb welded onto standard shot.",
	"overpressure": "Spillway boiler pin set just shy of the red mark.",
	"clean_break": "Redjaw shear bolt that snaps loud on finish.",
	"tracer_round": "Fleet night-shift round packed with glowing filings.",
	"impact_driver": "Redjaw hammer cam powered by every wall bounce.",
	"last_word": "Redjaw emergency pin welded for desperate rolls.",
	"light_frame": "Highdraft hollow rib cut from bridge trusses.",
	"glide_vane": "Roost wing flap stiffened with frosted wire.",
	"grapple_coil": "Waking line drum built to reach across dry docks.",
	"tumbler_bearing": "Highdraft axle race packed with dry graphite.",
	"slipstream": "Highdraft wind scoop honed on test towers.",
	"anchor_spring": "Waking mooring coil that snaps launches upward.",
	"jet_vent": "Roost louver duct wired directly to smoke valves.",
	"low_rider": "Highdraft low-slung skid built for flat corners.",
	"rivet_seam": "Fleet double-lap seam hammered down by hand.",
	"shock_liner": "Spillway copper mat that bites back on contact.",
	"crush_guard": "Fleet barge fender bent into a ribbed collar.",
	"deflect_plate": "Spillway angled shield sloped off old sluice gates.",
	"brace_frame": "Waking cross-strut pinned for hard landings.",
	"scrap_armor": "Fleet bin plate bolted wherever space remained.",
	"rebound_skin": "Waking gum-rubber coat cured over steel mesh.",
	"warden_ward": "Fleet watchman seal hammered after the first breach.",
	"spare_frame": "Fleet emergency chassis kept welded to the keel.",
	"magnet_coil": "Fleet crane winding that pulls bolts out of mud.",
	"cache_key": "Fleet paymaster key clipped to scrap chutes.",
	"beacon_lamp": "Spillway fog lens wired straight to hull power.",
	"fast_hands": "Moss tool roll greased for quick bench swaps.",
	"echo_locator": "Waking sonar ping tuned to buried vault doors.",
	"synergy_lens": "Mind Glass split prism showing how parts answer.",
	"salvage_drone": "Fleet yard skimmer tuned to clean bright floors.",
	"par_chip": "Mind Glass clock crystal etched with shift par.",
	"backwash": "Spillway turbine exhaust routed under the rear skid.",
	"barbed_reel": "Redjaw hook winch strung with jagged wire.",
	"faultline_cap": "Waking hammer head scored to split concrete forward.",
	"second_bell": "Mind Glass chime striker wound for double rings.",
	"long_leash": "Moss yard tow cable clipped for patient pulls.",
	"cell_weapon": "Moss bench cartridge marked hot for sidearms.",
	"cell_movement": "Moss runner cell sealed for quick bursts.",
	"cell_special": "Moss reserve cell built for main discharges.",
	"cell_smash": "Moss breaker cell packed for heavy drops.",
}


static func lenticular_mutation(part_id: String) -> Dictionary:
	if LENTICULAR_MUTATIONS.has(part_id):
		return (LENTICULAR_MUTATIONS[part_id] as Dictionary).duplicate(true)
	var base := micro_mutation(part_id)
	if not base.is_empty():
		return base
	if Panels.MICRO_MUTATIONS.has(part_id):
		var pm := Panels.micro_of(part_id)
		if not pm.has("part_id"):
			pm["part_id"] = part_id
		return pm
	if Attachments.MICRO_MUTATIONS.has(part_id):
		var am := Attachments.micro_of(part_id)
		if not am.has("part_id"):
			am["part_id"] = part_id
		return am
	var relic_key := Relics.relic_of(part_id) if Relics.is_relic(part_id) else part_id
	if Relics.MICRO_MUTATIONS.has(relic_key):
		var rm := Relics.micro_of(relic_key)
		if not rm.has("part_id"):
			rm["part_id"] = part_id
		return rm
	return {}


static func lenticular_ids() -> Array:
	return LENTICULAR_MUTATIONS.keys()


static func active_lenticular_mutations(held: Array) -> Array:
	var out: Array = active_micro_mutations(held)
	var seen := {}
	for entry in out:
		var eid := String((entry as Dictionary).get("part_id", ""))
		if eid != "":
			seen[eid] = true
	for raw_id in held:
		var pid := String(raw_id)
		if pid == "" or seen.has(pid):
			continue
		if LENTICULAR_MUTATIONS.has(pid):
			seen[pid] = true
			out.append((LENTICULAR_MUTATIONS[pid] as Dictionary).duplicate(true))
		elif Panels.MICRO_MUTATIONS.has(pid):
			var pm := Panels.micro_of(pid)
			if not pm.has("part_id"):
				pm["part_id"] = pid
			seen[pid] = true
			out.append(pm)
		elif Attachments.MICRO_MUTATIONS.has(pid):
			var am := Attachments.micro_of(pid)
			if not am.has("part_id"):
				am["part_id"] = pid
			seen[pid] = true
			out.append(am)
		else:
			var relic_key := Relics.relic_of(pid) if Relics.is_relic(pid) else pid
			if Relics.MICRO_MUTATIONS.has(relic_key):
				var rm := Relics.micro_of(relic_key)
				if not rm.has("part_id"):
					rm["part_id"] = pid
				seen[pid] = true
				out.append(rm)
	return out


static func active_pair_bonds(held: Array) -> Array:
	var out: Array = []
	for key in REDUNDANT_PAIR_BONDS:
		var bond: Dictionary = REDUNDANT_PAIR_BONDS[key]
		var pair: Array = bond["pair"]
		if pair.size() == 2 and String(pair[0]) in held and String(pair[1]) in held:
			out.append(bond.duplicate(true))
	return out


static func story_of(id_or_part: String) -> String:
	if MAKER_STORIES.has(id_or_part):
		return String(MAKER_STORIES[id_or_part])
	if Relics.is_relic(id_or_part):
		var rid := Relics.relic_of(id_or_part)
		var rs := Relics.story_of(rid)
		if rs != "":
			return rs
	if Panels.ROWS.has(id_or_part):
		var ps := Panels.story_of(id_or_part)
		if ps != "":
			return ps
	if Attachments.ROWS.has(id_or_part):
		var ats := Attachments.story_of(id_or_part)
		if ats != "":
			return ats
	var r := row(id_or_part)
	var m := String(r.get("maker", ""))
	if m != "":
		return "Yard-stamped %s work built to outlast the shift." % m.replace("_", " ").capitalize()
	return ""


static func apply_lenticular_bus(bus, held: Array, element_field = null, run = null, kind: int = Triggers.Kind.ON_HIT, at := Vector3.ZERO, rng: RandomNumberGenerator = null, shared_ctx := {}) -> int:
	if bus == null:
		return 0
	var trigger_name := Triggers.name_of(kind)
	var hooked := 0
	var active := active_lenticular_mutations(held)
	var bonds := active_pair_bonds(held)
	for m in active:
		if String(m.get("trigger", "")) != trigger_name:
			continue
		var c_ctx := {"lenticular_spec": m, "out": shared_ctx}
		var c := Triggers.Commitment.new(kind, "lenticular", 1.0, at, null, float(m.get("damage", 0.0)), 0, String(m.get("part_id", "")), c_ctx)
		if bus.post(c):
			hooked += 1
	for bond in bonds:
		if String(bond.get("trigger", "")) != trigger_name:
			continue
		var bid := String(bond.get("id", ""))
		var b_ctx := {"pair_bond_spec": bond, "out": shared_ctx}
		var bc := Triggers.Commitment.new(kind, "lenticular_bond", 1.0, at, null, 0.0, 0, bid, b_ctx)
		if bus.post(bc):
			hooked += 1
	var local_rng := rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.seed = 1
	bus.run(func(c: Triggers.Commitment, _draw: float) -> void:
		resolve_lenticular_commitment(c, element_field, run)
	, local_rng)
	return hooked


static func resolve_lenticular_spec(spec: Dictionary, c: Triggers.Commitment, out: Dictionary, element_field = null, run = null) -> void:
	var tags: Array
	if out.has("lenticular_tags"):
		tags = out["lenticular_tags"]
	else:
		tags = []
		out["lenticular_tags"] = tags
	var mid := String(spec.get("id", ""))
	if mid != "" and not tags.has(mid):
		tags.append(mid)
	if String(spec.get("verb_tag", "")) == "curse_synergy" and run != null and run.has_method("curse_damage_bonus"):
		out["curse_bonus"] = float(run.curse_damage_bonus())
	if element_field != null:
		var elem := String(spec.get("element", ""))
		if elem == "frost":
			var ef := element_field as ElementField
			if ef != null:
				ef.frost_patch(c.at, float(spec.get("radius_m", 2.0)), "lenticular")
				out["element_applied"] = elem
			elif element_field.has_method("frost_patch"):
				element_field.frost_patch(c.at, float(spec.get("radius_m", 2.0)), "lenticular")
				out["element_applied"] = elem
		elif elem != "":
			var ef := element_field as ElementField
			if ef != null:
				ef.apply(elem, c.at, "lenticular")
				out["element_applied"] = elem
			elif element_field.has_method("apply"):
				element_field.apply(elem, c.at, "lenticular")
				out["element_applied"] = elem


static func resolve_pair_bond_spec(bspec: Dictionary, c: Triggers.Commitment, out: Dictionary, element_field = null) -> void:
	var btags: Array = out.get("pair_bonds", [])
	var bid := String(bspec.get("id", ""))
	if bid != "" and not btags.has(bid):
		btags.append(bid)
		out["pair_bonds"] = btags
	elif not out.has("pair_bonds"):
		out["pair_bonds"] = btags
	if element_field != null:
		var belem := String(bspec.get("element", ""))
		if belem == "frost":
			var ef := element_field as ElementField
			if ef != null:
				ef.frost_patch(c.at, 2.5, "lenticular_bond")
				out["element_applied"] = belem
			elif element_field.has_method("frost_patch"):
				element_field.frost_patch(c.at, 2.5, "lenticular_bond")
				out["element_applied"] = belem
		elif belem != "":
			var ef := element_field as ElementField
			if ef != null:
				ef.apply(belem, c.at, "lenticular_bond")
				out["element_applied"] = belem
			elif element_field.has_method("apply"):
				element_field.apply(belem, c.at, "lenticular_bond")
				out["element_applied"] = belem


static func resolve_lenticular_commitment(c: Triggers.Commitment, element_field = null, run = null) -> Dictionary:
	if c == null:
		return {}
	var out: Dictionary = c.context.get("out", c.context) as Dictionary
	if c.context.has("lenticular_spec"):
		resolve_lenticular_spec(c.context["lenticular_spec"], c, out, element_field, run)
	if c.context.has("pair_bond_spec"):
		resolve_pair_bond_spec(c.context["pair_bond_spec"], c, out, element_field)
	return out


const GRAPPLE_MUTATION_PREFIX := "grapple_mut:"
const GRAPPLE_SWAP_SLOTS := ["head", "line", "drive"]
const GRAPPLE_MUT_MODEL_DIR := "res://assets/models/grapple_muts/"

const GRAPPLE_MUTATIONS := {
	"hot_wire": {
		"id": "hot_wire",
		"part_id": "grapple_mut:hot_wire",
		"name": "Hot-Wire Arc Cutter",
		"family": "heat",
		"tags": ["heat"],
		"swaps": "line",
		"maker": "spillway_works",
		"maker_pieces": 3,
		"asset_id": "grapple_mut_hot_wire_line",
		"glb_path": GRAPPLE_MUT_MODEL_DIR + "grapple_mut_hot_wire_line.glb",
		"color": Palette.AMBER,
		"uses_amber_glow": true,
		"actuator_bones": [],
		"text": "Taut amber line slices enemies, boom floats, and Tier 1-2 props.",
		"line_width_m": 1.6,
		"damage_base": 24.0,
		"max_destructible_tier": 2,
		"float_reach_m": 2.2,
		"hit_cooldown_s": 0.35,
	},
	"det_cord": {
		"id": "det_cord",
		"part_id": "grapple_mut:det_cord",
		"name": "Det-Cord Line",
		"family": "burst",
		"tags": ["split"],
		"swaps": "line",
		"maker": "redjaw",
		"maker_pieces": 3,
		"asset_id": "grapple_mut_det_cord_line",
		"glb_path": GRAPPLE_MUT_MODEL_DIR + "grapple_mut_det_cord_line.glb",
		"color": Palette.COPPER,
		"uses_amber_glow": false,
		"actuator_bones": [],
		"text": "Release detonates sequenced shaped charges down the tether path.",
		"spacing_m": 3.5,
		"max_nodes": 6,
		"step_delay_s": 0.06,
		"blast_radius_m": 4.2,
		"damage_base": 22.0,
		"knock": 9.0,
		"tier_bonus": 1,
	},
	"dragnet_siphon": {
		"id": "dragnet_siphon",
		"part_id": "grapple_mut:dragnet_siphon",
		"name": "Dragnet Siphon",
		"family": "salvage",
		"tags": ["mass"],
		"swaps": "head",
		"maker": "moss",
		"maker_pieces": 2,
		"asset_id": "grapple_mut_dragnet_siphon_head",
		"glb_path": GRAPPLE_MUT_MODEL_DIR + "grapple_mut_dragnet_siphon_head.glb",
		"color": Palette.STEEL,
		"uses_amber_glow": false,
		"actuator_bones": ["mouth"],
		"text": "Tether span vacuums scrap, cogs, and pocket consumables within 5 m.",
		"vacuum_radius_m": 5.0,
		"pull_speed": 26.0,
	},
	"sonic_snap_sling": {
		"id": "sonic_snap_sling",
		"part_id": "grapple_mut:sonic_snap_sling",
		"name": "Sonic Snap-Sling",
		"family": "speed",
		"tags": ["speed"],
		"swaps": "drive",
		"maker": "highdraft_roosts",
		"maker_pieces": 3,
		"asset_id": "grapple_mut_sonic_snap_sling_drive",
		"glb_path": GRAPPLE_MUT_MODEL_DIR + "grapple_mut_sonic_snap_sling_drive.glb",
		"color": Palette.COPPER,
		"uses_amber_glow": false,
		"actuator_bones": ["pawl"],
		"text": "Pendulum apex release grants +12 m/s Blazing burst and Air-Jump.",
		"burst_speed": 12.0,
		"apex_vy_tol": 6.5,
		"min_drop_m": 0.5,
		"min_swing_s": 0.05,
	},
	"live_bus": {
		"id": "live_bus",
		"part_id": "grapple_mut:live_bus",
		"name": "Live-Bus Conductor",
		"family": "arc",
		"tags": ["arc", "chain"],
		"swaps": "head",
		"maker": "mind_glass",
		"maker_pieces": 3,
		"asset_id": "grapple_mut_live_bus_head",
		"glb_path": GRAPPLE_MUT_MODEL_DIR + "grapple_mut_live_bus_head.glb",
		"color": Palette.AMBER,
		"uses_amber_glow": true,
		"actuator_bones": ["jaw.0", "jaw.1"],
		"text": "Latching powered world props charges next strike with amber bus current.",
		"bonus_mult": 1.65,
		"bonus_flat": 24.0,
		"charge_duration_s": 8.0,
		"arc_radius_m": 8.0,
	},
	"tether_slam": {
		"id": "tether_slam",
		"part_id": "grapple_mut:tether_slam",
		"name": "Tether-Slam Clutch",
		"family": "pull",
		"tags": ["kinetic"],
		"swaps": "drive",
		"maker": "waking",
		"maker_pieces": 3,
		"asset_id": "grapple_mut_tether_slam_drive",
		"glb_path": GRAPPLE_MUT_MODEL_DIR + "grapple_mut_tether_slam_drive.glb",
		"color": Palette.COPPER,
		"uses_amber_glow": false,
		"actuator_bones": [],
		"text": "Smash while tethered yanks both ends to mid-point for 2x crush.",
		"crush_mult": 2.0,
		"slam_radius_m": 8.0,
		"damage_base": 32.0,
		"knock": 16.0,
		"yank_speed": 24.0,
		"armed_window_s": 1.2,
	},
	"wrecking_flail": {
		"id": "wrecking_flail",
		"part_id": "grapple_mut:wrecking_flail",
		"name": "Wrecking Flail",
		"family": "mass",
		"tags": ["mass"],
		"swaps": "head",
		"maker": "fleet_surplus",
		"maker_pieces": 3,
		"asset_id": "grapple_mut_wrecking_flail_head",
		"glb_path": GRAPPLE_MUT_MODEL_DIR + "grapple_mut_wrecking_flail_head.glb",
		"color": Palette.STEEL,
		"uses_amber_glow": false,
		"actuator_bones": ["flail"],
		"text": "Taut swing through Heft props or armor adds +1 effective Heft tier.",
		"heft_bonus": 1,
		"armor_shred_bonus": 25.0,
		"swing_reach_m": 3.2,
		"min_speed": 8.0,
	},
}


static func grapple_mutation_ids() -> Array:
	return GRAPPLE_MUTATIONS.keys()


static func is_grapple_mutation_part(part_id: String) -> bool:
	return part_id.begins_with(GRAPPLE_MUTATION_PREFIX) and GRAPPLE_MUTATIONS.has(part_id.substr(GRAPPLE_MUTATION_PREFIX.length()))


static func grapple_mutation_id_of(part_id: String) -> String:
	if GRAPPLE_MUTATIONS.has(part_id):
		return part_id
	if part_id.begins_with(GRAPPLE_MUTATION_PREFIX):
		var stripped := part_id.substr(GRAPPLE_MUTATION_PREFIX.length())
		return stripped if GRAPPLE_MUTATIONS.has(stripped) else ""
	var from_item := Items.grapple_mutation_of(part_id)
	return from_item if GRAPPLE_MUTATIONS.has(from_item) else ""


static func grapple_mutation(id_or_part: String) -> Dictionary:
	var mid := grapple_mutation_id_of(id_or_part)
	if mid == "":
		return {}
	return (GRAPPLE_MUTATIONS[mid] as Dictionary).duplicate(true)


static func active_grapple_mutations(held: Array, maker_muts: Array = []) -> Dictionary:
	var by_slot := {}
	var makers_to_check := maker_muts
	if makers_to_check.is_empty() and not held.is_empty():
		var counted := maker_counts(held)
		makers_to_check = []
		for mid in GRAPPLE_MUTATIONS:
			var row: Dictionary = GRAPPLE_MUTATIONS[mid]
			var maker := String(row.get("maker", ""))
			var need := int(row.get("maker_pieces", 3))
			if maker != "" and int(counted.get(maker, 0)) >= need:
				makers_to_check.append(mid)
	for mid in makers_to_check:
		if GRAPPLE_MUTATIONS.has(mid):
			var row: Dictionary = GRAPPLE_MUTATIONS[mid]
			by_slot[String(row["swaps"])] = row.duplicate(true)
	for raw_id in held:
		var mid := grapple_mutation_id_of(String(raw_id))
		if mid != "":
			var row: Dictionary = GRAPPLE_MUTATIONS[mid]
			by_slot[String(row["swaps"])] = row.duplicate(true)
	return by_slot


static func has_grapple_mutation(held: Array, mut_id: String, maker_muts: Array = []) -> bool:
	var mid := grapple_mutation_id_of(mut_id)
	if mid == "":
		return false
	var active := active_grapple_mutations(held, maker_muts)
	for slot in active:
		if String(active[slot]["id"]) == mid:
			return true
	return false


static func grapple_mutation_problems() -> Array:
	var found: Array = []
	var allowed := [Palette.AMBER, Palette.COPPER, Palette.STEEL, Palette.SAND, Palette.VERDIGRIS]
	for mid in GRAPPLE_MUTATIONS:
		var row: Dictionary = GRAPPLE_MUTATIONS[mid]
		if String(row.get("id", "")) != mid:
			found.append("%s id mismatch" % mid)
		if not String(row.get("swaps", "")) in GRAPPLE_SWAP_SLOTS:
			found.append("%s swaps invalid slot %s" % [mid, row.get("swaps", "")])
		if String(row.get("glb_path", "")).strip_edges().is_empty():
			found.append("%s missing glb_path" % mid)
		var col: Color = row.get("color", Color.BLACK)
		var ok := false
		for a: Color in allowed:
			if col.is_equal_approx(a):
				ok = true
				break
		if not ok:
			found.append("%s uses disallowed colour" % mid)
		if mid in ["hot_wire", "live_bus"] and not col.is_equal_approx(Palette.AMBER):
			found.append("%s must use Palette.AMBER" % mid)
	return found

const PATTERN_PARTS := ["spiral_wave", "cross_split", "chain_arc"]
const PATTERN_GUARANTEE_STAGE := 2
const RUNG_FLOOR := 1

const GENERATED_SHARE := 0.25

const KITS := {
	"pylon_engineer": {"skill": ["arc", "anchor"], "defence": ["arc", "anchor", "kinetic"]},
	"runner_gunner": {"skill": ["speed"], "movement": ["speed"]},
	"demolitions_caster": {"weapon": ["arc", "chain", "frost", "spiral"], "movement": []},
	"tarn": {"weapon": ["kinetic"], "defence": ["kinetic", "anchor"]},
	"tally": {"weapon": ["split"], "defence": ["speed", "mass"]},
	"remembered_cannon": {"weapon": ["mass"], "skill": ["mass", "kinetic", "speed"]},
}
const KIT_SHARE := 0.7
const REST_OF_NEUTRAL := 0.15
const KIT_PART_CAP := 0.25
const MOVEMENT_SHARE := 0.12
const CLASS_MOVEMENT_SHARE := 0.06
const NEUTRAL_SHELF := ["hot_rivets", "loose_trigger", "long_barrel", "rivet_plating", "rivet_seam", "magnet_spool", "fast_hands"]
const NEUTRAL_LEAN := 4.0
const NEUTRAL_WEAPON_EASE := 0.1
const NEUTRAL_REPEAT_CAP := 2

const BURDEN_HP := 4.0
const BURDEN_SCRAP_LOSS := 0.05
const BURDEN_MAGNET_LOSS := 0.10
const HOTWIRED := {
	"riveted_shell": {"name": "Riveted Shell", "tags": ["mass"], "maker": "fleet_surplus", "needs_armor": true, "recycle_commons": 2,
		"label": "{armor} armour. Air steering \u2212{steer}%.",
		"upside": {"icon": "cat_defense", "words": "{armor_x}x armour"},
		"downside": {"icon": "cat_mobility", "words": "Air steering \u2212{steer}%"}},
	"spark_tread": {"name": "Spark Tread", "tags": ["kinetic", "arc"], "maker": "spillway_works", "needs_armor": true, "recycle_commons": 3,
		"label": "Big signature hits. {wear} rolling wear.",
		"upside": {"icon": "cat_damage", "words": "+{bonus}% signature hit"},
		"downside": {"icon": "cat_defense", "words": "{wear_x}x rolling wear"}},
	"cracked_plating": {"name": "Cracked Hull", "tags": ["mass"], "burden": true, "recycle_commons": 1,
		"label": "Costs {hp} max health.",
		"downside": {"icon": "cat_defense", "words": "−{hp} max health"},
		"part": {"verb": "Costs max health", "family": "stat", "max_hp_bonus": -BURDEN_HP}},
	"thin_pickings": {"name": "Thin Pickings", "tags": ["anchor"], "burden": true, "recycle_commons": 1,
		"label": "Costs {scrap}% scrap per kill.",
		"downside": {"icon": "cat_utility", "words": "−{scrap}% kill scrap"},
		"part": {"verb": "Costs kill scrap", "family": "stat", "kill_scrap": 1.0 - BURDEN_SCRAP_LOSS}},
	"slack_coil": {"name": "Slack Coil", "tags": ["arc"], "burden": true, "recycle_commons": 1,
		"label": "Costs {magnet}% magnet reach.",
		"downside": {"icon": "cat_utility", "words": "−{magnet}% magnet reach"},
		"part": {"verb": "Costs magnet reach", "family": "stat", "magnet": 1.0 - BURDEN_MAGNET_LOSS}},
}
const RECYCLE_COMMON := 10

const EVOLVED := {
	"breaker_drive": {"name": "Breaker Drive", "verb": "Hit 35% harder, +8 punch", "text": "+8 punch, +35% weapon damage. From Wrecking Ball.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["kinetic", "speed"], "punch": 8.0,
		"mods": {"weapon_damage": 1.35}},
	"bladestorm_rotor": {"name": "Bladestorm Rotor", "verb": "Spiral level up, fire faster", "text": "Spiral level +1, +20% fire rate. From Pinwheel.",
		"rarity": "evolved", "tier": 3, "family": "pattern", "tags": ["spiral", "speed"], "patterns": {"spiral_wave": 1},
		"mods": {"weapon_rate": 1.2}},
	"storm_mast": {"name": "Storm Mast", "verb": "Fire 20% faster, +6 punch", "text": "+6 punch, +20% fire rate. From Tesla Pylon.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["anchor", "arc"], "punch": 6.0,
		"mods": {"weapon_rate": 1.2}},
	"grounding_spike": {"name": "Grounding Spike", "verb": "Hit 25% harder, +8 punch", "text": "+8 punch, +25% weapon damage. From Lightning Rod.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["arc", "mass"], "punch": 8.0,
		"mods": {"weapon_damage": 1.25}},
	"grapeshot_press": {"name": "Grapeshot Press", "verb": "Splits fly tight and knock back", "text": "Tight splits knock machines back. From Shrapnel Bloom.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["split", "kinetic"], "bits": []},
	"hoar_barrel": {"name": "Hoar Barrel", "verb": "Piercing shots frost and burst ice", "text": "Pierce frosts machines, bursts ice. From Shatter Crew.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["frost", "kinetic"], "bits": []},
	"fault_hammer": {"name": "Fault Hammer", "verb": "Slams ring a delayed aftershock", "text": "Half-damage aftershock shatters ice. From Thermal Shock.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["mass", "frost"], "bits": []},
}
const VERB_EVOLVED := ["grapeshot_press", "hoar_barrel", "fault_hammer"]

const EXPANSION_PARTS := {
	"boomerang_spool": {
		"maker": "moss", "touches": "fire", "base": "weapon", "name": "Boomerang Spool",
		"verb": "Shots pause and whip back once", "text": "Bolts pause 0.15s and return once",
		"rarity": "rare", "tier": 3, "tags": ["anchor", "split"], "bits": [],
		"stack": "linear", "cap": 5,
		"effect": {"do": "boomerang_return", "pause_s": 0.15, "damage_per_stack": 0.20, "width_per_stack": 0.25,
			"max_damage_mult": 2.0, "max_width_mult": 2.25},
	},
	"orbital_flywheel": {
		"maker": "waking", "touches": "roll", "base": "pattern", "name": "Orbital Flywheel",
		"verb": "Spin scrap satellites around you", "text": "Spawns 1 to 5 speed-scaled satellites",
		"rarity": "rare", "tier": 3, "tags": ["spiral", "mass"], "bits": [],
		"stack": "capped", "cap": 5,
		"effect": {"do": "orbital_satellites", "count": 1, "max_count": 5, "damage": 14.0, "base_radius": 3.0},
	},
	"prism_splitter": {
		"maker": "mind_glass", "touches": "fire", "base": "weapon", "name": "Prism Splitter",
		"verb": "Plated hits refract copper rays", "text": "Plated hits refract 3 to 5 rays",
		"rarity": "rare", "tier": 3, "tags": ["arc", "split"], "bits": [],
		"stack": "linear", "cap": 3,
		"effect": {"do": "prism_refract", "base_rays": 2, "per_stack": 1, "max_rays": 5,
			"reach": 10.0, "damage_share": 0.55},
	},
	"debt_collector": {
		"maker": "fleet_surplus", "touches": "roll", "base": "utility", "name": "Debt Collector",
		"verb": "Cog pickups fire brass coin shots", "text": "Cogs fire a coin shot, 0.35s gap",
		"rarity": "uncommon", "tier": 2, "tags": ["mass", "kinetic"], "bits": [],
		"stack": "hyperbolic", "cap": 0.75,
		"effect": {"do": "coin_shot", "cooldown_s": 0.35, "damage": 16.0, "scale_per": 0.35, "reach": 22.0},
	},
	"slag_furnace": {
		"maker": "redjaw", "touches": "fire", "base": "weapon", "name": "Slag Furnace",
		"verb": "Every fifth kill drops molten slag", "text": "5th kill drops 4s slag heat zone",
		"rarity": "rare", "tier": 3, "tags": ["kinetic", "mass"], "bits": ["heat"],
		"stack": "hyperbolic", "cap": 0.75,
		"effect": {"do": "slag_zone", "every_kills": 5, "duration_s": 4.0, "base_radius": 3.2,
			"radius_per": 0.45, "max_radius": 6.5, "dps": 18.0},
	},
	"patch_tether": {
		"maker": "moss", "touches": "roll", "base": "utility", "name": "Patch Tether",
		"verb": "Held pocket tool boosts hit damage", "text": "Holding a pocket tool adds +18% hit",
		"rarity": "uncommon", "tier": 2, "tags": ["anchor", "speed"], "bits": [],
		"stack": "hyperbolic", "cap": 0.65,
		"effect": {"do": "pocket_aura", "per": 0.22, "cap_bonus": 0.65},
	},
	"basalt_ram": {
		"maker": "waking", "touches": "haul", "base": "weapon", "name": "Basalt Ram",
		"verb": "Carving or breaking fires seismic cone", "text": "Wall-carves and breaches fire seismic cone",
		"rarity": "rare", "tier": 3, "world": 2, "tags": ["mass", "kinetic"], "bits": [],
		"stack": "linear", "cap": 4,
		"effect": {"do": "seismic_cone", "length": 11.0, "half_angle_deg": 24.0, "damage": 24.0,
			"per_stack": 0.25, "max_mult": 2.0, "cooldown_s": 0.75},
	},
	"storm_capacitor": {
		"maker": "highdraft_roosts", "touches": "jump", "base": "weapon", "name": "Storm Capacitor",
		"verb": "Air hits charge landing arc blast", "text": "Air hits bank static, release on land",
		"rarity": "rare", "tier": 3, "world": 3, "tags": ["arc", "speed"], "bits": [],
		"stack": "hyperbolic", "cap": 0.75,
		"effect": {"do": "air_static", "per_hit": 10.0, "max_charges": 8, "per_stack": 0.35, "radius": 8.5},
	},
}

const EVOLVED_W50 := {
	"gyro_foundry": {"name": "Gyro Foundry", "verb": "Satellites ring seismic shocks on hit", "text": "Orbital hits ring seismic shocks. From Storm Front.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["spiral", "mass"], "bits": []},
	"arc_prism": {"name": "Arc Prism", "verb": "Prism rays fire unplated and arc", "text": "Prism rays chain arc once. From Live Wire.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["arc", "split"], "bits": []},
	"whiplash_spool": {"name": "Whiplash Spool", "verb": "Returning bolts pull light machines inward", "text": "Boomerang return drags light machines. From Lightning Rod.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["anchor", "split"], "bits": []},
}
const VERB_EVOLVED_W50 := ["gyro_foundry", "arc_prism", "whiplash_spool"]

const EVOLVED_W52 := {
	"furnace_core": {"name": "Furnace Core", "verb": "Hot hits vent slag and shatter", "text": "Redline blasts shatter slagged machines. From Slag Vent.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["kinetic", "mass"], "bits": []},
	"command_grid": {"name": "Command Grid", "verb": "Overclocked units link high-voltage arc tethers", "text": "All deployed units fire paired arc tethers. From Pack Relay.",
		"rarity": "evolved", "tier": 3, "family": "weapon", "tags": ["anchor", "arc"], "bits": []},
}
const VERB_EVOLVED_W52 := ["furnace_core", "command_grid"]

static var _defs := {}
static var _run_ref: WeakRef


static func bind_run(run) -> void:
	var held = _run_ref.get_ref() if _run_ref != null else null
	if held != null and held != run and held.get("events") != null and (run == null or run.get("events") == null):
		return
	_run_ref = weakref(run)


static func active_tier() -> int:
	var run = _run_ref.get_ref() if _run_ref != null else null
	return run.selected_run_tier() if run != null else 0


static func _pick_rarity(rng: RandomNumberGenerator, allowed: Array) -> String:
	return _pick_rarity_scaled(rng, allowed, 1.0)


static func _pick_rarity_scaled(rng: RandomNumberGenerator, allowed: Array, rare_mult := 1.0) -> String:
	var tier_mult: float = float(RunTier.row(active_tier()).rare_weight) if active_tier() != 0 else 1.0
	var combined_rare := tier_mult * rare_mult
	if is_equal_approx(combined_rare, 1.0):
		return ItemGen.pick_rarity(rng, allowed)
	var total := 0.0
	var weights := {}
	for rarity in allowed:
		weights[rarity] = ItemGen.weight_of(rarity) * (combined_rare if rarity == "rare" else 1.0)
		total += weights[rarity]
	var x := rng.randf() * total
	for rarity in allowed:
		x -= weights[rarity]
		if x < 0.0:
			return rarity
	return allowed[-1]

static var _rows := {}
static var _all_rows := {}
static var seams := {}
static var opened_items := {}


static func reset_for_tests() -> void:
	maker_nudge_on = true
	archetype_nudge_on = true
	answer_nudge_on = true
	_run_ref = null
	_defs.clear()
	_rows.clear()
	_all_rows.clear()
	_maker_of.clear()
	_answering_by_class.clear()
	seams = {}
	opened_items = {}
	EnvTags.reset()
	PartResource.reset()
	JuryRigSynergies.reset()


static func graduated_catalogue() -> Array[Resource]:
	return JuryRigSynergies.all_catalogue()


static func graduated_part(part_id: StringName) -> Resource:
	return JuryRigSynergies.load_part(part_id)


static func rows() -> Dictionary:
	if _rows.is_empty():
		for key in CATALOGUE:
			_rows[key] = _settled(CATALOGUE[key])
		for key in Items.TABLE:
			_rows[key] = _settled(ItemGen.finish(key, Items.TABLE[key]))
		for key in Items.CELLS:
			_rows[key] = _settled(ItemGen.finish(key, Items.CELLS[key]))
	return _rows


static func all_rows() -> Dictionary:
	if _all_rows.is_empty():
		for key in rows():
			_all_rows[key] = rows()[key]
		for key in EXPANSION_PARTS:
			_all_rows[key] = _settled(ItemGen.finish(key, EXPANSION_PARTS[key]))
	return _all_rows


static func expansion_ids() -> Array:
	return EXPANSION_PARTS.keys()


static func all_evolved() -> Dictionary:
	var out := EVOLVED.duplicate(true)
	for key in EVOLVED_W50:
		out[key] = EVOLVED_W50[key]
	for key in EVOLVED_W52:
		out[key] = EVOLVED_W52[key]
	return out


static func all_verb_evolved() -> Array:
	return VERB_EVOLVED + VERB_EVOLVED_W50 + VERB_EVOLVED_W52


static func _settled(spec: Dictionary) -> Dictionary:
	var out := spec.duplicate(true)
	var rarity := ItemGen.resolve_rarity(String(spec.get("rarity", "common")))
	out["rarity"] = rarity if rarity != "" else "common"
	if out["rarity"] != "common" and PartDef.from_row("_", out).percentage_only():
		out["rarity"] = "common"
	return out


static func rarity_of(part_id: String) -> String:
	return String(row(part_id).get("rarity", "common"))


static func row(part_id: String, tier := -1) -> Dictionary:
	var base := _base_row(part_id)
	return RunTier.effective_part(part_id, base, active_tier() if tier < 0 else tier)


static func _base_row(part_id: String) -> Dictionary:
	var authored: Dictionary = all_rows().get(part_id, {})
	if not authored.is_empty():
		return authored
	if EVOLVED.has(part_id):
		var evolved := _settled(EVOLVED[part_id])
		if part_id in VERB_EVOLVED:
			evolved["rarity"] = String(EVOLVED[part_id]["rarity"])
		return evolved
	if EVOLVED_W50.has(part_id):
		var evolved_w50 := _settled(EVOLVED_W50[part_id])
		if part_id in VERB_EVOLVED_W50:
			evolved_w50["rarity"] = String(EVOLVED_W50[part_id]["rarity"])
		return evolved_w50
	if EVOLVED_W52.has(part_id):
		var evolved_w52 := _settled(EVOLVED_W52[part_id])
		if part_id in VERB_EVOLVED_W52:
			evolved_w52["rarity"] = String(EVOLVED_W52[part_id]["rarity"])
		return evolved_w52
	if is_burden(part_id):
		return _settled(_burden_spec(part_id))
	if Relics.is_relic(part_id):
		return Relics.part_row(part_id)
	if HOTWIRED.has(part_id):
		return _hotwired_spec(part_id)
	if is_grapple_mutation_part(part_id):
		return _grapple_mut_spec(part_id)
	var generated := ItemGen.generated_row(part_id)
	return _settled(generated) if not generated.is_empty() else generated


static func level_problems(part_id: String, r: Dictionary) -> Array:
	var levels: Array = r.get("levels", [])
	if levels.is_empty():
		return []
	var out: Array = []
	if levels.size() != PartDef.MAX_LEVEL:
		out.append("%s has %d levels, not %d" % [part_id, levels.size(), PartDef.MAX_LEVEL])
	if r.get("stack", "linear") != "capped" or int(r.get("cap", 0)) != PartDef.MAX_LEVEL:
		out.append("%s levels need a capped stack of %d" % [part_id, PartDef.MAX_LEVEL])
	var mods: Dictionary = r.get("mods", {})
	for i in levels.size():
		var lv: Dictionary = levels[i]
		for key in lv:
			if not key in PartDef.LEVEL_KEYS or not r.has(key):
				out.append("%s level %d sets %s, which the row does not" % [part_id, i + 1, key])
		for knob in lv.get("mods", {}):
			if not mods.has(knob):
				out.append("%s level %d moves %s, which the row does not" % [part_id, i + 1, knob])
		if i == 0:
			for key in lv:
				if lv[key] != r.get(key):
					out.append("%s level 1 %s is %s, the row says %s" % [part_id, key, lv[key], r.get(key)])
			continue
		var prev: Dictionary = levels[i - 1]
		for key in ["punch", "max_hp_bonus", "magnet"]:
			if lv.has(key) and float(lv[key]) < float(prev.get(key, r.get(key, lv[key]))):
				out.append("%s level %d %s falls" % [part_id, i + 1, key])
		for knob in lv.get("mods", {}):
			if float(lv["mods"][knob]) < float(prev.get("mods", mods).get(knob, 1.0)):
				out.append("%s level %d %s falls" % [part_id, i + 1, knob])
	return out


static func offer_def(part_id: String, held: Array) -> Resource:
	return def_at(part_id, next_level(part_id, held))


static func offer_headline(part_id: String, held: Array) -> String:
	return headline(part_id, next_level(part_id, held))


static func next_level(part_id: String, held: Array) -> int:
	return mini(level_of(part_id, held) + 1, PartDef.MAX_LEVEL)


static func level_of(part_id: String, held: Array) -> int:
	var d: Resource = def(part_id)
	if d == null or d.levels.is_empty():
		return 0
	return mini(held.count(part_id), PartDef.MAX_LEVEL)


static func maxed(part_id: String, held: Array) -> bool:
	return level_of(part_id, held) >= PartDef.MAX_LEVEL


static func stacked_out(part_id: String, held: Array) -> bool:
	if maxed(part_id, held):
		return true
	var d: Resource = def(part_id)
	if d == null or not d.levels.is_empty() or not d.stack_rule in ["linear", "capped"] or d.stack_cap < 1.0:
		return false
	return held.count(part_id) >= int(d.stack_cap)


static func _swap_stacked_out(rng: RandomNumberGenerator, class_id: String, held: Array, picks: Array, pool: Array,
		offered: Dictionary) -> Array:
	var out: Array = []
	var left: Array = _uncapped(class_id, pool, offered).filter(func(key): return not stacked_out(key, held) and not key in picks)
	for key in picks:
		if not stacked_out(key, held):
			out.append(key)
			continue
		var hard: bool = def(key).hits_harder()
		var shelf: bool = key in NEUTRAL_SHELF
		var kept: Array = left.filter(func(k): return (not hard or def(k).hits_harder()) and (not shelf or k in NEUTRAL_SHELF))
		if kept.is_empty():
			kept = left
		var bucket := bucket_of(key)
		var kit := in_kit(class_id, key)
		var same: Array = kept.filter(func(k): return bucket_of(k) == bucket and in_kit(class_id, k) == kit)
		if same.is_empty():
			same = kept.filter(func(k): return bucket_of(k) == bucket)
		if same.is_empty():
			same = kept
		if same.is_empty():
			continue
		var swap: String = same[rng.randi_range(0, same.size() - 1)]
		out.append(swap)
		left.erase(swap)
	return out


static func def_at(part_id: String, level: int) -> Resource:
	var base: Resource = def(part_id)
	if base == null or base.levels.is_empty():
		return base
	level = clampi(level, 1, base.levels.size())
	var key := "%d@%s:%s" % [active_tier(), level, part_id]
	if not _defs.has(key):
		var r := row(part_id).duplicate(true)
		r.merge(base.levels[level - 1], true)
		var d: Resource = PartDef.from_row(part_id, r)
		d.level = level
		_defs[key] = d
	return _defs[key]


static func def(part_id: String) -> Resource:
	var tier := active_tier()
	var key := "1:" + part_id if tier != RunTier.BASE and RunTier.ENHANCED.has(part_id) else part_id
	if not _defs.has(key):
		var r := row(part_id, tier)
		if r.is_empty():
			return null
		_defs[key] = PartDef.from_row(part_id, r)
	return _defs[key]


static func has(part_id: String) -> bool:
	return all_rows().has(part_id) or EVOLVED.has(part_id) or EVOLVED_W50.has(part_id) or EVOLVED_W52.has(part_id) or HOTWIRED.has(part_id) or Relics.is_relic(part_id) \
		or is_grapple_mutation_part(part_id) \
		or (ItemGen.is_generated(part_id) and not ItemGen.parse(part_id).is_empty())


static func ids() -> Array:
	return rows().keys()


static func hotwired(part_id: String) -> Dictionary:
	return HOTWIRED.get(part_id, {})


static func hotwire_offer(armor_mode: bool, held: Array = [], world := 1) -> Array:
	var held_count := held.filter(func(key): return HOTWIRED.has(key) and not is_burden(key)).size()
	if held_count >= hotwire_cap(world):
		return []
	var out: Array = []
	for key in HOTWIRED:
		if is_burden(key) or key in held:
			continue
		if HOTWIRED[key].get("needs_armor", false) and not armor_mode:
			continue
		out.append(key)
	return out


static func hotwire_cap(world: int) -> int:
	return Worlds.hotwire_cap(world)


static func is_burden(part_id: String) -> bool:
	return bool(HOTWIRED.get(part_id, {}).get("burden", false))


static func burdens() -> Array:
	return HOTWIRED.keys().filter(func(key): return is_burden(key))


static func burden_cost(part_id: String) -> Dictionary:
	if not is_burden(part_id):
		return {}
	var cost: Dictionary = HOTWIRED[part_id]["downside"]
	return {"icon": cost["icon"], "words": _burden_fill(cost["words"], HOTWIRED[part_id]["part"])}


static func _burden_fill(text: String, part: Dictionary) -> String:
	return text.replace("{hp}", str(int(round(-float(part.get("max_hp_bonus", 0.0)))))) \
		.replace("{scrap}", str(int(round((1.0 - float(part.get("kill_scrap", 1.0))) * 100.0)))) \
		.replace("{magnet}", str(int(round((1.0 - float(part.get("magnet", 1.0))) * 100.0))))


static func _burden_spec(part_id: String) -> Dictionary:
	var hot: Dictionary = HOTWIRED[part_id]
	var spec: Dictionary = hot["part"].duplicate(true)
	spec["name"] = hot["name"]
	spec["tags"] = hot["tags"]
	spec["rarity"] = "rare"
	spec["tier"] = 1
	spec["icon"] = String(hot["downside"]["icon"]).trim_prefix("cat_")
	spec["text"] = _burden_fill(hot["label"], hot["part"])
	return spec


static func _hotwired_spec(part_id: String) -> Dictionary:
	var hot: Dictionary = HOTWIRED[part_id]
	var line := HotwireRules.fill(hot["label"])
	return {"name": hot["name"], "verb": line, "text": line, "tags": hot["tags"], "maker": hot["maker"],
		"rarity": "rare", "tier": 2, "family": "stat", "icon": String(hot["upside"]["icon"]).trim_prefix("cat_"),
		"cap": 1, "stack": "capped"}


static func _grapple_mut_spec(part_id: String) -> Dictionary:
	var m := grapple_mutation(part_id)
	if m.is_empty():
		return {}
	return {"name": String(m["name"]), "verb": String(m["text"]), "text": String(m["text"]),
		"tags": (m["tags"] as Array).duplicate(), "maker": String(m.get("maker", "")),
		"rarity": "rare", "tier": 2, "family": "mobility", "icon": "mobility",
		"cap": 1, "stack": "capped"}


static func hotwire_recycle(part_id: String) -> int:
	return int(hotwired(part_id).get("recycle_commons", 0)) * RECYCLE_COMMON


static func seam_met(need: String) -> bool:
	return need == "" or seams.get(need, false)


static func display_name(part_id: String) -> String:
	var d: Resource = def(part_id)
	if d != null:
		return d.display_name
	return String(token(part_id).get("name", part_id.replace("_", " ").capitalize()))


const TOKENS := {
	"admirals_crest": {"name": "Admiral's Crest", "verb": "Fleet property. Yours now.", "stamp": "TROPHY"},
}


static func token(part_id: String) -> Dictionary:
	return TOKENS.get(part_id, {})


static func tags_of(part_id: String) -> Array:
	var d: Resource = def(part_id)
	return d.tags if d != null else []


static func icon_of(part_id: String) -> String:
	var d: Resource = def(part_id)
	if d == null:
		return ""
	if d.element != "":
		return "el_" + d.element
	return "cat_" + (d.icon_category if d.icon_category != "" else "utility")


static func headline(part_id: String, level := 1) -> String:
	var d: Resource = def_at(part_id, level)
	if d == null:
		return display_name(part_id)
	var line := "%s: %s." % [d.display_name, d.verb]
	if d.punch > 0.0:
		line += " +%d punch" % int(d.punch)
	return line


static func shop_line(part_id: String, level := 1) -> String:
	var d: Resource = def_at(part_id, level)
	if d == null:
		return display_name(part_id)
	var line := "%s. %s" % [d.display_name, d.text.substr(0, 1).to_upper() + d.text.substr(1)]
	if d.punch > 0.0 and not "punch" in d.text.to_lower():
		line += ". +%d punch" % int(d.punch)
	return line


static func offer_shop_line(part_id: String, held: Array) -> String:
	return shop_line(part_id, next_level(part_id, held))


static func milestone_ids() -> Array:
	var list: Array = []
	for key in rows():
		if rows()[key].get("milestone_only", false):
			list.append(key)
	return list


static func tag_sets(held: Array) -> Array:
	var sets: Array = []
	for part_id in held:
		sets.append(tags_of(part_id))
	return sets


static var _maker_of := {}


static func maker_of(part_id: String) -> String:
	if not _maker_of.has(part_id):
		_maker_of[part_id] = String(row(part_id).get("maker", "")) if has(part_id) else ""
	return _maker_of[part_id]


static func priced_count(held: Array) -> int:
	return held.filter(func(part_id): return not Relics.is_relic(String(part_id))).size()


static func maker_counts(held: Array) -> Dictionary:
	var seen := {}
	var out := {}
	for part_id in held:
		var maker := maker_of(String(part_id))
		if maker == "" or seen.has(part_id):
			continue
		seen[part_id] = true
		out[maker] = int(out.get(maker, 0)) + 1
	return out


static func completed_by(part_id: String, held: Array) -> String:
	if part_id in held:
		return ""
	var counted := maker_counts(held)
	var maker := maker_of(part_id)
	var base := Synergies.completed_by(counted, maker)
	if base != "":
		return base
	if maker != "" and int(counted.get(maker, 0)) == Synergies.AT - 1:
		var all := Synergies.all_rows()
		for tid in all:
			if String(all[tid].get("maker", "")) == maker:
				return String(tid)
	return ""


static func started_by(part_id: String, held: Array) -> String:
	if part_id in held:
		return ""
	var counted := maker_counts(held)
	var maker := maker_of(part_id)
	var base := Synergies.started_by(counted, maker)
	if base != "":
		return base
	if maker != "" and int(counted.get(maker, 0)) == 0:
		var all := Synergies.all_rows()
		for tid in all:
			if String(all[tid].get("maker", "")) == maker:
				return String(tid)
	return ""


static func completing_part(held: Array, pool: Array) -> String:
	var counted := maker_counts(held)
	var wanted := {}
	var all := Synergies.all_rows()
	for trick_id in all:
		var call := Synergies.callout(trick_id)
		if call.is_empty() or not Synergies.in_play(trick_id) or int(counted.get(all[trick_id]["maker"], 0)) != Synergies.AT - 1:
			continue
		if call["a"] in held and not call["b"] in held:
			wanted[call["b"]] = true
		elif call["b"] in held and not call["a"] in held:
			wanted[call["a"]] = true
	for key in pool:
		if wanted.has(key):
			return key
	return ""


static func floor_gate(rng: RandomNumberGenerator, picks: Array, class_id: String, held: Array,
		offered: Dictionary = {}, count := 2) -> Array:
	if picks.is_empty() or picks.any(func(key): return rung_of(key) >= RUNG_FLOOR and changes_behaviour(key)):
		return picks
	var out := picks.duplicate()
	var slot := -1
	for i in out.size():
		if rung_of(out[i]) == RUNG_FLOOR:
			slot = i
			break
	if slot < 0:
		slot = 0
		while slot < out.size() and (out[slot] in PATTERN_PARTS or rung_of(out[slot]) > RUNG_FLOOR):
			slot += 1
	if slot >= out.size() and out.size() >= count:
		if out.any(func(key): return rung_of(key) > RUNG_FLOOR):
			return picks
		slot = out.size()
		for i in range(out.size() - 1, -1, -1):
			if rung_of(out[i]) < RUNG_FLOOR:
				slot = i
				break
		if slot >= out.size():
			return picks
	var others: Array = out.filter(func(key): return key != out[slot]) if slot < out.size() else out
	var needs_hitter: bool = slot < out.size() and def(out[slot]) != null and def(out[slot]).hits_harder() \
		and not others.any(func(key): return def(key) != null and def(key).hits_harder())
	var plain: Array = offer_pool(class_id, ["rare"]).filter(func(key): return not changes_behaviour(key) \
		or (needs_hitter and not def(key).hits_harder()))
	var cobalt: Array = roll(rng, ["rare"], class_id, held, 1, picks + plain, offered)
	if cobalt.is_empty():
		var soft: Array = offer_pool(class_id, ["rare"]).filter(func(key): return needs_hitter and not def(key).hits_harder())
		cobalt = roll(rng, ["rare"], class_id, held, 1, picks + soft, offered)
	if cobalt.is_empty():
		return picks
	if slot < out.size():
		out[slot] = cobalt[0]
	else:
		out.append(cobalt[0])
	return out


static func changes_behaviour(part_id: String) -> bool:
	if is_grapple_mutation_part(part_id):
		return true
	var d: Resource = def(part_id)
	if d == null:
		return false
	return d.changes_behaviour() or String(d.effect.get("do", "")) in VERB_EFFECTS


static func is_high_impact(part_id: String) -> bool:
	if Relics.is_relic(part_id) or is_grapple_mutation_part(part_id) or changes_behaviour(part_id):
		return true
	if Items.grapple_mutation_of(part_id) != "":
		return true
	var d: Resource = def(part_id)
	return d != null and d.bits != 0 and rung_of(part_id) >= RUNG_FLOOR


static func world_for_stage(stage: int) -> int:
	return 1 if stage < WORLD_ESCALATION_STAGE_W2 else (2 if stage < WORLD_ESCALATION_STAGE_W3 else 3)


static func stage_rare_mult(stage: int) -> float:
	return float(STAGE_RARE_MULT.get(world_for_stage(stage), 1.0))


static func source_rarities(source: String, stage := 1) -> Array:
	var table: Dictionary = SOURCE_RARITIES_BY_WORLD.get(world_for_stage(stage), SOURCE_RARITIES)
	return (table.get(source, SOURCE_RARITIES.get(source, ["common"])) as Array).duplicate()


static func rung_of(part_id: String) -> int:
	var d: Resource = def(part_id)
	return maxi(0, ItemGen.RARITIES.find(ItemGen.resolve_rarity(String(d.rarity)))) if d != null else 0


static func gate_rarities(bonus_cores: int, stage := 1) -> Array:
	var tiers: Array = GATE_RARITIES_BY_WORLD.get(world_for_stage(stage), GATE_RARITIES_BY_WORLD[1])
	return (tiers[clampi(bonus_cores, 0, tiers.size() - 1)] as Array).duplicate()


static func listed_only() -> bool:
	return Synergies.table != null and Synergies.table.parts_listed()


static func offer_pool(class_id: String, rarities: Array) -> Array:
	rarities = ItemGen.resolve_rarities(rarities)
	var pool: Array = []
	var all := all_rows()
	var listed := listed_only()
	for key in all:
		var r: Dictionary = all[key]
		if listed and not Synergies.table.part_in_play(key) and not opened_items.has(key):
			continue
		if is_burden(key):
			continue
		if not r["rarity"] in rarities or r.get("shop_only", false) or not seam_met(r.get("needs", "")):
			continue
		var only: String = r.get("class_id", "")
		if only != "" and only != class_id:
			continue
		pool.append(key)
	return pool


static func bucket_of(part_id: String) -> String:
	var r := row(part_id)
	var family := String(r.get("family", ""))
	var touches := String(r.get("touches", ""))
	if touches in ["haul", "special"] or family == "class":
		return "skill"
	if family in ["weapon", "pattern"] or touches == "fire":
		return "weapon"
	if family == "mobility" or r.get("mods", {}).has("cruise"):
		return "movement"
	var shown: String = r.get("icon", PartDef.ICON_FOR_FAMILY.get(family, "utility"))
	match shown:
		"defense":
			return "defence"
		"damage", "transform":
			return "weapon"
		"mobility":
			return "movement"
	return "skill"


static func in_kit(class_id: String, part_id: String) -> bool:
	if not KITS.has(class_id):
		return false
	var r := row(part_id)
	if String(r.get("class_id", "")) == class_id:
		return true
	var tags: Array = KITS[class_id].get(bucket_of(part_id), [])
	return r.get("tags", []).any(func(tag): return tag in tags)


static func _neutral_slot(class_id: String, pool: Array, offered: Dictionary) -> Array:
	return pool.filter(func(key): return key in NEUTRAL_SHELF and not in_kit(class_id, key) \
		and int(offered.get(key, 0)) < NEUTRAL_REPEAT_CAP)


static func _uncapped(class_id: String, pool: Array, offered: Dictionary) -> Array:
	return pool.filter(func(key): return not key in NEUTRAL_SHELF or in_kit(class_id, key) \
		or int(offered.get(key, 0)) < NEUTRAL_REPEAT_CAP)


static func _lean_slot(rng: RandomNumberGenerator, rarity: String, class_id: String, pool: Array,
		offered: Dictionary, picks: Array, exclude: Array, nudge: Dictionary = {}) -> String:
	if not listed_only() and rng.randf() < (1.0 - KIT_SHARE) * GENERATED_SHARE:
		var recipe := ItemGen.roll_id(rng, rarity)
		return "" if recipe in picks or recipe in exclude else recipe
	var slot := slot_weights(rarity, class_id, pool, offered, nudge)
	if slot["candidates"].is_empty():
		return ""
	return _pick_weight(rng, slot["candidates"], slot["weights"])


static func slot_weights(rarity: String, class_id: String, pool: Array, offered: Dictionary,
		nudge: Dictionary = {}) -> Dictionary:
	var kit: Dictionary = KITS[class_id]
	var open := _uncapped(class_id, pool, offered)
	var all := all_rows()
	var candidates: Array = open.filter(func(key): return String(all.get(key, {}).get("rarity", "common")) == rarity)
	if candidates.is_empty():
		candidates = open
	if candidates.is_empty():
		return {"candidates": [], "weights": {}}
	var groups := {"moving": [], "still": [], "shelf": [], "rest": []}
	for key in candidates:
		if in_kit(class_id, key):
			groups["moving" if bucket_of(key) == "movement" else "still"].append(key)
		elif key in NEUTRAL_SHELF:
			groups["shelf"].append(key)
		else:
			groups["rest"].append(key)
	var moving := MOVEMENT_SHARE if kit.has("movement") \
		else minf(MOVEMENT_SHARE, CLASS_MOVEMENT_SHARE * groups["moving"].size())
	var neutral := 1.0 - KIT_SHARE
	var rest_share := neutral * REST_OF_NEUTRAL if not groups["rest"].is_empty() else 0.0
	var share := {"moving": moving, "still": KIT_SHARE - moving, "shelf": neutral - rest_share, "rest": rest_share}
	if groups["moving"].is_empty():
		share["still"] += share["moving"]
		share["moving"] = 0.0
	if groups["still"].is_empty():
		if not groups["shelf"].is_empty():
			share["shelf"] += share["still"]
		else:
			share["rest"] += share["still"]
		share["still"] = 0.0
	if groups["shelf"].is_empty():
		if not groups["still"].is_empty():
			share["still"] += share["shelf"]
		else:
			share["rest"] += share["shelf"]
		share["shelf"] = 0.0
	if groups["rest"].is_empty() and share["rest"] > 0.0:
		share["moving"] += share["rest"]
		share["rest"] = 0.0
	var weights := {}
	for name in groups:
		var raw := {}
		var sum := 0.0
		for key in groups[name]:
			var b := bucket_of(key)
			var lean := 1.0
			if name == "shelf" and kit.has(b) and (b != "weapon" or kit.has("movement")):
				lean = NEUTRAL_LEAN
			elif (name == "shelf" or (name == "rest" and not groups["shelf"].is_empty())) and b == "weapon" and not kit.has("weapon"):
				lean = NEUTRAL_WEAPON_EASE
			raw[key] = lean / (1.0 + offered.get(key, 0))
			sum += raw[key]
		for key in raw:
			weights[key] = share[name] * raw[key] / sum
	var excess := 0.0
	for key in groups["moving"] + groups["still"]:
		if weights[key] > KIT_PART_CAP:
			excess += weights[key] - KIT_PART_CAP
			weights[key] = KIT_PART_CAP
	for name in ["shelf", "rest"]:
		if excess > 0.0 and not groups[name].is_empty():
			var room := 0.0
			for key in groups[name]:
				room += weights[key]
			for key in groups[name]:
				weights[key] += excess * (weights[key] / room if room > 0.0 else 1.0 / groups[name].size())
			excess = 0.0
	if not nudge.is_empty():
		for name in groups:
			var part: Dictionary = {}
			for key in groups[name]:
				part[key] = weights[key]
			part = _nudged(part, nudge)
			for key in part:
				weights[key] = part[key]
	return {"candidates": candidates, "weights": weights}


static func _pick_weight(rng: RandomNumberGenerator, keys: Array, weights: Dictionary) -> String:
	var total := 0.0
	for key in keys:
		total += weights.get(key, 0.0)
	var x := rng.randf()
	if total <= 0.0:
		return keys[mini(int(x * keys.size()), keys.size() - 1)]
	x *= total
	for key in keys:
		x -= weights.get(key, 0.0)
		if x < 0.0:
			return key
	return keys[-1]


static func milestone_for(event_id: String, held: Array) -> String:
	if MILESTONE_FOR_EVENT.has(event_id):
		return MILESTONE_FOR_EVENT[event_id]
	for key in MILESTONE_ORDER:
		if not key in held:
			return key
	return MILESTONE_ORDER[0]


static func roll(rng: RandomNumberGenerator, rarities: Array, class_id: String, held: Array, count: int,
		exclude: Array = [], offered: Dictionary = {}) -> Array:
	rarities = ItemGen.resolve_rarities(rarities)
	var pool: Array = offer_pool(class_id, rarities).filter(func(key): return not key in exclude and not maxed(key, held))
	return _roll_core(rng, {
		"rarities": rarities, "class_id": class_id, "held": held, "count": count,
		"exclude": exclude, "offered": offered, "pool": pool, "full_pool": pool,
		"nudge": answer_nudge(class_id, pool, maker_nudge(held, pool)),
		"bait": _bait(class_id, held, pool, offered, count),
		"bait_chance": SYNERGY_BAIT, "rare_mult": 1.0, "high_impact": false, "fallback_fill": false,
	})


static func _roll_core(rng: RandomNumberGenerator, spec: Dictionary) -> Array:
	var rarities: Array = spec["rarities"]
	var class_id: String = spec["class_id"]
	var held: Array = spec["held"]
	var count: int = spec["count"]
	var exclude: Array = spec["exclude"]
	var offered: Dictionary = spec["offered"]
	var pool: Array = spec["pool"]
	var full_pool: Array = spec["full_pool"]
	var nudge: Dictionary = spec["nudge"]
	var bait: String = spec["bait"]
	var bait_chance: float = spec["bait_chance"]
	var rare_mult: float = spec["rare_mult"]
	var high_impact: bool = spec["high_impact"]
	var fallback_fill: bool = spec["fallback_fill"]
	var picks: Array = []
	var leans := KITS.has(class_id)
	if bait != "" and rng.randf() < bait_chance:
		picks.append(bait)
		pool.erase(bait)
	var tries := 0
	while picks.size() < count and not pool.is_empty() and tries < count * 8:
		tries += 1
		var rarity := _pick_rarity_scaled(rng, rarities, rare_mult)
		if leans:
			var slot := _lean_slot(rng, rarity, class_id, pool, offered, picks, exclude, nudge)
			if slot != "":
				picks.append(slot)
				pool.erase(slot)
			continue
		if not listed_only() and rng.randf() < GENERATED_SHARE:
			var recipe := ItemGen.roll_id(rng, rarity)
			if not recipe in picks and not recipe in exclude and not stacked_out(recipe, held):
				picks.append(recipe)
			continue
		var bucket: Array = pool.filter(func(key): return String(all_rows().get(key, {}).get("rarity", "common")) == rarity)
		if bucket.is_empty():
			bucket = pool
		var chosen := _weighted(rng, bucket, offered, {}, nudge)
		picks.append(chosen)
		pool.erase(chosen)
	if fallback_fill and picks.size() < count and pool != full_pool:
		var rest: Array = full_pool.filter(func(key): return not key in picks)
		for extra in roll(rng, rarities, class_id, held, count - picks.size(), exclude + picks, offered):
			if not extra in picks:
				picks.append(extra)
		if picks.size() < count and not rest.is_empty():
			for key in rest:
				if picks.size() >= count:
					break
				if not key in picks:
					picks.append(key)
	if picks.size() >= 2 and not picks.any(func(key): return def(key).hits_harder()):
		var harder: Array = pool.filter(func(key): return def(key).hits_harder())
		if leans:
			var kit: Array = harder.filter(func(key): return in_kit(class_id, key))
			var still: Array = kit.filter(func(key): return bucket_of(key) != "movement")
			var shelf: Array = _neutral_slot(class_id, harder, offered)
			for side in [still, kit, shelf, _uncapped(class_id, harder, offered)]:
				if not side.is_empty():
					harder = side
					break
		var at := picks.size() - 1
		if leans:
			var first := 1 if not picks.is_empty() and picks[0] == bait else 0
			for i in range(picks.size() - 1, first - 1, -1):
				if not (in_kit(class_id, picks[i]) and bucket_of(picks[i]) == "movement"):
					at = i
					break
		if not harder.is_empty():
			picks[at] = harder[rng.randi_range(0, harder.size() - 1)]
	if leans and not high_impact:
		_keep_a_neutral(rng, class_id, picks, pool, offered, 1 if not picks.is_empty() and picks[0] == bait else 0)
	return _swap_stacked_out(rng, class_id, held, picks, full_pool, offered)


static func _keep_a_neutral(rng: RandomNumberGenerator, class_id: String, picks: Array, pool: Array,
		offered: Dictionary, first: int) -> void:
	if picks.size() < 2 or picks.any(func(key): return in_kit(class_id, key) or key in NEUTRAL_SHELF):
		return
	var shelf := _neutral_slot(class_id, pool.filter(func(key): return not key in picks), offered)
	if shelf.is_empty():
		return
	var hitters: Array = picks.filter(func(key): return def(key).hits_harder())
	for i in range(first, picks.size()):
		if rarity_of(picks[i]) != rarity_of(shelf[0]):
			continue
		if picks.size() < 2 or hitters.size() != 1 or picks[i] != hitters[0]:
			picks[i] = shelf[rng.randi_range(0, shelf.size() - 1)]
			return


static func _bait(class_id: String, held: Array, pool: Array, offered: Dictionary, count: int) -> String:
	if not KITS.has(class_id):
		return completing_part(held, pool)
	var open := _uncapped(class_id, pool, offered)
	var near := completing_part(held, _near(class_id, open))
	return near if near != "" or count >= 2 else completing_part(held, open)


static func _near(class_id: String, pool: Array) -> Array:
	return pool.filter(func(key): return in_kit(class_id, key) or key in NEUTRAL_SHELF)


static func maker_nudge(held: Array, pool: Array) -> Dictionary:
	if not maker_nudge_on:
		return {}
	var pieces := {}
	var table := all_rows()
	for part_id in held:
		var maker := String(table.get(part_id, {}).get("maker", ""))
		if maker != "":
			if not pieces.has(maker):
				pieces[maker] = {}
			pieces[maker][part_id] = true
	var out := {}
	for part_id in pool:
		var maker := String(table.get(part_id, {}).get("maker", ""))
		if maker != "" and (pieces.get(maker, {}) as Dictionary).size() >= MAKER_NUDGE_AT and not part_id in held:
			out[part_id] = MAKER_NUDGE
	return out


static func answers_of(part_id: String) -> Array:
	return ANSWERS.get(part_id, [])


static func answer_nudge(class_id: String, pool: Array, nudge: Dictionary) -> Dictionary:
	if not answer_nudge_on or Nemesis.of(class_id).is_empty():
		return nudge
	var answering := _answering(class_id)
	var out := nudge
	var copied := false
	for part_id in pool:
		if answering.has(part_id):
			if not copied:
				out = nudge.duplicate()
				copied = true
			out[part_id] = float(out.get(part_id, 1.0)) * Nemesis.OFFER_WEIGHT
	return out


static var _answering_by_class := {}


static func _answering(class_id: String) -> Dictionary:
	if not _answering_by_class.has(class_id):
		var ids := {}
		for part_id in ANSWERS:
			if Nemesis.answers(class_id, ANSWERS[part_id]):
				ids[part_id] = true
		_answering_by_class[class_id] = ids
	return _answering_by_class[class_id]


static func _nudged(raw: Dictionary, nudge: Dictionary) -> Dictionary:
	if nudge.is_empty():
		return raw
	var touched := false
	for key in nudge:
		if raw.has(key):
			touched = true
			break
	if not touched:
		return raw
	var before := {}
	var after := {}
	var out := {}
	var buckets := {}
	for key in raw:
		var b := bucket_of(key)
		buckets[key] = b
		out[key] = float(raw[key]) * float(nudge.get(key, 1.0))
		before[b] = float(before.get(b, 0.0)) + float(raw[key])
		after[b] = float(after.get(b, 0.0)) + out[key]
	for key in out:
		var b: String = buckets[key]
		if after[b] > 0.0:
			out[key] *= before[b] / after[b]
	return out


static func _weighted(rng: RandomNumberGenerator, bucket: Array, offered: Dictionary, lean: Dictionary = {},
		nudge: Dictionary = {}) -> String:
	var raw := {}
	var total := 0.0
	for key in bucket:
		raw[key] = lean.get(key, 1.0) / (1.0 + offered.get(key, 0))
	raw = _nudged(raw, nudge)
	for key in bucket:
		total += raw[key]
	var x := rng.randf() * total
	for key in bucket:
		x -= raw[key]
		if x < 0.0:
			return key
	return bucket[-1]


static func holds_pattern(held: Array) -> bool:
	return held.any(func(key): return def(key) != null and not def(key).patterns.is_empty())


static func dominant_archetype(held: Array) -> String:
	if held.is_empty():
		return ""
	var scores := {}
	var seen := {}
	for raw_id in held:
		var part_id := String(raw_id)
		if seen.has(part_id):
			continue
		seen[part_id] = true
		var gmut := grapple_mutation_id_of(part_id)
		var maker := maker_of(part_id)
		for arch in ARCHETYPES:
			var spec: Dictionary = ARCHETYPES[arch]
			var pts := 0
			if part_id in (spec["anchors"] as Array):
				pts += 2
			elif gmut != "" and gmut in (spec["grapple_muts"] as Array):
				pts += 2
			elif Relics.is_relic(part_id) and maker in (spec["makers"] as Array):
				pts += 1
			if pts > 0:
				scores[arch] = int(scores.get(arch, 0)) + pts
	var best_arch := ""
	var best_score := 0
	for arch in ARCHETYPES:
		var sc := int(scores.get(arch, 0))
		if sc >= ARCHETYPE_NUDGE_AT * 2 and sc > best_score:
			best_score = sc
			best_arch = arch
	return best_arch


static func archetype_nudge(held: Array, pool: Array) -> Dictionary:
	if not archetype_nudge_on:
		return {}
	var arch := dominant_archetype(held)
	if arch == "":
		return {}
	var spec: Dictionary = ARCHETYPES[arch]
	var anchors: Array = spec["anchors"]
	var gmuts: Array = spec["grapple_muts"]
	var out := {}
	for part_id in pool:
		var pid := String(part_id)
		if pid in held:
			continue
		var gm := Items.grapple_mutation_of(pid)
		if pid in anchors or (gm != "" and gm in gmuts):
			out[pid] = ARCHETYPE_NUDGE
	return out


static func world_nudge(stage: int, pool: Array) -> Dictionary:
	if stage < WORLD_ESCALATION_STAGE_W2:
		return {}
	var world := world_for_stage(stage)
	var table := all_rows()
	var out := {}
	for part_id in pool:
		var pid := String(part_id)
		var row_world := int(table.get(pid, {}).get("world", 0))
		if row_world == world:
			out[pid] = WORLD_SIGNATURE_NUDGE
		elif pid in WORLD_VERB_PARTS or changes_behaviour(pid):
			out[pid] = WORLD_VERB_NUDGE
	return out


static func _merge_nudges(base: Dictionary, extra: Dictionary) -> Dictionary:
	if extra.is_empty():
		return base
	var out := base.duplicate()
	for key in extra:
		out[key] = float(out.get(key, 1.0)) * float(extra[key])
	return out


static func completing_archetype_part(held: Array, pool: Array) -> String:
	var base := completing_part(held, pool)
	if base != "":
		return base
	var evos := Synergies.all_evolutions_w52()
	for evo_id in evos:
		if evo_id in held:
			continue
		var pair: Array = evos[evo_id]
		if pair.size() != 2:
			continue
		if pair[0] in held and not pair[1] in held and pair[1] in pool:
			return String(pair[1])
		if pair[1] in held and not pair[0] in held and pair[0] in pool:
			return String(pair[0])
	var counted := maker_counts(held)
	for maker in MAKER_SET_PIECES:
		var need := int(MAKER_SET_PIECES[maker])
		if int(counted.get(maker, 0)) == need - 1:
			for key in pool:
				if not key in held and maker_of(String(key)) == maker:
					return String(key)
	return ""


static func roll_for_stage(rng: RandomNumberGenerator, rarities: Array, class_id: String, held: Array, count: int,
		stage := 1, exclude: Array = [], offered: Dictionary = {}, high_impact := false) -> Array:
	rarities = ItemGen.resolve_rarities(rarities)
	var full_pool: Array = offer_pool(class_id, rarities).filter(func(key): return not key in exclude and not maxed(key, held) and not stacked_out(key, held))
	if full_pool.is_empty():
		return []
	var pool := full_pool
	if high_impact:
		var impact_pool: Array = full_pool.filter(func(key): return is_high_impact(key))
		if not impact_pool.is_empty():
			pool = impact_pool
	var leans := KITS.has(class_id)
	var nudge := maker_nudge(held, pool)
	nudge = _merge_nudges(nudge, archetype_nudge(held, pool))
	nudge = _merge_nudges(nudge, world_nudge(stage, pool))
	nudge = answer_nudge(class_id, pool, nudge)
	var bait_pool := _near(class_id, _uncapped(class_id, pool, offered)) if leans else pool
	var bait := completing_archetype_part(held, bait_pool)
	if bait == "" and not bait_pool.is_empty():
		bait = completing_archetype_part(held, pool)
	var bait_chance := HIGH_IMPACT_SYNERGY_BAIT if high_impact else SYNERGY_BAIT
	return _roll_core(rng, {
		"rarities": rarities, "class_id": class_id, "held": held, "count": count,
		"exclude": exclude, "offered": offered, "pool": pool, "full_pool": full_pool,
		"nudge": nudge, "bait": bait, "bait_chance": bait_chance,
		"rare_mult": stage_rare_mult(stage), "high_impact": high_impact, "fallback_fill": true,
	})


static func roll_high_impact(rng: RandomNumberGenerator, rarities: Array, class_id: String, held: Array, count: int,
		exclude: Array = [], offered: Dictionary = {}, stage := 1, allow_pilot_relic := false, tree = null) -> Array:
	rarities = ItemGen.resolve_rarities(rarities)
	var picks: Array = []
	var slice_locked: bool = listed_only() and not Synergies.table.part_in_play("slag_pike")
	if allow_pilot_relic and not slice_locked and "relic" in rarities and count >= 1 and class_id in Relics.PILOTS:
		var world := world_for_stage(stage)
		var relic_pool := Relics.eligible_swaps(class_id, Relics.held(held), tree, world, stage >= WORLD_ESCALATION_STAGE_W2)
		if relic_pool.is_empty():
			relic_pool = Relics.eligible(class_id, Relics.held(held), tree, world, true)
		relic_pool = relic_pool.filter(func(id): return not Relics.part_of(id) in exclude)
		if not relic_pool.is_empty():
			var has_other := not offer_pool(class_id, rarities.filter(func(r): return r != "relic")).is_empty()
			var relic_chance := 0.45 if has_other else 1.0
			if rng.randf() < relic_chance:
				var chosen_relic := String(relic_pool[rng.randi_range(0, relic_pool.size() - 1)])
				picks.append(Relics.part_of(chosen_relic))
	var need := count - picks.size()
	if need > 0:
		var rolled := roll_for_stage(rng, rarities, class_id, held, need, stage, exclude + picks, offered, true)
		picks.append_array(rolled)
	return picks


static func roll_gate(rng: RandomNumberGenerator, rarities: Array, class_id: String, held: Array, count: int,
		stage: int, offered: Dictionary = {}) -> Array:
	rarities = ItemGen.resolve_rarities(rarities)
	var picks: Array = roll(rng, rarities, class_id, held, count, [], offered)
	if stage != PATTERN_GUARANTEE_STAGE or count < 1 or holds_pattern(held) \
			or picks.any(func(key): return key in PATTERN_PARTS):
		return picks
	var eligible: Array = PATTERN_PARTS.filter(func(key): return def(key).rarity in rarities)
	if eligible.is_empty():
		eligible = PATTERN_PARTS.duplicate()
	if KITS.has(class_id):
		var own: Array = eligible.filter(func(key): return in_kit(class_id, key))
		eligible = own if not own.is_empty() else eligible
	var pattern: String = eligible[rng.randi_range(0, eligible.size() - 1)]
	if picks.size() < count:
		picks.append(pattern)
	elif picks.size() >= 2 or picks[0] != _bait(class_id, held, offer_pool(class_id, rarities), offered, count):
		picks[picks.size() - 1] = pattern
	return picks
