extends RefCounted

# A species: its model, how far each step of detail reaches in metres, how it
# moves and how wide the litter at its foot lies. A tree that sheds names how
# many leaves are in the air under it and the crown they let go from:
# [out to this radius, above this height, below this one].
const SPECIES := {
	"juniper": {"model": "res://assets/plants/w1_juniper_a.glb", "reach": [45.0, 600.0],
		"sway": 0.085, "flutter": 0.007, "bend": 0.0, "litter": 1.9, "tint": Color(1.86, 1.78, 1.56),
		"drop": 12, "crown": [2.2, 1.2, 3.2]},
	"sagebrush": {"model": "res://assets/plants/w1_sagebrush_a.glb", "reach": [30.0, 260.0],
		"sway": 0.05, "flutter": 0.005, "bend": 0.35, "litter": 0.8, "tint": Color(1.55, 1.38, 1.02)},
	"bunchgrass": {"model": "res://assets/plants/w1_bunchgrass_a.glb", "reach": [16.0, 45.0, 170.0],
		"sway": 0.11, "flutter": 0.007, "bend": 0.55, "litter": 0.5, "tint": Color(1.75, 1.38, 0.82)},
}

# map title: [species, x, z, turn in degrees, size]
const STANDS := {
	"park_dam": [
		["juniper", 160.0, -343.0, 20.0, 1.0],
		["sagebrush", 157.8, -343.0, 115.0, 1.0],
		["bunchgrass", 159.8, -346.0, 250.0, 1.0],
	],
}
