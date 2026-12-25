extends RefCounted

# What grows in a park where that is not as its ground has it. A row goes with the park, not with the ground, which other
# places wear too. `turf`: its thin and its deep soil, in linear light. `leaves` and `bark`: the plants' own colours times these.
const ROWS := {
	# Lightning has burnt the grass here, and so nobody takes the Crown for the Hanging Isles.
	"park_crown": {"turf": [Vector3(0.168, 0.165, 0.154), Vector3(0.055, 0.056, 0.057)],
			"leaves": Vector3(0.21, 0.225, 0.29), "bark": Vector3(0.5, 0.47, 0.46)},
}


static func of(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})
