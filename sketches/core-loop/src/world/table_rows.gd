extends RefCounted

# The shots of each park that plays as a pinball table, by map (rules: docs/DESIGN.md, "The park as a table").
# A shot is the id of a row the park already has: its place comes from that row, so a row that moves takes its shot
# along. A lane between rocks has no row; it is written
# {id, at}, with at as [x, z] on the ground or [x, y, z] in the air. park_shots_test asks for five to eight, all in the park, of two kinds or more, and three close together.
const TABLES := {
	# Three lanes fall down the slope into the yard before the wall. The yard holds the other four.
	"park_dam": [
		{"id": "lane_west", "at": [-33, 363]}, {"id": "lane_east", "at": [46, 363]}, {"id": "lane_haul", "at": [133, 378]},
		"apron_kicker", "apron_overlook_geyser", "ring_bend", "pool_geyser",
	],
	"park_flume": ["flume_slabs", "ring_line", "weir_surge", "mesa_geyser", "siphon_camp", "weir_valve", "gorge_geyser"],
}
const SECTIONS := ["contraption_rows", "activity_rows", "ring_rows", "domino_rows", "trough_rows", "survival_rows", "park_rows"]
const LANE := "lane"


static func of(map_id: String) -> Array:
	return TABLES.get(map_id, [])


# The shots of a park: {id, kind (the section its row stands in), at (seen from above)}. One whose row is gone is left out.
static func shots_of(park: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for shot: Variant in of(String(park.get("map", ""))):
		if shot is Dictionary:
			out.append({"id": shot.id, "kind": LANE, "at": Vector2(shot.at[0], shot.at[-1])}.merged({"y": shot.at[1]} if shot.at.size() == 3 else {}))
			continue
		var id := String(shot)
		for section: String in SECTIONS:
			for row: Dictionary in park.get(section, []):
				if String(row.get("id", "")) == id:
					var at: Array = row.at if row.has("at") else row.slabs[0]
					out.append({"id": id, "kind": section, "at": Vector2(at[0], at[-1])})
	return out
