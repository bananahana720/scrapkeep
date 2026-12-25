extends RefCounted

# Machines that run off with a part (runner.gd), by map. `road` holds the points it runs through, x and z. At the last
# one it turns round and runs back to point `home`, then turns again, so a machine that was missed comes back. From
# `home` on, the road is level: whoever meets it there can ride it both ways. runner_way_test rides every road.
# `body` is the machine, drawn `size` times its file, and it leans about a point `pivot` metres over the road; one with
# `hung` hangs from there. `wheel` says how far its wheels are from its middle and how much larger than their file.
# In it stands a part of one of the `rarities`, its middle `seat` metres over the road.
const ROWS := {
	"park_pit": [{"id": "bench_cart", "body": "res://assets/models/dig_mechanical/cart_body.glb", "size": 1.6, "pivot": 0.5, "seat": 4.3,
		"wheel": {"x": 1.18, "z": 1.52, "size": 1.6}, "rarities": ["rare"],
		"home": 0, "road": [[32, 56], [0, 55], [-50, 44], [-105, 40], [-152, 48],
			[-184, 44], [-190, 22], [-160, 10], [-100, 16], [-40, 24], [20, 26], [75, 24], [130, 14], [186, 12]]}],
	"park_islands": [{"id": "deck_bucket", "body": "res://assets/models/highdraft/w3_ore_bucket.glb", "size": 1.2, "pivot": 7.0, "seat": 4.8, "hung": true,
		"wheel": {"x": 2.2, "z": 1.9, "size": 2.4}, "rarities": ["rare"],
		"home": 1, "road": [[-40, -69], [0, -62], [60, -45], [104, -18], [122, 20], [122, 62], [106, 84], [82, 110],
			[40, 110], [-60, 108], [-95, 98], [-125, 56], [-142, 10], [-130, -45], [-90, -85], [-40, -92]]}],
}


static func of(map_id: String) -> Array:
	return ROWS.get(map_id, [])


static func road(row: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for at: Array in row.road:
		out.append(Vector2(at[0], at[1]))
	return out
