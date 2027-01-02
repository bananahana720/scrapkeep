extends RefCounted

# The shots of each park that plays as a pinball table stand in table_shots.json, by map (rules: docs/DESIGN.md, "The park as a table").
# A shot is the id of a row the park already has: its place comes from that row, so a row that moves takes its shot
# along. A lane between rocks has no row; it is written
# {id, at}, with at as [x, z] on the ground or [x, y, z] in the air. park_shots_test asks for five to eight, all in the park, of two kinds or more, and three close together.
const FILE := "res://src/world/table_shots.json"
# The parks whose chain also counts the moves of the ball.
const MOVES_FILE := "res://src/world/table_moves.json"
const SECTIONS := ["contraption_rows", "activity_rows", "ring_rows", "domino_rows", "trough_rows", "survival_rows", "park_rows"]
const LANE := "lane"


static func tables() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FILE))


static func counts_moves(map_id: String) -> bool:
	var maps: Array = JSON.parse_string(FileAccess.get_file_as_string(MOVES_FILE))
	return map_id in maps


static func of(map_id: String) -> Array:
	return tables().get(map_id, [])


# The shots of a park: {id, kind (the section its row stands in), at (seen from above)}. One whose row is gone is left out.
static func shots_of(park: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for shot: Variant in of(String(park.get("map", ""))):
		if shot is Dictionary:
			var free: Dictionary = shot
			var spot: Array = free.at
			var place := {"id": free.id, "kind": LANE, "at": Vector2(spot[0], spot[-1])}
			if spot.size() == 3:
				place["y"] = spot[1]
			out.append(place)
			continue
		var id := String(shot)
		for section: String in SECTIONS:
			for row: Dictionary in park.get(section, []):
				if String(row.get("id", "")) == id:
					var at: Array = row.at if row.has("at") else row.slabs[0]
					out.append({"id": id, "kind": section, "at": Vector2(at[0], at[-1])})
	return out
