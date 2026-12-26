extends RefCounted

# How much room a road needs on each side of its middle.
const FREE_M := 4.0

# Machines that run off with a part (runner.gd), by map. `road` holds the points it runs through, x and z. At the last
# one it turns round and runs back to point `home`, then turns again, so a machine that was missed comes back. From
# `home` on, the road is level: whoever meets it there can ride it both ways. runner_way_test rides every road.
# `lead` ends where the road begins, and it stands there first. It drives over that stretch only to look for the ball.
# `body` is the machine, drawn `size` times its file, and it leans about a point `pivot` metres over the road; one with
# `hung` hangs from there. `wheel` says how far its wheels are from its middle, and their radius. `dust` is the
# colour of the ground it drives on. In it stands a part of one of the `rarities`, its middle `seat` metres over the road.
const ROWS := {
	"park_pit": [{"id": "bench_cart", "body": "res://assets/models/dig_mechanical/cart_body.glb", "size": 1.6, "pivot": 0.5, "seat": 4.3,
		"wheel": {"x": 1.18, "z": 1.52, "r": 0.48}, "dust": Color("a9a196"), "rarities": ["rare"],
		"lead": [[186, 12], [130, 14], [75, 24]],
		"home": 0, "road": [[32, 56], [0, 55], [-50, 44], [-105, 40], [-152, 48],
			[-184, 44], [-190, 22], [-160, 10], [-100, 16], [-40, 24], [20, 26], [75, 24], [130, 14], [186, 12]]}],
	"park_islands": [{"id": "deck_bucket", "body": "res://assets/models/highdraft/w3_ore_bucket.glb", "size": 1.2, "pivot": 7.0, "seat": 4.8, "hung": true,
		"wheel": {"x": 2.2, "z": 1.9, "r": 0.72}, "dust": Color("7b7654"), "rarities": ["rare"],
		"lead": [[78, -16], [86, 24], [80, 58], [62, 86]],
		"home": 0, "road": [[34, 109], [0, 110], [-34, 104], [-62, 86], [-82, 58], [-96, 20], [-100, -20], [-90, -62],
			[-40, -92], [0, -62], [56, -44], [78, -16], [86, 24], [80, 58], [62, 86]]}],
}


static func of(map_id: String) -> Array:
	return ROWS.get(map_id, [])


static func road(row: Dictionary) -> PackedVector2Array:
	return _points(row.road)


static func lead(row: Dictionary) -> PackedVector2Array:
	return _points(row.lead)


# Whether a square with this half side, turned any way about `at`, leaves every road of the map free. What a shift
# draws anew, a stall or a room, may stand only there.
static func leaves_free(map_id: String, at: Vector2, half: float) -> bool:
	for row: Dictionary in of(map_id):
		var way := lead(row) + road(row)
		for i in range(1, way.size()):
			if Geometry2D.get_closest_point_to_segment(at, way[i - 1], way[i]).distance_to(at) < half * sqrt(2.0) + FREE_M:
				return false
	return true


static func _points(list: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for at: Array in list:
		out.append(Vector2(at[0], at[1]))
	return out
