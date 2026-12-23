extends SceneTree

# Cuts Camp's canyon walls from its ground (tools/camp_land.py) the way tools/park_cliff_bake.gd
# does for a park, and lays the stones at their feet. Writes into assets/park/camp/:
# cliffs.res, cliff_mask.bin, rubble.bin, brush.json and cliffs.json.
#
#   godot --headless --path sketches/core-loop --script res://tools/camp_cliff_bake.gd

const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const CliffMesher := preload("res://tools/cliff_mesher.gd")
const ParkBake := preload("res://tools/park_cliff_bake.gd")
const ParkRubble := preload("res://tools/park_rubble.gd")
const Layout := preload("res://src/world/camp_layout.gd")
const Scrap := preload("res://src/world/camp_scrap.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")

const DIR := "res://assets/park/camp"
const SALT := 0xca47
# Nobody sees the back of the rock, so it stays plain ground.
const DRAWN_M := 430.0
const NEAR_M := [150.0, 260.0]
const THREADS := 7
const SOLID_M := 192.0
const SOLID_SIDE := 385
const STREWN := 60000
# Tries for the small stones the ball pushed aside, all within this far of the middle.
const PUSHED := 170000
const PUSHED_M := 92.0
const BRUSH := 760


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	var ground := _read_ground()
	if ground == null:
		printerr("camp_cliff_bake: no ground in %s, run tools/camp_land.py first" % DIR)
		quit(1)
		return
	var tiles: Array[Vector3i] = []
	for z in ParkBake.TILES:
		for x in ParkBake.TILES:
			var away := _away(x, z)
			if away < DRAWN_M:
				tiles.append(Vector3i(x, z, _fineness(away)))
	var built: Array = []
	built.resize(tiles.size())
	# Wider blocks than a park's: narrow ones stand along Camp's rim like the teeth of a castle.
	var kind: Dictionary = CliffShape.ROCKS.sandstone.duplicate()
	kind.joints_m = [3.6, 9.5]
	var job := WorkerThreadPool.add_group_task(func(at: int) -> void:
		var tile := tiles[at]
		var mixed := false
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			mixed = mixed or _fineness(_away(tile.x + side.x, tile.y + side.y)) != tile.z
		var mesher := CliffMesher.new(CliffShape.new(ground, kind, SALT))
		if mesher.build(tile.x, tile.y, tile.z, mixed):
			built[at] = mesher
	, built.size(), THREADS, false, "camp cliffs")
	WorkerThreadPool.wait_for_group_task_completion(job)
	var meshes: Array[ArrayMesh] = []
	var places := PackedVector3Array()
	var triangles := 0
	var drawn := {}
	var blocks := {}
	for at in built.size():
		if built[at] != null:
			triangles += built[at].faces.size() / 3
			blocks.get_or_add(Vector2i(tiles[at].x, tiles[at].y) / ParkBake.JOINED, []).append(built[at])
	for block: Vector2i in blocks:
		var from := Vector3(block.x, 0.0, block.y) * ParkBake.JOINED * CliffMesher.TILE_M - Vector3(CliffShape.HALF, 0.0, CliffShape.HALF)
		meshes.append(CliffMesher.mesh_of(blocks[block], from))
		places.append(from)
	for tile in tiles:
		drawn[Vector2i(tile.x, tile.y)] = true
	var pack := Resource.new()
	pack.set_meta(&"tiles", meshes)
	pack.set_meta(&"places", places)
	var mask := ground.mask()
	for k in mask.size():
		var spot := Vector2i(k % CliffShape.SIDE, k / CliffShape.SIDE) * int(CliffShape.STEP) / int(CliffMesher.TILE_M)
		if not drawn.has(spot):
			mask[k] = 0
	# The stones ask for a park's graph to keep off its lines. Camp has none.
	var none := ParkGraph.new()
	none.off = PackedInt32Array([0])
	_store("graph.bin", none.to_bytes())
	var stones: Array[PackedFloat32Array] = ParkRubble.new(ground, _nothing_built(), "camp").lay([]).filter(
		func(stone: PackedFloat32Array) -> bool: return Vector2(stone[0], stone[2]).length() < 230.0)
	_strew(ground, stones)
	_push_aside(stones)
	var brush := _sow()
	DirAccess.remove_absolute(DIR + "/graph.bin")
	var wrong := ResourceSaver.save(pack, DIR + "/cliffs.res", ResourceSaver.FLAG_COMPRESS)
	if wrong != OK or not _store("cliff_mask.bin", mask) or not _store("rubble.bin", ParkRubble.pack(stones)):
		printerr("camp_cliff_bake: cannot write into %s" % DIR)
		quit(1)
		return
	var list := FileAccess.open(DIR + "/brush.json", FileAccess.WRITE)
	list.store_string("[\n" + ",\n".join(brush.map(func(row: Array) -> String: return JSON.stringify(row))) + "\n]\n")
	list.close()
	var note := FileAccess.open(DIR + "/cliffs.json", FileAccess.WRITE)
	note.store_string(JSON.stringify({"ground_sha256": FileAccess.get_sha256(DIR + "/ground.bin"), "tiles": meshes.size(),
		"triangles": triangles, "stones": stones.size()}, "  ", true) + "\n")
	note.close()
	print("camp_cliff_bake: %d tiles, %d triangles, %d stones, %.1f MB in %.1f s" % [meshes.size(), triangles, stones.size(),
		FileAccess.get_file_as_bytes(DIR + "/cliffs.res").size() / 1048576.0, (Time.get_ticks_msec() - started) / 1000.0])
	quit(0)


# Stones that rolled off the wall, thick on the slopes under it, cobbles in the wash, and a few
# small ones on the open floor where no rut runs.
static func _strew(ground: CliffShape.Ground, stones: Array[PackedFloat32Array]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SALT
	var lumps := FastNoiseLite.new()
	lumps.seed = SALT
	lumps.frequency = 0.045
	var marks := Image.load_from_file(ProjectSettings.globalize_path(DIR + "/marks.png"))
	var fine := _solid()
	var mask := ground.mask()
	for k in STREWN:
		var x := rng.randf_range(-SOLID_M, SOLID_M - 2.0)
		var z := rng.randf_range(-SOLID_M, SOLID_M - 2.0)
		var i := int(x + SOLID_M)
		var j := int(z + SOLID_M)
		var at := j * SOLID_SIDE + i
		if mask[int((z + CliffShape.HALF) / CliffShape.STEP) * CliffShape.SIDE + int((x + CliffShape.HALF) / CliffShape.STEP)] > 120:
			continue
		var u := x + SOLID_M - i
		var v := z + SOLID_M - j
		var y := lerpf(lerpf(fine[at], fine[at + 1], u), lerpf(fine[at + SOLID_SIDE], fine[at + SOLID_SIDE + 1], u), v)
		var lean := Vector2(fine[at + 1] - fine[at], fine[at + SOLID_SIDE] - fine[at]).length()
		var mark := Color(0, 0, 0)
		if maxf(absf(x), absf(z)) < 127.0:
			mark = marks.get_pixel(int((x + 128.0) * 8.0), int((z + 128.0) * 8.0))
		var slope := smoothstep(0.10, 0.30, lean)
		var lump := 0.5 + 0.9 * lumps.get_noise_2d(x, z)
		var wash := mark.b * (1.0 - slope)
		var chance := maxf(slope * (0.25 + lump), maxf(wash * 0.7, 0.10 * smoothstep(0.55, 0.9, lump)))
		if rng.randf() > chance * (1.0 - smoothstep(0.12, 0.35, mark.r)):
			continue
		# Few big ones, many small ones.
		var most := lerpf(0.22, 2.9, slope * clampf(lump, 0.0, 1.0)) if wash < 0.3 else 0.5
		var size := clampf(lerpf(0.12, 0.27, slope) / pow(rng.randf_range(0.004, 1.0), 0.6), 0.12, most)
		var kind := rng.randi_range(0, 3) if size > 0.9 and rng.randf() < 0.6 else rng.randi_range(4, 7)
		stones.append(PackedFloat32Array([x, y - size * rng.randf_range(0.10, 0.22), z, size, kind, rng.randf()]))


# Along every rut and wheel mark lie the small stones that rolling squeezed out of it.
static func _push_aside(stones: Array[PackedFloat32Array]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SALT + 7
	var lumps := FastNoiseLite.new()
	lumps.seed = SALT + 7
	lumps.frequency = 0.09
	var marks := Image.load_from_file(ProjectSettings.globalize_path(DIR + "/marks.png"))
	var fine := _solid()
	for k in PUSHED:
		var x := rng.randf_range(-PUSHED_M, PUSHED_M)
		var z := rng.randf_range(-PUSHED_M, PUSHED_M)
		var mark := marks.get_pixel(int((x + 128.0) * 8.0), int((z + 128.0) * 8.0))
		if mark.r < 0.015 or mark.r > 0.30 or mark.b > 0.6 or rng.randf() > 0.42 * smoothstep(-0.35, 0.5, lumps.get_noise_2d(x, z)):
			continue
		var i := int(x + SOLID_M)
		var j := int(z + SOLID_M)
		var at := j * SOLID_SIDE + i
		var y := lerpf(lerpf(fine[at], fine[at + 1], x + SOLID_M - i), lerpf(fine[at + SOLID_SIDE], fine[at + SOLID_SIDE + 1], x + SOLID_M - i), z + SOLID_M - j)
		var size := clampf(0.055 / pow(rng.randf_range(0.02, 1.0), 0.45), 0.055, 0.26)
		stones.append(PackedFloat32Array([x, y - size * 0.2, z, size, rng.randi_range(4, 7), rng.randf()]))


# Sagebrush, rabbitbrush and bunchgrass in loose patches, thickest at the bank and by the wash, none where the ball rolls.
static func _sow() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = SALT + 1
	var marks := Image.load_from_file(ProjectSettings.globalize_path(DIR + "/marks.png"))
	var fine := _solid()
	var out := []
	var tries := 0
	while out.size() < BRUSH and tries < 40000:
		tries += 1
		var mid := Vector2.from_angle(rng.randf() * TAU) * 118.0 * sqrt(rng.randf())
		var many := rng.randi_range(2, 7)
		var sage := rng.randf() < 0.45
		for k in many:
			var at := mid + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 3.6)
			var spot := Vector2i(int((at.x + 128.0) * 8.0), int((at.y + 128.0) * 8.0))
			if spot.x < 8 or spot.y < 8 or spot.x > 2039 or spot.y > 2039:
				continue
			var mark := marks.get_pixelv(spot)
			var cell := int(at.y + SOLID_M) * SOLID_SIDE + int(at.x + SOLID_M)
			var lean := Vector2(fine[cell + 1] - fine[cell], fine[cell + SOLID_SIDE] - fine[cell]).length()
			var clear := true
			for id: String in Layout.PLACES:
				clear = clear and at.distance_to(Layout.PLACES[id].at) > 9.0
			clear = clear and at.distance_to(Vector2(Layout.OLD_TREE[1], Layout.OLD_TREE[2])) > 3.0
			for row: Array in Scrap.LIES:
				clear = clear and at.distance_to(Vector2(row[1], row[2])) > 3.4 * float(row[4])
			if not clear or mark.r > 0.10 or lean > 0.5 or mark.b > 0.5:
				continue
			if rng.randf() > 0.42 + 0.58 * smoothstep(38.0, 80.0, at.length()):
				continue
			var bush := "rabbitbrush" if many % 3 == 0 else "sagebrush"
			var kind := bush if sage and k % 3 != 1 else "bunchgrass"
			out.append([kind, snappedf(at.x, 0.01), snappedf(at.y, 0.01), rng.randi_range(0, 359), snappedf(rng.randf_range(0.7, 1.35), 0.01)])
	return out


static func _solid() -> PackedFloat32Array:
	var file := FileAccess.open_compressed(DIR + "/solid.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	return file.get_buffer(SOLID_SIDE * SOLID_SIDE * 4).to_float32_array()


static func _away(x: int, z: int) -> float:
	return (Vector2(x + 0.5, z + 0.5) * CliffMesher.TILE_M - Vector2.ONE * CliffShape.HALF).length()


static func _fineness(away: float) -> int:
	return 0 if away < NEAR_M[0] else 1 if away < NEAR_M[1] else 2


static func _read_ground() -> CliffShape.Ground:
	var file := FileAccess.open_compressed(DIR + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return null
	return CliffShape.Ground.make(file.get_buffer(CliffShape.SIDE * CliffShape.SIDE * 4).to_float32_array(), _nothing_built())


static func _nothing_built() -> PackedByteArray:
	var none := PackedByteArray()
	none.resize((CliffShape.SIDE - 1) * (CliffShape.SIDE - 1))
	return none


static func _store(file_name: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open_compressed("%s/%s" % [DIR, file_name], FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return true
