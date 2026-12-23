extends RefCounted

# Guards that keep a post and wear a part in the open, by map. `enemy` is a kind the spawner knows, `at` the post.
# `wears` is a part, or "missing_half" for the half a hole on the ball asks for.
# A post keeps clear of the selling rack: guard_place_test measures from the hanging parts to the edge of the fight.
const ROWS := {
	"park_flume": [{"id": "bend_guard", "enemy": "plated_brute", "at": [-264, -323], "wears": "missing_half"}],
}


static func of(map_id: String) -> Array:
	return ROWS.get(map_id, [])
