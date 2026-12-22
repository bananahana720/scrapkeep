extends RefCounted

const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const SIDE := ParkTerrain.SIDE
const STEP := ParkTerrain.STEP
const HALF := ParkTerrain.HALF
const RISE := 1.732051 * STEP  # tan(60 degrees) over one grid interval


# A foot of a scarp, the uphill direction, and the tangent along the low side.
# Read the live bake each time. Ignore holes and the outer apron.
static func find(ground, count := 6) -> Array:
	var h: PackedFloat32Array = ground.heights
	var holes: PackedByteArray = ground.holes
	var candidates := []
	for j in range(8, SIDE - 8):
		for i in range(8, SIDE - 8):
			var n := j * SIDE + i
			if absf(h[n + 1] - h[n]) <= RISE and absf(h[n + SIDE] - h[n]) <= RISE:
				continue
			for step: int in [1, SIDE]:
				var sign_up := 1 if h[n + step] > h[n] else -1
				var low := n if sign_up > 0 else n + step
				var up := sign_up * step
				if h[low + up] - h[low] <= RISE or h[low + 3 * up] - h[low] <= 8.0:
					continue
				var along := SIDE if step == 1 else 1
				if absf(h[low + along] - h[low - along]) > 2.0 or h[low - up] > h[low] + 0.5:
					continue
				var cell := low - low / SIDE
				if holes[cell] != 0 or holes[cell - 1] != 0 or holes[cell - SIDE] != 0 or holes[cell - SIDE + 1] != 0:
					continue
				var wall := (Vector3.RIGHT if step == 1 else Vector3.BACK) * sign_up
				var foot := Vector3((low % SIDE) * STEP - HALF, h[low], (low / SIDE) * STEP - HALF)
				candidates.append({"at": foot - wall, "wall": wall, "gap": INF})
	# Spread the sample by choosing the point furthest from all previous picks.
	var sites := []
	var last := Vector3.ZERO
	while sites.size() < count and not candidates.is_empty():
		var best := -1.0
		var pick := 0
		for index in candidates.size():
			var row: Dictionary = candidates[index]
			var at: Vector3 = row.at
			var gap := Vector2(at.x - last.x, at.z - last.z).length_squared()
			row.gap = minf(row.gap, gap) if not sites.is_empty() else INF
			var score := float(row.gap) if not sites.is_empty() else -gap
			if index == 0 or score > best:
				best = score
				pick = index
		var selected: Dictionary = candidates.pop_at(pick)
		sites.append(selected)
		last = selected.at
	return sites
