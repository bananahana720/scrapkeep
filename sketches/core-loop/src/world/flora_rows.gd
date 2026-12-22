extends RefCounted

# A species: its model, how far each step of detail reaches in metres, how it
# moves and how wide the litter at its foot lies. One that is painted on other
# sheets than w1_leaf and w1_bark names its "atlas" and "bark". A tree that
# sheds names how many leaves are in the air under it and the crown they let go
# from, [out to this radius, above this height, below this one]; "fallen" is how
# yellow those leaves are.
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
	"sagebrush": {"model": "res://assets/plants/w1_sagebrush_a.glb", "reach": [30.0, 260.0],
		"sway": 0.05, "flutter": 0.005, "bend": 0.35, "litter": 0.8, "tint": Color(1.55, 1.38, 1.02)},
	"bunchgrass": {"model": "res://assets/plants/w1_bunchgrass_a.glb", "reach": [16.0, 45.0, 170.0],
		"sway": 0.11, "flutter": 0.007, "bend": 0.55, "litter": 0.5, "tint": Color(1.75, 1.38, 0.82)},
	"cottonwood": {"model": "res://assets/plants/w1_cottonwood_a.glb", "reach": [60.0, 700.0],
		"sway": 0.14, "flutter": 0.025, "bend": 0.0, "litter": 4.5, "tint": Color(1.22, 1.24, 1.08),
		"atlas": "w1_broad", "bark": "w1_bark_grey", "drop": 30, "crown": [7.0, 5.0, 13.0], "fallen": 1.0},
	"rabbitbrush": {"model": "res://assets/plants/w1_rabbitbrush_a.glb", "reach": [25.0, 70.0, 220.0],
		"sway": 0.05, "flutter": 0.004, "bend": 0.4, "litter": 0.7, "tint": Color(1.6, 1.5, 1.2),
		"atlas": "w1_broad"},
}

# Park prop kinds that were plants. The park props draw none of them; their
# layouts stay as pinned, and what grows is what STANDS places.
const RETIRED_PROPS := ["bursage", "cave_fern", "cholla", "desert_scrub", "grass_tufts", "manzanita",
	"pine_sapling", "prickly_pear", "rabbitbrush", "rebar_bloom", "reed_clump", "saltbush", "yucca"]

# map title: [species, x, z, turn in degrees, size]
const STANDS := {
	"park_dam": [
		["juniper", 160.0, -343.0, 20.0, 1.0],
		["sagebrush", 157.8, -343.0, 115.0, 1.0],
		["bunchgrass", 159.8, -346.0, 250.0, 1.0],
	],
}
