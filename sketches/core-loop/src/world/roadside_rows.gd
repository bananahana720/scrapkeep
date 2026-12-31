extends RefCounted
# By the name a trail's scrap row gives (lines.json): what stands beside a park's scrap trail and before its boss: the posts to knock down, the crates and what they burst
# into, the rack beside them and the frame over the scales. World 1's own where nothing is said. A park with a name has
# no furnace on its skyline. post_every_m: the metres of trail between two places for a row of posts.
# post_every_run: no place is left out by the run's draw; the cave has room for one row only.
# racks: how many rows of crates, where not the usual number. last_m: how far before the trail's end the approach may start; in the cave that is before the water tube.

const W2_CRATE_PIECES := [
	"res://assets/models/litter/w2_scrap_timber.glb", "res://assets/models/litter/w2_scrap_wedge.glb",
	"res://assets/models/litter/w2_scrap_chain.glb", "res://assets/models/litter/w2_scrap_lamp.glb",
]
const ROWS := {
	"mine": {
		"world": 2, "post_every_m": 130.0,
		"post": {"model": "res://assets/models/world_two/pit_deck_prop.glb", "scale": 0.6},
		"crate": {"model": "res://assets/models/dig_mechanical/ml_ore_bucket.glb", "scale": 1.0},
		"rack": {"model": "res://assets/models/dig_mechanical/ml_cable_reel.glb", "scale": 1.6},
		"gate": {"model": "res://assets/models/world_two/sink_shoring_set.glb", "scale": 1.5},
		"pieces": W2_CRATE_PIECES,
	},
	"cave": {
		"world": 2, "post_every_m": 125.0, "post_every_run": true, "last_m": 900.0, "racks": 1,
		"post": {"model": "res://assets/models/world_two/sink_lamp_post.glb", "scale": 1.0},
		"crate": {"model": "res://assets/models/dig_mechanical/ml_timber_crib.glb", "scale": 1.0},
		"rack": {"model": "res://assets/models/world_two/pit_lamp_rack.glb", "scale": 0.7},
		"gate": {"model": "res://assets/models/world_two/sink_tube_rib.glb", "scale": 1.25},
		"pieces": W2_CRATE_PIECES,
	},
}


static func of(trail: Dictionary) -> Dictionary:
	return ROWS.get(trail.get("roadside", ""), {})
