extends RefCounted

# Machines that run off with a part (runner.gd), by map. `road` holds the points it runs through, x and z. At the last
# one it turns round and runs back to point `home`, then turns again, so a machine that was missed comes back. From
# `home` on, the road is level: whoever meets it there can ride it both ways. runner_way_test rides every road.
# `body` is the machine, `size` how much larger than its file it is drawn, and `lift` how high its origin is over the road.
# On it stands a part of one of the `rarities`, `seat` metres over the road.
const ROWS := {
	"park_pit": [{"id": "bench_cart", "body": "res://assets/models/dig_mechanical/cart_body.glb", "size": 1.6, "lift": 0.2, "seat": 4.6, "rarities": ["rare"],
		"home": 5, "road": [[110, -142], [62, -130], [40, -100], [10, -56], [-20, -8], [-56, 28], [-105, 40], [-152, 48],
			[-184, 44], [-190, 22], [-160, 10], [-100, 16], [-40, 24], [20, 26], [75, 24], [130, 14], [186, 12]]}],
	"park_islands": [{"id": "deck_bucket", "body": "res://assets/models/highdraft/w3_ore_bucket.glb", "size": 0.9, "lift": 4.6, "seat": 6.9, "rarities": ["rare"],
		"home": 1, "road": [[-70, -75], [0, -62], [60, -45], [104, -18], [122, 20], [122, 62], [106, 84], [82, 110],
			[40, 110], [-60, 108], [-95, 98], [-125, 56], [-142, 10], [-130, -45], [-90, -85], [-40, -92]]}],
}


static func of(map_id: String) -> Array:
	return ROWS.get(map_id, [])


static func road(row: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for at: Array in row.road:
		out.append(Vector2(at[0], at[1]))
	return out
