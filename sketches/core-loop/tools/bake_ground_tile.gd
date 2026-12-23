extends SceneTree

# Bakes assets/textures/ground_tile.png, the one tile the World 1 floor reads at three sizes
# (assets/shaders/ground_canyon.gdshaderinc). It wraps in both directions.
# R and G: two unrelated bent patch fields, each value as common as any other.
# B: loose stones. 0 is none, else 0.5 to 1: a stone's rank, so the shader can show fewer or more.
# A: the tone of each stone's broken faces, 0.5 between them.
# Run: godot --headless --path . -s res://tools/bake_ground_tile.gd

const SIZE := 512
const OUT := "res://assets/textures/ground_tile.png"
# Fewest and most crests across the tile, how many waves and how tall.
const BANDS := [[3.0, 7.0, 16, 1.0], [8.0, 14.0, 28, 0.55], [18.0, 28.0, 48, 0.3], [40.0, 56.0, 72, 0.16]]
# Stones across the tile and how large, as shares of their cell. Read at 9 m, half a metre and 15 cm.
const STONES := [[18, 0.10, 0.22, 0.45], [60, 0.14, 0.26, 0.3]]
const FACES: Array[Vector2] = [
	Vector2(1.0, 0.0), Vector2(0.309, 0.951), Vector2(-0.809, 0.588), Vector2(-0.809, -0.588), Vector2(0.309, -0.951)
]


func _initialize() -> void:
	var fields: Array[PackedFloat32Array] = [_field(11), _field(53)]
	var rank := PackedFloat32Array()
	var tone := PackedFloat32Array()
	rank.resize(SIZE * SIZE)
	tone.resize(SIZE * SIZE)
	tone.fill(0.5)
	# Small first, so a large stone lies over the small ones.
	for i in range(STONES.size() - 1, -1, -1):
		_stones(rank, tone, STONES[i], 200 + i)
	var data := PackedByteArray()
	data.resize(SIZE * SIZE * 4)
	for i in SIZE * SIZE:
		data[i * 4] = roundi(fields[0][i] * 255.0)
		data[i * 4 + 1] = roundi(fields[1][i] * 255.0)
		data[i * 4 + 2] = roundi(rank[i] * 255.0)
		data[i * 4 + 3] = maxi(1, roundi(tone[i] * 255.0))
	var picture := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, data)
	var failed := picture.save_png(OUT)
	print("bake_ground_tile: %s %s" % [OUT, error_string(failed)])
	quit(1 if failed != OK else 0)


static func _hash(x: int, y: int, salt: int) -> float:
	var h := (x * 374761393 + y * 668265263 + salt * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xffffff) / 16777216.0


# A patch field that wraps: waves crossing in every direction, in four sizes, so that no grid
# shows where a threshold cuts it. Spread so that the share of it above t is 1 - t.
static func _field(salt: int) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	values.resize(SIZE * SIZE)
	var turns := PackedFloat32Array()
	turns.resize(SIZE)
	for band in BANDS.size():
		var row: Array = BANDS[band]
		for wave in int(row[2]):
			# A whole number of crests each way, so the wave meets itself across the edge.
			var angle := _hash(wave, band, salt) * TAU
			var crests := lerpf(row[0], row[1], _hash(wave, band, salt + 1))
			var u := roundi(cos(angle) * crests)
			var v := roundi(sin(angle) * crests)
			var phase := _hash(wave, band, salt + 2) * TAU
			var tall: float = row[3] / sqrt(row[2])
			for y in SIZE:
				var base := y * SIZE
				var along := phase + TAU * float(v * y) / SIZE
				for x in SIZE:
					values[base + x] += tall * cos(along + TAU * float(u * x) / SIZE)
	var order := values.duplicate()
	order.sort()
	for i in values.size():
		values[i] = float(order.bsearch(values[i])) / values.size()
	return values


# One stone to a cell at most: five broken faces, half worn round.
static func _stones(rank: PackedFloat32Array, tone: PackedFloat32Array, row: Array, salt: int) -> void:
	var cells: int = row[0]
	var side := float(SIZE) / cells
	for cy in cells:
		for cx in cells:
			if _hash(cx, cy, salt) > float(row[3]):
				continue
			var centre := Vector2(cx + 0.5, cy + 0.5) + (Vector2(_hash(cx, cy, salt + 1), _hash(cx, cy, salt + 2)) - Vector2.ONE * 0.5) * 0.8
			var size := _hash(cx, cy, salt + 3)
			var radius := lerpf(row[1], row[2], size * size)
			var axis := Vector2.from_angle(_hash(cx, cy, salt + 4) * TAU)
			var long := lerpf(1.05, 1.55, _hash(cx, cy, salt + 5))
			var worn := 0.35 + 0.6 * _hash(cx, cy, salt + 6)
			var turned := Vector2.from_angle(_hash(cx, cy, salt + 7) * TAU)
			var mine := 0.5 + 0.5 * _hash(cx, cy, salt + 8)
			for py in range(floori((centre.y - 0.6) * side), ceili((centre.y + 0.6) * side) + 1):
				for px in range(floori((centre.x - 0.6) * side), ceili((centre.x + 0.6) * side) + 1):
					var off := Vector2(px + 0.5, py + 0.5) / side - centre
					var local := Vector2(off.dot(axis), off.dot(Vector2(-axis.y, axis.x)) * long) / radius
					var reach := -INF
					var face := 0
					for f in FACES.size():
						var at := local.dot(FACES[f]) / (0.64 + 0.45 * _hash(cx, cy, salt + 9 + f))
						if at > reach:
							reach = at
							face = f
					reach = lerpf(local.length() / 0.86, reach, worn)
					if reach > 1.0:
						continue
					var i := posmod(py, SIZE) * SIZE + posmod(px, SIZE)
					rank[i] = mine
					tone[i] = 0.5 + 0.5 * FACES[face].dot(turned) if reach > 0.55 else 0.68
