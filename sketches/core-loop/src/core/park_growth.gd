extends RefCounted

# What grows in a park where that is not as its ground has it. A row goes with the park, not with the ground, which other
# places wear too. `turf`: its thin and its deep soil, in linear light. `leaves` and `bark`: the plants' own colours times these.
# `struck`: trees that lightning has burnt to charcoal, [kind of burnt_trees.gd, x, z, turn in degrees, size], off every way.
# `on_way`: some of those that stand where the ball comes by first. `stakes`: burnt stakes along both edges of a way,
# [from x, z, to x, z, metres to the side, metres apart]. `kit`: how the fire left what people built there, by the name of a
# material (burnt_kit.gd): its own colour times this.
const ROWS := {
	# Lightning has burnt the grass here, and so nobody takes the Crown for the Hanging Isles.
	"park_crown": {"turf": [Vector3(0.240, 0.238, 0.203), Vector3(0.200, 0.204, 0.180)],
			"leaves": Vector3(0.21, 0.225, 0.29), "bark": Vector3(0.5, 0.47, 0.46),
			"kit": {"wood": Vector3(0.20, 0.185, 0.19), "canvas": Vector3(0.62, 0.62, 0.66), "rope": Vector3(0.35, 0.34, 0.36), "lamp": Vector3(0.05, 0.05, 0.055)},
			"on_way": [["spike", -1.3, -668.0, 40, 0.8], ["stub", 2.5, -631.0, 200, 0.9]],
			"stakes": [[0.0, -694.0, 0.0, -566.0, 5.7, 7.0], [0.0, -306.0, 0.0, -218.0, 5.7, 7.0]],
			"struck": [
				["spike", 23.0, -649.3, 97, 0.94], ["fork", -24.2, -681.5, 72, 0.9], ["stub", -30.2, -636.4, 231, 1.18],
				["stub", -17.8, -636.0, 167, 1.07], ["fork", -24.0, -648.8, 208, 1.35], ["fork", -14.6, -654.0, 197, 0.88],
				["spike", -14.3, -670.8, 240, 1.04], ["fork", 28.2, -683.4, 345, 0.98], ["stub", 15.7, -688.6, 60, 0.92],
				["stub", -61.8, -683.7, 90, 1.19], ["fork", -38.5, -586.5, 214, 1.17], ["spike", 35.2, -586.0, 138, 1.28],
				["spike", -63.0, -640.0, 107, 0.94], ["fork", 60.5, -641.0, 109, 1.07], ["stub", 30.4, -602.8, 37, 0.89],
				["fork", -39.4, -688.4, 190, 1.16], ["fork", 36.1, -670.8, 159, 1.3], ["fork", -66.8, -613.8, 322, 1.32],
				["spike", 38.8, -597.4, 40, 1.06], ["spike", 41.5, -663.0, 251, 1.0], ["stub", -37.9, -676.7, 286, 1.18],
				["fork", -57.7, -660.6, 8, 0.88], ["fork", -48.5, -683.7, 144, 1.03], ["fork", -52.2, -575.3, 230, 1.34],
				["spike", -57.7, -523.1, 243, 1.31], ["fork", 56.4, -577.9, 163, 0.92], ["spike", 19.7, -527.7, 66, 1.25],
				["stub", -45.8, -493.5, 15, 1.28], ["spike", 52.2, -545.2, 311, 0.89], ["stub", -20.9, -480.7, 169, 1.04],
				["spike", -69.5, -530.5, 15, 1.01], ["spike", -20.7, -560.8, 254, 1.24], ["spike", 57.9, -558.1, 188, 1.0],
				["stub", 80.8, -174.4, 255, 1.3], ["stub", 47.5, -248.2, 102, 1.29], ["spike", 32.5, -146.1, 32, 1.33],
				["stub", -43.6, -261.9, 140, 1.31], ["spike", 60.5, -165.4, 231, 1.01], ["spike", 86.6, -140.3, 347, 1.2],
				["fork", -66.0, -215.2, 12, 1.23], ["spike", -42.8, -152.5, 228, 0.9], ["fork", 63.8, -126.6, 102, 1.26],
				["fork", -63.7, -251.3, 177, 1.12]
			]},
}


static func of(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})
