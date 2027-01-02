extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

static var _park_fx := {}
static var _sets := {}


static func reset_for_tests() -> void:
	_park_fx.clear()
	_sets = {}


const KIT := {
	"FOAM": Color("e8efe9"),
	"SPRAY": Color("cfe2df"),
	# Off a flood that carries the banks with it.
	"SILT_FOAM": Color("ddd0bd"),
	"SILT_SPRAY": Color("a98b70"),
	"MUD_SPRAY": Color("94683f"),
	"MIST": Color("dfe6e2"),
	"STEAM": Color("eceae4"),
	"SOOT": Color("3a3634"),
	"SMOKE": Color("8a8178"),
	"CLOUD": Color("f3f1ea"),
	"ICE": Color("e9f6ff"),
	"EMBER": Color("ffb35a"),
	"CONFETTI_RED": Color("c8553d"),
	"CONFETTI_TEAL": Color("4f8f8a"),
	"RAIN": Color("aab8c4"),
	"NIGHT_STEAM": Color("8d99a8"),
	"GREY_MIST": Color("8493a3"),
	"ASH": Color("a39c93"),
}

const RESERVED := ["HAZARD", "ARC", "ANCIENT"]

const SPECS := {
	"spill_mist": {"attach": "camera", "shape": "dot", "blend": "mix", "ambient": true,
		"max": 70, "life": 7.0, "speed": [0.2, 0.6], "dir": Vector3(1, 0.1, 0.3), "spread": 30.0, "gravity": 0.03,
		"size": [2.2, 4.4], "emit": {"box": Vector3(26, 3, 26)}, "offset": Vector3(0, -3, -14), "colour": "MIST",
		"alpha": 0.26, "grow": "grow", "low": 0.4},
	"spill_midges": {"attach": "ball", "shape": "dot", "blend": "mix", "ambient": true,
		"max": 36, "life": 4.0, "speed": [0.2, 0.5], "spread": 180.0, "turb": [3.0, 1.2],
		"size": [0.008, 0.014], "emit": {"box": Vector3(14, 1.6, 14)}, "offset": Vector3(0, 1.2, 0), "colour": "CHARCOAL",
		"alpha": 1.0, "low": 0.0},
	"spill_falls_spray": {"attach": "anchor", "shape": "streak", "blend": "mix", "width": 0.26,
		"max": 90, "life": 1.3, "speed": [4.0, 8.0], "spread": 38.0, "gravity": -9.8,
		"size": [0.63, 1.26], "emit": {"ring": 2.5, "inner": 0.2}, "colour": "FOAM", "alpha": 0.75, "lod_m": 180.0, "low": 0.5},
	"spill_falls_mist": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 26, "life": 4.0, "speed": [1.5, 3.5], "dir": Vector3(0, 0.3, 1), "spread": 70.0, "gravity": 0.15, "damping": [0.3, 0.6],
		"size": [5.4, 10.8], "emit": {"ring": 2.0, "inner": 0.3}, "colour": "MIST", "alpha": 0.35, "grow": "grow",
		"near_m": 6.0, "lod_m": 320.0, "low": 0.5, "impostor": {"size": 22.0, "alpha": 0.22, "colour": "MIST", "lift": 4.0}},
	"spill_pipe_drip": {"attach": "anchor", "shape": "streak", "blend": "mix", "width": 0.125,
		"max": 8, "life": 0.9, "speed": [0.0, 0.3], "spread": 4.0, "dir": Vector3.DOWN, "gravity": -9.8,
		"size": [0.324, 0.468], "emit": {"box": Vector3(0.25, 0.02, 0.25)}, "colour": "SPRAY", "alpha": 0.9, "lod_m": 70.0, "low": 0.5},
	"spill_ripples": {"attach": "anchor", "shape": "ring", "blend": "mix",
		"max": 6, "life": 2.4, "speed": [0.0, 0.0], "spread": 0.0,
		"size": [2.16, 3.96], "emit": {"box": Vector3(3, 0, 3)}, "colour": "FOAM", "alpha": 0.5, "grow": "grow", "lod_m": 90.0, "low": 0.5},
	"spill_splash_crown": {"attach": "burst", "shape": "streak", "blend": "mix", "width": 0.32,
		"max": 28, "life": 0.7, "speed": [3.5, 6.5], "spread": 32.0, "gravity": -11.0,
		"size": [0.54, 0.99], "emit": {"ring": 0.9, "inner": 0.7}, "colour": "FOAM", "alpha": 0.9},
	"spill_splash_ring": {"attach": "burst", "shape": "ring", "blend": "mix",
		"max": 2, "life": 0.8, "speed": [0.0, 0.0], "spread": 0.0, "explosive": 0.6,
		"size": [6.3, 7.2], "colour": "FOAM", "alpha": 0.7, "grow": "grow"},
	"spill_wake_spray": {"attach": "wake", "shape": "streak", "blend": "mix", "width": 0.28,
		"max": 40, "life": 0.55, "speed": [3.5, 7.0], "dir": Vector3(0, 0.8, 1), "spread": 22.0, "gravity": -11.0,
		"size": [0.45, 0.9], "emit": {"sphere": 0.5}, "colour": "FOAM", "alpha": 0.7, "low": 0.5},
	"spill_wake_foam": {"attach": "wake", "shape": "ring", "blend": "mix",
		"max": 10, "life": 1.4, "speed": [0.0, 0.2], "spread": 180.0,
		"size": [1.4, 2.4], "emit": {"sphere": 0.4}, "colour": "FOAM", "alpha": 0.45, "grow": "grow", "low": 0.5},
	"spill_powerhouse_steam": {"attach": "anchor", "shape": "dot", "blend": "mix", "pulse": [3.4, 1.6],
		"max": 22, "life": 3.2, "speed": [2.5, 4.0], "dir": Vector3(0.2, 1, 0), "spread": 12.0, "gravity": 0.5,
		"damping": [0.6, 1.0], "turb": [0.8, 0.5], "size": [1.6, 4.8], "emit": {"sphere": 0.5}, "colour": ["STEAM", "SMOKE"],
		"alpha": 0.6, "grow": "grow", "near_m": 4.0, "lod_m": 260.0, "low": 0.5,
		"impostor": {"size": 10.0, "alpha": 0.16, "colour": "STEAM", "lift": 5.0}},
	# A fuel drum goes off: a white blink, a ball of fire that rolls up, sparks, and black smoke that stays longest. Six in a
	# row burn at once.
	"drum_blink": {"attach": "burst", "shape": "dot", "blend": "add",
		"max": 2, "life": 0.13, "speed": [0.0, 0.0], "spread": 0.0, "explosive": 1.0,
		"size": [4.6, 5.6], "colour": "FOAM", "alpha": 0.9, "glow": 1.6, "grow": "puff", "near_m": 6.0, "low": 1.0},
	"drum_fire": {"attach": "burst", "shape": "dot", "blend": "mix", "pool": 6,
		"max": 18, "life": 0.75, "speed": [3.0, 10.0], "dir": Vector3.UP, "spread": 80.0, "gravity": 4.0, "damping": [10.0, 14.0],
		"explosive": 0.9, "size": [2.4, 4.6], "emit": {"sphere": 0.8}, "colour": "EMBER", "alpha": 1.0, "glow": 1.2,
		"grow": "puff", "near_m": 6.0, "low": 0.6},
	"drum_smoke": {"attach": "burst", "shape": "dot", "blend": "mix", "pool": 6,
		"max": 18, "life": 2.2, "speed": [0.5, 9.0], "dir": Vector3.UP, "spread": 20.0, "gravity": 1.6, "damping": [2.0, 3.0],
		"explosive": 0.75, "size": [3.2, 5.8], "emit": {"sphere": 1.0}, "colour": "SOOT", "alpha": 0.95, "grow": "grow",
		"near_m": 8.0, "low": 0.5},
	"drum_sparks": {"attach": "burst", "shape": "streak", "blend": "add", "width": 0.14, "pool": 6,
		"max": 16, "life": 0.8, "speed": [9.0, 19.0], "dir": Vector3.UP, "spread": 72.0, "gravity": -15.0, "explosive": 0.95,
		"size": [0.5, 1.2], "colour": ["FOAM", "EMBER"], "alpha": 1.0, "glow": 1.7, "near_m": 4.0, "low": 0.5},
	"spill_powerhouse_soot": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 10, "life": 5.0, "speed": [0.8, 1.4], "dir": Vector3(0.3, 1, 0.1), "spread": 15.0, "gravity": 0.25,
		"turb": [0.5, 0.4], "size": [0.9, 2.6], "emit": {"sphere": 0.4}, "colour": ["SOOT", "SMOKE"],
		"alpha": 0.3, "grow": "grow", "lod_m": 160.0, "low": 0.0},
	"spill_flood_foam": {"attach": "anchor", "shape": "ring", "blend": "mix", "level": true, "fit": true,
		"max": 24, "life": 2.6, "speed": [0.0, 0.4], "spread": 180.0,
		"size": [1.6, 3.2], "emit": {"box": Vector3(4, 0.05, 4)}, "colour": "FOAM", "alpha": 0.55, "grow": "grow",
		"lod_m": 160.0, "low": 0.5, "aabb": AABB(Vector3(-80, -6, -80), Vector3(160, 12, 160))},
	"spill_flood_flecks": {"attach": "anchor", "shape": "dot", "blend": "mix", "level": true, "fit": true,
		"max": 20, "life": 1.6, "speed": [0.3, 1.2], "dir": Vector3.UP, "spread": 60.0, "gravity": -3.0,
		"size": [0.25, 0.6], "emit": {"box": Vector3(4, 0.05, 4)}, "colour": "FOAM",
		"alpha": 0.8, "lod_m": 120.0, "low": 0.5, "aabb": AABB(Vector3(-80, -6, -80), Vector3(160, 12, 160))},
	"spill_surge_spray": {"attach": "anchor", "shape": "streak", "blend": "mix", "width": 0.5, "level": true,
		"max": 75, "life": 0.9, "speed": [13.0, 22.0], "dir": Vector3(0, 0.55, 1), "spread": 16.0, "gravity": -13.0,
		"size": [0.3, 1.0], "emit": {"box": Vector3(5.0, 0.6, 1.0)}, "colour": "FOAM", "alpha": 0.95, "near_m": 9.0, "lod_m": 260.0, "low": 0.5},
	"spill_surge_foot": {"attach": "anchor", "shape": "streak", "blend": "mix", "width": 0.5, "level": true,
		"max": 75, "life": 0.45, "speed": [24.0, 31.0], "dir": Vector3(0, 0.22, 1), "spread": 13.0, "gravity": -12.0,
		"size": [0.3, 1.1], "emit": {"box": Vector3(4.6, 0.6, 0.5)}, "offset": Vector3(0, -3.0, 1.0), "colour": "FOAM", "alpha": 0.95,
		"near_m": 9.0, "lod_m": 200.0, "low": 0.5},
	"spill_surge_veil": {"attach": "anchor", "shape": "dot", "blend": "mix", "level": true,
		"max": 28, "life": 0.9, "speed": [11.0, 17.0], "dir": Vector3(0, 0.6, 1), "spread": 14.0, "gravity": -5.0,
		"size": [1.2, 3.2], "emit": {"box": Vector3(4.0, 0.5, 0.8)}, "colour": "SILT_FOAM",
		"alpha": 0.14, "grow": "grow", "near_m": 5.0, "lod_m": 300.0, "low": 0.5},
	"spill_surge_mist": {"attach": "anchor", "shape": "dot", "blend": "mix", "level": true,
		"max": 26, "life": 0.6, "speed": [22.0, 26.0], "dir": Vector3(0, 0.1, 1), "spread": 9.0, "gravity": -1.0,
		"size": [1.4, 3.2], "emit": {"box": Vector3(4.2, 0.3, 0.6)}, "offset": Vector3(0, -3.0, 1.0), "colour": "SILT_FOAM",
		"alpha": 0.13, "grow": "grow", "near_m": 6.0, "lod_m": 260.0, "low": 0.5},
	"spill_surge_jets": {"attach": "anchor", "shape": "streak", "blend": "mix", "width": 0.34, "level": true,
		"max": 40, "life": 0.95, "speed": [8.0, 14.0], "dir": Vector3(0, 1, 0.35), "spread": 13.0, "gravity": -18.0,
		"size": [0.06, 0.2], "emit": {"box": Vector3(0.5, 0.3, 6)}, "colour": "SILT_FOAM", "alpha": 0.6, "lod_m": 200.0, "low": 0.5},
	"spill_bridge_dust": {"attach": "anchor", "shape": "dot", "blend": "mix", "level": true,
		"max": 30, "life": 1.8, "speed": [2.0, 7.0], "dir": Vector3(0, 0.6, 1), "spread": 45.0, "gravity": -1.0, "damping": [1.5, 3.0],
		"size": [4.5, 9.0], "emit": {"box": Vector3(3.0, 3.5, 0.5)}, "colour": ["SANDSTONE", "SAND"], "pick": "random", "alpha": 0.95, "grow": "grow", "lod_m": 220.0, "low": 0.5},
	"spill_surge_drop": {"attach": "anchor", "shape": "streak", "blend": "mix", "width": 0.36, "level": true,
		"max": 40, "life": 1.3, "speed": [1.0, 4.0], "dir": Vector3(0, 0.2, 1), "spread": 45.0, "gravity": -14.0,
		"size": [0.7, 1.4], "emit": {"box": Vector3(6, 1, 1.5)}, "colour": "SILT_FOAM", "alpha": 0.7, "lod_m": 200.0, "low": 0.5},
	"spill_surge_past": {"attach": "anchor", "shape": "streak", "blend": "mix", "width": 0.36, "level": true,
		"max": 40, "life": 0.6, "speed": [6.0, 12.0], "dir": Vector3(0, 0.9, 1), "spread": 34.0, "gravity": -16.0,
		"size": [0.5, 1.1], "emit": {"sphere": 0.9}, "colour": "SILT_FOAM", "alpha": 0.85, "lod_m": 90.0, "low": 0.5},
	"spill_surge_crown": {"attach": "burst", "shape": "streak", "blend": "mix", "width": 0.4,
		"max": 110, "life": 0.7, "speed": [3.0, 9.0], "spread": 40.0, "gravity": -14.0,
		"size": [0.08, 0.30], "emit": {"ring": 0.9, "inner": 0.7}, "colour": "SILT_FOAM", "alpha": 0.9},
	"spill_burst_drops": {"attach": "burst", "shape": "streak", "blend": "mix", "width": 0.26,
		"max": 110, "life": 1.2, "speed": [7.0, 17.0], "dir": Vector3.UP, "spread": 24.0, "gravity": -19.0, "explosive": 0.85,
		"size": [0.14, 0.60], "emit": {"sphere": 1.2}, "colour": "MUD_SPRAY",
		"alpha": 0.95, "near_m": 5.0, "low": 0.5},
	"spill_burst_skirt": {"attach": "burst", "shape": "streak", "blend": "mix", "width": 0.26,
		"max": 80, "life": 0.7, "speed": [7.0, 13.0], "dir": Vector3.UP, "spread": 74.0, "gravity": -17.0, "explosive": 0.9,
		"size": [0.12, 0.45], "emit": {"sphere": 1.6}, "colour": "MUD_SPRAY",
		"alpha": 0.95, "near_m": 5.0, "low": 0.5},
	"spill_surge_plume": {"attach": "anchor", "shape": "dot", "blend": "mix", "level": true,
		"max": 28, "life": 2.2, "speed": [11.0, 15.0], "dir": Vector3(0, 1, 0), "spread": 4.0, "gravity": 0.0,
		"size": [3.0, 5.0], "emit": {"sphere": 1.2}, "colour": "FOAM", "alpha": 0.9, "grow": "grow", "lod_m": 320.0, "low": 0.6},
	"spill_surge_fountain": {"attach": "anchor", "shape": "streak", "blend": "mix", "width": 0.2, "level": true,
		"max": 36, "life": 1.9, "speed": [18.0, 23.0], "dir": Vector3(0, 1, 0), "spread": 7.0, "gravity": -18.0,
		"size": [1.2, 2.2], "emit": {"sphere": 1.0}, "colour": "FOAM", "alpha": 0.9, "lod_m": 260.0, "low": 0.6},

	"dig_haze": {"attach": "camera", "shape": "dot", "blend": "mix", "ambient": true,
		"max": 60, "life": 8.0, "speed": [0.1, 0.35], "spread": 180.0, "turb": [0.6, 0.3],
		"size": [1.8, 3.6], "emit": {"box": Vector3(22, 6, 22)}, "offset": Vector3(0, -2, -12), "colour": "SANDSTONE",
		"alpha": 0.19, "grow": "grow", "low": 0.4},
	"dig_lamp_specks": {"attach": "camera", "shape": "dot", "blend": "add", "ambient": true,
		"max": 70, "life": 6.0, "speed": [0.05, 0.2], "spread": 180.0, "gravity": -0.02, "turb": [0.8, 0.6],
		"size": [0.012, 0.02], "emit": {"box": Vector3(12, 5, 12)}, "offset": Vector3(0, -1, -8), "colour": "AMBER",
		"alpha": 1.0, "glow": 1.4, "low": 0.0},
	"dig_drill_grit": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 40, "life": 0.8, "speed": [5.0, 10.0], "dir": Vector3(0, 0.3, 1), "spread": 28.0, "gravity": -18.0,
		"size": [0.144, 0.324], "colour": ["SANDSTONE", "CHARCOAL"], "pick": "random", "alpha": 1.0, "lod_m": 120.0, "low": 0.5},
	"dig_drill_sparks": {"attach": "anchor", "shape": "streak", "blend": "add", "width": 0.1, "motion": false,
		"max": 30, "life": 0.35, "speed": [8.0, 15.0], "dir": Vector3(0, 0.4, 1), "spread": 40.0, "gravity": -14.0,
		"size": [0.45, 0.9], "colour": ["EMBER", "AMBER", "RUST"], "alpha": 1.0, "glow": 1.6, "lod_m": 140.0, "low": 0.5},
	"dig_rockfall": {"attach": "anchor", "shape": "paper", "blend": "mix", "spin": 360.0,
		"max": 10, "life": 1.6, "speed": [0.0, 0.6], "dir": Vector3.DOWN, "spread": 10.0, "gravity": -9.8,
		"size": [0.216, 0.54], "emit": {"box": Vector3(1.5, 0.1, 0.6)}, "colour": ["CHARCOAL", "SANDSTONE"], "pick": "random",
		"alpha": 1.0, "lod_m": 110.0, "low": 0.5},
	"dig_rockfall_dust": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 12, "life": 2.4, "speed": [0.2, 0.8], "dir": Vector3.DOWN, "spread": 20.0, "gravity": -1.0,
		"size": [1.44, 3.24], "emit": {"box": Vector3(1.5, 0.2, 0.6)}, "colour": "SANDSTONE", "alpha": 0.3, "grow": "grow",
		"lod_m": 140.0, "low": 0.5},
	"dig_vent_steam": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 18, "life": 3.0, "speed": [2.0, 3.5], "spread": 10.0, "gravity": 0.4, "damping": [0.5, 0.9], "turb": [0.8, 0.5],
		"size": [1.44, 4.68], "emit": {"sphere": 0.3}, "colour": "STEAM", "alpha": 0.45, "grow": "grow", "lod_m": 200.0, "low": 0.5},
	"dig_lamp_moths": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 5, "life": 6.0, "speed": [0.3, 0.6], "spread": 180.0, "orbit": [0.25, 0.45], "turb": [2.0, 2.0],
		"size": [0.03, 0.045], "emit": {"sphere": 0.8}, "colour": "LEDGER", "alpha": 1.0, "lod_m": 40.0, "low": 0.0},

	"hd_wind_streaks": {"attach": "camera", "shape": "streak", "blend": "mix", "ambient": true, "width": 0.125,
		"max": 60, "life": 1.4, "speed": [16.0, 24.0], "dir": Vector3(1, 0.05, 0.25), "spread": 6.0,
		"size": [3.0, 6.0], "emit": {"box": Vector3(30, 10, 30)}, "offset": Vector3(-12, 0, -16), "colour": "CLOUD",
		"alpha": 0.35, "low": 0.5},
	"hd_cloud_wisps": {"attach": "camera", "shape": "dot", "blend": "mix", "ambient": true,
		"max": 24, "life": 22.0, "speed": [3.0, 5.0], "dir": Vector3(1, 0, 0.25), "spread": 8.0,
		"size": [24.0, 48.0], "emit": {"box": Vector3(260, 20, 260)}, "offset": Vector3(0, -70, -120), "colour": "CLOUD",
		"alpha": 0.42, "near_m": 70.0, "grow": "grow", "low": 0.5,
		"aabb": AABB(Vector3(-320, -120, -420), Vector3(640, 160, 640))},
	"hd_ice_glints": {"attach": "camera", "shape": "dot", "blend": "add", "ambient": true,
		"max": 24, "life": 2.5, "speed": [0.5, 1.2], "dir": Vector3(1, 0, 0.2), "spread": 30.0,
		"size": [0.008, 0.016], "emit": {"box": Vector3(14, 6, 14)}, "offset": Vector3(0, 1, -10), "colour": "ICE",
		"alpha": 1.0, "glow": 1.3, "low": 0.0},
	"hd_cable_flutter": {"attach": "anchor", "shape": "paper", "blend": "mix", "spin": 220.0,
		"max": 6, "life": 3.0, "speed": [2.0, 4.0], "dir": Vector3(1, 0.2, 0.2), "spread": 15.0, "gravity": -0.6, "turb": [1.5, 1.0],
		"size": [0.05, 0.08], "colour": ["LEDGER", "COPPER"], "pick": "random", "alpha": 1.0, "lod_m": 60.0, "low": 0.0},

	"lm_dam_curtain": {"attach": "anchor", "shape": "streak", "blend": "mix", "width": 0.25,
		"max": 140, "life": 2.8, "speed": [1.5, 2.5], "dir": Vector3(0, -0.4, 1), "spread": 6.0, "gravity": -9.8,
		"size": [5.4, 10.8], "emit": {"box": Vector3(30, 0.3, 0.4)}, "colour": "FOAM", "alpha": 0.6, "lod_m": 420.0, "low": 0.5},
	"lm_dam_foot_mist": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 40, "life": 6.0, "speed": [2.0, 4.0], "dir": Vector3(0, 0.25, 1), "spread": 40.0, "gravity": 0.2, "damping": [0.3, 0.5],
		"size": [6.0, 12.0], "emit": {"box": Vector3(30, 1, 2)}, "offset": Vector3(0, -22, 3), "colour": "MIST", "alpha": 0.32,
		"grow": "grow", "near_m": 10.0, "lod_m": 600.0, "low": 0.5,
		"impostor": {"size": 70.0, "alpha": 0.25, "colour": "MIST", "lift": -16.0}},
	"lm_penstock_vent": {"attach": "anchor", "shape": "dot", "blend": "mix", "pulse": [2.6, 1.3],
		"max": 36, "life": 2.6, "speed": [7.0, 11.0], "dir": Vector3(1, 0.35, 0), "spread": 9.0, "gravity": 0.6, "damping": [1.5, 2.5],
		"size": [1.8, 6.3], "emit": {"sphere": 0.4}, "colour": ["STEAM", "SMOKE"], "alpha": 0.85, "grow": "grow", "near_m": 4.0,
		"lod_m": 380.0, "low": 0.5, "impostor": {"size": 16.0, "alpha": 0.18, "colour": "STEAM", "lift": 2.0}},
	"lm_headframe_beam_dust": {"attach": "anchor", "shape": "dot", "blend": "add",
		"max": 50, "life": 5.0, "speed": [0.2, 0.6], "dir": Vector3.DOWN, "spread": 30.0, "gravity": -0.15, "turb": [0.5, 0.4],
		"size": [0.108, 0.252], "emit": {"box": Vector3(2.5, 12, 2.5)}, "offset": Vector3(0, -12, 0), "colour": "AMBER",
		"alpha": 0.6, "glow": 1.3, "lod_m": 160.0, "low": 0.5},
	"lm_headframe_sheave_sparks": {"attach": "anchor", "shape": "streak", "blend": "add", "width": 0.1,
		"motion": false, "pulse": [2.4, 0.35],
		"max": 24, "life": 0.6, "speed": [4.0, 9.0], "dir": Vector3(1, 0.2, 0), "spread": 35.0, "gravity": -12.0,
		"size": [0.36, 0.81], "colour": ["EMBER", "AMBER"], "alpha": 1.0, "glow": 1.6, "lod_m": 260.0, "low": 0.5},
	"lm_sinkhole_grit": {"attach": "anchor", "shape": "paper", "blend": "mix", "spin": 300.0,
		"max": 40, "life": 4.0, "speed": [0.5, 1.5], "radial": [-3.0, -2.0], "orbit": [0.05, 0.09], "gravity": -2.0,
		"size": [0.03, 0.06], "emit": {"ring": 44.0, "inner": 0.9, "height": 0.5}, "colour": ["SOOT", "LEDGER"], "pick": "random",
		"alpha": 1.0, "lod_m": 200.0, "low": 0.5, "aabb": AABB(Vector3(-60, -40, -60), Vector3(120, 60, 120))},
	"lm_island_shed": {"attach": "anchor", "shape": "paper", "blend": "mix", "spin": 240.0,
		"max": 30, "life": 6.0, "speed": [0.0, 0.5], "dir": Vector3.DOWN, "spread": 10.0, "gravity": -4.0, "damping": [0.1, 0.3],
		"size": [0.04, 0.08], "emit": {"box": Vector3(14, 0.5, 14)}, "colour": ["CHARCOAL", "RUST", "SANDSTONE"], "pick": "random",
		"alpha": 1.0, "lod_m": 380.0, "low": 0.5, "aabb": AABB(Vector3(-30, -140, -30), Vector3(60, 150, 60))},
	"lm_island_dust_trail": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 30, "life": 8.0, "speed": [0.3, 1.0], "dir": Vector3.DOWN, "spread": 15.0, "gravity": -1.4, "damping": [0.1, 0.2],
		"size": [3.0, 8.0], "emit": {"box": Vector3(12, 0.5, 12)}, "colour": "SANDSTONE", "alpha": 0.22, "grow": "grow",
		"near_m": 8.0, "lod_m": 600.0, "low": 0.5, "aabb": AABB(Vector3(-40, -160, -40), Vector3(80, 170, 80)),
		"impostor": {"size": 40.0, "alpha": 0.16, "colour": "SANDSTONE", "lift": -30.0}},
	"lm_island_tether_sparks": {"attach": "anchor", "shape": "glint", "blend": "add", "motion": false,
		"pulse": [1.8, 0.25], "max": 12, "life": 0.5, "speed": [1.0, 3.0], "spread": 180.0, "gravity": -3.0,
		"size": [0.45, 0.9], "colour": ["EMBER", "BRASS"], "alpha": 1.0, "glow": 1.5, "lod_m": 220.0, "low": 0.5},

	"relay_charge_motes": {"attach": "anchor", "shape": "dot", "blend": "add", "level": true,
		"max": 80, "life": 1.6, "speed": [0.0, 0.0], "radial": [-14.0, -12.0], "gravity": 2.0, "orbit": [0.12, 0.18],
		"size": [0.45, 0.81], "emit": {"ring": 22.0, "inner": 0.95, "height": 0.5}, "colour": "AMBER", "alpha": 1.0, "glow": 2.0,
		"lod_m": 300.0, "low": 0.5, "aabb": AABB(Vector3(-30, -5, -30), Vector3(60, 30, 60))},
	"relay_charge_column": {"attach": "anchor", "shape": "ring", "blend": "add", "level": true,
		"max": 10, "life": 1.6, "speed": [6.0, 6.0], "dir": Vector3.UP, "spread": 0.0,
		"size": [4.68, 5.76], "colour": "AMBER", "alpha": 0.85, "glow": 1.6, "grow": "fade", "lod_m": 400.0, "low": 0.5,
		"aabb": AABB(Vector3(-5, -2, -5), Vector3(10, 20, 10))},
	"relay_ring_tick": {"attach": "burst", "shape": "dot", "blend": "add",
		"max": 64, "life": 0.9, "speed": [0.0, 0.5], "dir": Vector3.UP, "spread": 20.0, "gravity": 1.5,
		"size": [0.9, 1.44], "emit": {"ring": 24.0, "inner": 0.99}, "colour": "AMBER", "alpha": 0.9, "glow": 1.4,
		"aabb": AABB(Vector3(-30, -5, -30), Vector3(60, 15, 60))},
	"relay_stake_flare": {"attach": "burst", "shape": "ring", "blend": "add",
		"max": 3, "life": 0.9, "speed": [3.0, 5.0], "dir": Vector3.UP, "spread": 0.0, "explosive": 0.7,
		"size": [7.2, 10.8], "colour": "BRASS", "alpha": 0.9, "glow": 1.5, "grow": "grow"},
	"relay_stake_sparks": {"attach": "burst", "shape": "streak", "blend": "add", "width": 0.125,
		"max": 30, "life": 0.6, "speed": [6.0, 12.0], "dir": Vector3.UP, "spread": 50.0, "gravity": -9.0,
		"size": [0.54, 1.08], "colour": ["BRASS", "EMBER"], "alpha": 1.0, "glow": 1.5},
	"relay_full_burst": {"attach": "burst", "shape": "streak", "blend": "add", "width": 0.2,
		"max": 90, "life": 1.1, "speed": [14.0, 26.0], "dir": Vector3.UP, "spread": 70.0, "gravity": -10.0,
		"size": [1.08, 2.52], "colour": ["EMBER", "AMBER", "BRASS"], "alpha": 1.0, "glow": 1.7,
		"aabb": AABB(Vector3(-30, -5, -30), Vector3(60, 45, 60))},
	"relay_full_ring": {"attach": "burst", "shape": "ring", "blend": "add",
		"max": 3, "life": 1.0, "speed": [0.0, 0.0], "spread": 0.0, "explosive": 0.8,
		"size": [40.0, 52.0], "colour": "AMBER", "alpha": 0.8, "glow": 1.4, "grow": "grow",
		"aabb": AABB(Vector3(-30, -5, -30), Vector3(60, 10, 60))},

	"mod_plenty_glints": {"attach": "camera", "shape": "glint", "blend": "add", "ambient": true,
		"max": 30, "life": 3.0, "speed": [0.3, 0.8], "spread": 180.0, "gravity": 0.2,
		"size": [0.05, 0.08], "emit": {"box": Vector3(20, 4, 20)}, "offset": Vector3(0, 0, -12), "colour": "BRASS",
		"alpha": 1.0, "glow": 1.2, "low": 0.0},
	"mod_scarce_ash": {"attach": "camera", "shape": "paper", "blend": "mix", "ambient": true, "spin": 120.0,
		"max": 40, "life": 6.0, "speed": [0.2, 0.6], "dir": Vector3.DOWN, "spread": 30.0, "gravity": -0.3, "turb": [0.8, 0.6],
		"size": [0.02, 0.05], "emit": {"box": Vector3(16, 6, 16)}, "offset": Vector3(0, 4, -10), "colour": "SOOT",
		"alpha": 0.96, "low": 0.0},
	"mod_hidden_haze": {"attach": "ball", "shape": "dot", "blend": "mix", "ambient": true,
		"max": 30, "life": 7.0, "speed": [0.1, 0.3], "spread": 180.0, "turb": [0.4, 0.2],
		"size": [5.0, 9.0], "emit": {"box": Vector3(40, 1.5, 40)}, "offset": Vector3(0, 0.5, 0), "colour": "MIST",
		"alpha": 0.32, "grow": "grow", "near_m": 6.0, "low": 0.5},
	"mod_far_flare": {"attach": "anchor", "shape": "glint", "blend": "add",
		"max": 4, "life": 1.6, "speed": [0.0, 0.0], "spread": 0.0,
		"size": [9.0, 12.6], "colour": "BRASS", "alpha": 0.8, "glow": 1.3, "grow": "puff", "lod_m": 900.0, "low": 1.0},
	"mod_announce_burst": {"attach": "burst", "shape": "paper", "blend": "mix", "ink": 0.0, "spin": 500.0,
		"max": 40, "life": 1.4, "speed": [6.0, 12.0], "dir": Vector3.UP, "spread": 65.0, "gravity": -9.0, "damping": [1.0, 2.0],
		"size": [0.05, 0.08], "colour": ["LEDGER", "BRASS", "CONFETTI_RED"], "pick": "random", "alpha": 0.72},
	"weather_dust_streaks": {"attach": "camera", "shape": "streak", "blend": "mix", "ambient": true, "width": 0.25,
		"max": 70, "life": 1.2, "speed": [12.0, 18.0], "dir": Vector3(1, -0.05, 0.3), "spread": 8.0,
		"size": [2.1, 4.5], "emit": {"box": Vector3(26, 6, 26)}, "offset": Vector3(-10, -2, -14), "colour": "SANDSTONE",
		"alpha": 0.4, "low": 0.5},
	"weather_storm_rain": {"attach": "camera", "shape": "streak", "blend": "mix", "ambient": true, "width": 0.075,
		"max": 160, "life": 0.9, "speed": [20.0, 24.0], "dir": Vector3(0.15, -1, 0.05), "spread": 3.0,
		"size": [1.2, 1.95], "emit": {"box": Vector3(18, 2, 18)}, "offset": Vector3(0, 12, -8), "colour": "RAIN",
		"alpha": 0.45, "near_m": 3.0, "low": 0.4},

	"secret_glint": {"attach": "anchor", "shape": "glint", "blend": "add",
		"max": 6, "life": 2.2, "speed": [0.1, 0.3], "dir": Vector3.UP, "spread": 40.0,
		"size": [0.63, 1.26], "emit": {"sphere": 1.2}, "colour": ["LEDGER", "AMBER"], "alpha": 0.9, "glow": 1.4,
		"grow": "puff", "lod_m": 45.0, "low": 1.0},
	"secret_found_confetti": {"attach": "burst", "shape": "paper", "blend": "mix", "ink": 1.0, "spin": 600.0,
		"max": 60, "life": 2.0, "speed": [5.0, 10.0], "dir": Vector3.UP, "spread": 50.0, "gravity": -6.0, "damping": [1.5, 2.5],
		"size": [0.2, 0.35], "colour": ["LEDGER", "BRASS", "CONFETTI_TEAL", "CONFETTI_RED"], "pick": "random", "alpha": 1.0},
	"secret_found_glints": {"attach": "burst", "shape": "glint", "blend": "add",
		"max": 16, "life": 1.0, "speed": [2.0, 5.0], "spread": 180.0, "damping": [3.0, 4.0],
		"size": [0.5, 1.0], "colour": "LEDGER", "alpha": 1.0, "glow": 1.5, "grow": "puff"},

	"camp_fire_embers": {"attach": "anchor", "shape": "dot", "blend": "add",
		"max": 40, "life": 2.4, "speed": [1.0, 2.2], "spread": 18.0, "gravity": 0.8, "turb": [1.2, 0.8],
		"size": [0.018, 0.042], "emit": {"sphere": 0.5}, "colour": ["EMBER", "RUST", "EMBER"], "alpha": 1.0, "glow": 1.6,
		"lod_m": 120.0, "low": 0.5},
	"camp_generator_soot": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 5, "life": 1.6, "speed": [0.9, 1.6], "dir": Vector3(0.3, 1, 0), "spread": 10.0, "gravity": Vector3(0.3, -0.2, 0.0), "turb": [0.5, 0.4],
		"size": [0.012, 0.03], "colour": "SMOKE", "alpha": 0.45, "lod_m": 70.0, "low": 0.5},

	"kiln_ash": {"attach": "camera", "shape": "dot", "blend": "mix", "ambient": true,
		"max": 60, "life": 9.0, "speed": [0.1, 0.4], "dir": Vector3(0.6, -1, 0.2), "spread": 50.0, "gravity": -0.05, "turb": [0.9, 0.4],
		"size": [0.018, 0.042], "emit": {"box": Vector3(16, 7, 16)}, "offset": Vector3(0, 2, -11), "colour": "ASH",
		"alpha": 0.7, "low": 0.3},
	"kiln_fire_motes": {"attach": "anchor", "shape": "dot", "blend": "add",
		"max": 44, "life": 3.6, "speed": [1.6, 3.6], "spread": 14.0, "gravity": 0.7, "turb": [1.4, 0.7],
		"size": [0.03, 0.075], "emit": {"box": Vector3(5, 0.3, 3)}, "colour": ["EMBER", "RUST", "EMBER"], "alpha": 1.0, "glow": 1.6,
		"lod_m": 160.0, "low": 0.4},
	"kiln_pool_steam": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 16, "life": 4.5, "speed": [0.5, 1.2], "spread": 22.0, "gravity": 0.12, "damping": [0.1, 0.3], "turb": [0.7, 0.35],
		"size": [1.8, 4.2], "emit": {"box": Vector3(7, 0.2, 2.5)}, "colour": "NIGHT_STEAM", "alpha": 0.26, "grow": "grow",
		"lod_m": 150.0, "low": 0.5},
	"kiln_lamp_moths": {"attach": "anchor", "shape": "dot", "blend": "mix",
		"max": 6, "life": 6.0, "speed": [0.3, 0.6], "spread": 180.0, "orbit": [0.25, 0.45], "turb": [2.0, 2.0],
		"size": [0.035, 0.055], "emit": {"sphere": 0.8}, "colour": "LEDGER", "alpha": 1.0, "lod_m": 45.0, "low": 0.0},
	"track_mist": {"attach": "camera", "shape": "dot", "blend": "mix", "ambient": true,
		"max": 60, "life": 9.0, "speed": [0.15, 0.45], "dir": Vector3(1, 0, 0.4), "spread": 25.0,
		"size": [3.0, 6.0], "emit": {"box": Vector3(34, 1.2, 30)}, "offset": Vector3(0, -5.5, -26), "colour": "GREY_MIST",
		"alpha": 0.2, "grow": "grow", "low": 0.4},
	"track_dust": {"attach": "camera", "shape": "dot", "blend": "mix", "ambient": true,
		"max": 40, "life": 7.0, "speed": [0.05, 0.2], "spread": 180.0, "gravity": -0.01, "turb": [0.7, 0.5],
		"size": [0.012, 0.022], "emit": {"box": Vector3(12, 5, 12)}, "offset": Vector3(0, -0.5, -8), "colour": "LEDGER",
		"alpha": 0.8, "low": 0.0},

	"title_shaft_dust": {"attach": "anchor", "shape": "dot", "blend": "add",
		"max": 80, "life": 9.0, "speed": [0.05, 0.15], "spread": 180.0, "turb": [0.3, 0.3],
		"size": [0.03, 0.07], "emit": {"box": Vector3(1.6, 4.0, 1.6)}, "colour": "LEDGER", "alpha": 0.7, "glow": 1.2,
		"near_m": 0.6, "low": 0.5},
	"title_slam_lines": {"attach": "burst", "shape": "streak", "blend": "mix", "width": 0.1,
		"max": 40, "life": 0.35, "speed": [22.0, 30.0], "dir": Vector3(0, 0, 1), "spread": 180.0, "damping": [20.0, 30.0],
		"size": [1.2, 2.4], "emit": {"sphere": 1.0}, "colour": "LEDGER", "alpha": 1.0, "near_m": 0.6},
	"title_slam_puffs": {"attach": "burst", "shape": "dot", "blend": "mix", "ink": 1.0,
		"max": 14, "life": 0.7, "speed": [3.0, 6.0], "spread": 180.0, "damping": [6.0, 8.0],
		"size": [0.5, 1.0], "emit": {"ring": 1.2, "inner": 0.8}, "colour": "LEDGER", "alpha": 1.0, "grow": "puff", "near_m": 0.6},

	"summary_win_confetti": {"attach": "anchor", "shape": "paper", "blend": "mix", "ink": 1.0, "spin": 420.0,
		"max": 90, "life": 4.0, "speed": [0.5, 1.5], "dir": Vector3.DOWN, "spread": 25.0, "gravity": -1.4, "turb": [1.0, 0.8],
		"size": [0.08, 0.16], "emit": {"box": Vector3(4, 0.2, 2)}, "offset": Vector3(0, 3.5, 0),
		"colour": ["LEDGER", "BRASS", "CONFETTI_TEAL", "CONFETTI_RED", "COPPER"], "pick": "random", "alpha": 1.0,
		"near_m": 0.6, "low": 0.5},
	"summary_win_popper": {"attach": "burst", "shape": "paper", "blend": "mix", "ink": 1.0, "spin": 700.0,
		"max": 50, "life": 2.2, "speed": [6.0, 10.0], "dir": Vector3(0, 1, 0.3), "spread": 30.0, "gravity": -5.0, "damping": [1.5, 2.0],
		"size": [0.08, 0.15], "colour": ["LEDGER", "BRASS", "CONFETTI_TEAL", "CONFETTI_RED"], "pick": "random", "alpha": 1.0,
		"near_m": 0.6},
	"summary_win_sparks": {"attach": "burst", "shape": "glint", "blend": "add",
		"max": 14, "life": 0.9, "speed": [2.0, 4.0], "spread": 180.0, "damping": [3.0, 4.0],
		"size": [0.2, 0.4], "colour": "BRASS", "alpha": 1.0, "glow": 1.5, "grow": "puff", "near_m": 0.6},
	"summary_loss_ledger": {"attach": "anchor", "shape": "paper", "blend": "mix", "ink": 0.6, "spin": 60.0,
		"max": 8, "life": 7.0, "speed": [0.05, 0.15], "dir": Vector3.DOWN, "spread": 20.0, "gravity": -0.25, "turb": [0.4, 0.3],
		"size": [0.3, 0.42], "emit": {"box": Vector3(3, 0.2, 1)}, "offset": Vector3(0, 3.2, 0), "colour": "LEDGER", "alpha": 1.0,
		"near_m": 0.6, "low": 1.0},
	"summary_loss_cloud": {"attach": "anchor", "shape": "dot", "blend": "mix", "ink": 1.0,
		"max": 7, "life": 30.0, "speed": [0.0, 0.05], "spread": 180.0,
		"size": [0.7, 1.1], "emit": {"box": Vector3(0.7, 0.1, 0.25)}, "offset": Vector3(0, 3.3, 0), "colour": "SLATE",
		"alpha": 1.0, "grow": "const", "near_m": 0.6, "low": 1.0},
	"summary_loss_rain": {"attach": "anchor", "shape": "streak", "blend": "mix", "width": 0.12,
		"max": 30, "life": 0.5, "speed": [5.0, 6.0], "dir": Vector3.DOWN, "spread": 1.0,
		"size": [0.35, 0.5], "emit": {"box": Vector3(0.55, 0.05, 0.2)}, "offset": Vector3(0, 3.0, 0), "colour": "RAIN",
		"alpha": 0.85, "near_m": 0.6, "low": 1.0},
}

const SETS := {
	"dig": ["dig_haze", "dig_lamp_specks"],
	"kiln_night": ["kiln_ash"],
	"track_grey": ["track_mist", "track_dust"],
	"kiln_fire": ["kiln_fire_motes"],
	"kiln_pool": ["kiln_pool_steam"],
	"kiln_lamp": ["kiln_lamp_moths"],
	"cave": [],	# neither leaves nor dust hang in a cave's air
	"highdraft": ["hd_wind_streaks", "hd_cloud_wisps", "hd_ice_glints"],
	"spill_falls": ["spill_falls_spray", "spill_falls_mist"],
	"spill_pipe": ["spill_pipe_drip"],
	"spill_pool": ["spill_ripples"],
	"spill_wake": ["spill_wake_spray", "spill_wake_foam"],
	"spill_powerhouse": ["spill_powerhouse_steam", "spill_powerhouse_soot"],
	"spill_flood": ["spill_flood_foam", "spill_flood_flecks"],
	"spill_surge_head": ["spill_surge_spray", "spill_surge_foot", "spill_surge_veil", "spill_surge_mist"],
	"spill_surge_rim": ["spill_surge_jets"],
	"spill_surge_lip": ["spill_surge_drop"],
	"spill_surge_ball": ["spill_surge_past"],
	"spill_bridge": ["spill_bridge_dust"],
	"spill_surge_lift": ["spill_surge_plume", "spill_surge_fountain"],
	"dig_drill": ["dig_drill_grit", "dig_drill_sparks"],
	"dig_ledge": ["dig_rockfall", "dig_rockfall_dust"],
	"dig_vent": ["dig_vent_steam"],
	"pump_steam": ["dig_vent_steam"],	# silent: the pump has its own sounds
	"dig_lamp": ["dig_lamp_moths"],
	"cave_vent": ["dig_vent_steam"],
	# Only heard: what is seen there moves by itself.
	"ore_trolley": [],
	"still_lake": [],
	"hd_cable": ["hd_cable_flutter"],
	"landmark_dam": ["lm_dam_curtain", "lm_dam_foot_mist"],
	"landmark_penstock_tower": ["lm_penstock_vent"],
	"landmark_headframe": ["lm_headframe_beam_dust", "lm_headframe_sheave_sparks"],
	"landmark_sinkhole": ["lm_sinkhole_grit"],
	"landmark_sky_island": ["lm_island_shed", "lm_island_dust_trail", "lm_island_tether_sparks"],
	"landmark_spire": [],	# it sings and has nothing to draw
	"heat_fire": [],	# heat_view.gd draws the fires and the pools, and the air a kiln draws
	"heat_pool": [],
	"rising_air": [],	# also the dust devil of park_pit, which draws itself (dust_devil.gd)
	"isle_falls": [],	# drawn by isle_falls.gd
	"hung_cloth": [],	# drawn by the cloth itself (smash_show.gd)
	"relay": ["relay_charge_motes", "relay_charge_column"],
	"secret": ["secret_glint"],
	"camp": ["camp_fire_embers"],
	"camp_generator": ["camp_generator_soot"],
	"title": ["title_shaft_dust"],
	"summary_win": ["summary_win_confetti"],
	"summary_loss": ["summary_loss_ledger", "summary_loss_cloud", "summary_loss_rain"],
	"mod_far": ["mod_far_flare"],
}

const DRESSING := {
	"dig_lamp_motion": {"low": 0.0},
	"dig_cut_grit": {"low": 0.0},
	"dig_spent": {"colour": "SLATE"},
	"hd_thermal_motes": {"low": 1.0 / 3.0, "preset": "air_motes"},
	"hd_thermal_streaks": {"low": 1.0 / 3.0, "preset": "air_streaks"},
	"hd_thermal_edge": {"colour": "VERDIGRIS"},
	"hd_thermal_idle": {"alpha": 0.72},
	"hd_thermal_occupied": {"alpha": 0.92},
	"hd_cloud_drift": {"low": 0.5},
	"hd_net_ring": {"colour": "SAND", "reduced": 0.0},
	"hd_net_dust": {"reduced": 0.0},
}

const OVERLAYS := {
	"plenty": ["mod_plenty_glints"],
	"scarce": ["mod_scarce_ash"],
	"hidden": ["mod_hidden_haze"],
	"dust": ["weather_dust_streaks"],
	"storm_build": ["weather_storm_rain"],
}

const HOOKS := {
	"ball_splash": {"effects": ["spill_splash_crown", "spill_splash_ring"]},
	"surge_splash": {"effects": ["spill_surge_crown"]},
	"pool_splash": {"effects": ["spill_splash_crown"]},
	"cave_splash": {"effects": ["spill_splash_crown"]},
	"water_burst": {"effects": ["spill_burst_drops", "spill_burst_skirt"]},
	"drum_blast": {"effects": ["drum_fire", "drum_sparks", "drum_smoke"]},
	"drum_blink": {"effects": ["drum_blink"]},
	"relay_quarter": {"effects": ["relay_ring_tick"]},
	"relay_stake": {"effects": ["relay_stake_flare", "relay_stake_sparks"]},
	"relay_full": {"effects": ["relay_full_burst", "relay_full_ring"]},
	"modifier_shown": {"effects": ["mod_announce_burst"]},
	"secret_found": {"effects": ["secret_found_confetti", "secret_found_glints"]},
	"find_taken": {"effects": ["secret_found_confetti", "secret_found_glints"]},
	"camp_stove": {"effects": []},
	"camp_cup": {"effects": []},
	"camp_clock": {"effects": []},
	"camp_tin": {"effects": []},
	"headframe_creak": {"effects": []},
	"title_slam": {"effects": ["title_slam_lines", "title_slam_puffs"]},
	"summary_win": {"effects": ["summary_win_popper", "summary_win_sparks"]},
}

const GRAIN_DEFAULT := {"amount": [0.85, 1.0], "size": [0.92, 1.08], "speed": [0.92, 1.08]}
const GRAIN := {
	"kiln_fire_motes": {"amount": [0.45, 1.0], "size": [0.85, 1.2], "speed": [0.75, 1.25], "wind_deg": 20.0},
	"kiln_pool_steam": {"amount": [0.5, 1.0], "size": [0.8, 1.3], "speed": [0.7, 1.3], "wind_deg": 35.0},
	"track_mist": {"amount": [0.6, 1.0], "size": [0.8, 1.25], "speed": [0.6, 1.4], "wind_deg": 40.0},
	"spill_mist": {"amount": [0.55, 1.0], "size": [0.8, 1.25], "speed": [0.6, 1.5], "wind_deg": 40.0, "tint": ["SPRAY", 0.5]},
	"spill_midges": {"amount": [0.3, 1.0], "size": [0.85, 1.2], "speed": [0.7, 1.4]},
	"spill_falls_spray": {"amount": [0.75, 1.0], "size": [0.85, 1.2], "speed": [0.85, 1.2], "tint": ["SPRAY", 0.4]},
	"spill_falls_mist": {"amount": [0.6, 1.0], "size": [0.8, 1.25], "wind_deg": 30.0, "tint": ["SPRAY", 0.4]},
	"lm_dam_curtain": {"amount": [0.7, 1.0], "size": [0.9, 1.15], "speed": [0.8, 1.25], "tint": ["SPRAY", 0.35]},
	"lm_dam_foot_mist": {"amount": [0.55, 1.0], "size": [0.8, 1.3], "wind_deg": 35.0, "tint": ["SPRAY", 0.4]},
	"lm_penstock_vent": {"amount": [0.7, 1.0], "size": [0.85, 1.2], "speed": [0.8, 1.2], "wind_deg": 25.0, "pulse": [0.75, 1.35]},
	"spill_wake_spray": {"amount": [0.8, 1.0], "size": [0.85, 1.2], "speed": [0.85, 1.2], "tint": ["SPRAY", 0.3]},
	"spill_wake_foam": {"amount": [0.7, 1.0], "size": [0.8, 1.25]},
	"spill_powerhouse_steam": {"amount": [0.65, 1.0], "size": [0.8, 1.3], "speed": [0.8, 1.25], "wind_deg": 35.0,
		"tint": ["SMOKE", 0.35], "pulse": [0.7, 1.4]},
	"spill_powerhouse_soot": {"amount": [0.3, 1.0], "size": [0.8, 1.3], "wind_deg": 45.0},
	"spill_flood_foam": {"amount": [0.7, 1.0], "size": [0.8, 1.25], "tint": ["SANDSTONE", 0.25]},
	"spill_flood_flecks": {"amount": [0.6, 1.0], "size": [0.85, 1.2], "speed": [0.8, 1.3], "tint": ["SANDSTONE", 0.3]},
}

const SOUNDS := {
	"ball_splash": {"file": "spill_splash", "play": "once", "db": -2.0, "unit_m": 10.0, "reach_m": 70.0},
	"surge_splash": {"file": "spill_splash", "play": "once", "db": -2.0, "unit_m": 10.0, "reach_m": 70.0},
	"pool_splash": {"file": "spill_splash", "play": "once", "pitch": 0.9, "db": -3.0, "unit_m": 10.0, "reach_m": 70.0},
	"cave_splash": {"file": "cave_splash", "play": "once", "db": -3.0, "unit_m": 10.0, "reach_m": 70.0},
	"water_burst": {"file": "spill_splash", "play": "once", "db": 4.0, "unit_m": 16.0, "reach_m": 130.0},
	"spill_wake": {"file": "spill_wake", "play": "loop", "db": -4.0, "unit_m": 10.0, "reach_m": 60.0},
	"spill_falls": {"file": "spill_falls", "play": "loop", "db": 0.0, "unit_m": 12.0, "reach_m": 110.0},
	"landmark_dam": {"file": "dam_curtain", "play": "loop", "db": 2.0, "unit_m": 40.0, "reach_m": 320.0, "at": Vector3(0, -22, 3)},
	"spill_powerhouse": {"file": "steam_breath", "play": "pulse", "pulse_of": "spill_powerhouse_steam", "db": -8.0,
		"unit_m": 10.0, "reach_m": 90.0},
	"landmark_penstock_tower": {"file": "penstock_vent", "play": "pulse", "pulse_of": "lm_penstock_vent", "db": -2.0,
		"unit_m": 30.0, "reach_m": 260.0},
	# The great places (tools/sound/places.py), a little under the dam.
	"dig_vent": {"file": "place_vent", "play": "loop", "db": 0.0, "quiet_db": -14.0, "unit_m": 12.0, "reach_m": 110.0},
	"landmark_sky_island": {"file": "place_sky_island", "play": "loop", "db": -0.5, "unit_m": 34.0, "reach_m": 260.0},
	"landmark_spire": {"file": "place_spire", "play": "loop", "db": -1.0, "unit_m": 40.0, "reach_m": 320.0},
	"hd_cable": {"file": "place_cable", "play": "loop", "db": -1.0, "unit_m": 14.0, "reach_m": 60.0},
	"heat_fire": {"file": "place_fire", "play": "loop", "db": 0.0, "unit_m": 13.0, "reach_m": 90.0},
	"heat_pool": {"file": "place_pool", "play": "loop", "db": -1.0, "unit_m": 11.0, "reach_m": 75.0},
	"rising_air": {"file": "place_rising_air", "play": "loop", "db": 0.0, "quiet_db": -14.0, "unit_m": 18.0, "reach_m": 130.0},
	"isle_falls": {"file": "place_isle_falls", "play": "loop", "db": 0.0, "unit_m": 55.0, "reach_m": 330.0},
	"hung_cloth": {"file": "place_sails", "play": "loop", "db": 0.0, "unit_m": 12.0, "reach_m": 90.0},
	"camp": {"file": "camp_fire", "play": "loop", "db": 4.5, "unit_m": 7.0, "reach_m": 60.0},
	"camp_generator": {"file": "camp_generator", "play": "loop", "db": -0.5, "unit_m": 6.0, "reach_m": 55.0},
	"camp_stove": {"file": "camp_stove", "play": "once", "db": -4.0, "unit_m": 7.0, "reach_m": 45.0},
	"camp_cup": {"file": "camp_cup", "play": "once", "db": -3.0, "unit_m": 3.0, "reach_m": 20.0},
	"camp_clock": {"file": "camp_clock", "play": "once", "db": 0.0, "unit_m": 4.0, "reach_m": 30.0},
	"camp_tin": {"file": "camp_tin", "play": "once", "db": 0.0, "unit_m": 5.0, "reach_m": 30.0},
	"spill_flood": {"file": "flood_foam", "play": "loop", "db": 0.0, "quiet_db": -10.0, "unit_m": 14.0, "reach_m": 100.0},
	"spill_surge_head": {"file": "dam_curtain", "play": "loop", "db": 3.0, "quiet_db": -12.0, "unit_m": 34.0, "reach_m": 300.0},
	"spill_surge_lip": {"file": "spill_falls", "play": "loop", "db": 0.0, "quiet_db": -8.0, "unit_m": 14.0, "reach_m": 120.0},
	"spill_surge_ball": {"file": "spill_wake", "play": "loop", "db": 1.0, "quiet_db": -8.0, "unit_m": 10.0, "reach_m": 60.0},
	"spill_surge_lift": {"file": "spill_falls", "play": "loop", "db": 2.0, "quiet_db": -10.0, "unit_m": 22.0, "reach_m": 160.0},
	"landmark_headframe": {"file": "headframe_rope", "play": "loop", "db": -3.0, "unit_m": 30.0, "reach_m": 240.0},
	"headframe_creak": {"file": "headframe_creak", "play": "once", "db": -5.0, "unit_m": 30.0, "reach_m": 240.0},
	"landmark_sinkhole": {"file": "sinkhole_breath", "play": "loop", "db": -3.0, "unit_m": 40.0, "reach_m": 200.0},
	"cave_vent": {"file": "cave_vent", "play": "loop", "db": -8.0, "unit_m": 8.0, "reach_m": 70.0},
	"ore_trolley": {"file": "ore_trolley", "play": "loop", "db": -2.0, "unit_m": 14.0, "reach_m": 110.0},
	"still_lake": {"file": "lake_lap", "play": "loop", "db": -6.0, "unit_m": 8.0, "reach_m": 45.0},
}

const AMBIENT_CEILING := 330
const ANCHOR_SLOTS := 6
const ANCHOR_CEILING := 760


static func _hydrate_place(raw: Dictionary) -> Dictionary:
	var out := raw.duplicate(true)
	for key in ["local", "offset"]:
		if out.get(key) is Array and (out[key] as Array).size() == 3:
			var a: Array = out[key]
			out[key] = Vector3(float(a[0]), float(a[1]), float(a[2]))
	return out


static func for_park(map_id: String) -> Dictionary:
	if map_id == "":
		return {}
	if _park_fx.has(map_id):
		return (_park_fx[map_id] as Dictionary).duplicate(true)
	var path := "res://assets/park/%s/world_fx.json" % map_id
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {}
	var out := (parsed as Dictionary).duplicate(true)
	var places := []
	for p in out.get("places", []):
		if p is Dictionary:
			places.append(_hydrate_place(p))
	out["places"] = places
	_park_fx[map_id] = out
	return out.duplicate(true)


static func air_set_for_park(map_id: String) -> String:
	return String(for_park(map_id).get("air_set", ""))


static func places_for_park(map_id: String, mount := "scenery") -> Array:
	var places: Array = for_park(map_id).get("places", [])
	return places.filter(func(spot): return spot.get("mount", "scenery") == mount)


static func world_sets() -> Dictionary:
	var out := {}
	for row in ParkDefs.DEFS:
		var w := int(row["world"])
		if out.has(w):
			continue
		var s := air_set_for_park(String(row["map"]))
		if s != "":
			out[w] = s
	return out


static func all_sets() -> Dictionary:
	if not _sets.is_empty():
		return _sets
	var out := SETS.duplicate(true)
	for row in ParkDefs.DEFS:
		var park_sets: Dictionary = for_park(String(row["map"])).get("sets", {})
		for set_id in park_sets:
			out[set_id] = park_sets[set_id]
	for emitters in out.values():
		emitters.make_read_only()
	out.make_read_only()
	_sets = out
	return _sets


static func spill_places() -> Array:
	var out := []
	for row in ParkDefs.DEFS:
		out.append_array(places_for_park(String(row["map"])))
	return out


static func colour(name: String) -> Color:
	if KIT.has(name):
		return KIT[name]
	var named: Dictionary = (Palette as Script).get_script_constant_map()
	return named.get(name, Palette.SAND)


static func colour_names(id: String) -> Array:
	var c = SPECS[id].get("colour", "SAND")
	return c if c is Array else [c]
