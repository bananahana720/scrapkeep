extends RefCounted

# A species: its model, how far each step of detail reaches in metres, how it
# moves and how wide the litter at its foot lies. One that is painted on other
# sheets than w1_leaf and w1_bark names its "atlas" and "bark". A tree that
# sheds names how many leaves are in the air under it and the crown they let go
# from, [out to this radius, above this height, below this one]; "fallen" is how
# yellow those leaves are. A shrub that "breaks" under a fast ball names its
# half width in metres at size 1. A cactus names "knock", its
# trunk's radius, and "loose", the species of the arm a ball at speed takes off at
# "pivot" (one that "falls" goes over whole). A "low" plant may stand under a
# trough: a ball and the eye pass over it.
const SPECIES := {
	"juniper": {"model": "res://assets/plants/w1_juniper_a.glb", "reach": [45.0, 600.0],
		"sway": 0.085, "flutter": 0.007, "bend": 0.0, "litter": 1.9, "tint": Color(1.86, 1.78, 1.56),
		"drop": 12, "crown": [2.2, 1.2, 3.2]},
	"juniper_leaning": {"model": "res://assets/plants/w1_juniper_b.glb", "reach": [45.0, 600.0],
		"sway": 0.075, "flutter": 0.007, "bend": 0.0, "litter": 1.8, "tint": Color(1.86, 1.78, 1.56),
		"drop": 10, "crown": [2.2, 1.0, 2.8]},
	"juniper_broken": {"model": "res://assets/plants/w1_juniper_c.glb", "reach": [45.0, 600.0],
		"sway": 0.07, "flutter": 0.007, "bend": 0.0, "litter": 1.7, "tint": Color(1.86, 1.78, 1.56),
		"drop": 8, "crown": [1.8, 0.9, 2.2]},
	"sagebrush": {"breaks": 0.55, "model": "res://assets/plants/w1_sagebrush_a.glb", "reach": [30.0, 260.0],
		"sway": 0.05, "flutter": 0.005, "bend": 0.35, "litter": 0.8, "tint": Color(1.55, 1.38, 1.02)},
	"bunchgrass": {"low": true, "model": "res://assets/plants/w1_bunchgrass_a.glb", "reach": [16.0, 45.0, 170.0],
		"sway": 0.11, "flutter": 0.007, "bend": 0.55, "litter": 0.5, "tint": Color(1.75, 1.38, 0.82)},
	"reeds": {"model": "res://assets/plants/w1_reeds_a.glb", "reach": [24.0, 70.0, 220.0],
		"sway": 0.13, "flutter": 0.008, "bend": 0.55, "litter": 0.6, "tint": Color(1.2, 1.32, 0.98)},
	"cottonwood": {"model": "res://assets/plants/w1_cottonwood_a.glb", "reach": [60.0, 700.0],
		"sway": 0.14, "flutter": 0.025, "bend": 0.0, "litter": 4.5, "tint": Color(1.22, 1.24, 1.08),
		"atlas": "w1_broad", "bark": "w1_bark_grey", "drop": 30, "crown": [7.0, 5.0, 13.0], "fallen": 1.0},
	"saguaro": {"knock": 0.42, "loose": "saguaro_arm", "pivot": [0.39, 3.4, 0.09], "model": "res://assets/plants/w1_saguaro_a.glb", "reach": [35.0, 120.0, 600.0],
		"sway": 0.0, "flutter": 0.0, "bend": 0.0, "litter": 0.0, "tint": Color(1.0, 1.0, 1.0), "bark": "w1_saguaro"},
	"saguaro_two": {"knock": 0.4, "loose": "saguaro_two_arm", "pivot": [0.23, 4.0, -0.37], "model": "res://assets/plants/w1_saguaro_b.glb", "reach": [35.0, 120.0, 600.0],
		"sway": 0.0, "flutter": 0.0, "bend": 0.0, "litter": 0.0, "tint": Color(1.0, 1.0, 1.0), "bark": "w1_saguaro"},
	"saguaro_dead": {"knock": 0.44, "loose": "saguaro_dead_arm", "pivot": [-0.22, 4.8, -0.4], "model": "res://assets/plants/w1_saguaro_c.glb", "reach": [35.0, 120.0, 600.0],
		"sway": 0.0, "flutter": 0.0, "bend": 0.0, "litter": 0.0, "tint": Color(1.0, 1.0, 1.0), "bark": "w1_saguaro"},
	"saguaro_young": {"knock": 0.25, "falls": true, "model": "res://assets/plants/w1_saguaro_young.glb", "reach": [20.0, 90.0, 320.0],
		"sway": 0.0, "flutter": 0.0, "bend": 0.0, "litter": 0.0, "tint": Color(1.0, 1.0, 1.0), "bark": "w1_saguaro"},
	"saguaro_arm": {"limb": true, "model": "res://assets/plants/w1_saguaro_a_arm.glb", "reach": [35.0, 120.0, 600.0],
		"sway": 0.0, "flutter": 0.0, "bend": 0.0, "litter": 0.0, "tint": Color(1.0, 1.0, 1.0), "bark": "w1_saguaro"},
	"saguaro_two_arm": {"limb": true, "model": "res://assets/plants/w1_saguaro_b_arm.glb", "reach": [35.0, 120.0, 600.0],
		"sway": 0.0, "flutter": 0.0, "bend": 0.0, "litter": 0.0, "tint": Color(1.0, 1.0, 1.0), "bark": "w1_saguaro"},
	"saguaro_dead_arm": {"limb": true, "model": "res://assets/plants/w1_saguaro_c_arm.glb", "reach": [35.0, 120.0, 600.0],
		"sway": 0.0, "flutter": 0.0, "bend": 0.0, "litter": 0.0, "tint": Color(1.0, 1.0, 1.0), "bark": "w1_saguaro"},
	"rabbitbrush": {"breaks": 0.55, "model": "res://assets/plants/w1_rabbitbrush_a.glb", "reach": [25.0, 70.0, 220.0],
		"sway": 0.05, "flutter": 0.004, "bend": 0.4, "litter": 0.7, "tint": Color(1.6, 1.5, 1.2),
		"atlas": "w1_broad"},
	# The Pit's: what the diggers have not yet killed off has died by itself.
	"deadbrush": {"breaks": 0.55, "model": "res://assets/plants/w2_deadbrush_a.glb", "reach": [30.0, 240.0],
		"sway": 0.04, "flutter": 0.004, "bend": 0.4, "litter": 0.0, "tint": Color(1.5, 1.32, 1.1)},
	"deadgrass": {"low": true, "model": "res://assets/plants/w1_bunchgrass_a.glb", "reach": [16.0, 45.0, 170.0],
		"sway": 0.08, "flutter": 0.005, "bend": 0.55, "litter": 0.0, "tint": Color(1.3, 1.2, 1.02)},
	# The Sinkhole's, where the light falls in. "lies" tips a plant to the slope
	# it grows on.
	"fern": {"model": "res://assets/plants/w2_fern_a.glb", "reach": [22.0, 120.0],
		"sway": 0.012, "flutter": 0.002, "bend": 0.45, "litter": 0.0, "tint": Color(1.0, 1.0, 1.0), "atlas": "w2_cave"},
	"fern_dry": {"model": "res://assets/plants/w2_fern_b.glb", "reach": [22.0, 120.0],
		"sway": 0.012, "flutter": 0.002, "bend": 0.45, "litter": 0.0, "tint": Color(1.0, 0.94, 0.86), "atlas": "w2_cave"},
	"moss": {"low": true, "model": "res://assets/plants/w2_moss_a.glb", "reach": [30.0, 160.0],
		"sway": 0.0, "flutter": 0.0, "bend": 0.0, "litter": 0.0, "tint": Color(1.0, 1.0, 1.0), "atlas": "w2_cave", "lies": true},
	"roots": {"model": "res://assets/plants/w2_roots_a.glb", "reach": [90.0, 420.0],
		"sway": 0.3, "flutter": 0.006, "bend": 0.0, "litter": 0.0, "tint": Color(1.0, 1.0, 1.0), "atlas": "w2_cave",
		"bark": "w2_root"},
	# The high ledges': what one wind and very little water leave.
	"pine": {"model": "res://assets/plants/w3_pine_a.glb", "reach": [45.0, 160.0, 900.0],
		"sway": 0.07, "flutter": 0.006, "bend": 0.0, "litter": 1.5, "tint": Color(1.95, 1.9, 1.55)},
	"pine_low": {"model": "res://assets/plants/w3_pine_b.glb", "reach": [35.0, 120.0, 600.0],
		"sway": 0.06, "flutter": 0.006, "bend": 0.0, "litter": 1.1, "tint": Color(1.95, 1.9, 1.55)},
	"cushion": {"low": true, "model": "res://assets/plants/w3_cushion_a.glb", "reach": [22.0, 110.0],
		"sway": 0.0, "flutter": 0.001, "bend": 0.15, "litter": 0.55, "tint": Color(0.92, 1.16, 1.14), "lies": true},
	"ledge_grass": {"model": "res://assets/plants/w1_bunchgrass_a.glb", "reach": [16.0, 45.0, 170.0],
		"sway": 0.16, "flutter": 0.008, "bend": 0.55, "litter": 0.3, "tint": Color(1.65, 1.5, 1.15)},
	"ledge_bush": {"breaks": 0.55, "model": "res://assets/plants/w1_sagebrush_a.glb", "reach": [30.0, 260.0],
		"sway": 0.08, "flutter": 0.006, "bend": 0.35, "litter": 0.6, "tint": Color(1.45, 1.35, 1.12)},
}

# Park prop kinds that were plants. The park props draw none of them; their
# layouts stay as pinned, and what grows is what STANDS places.
const RETIRED_PROPS := ["bursage", "cave_fern", "cholla", "desert_scrub", "grass_tufts", "manzanita",
	"pine_sapling", "prickly_pear", "rabbitbrush", "rebar_bloom", "reed_clump", "saltbush", "yucca"]

# A park's plants are the rows of its flora.json: [species, x, z, turn in
# degrees, size], and for what hangs, how many metres over the ground it hangs from.
const STANDS_FILE := "res://assets/park/%s/flora.json"
