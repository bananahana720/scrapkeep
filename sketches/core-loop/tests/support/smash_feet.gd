extends RefCounted

# How far the corners of each thing to smash stand off the ground: it is set down by its middle and never tilts.

const SmashGroups := preload("res://src/world/smash_groups.gd")
const OFF_M := 0.35


# One line for each piece that floats or is sunk by more than OFF_M at a corner. A piece that hangs has a height of its own.
static func off_ground(park: Dictionary, height: Callable) -> Array:
	var out := []
	for row: Dictionary in park.get("smash_rows", []):
		var size: Vector3 = SmashGroups.PIECES[String(row["piece"])]["size"]
		var at: Array = row["at"]
		for i in at.size():
			var spot: Array = at[i]
			if spot.size() > 3:
				continue
			var foot := Vector3(float(spot[0]), 0.0, float(spot[1]))
			var level := float(height.call(foot.x, foot.z))
			var turn := Basis(Vector3.UP, deg_to_rad(float(spot[2])))
			var worst := 0.0
			for corner: Vector3 in [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
				var p := foot + turn * (corner * size * 0.5)
				var off := float(height.call(p.x, p.z)) - level
				worst = off if absf(off) > absf(worst) else worst
			if absf(worst) > OFF_M:
				out.append("%s %.2f m" % [SmashGroups.piece_id(String(row["id"]), i), worst])
	return out
