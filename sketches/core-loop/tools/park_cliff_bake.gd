extends SceneTree

# Bakes the drawn rock of a park's steep walls from its baked ground (third-stage
# bake, beside tools/park_region_bake.gd) into assets/park/<map_id>/:
#
#   cliffs.res        one mesh per 40 m tile with a wall in it, with its coarser levels,
#                     finer along the lines a ball takes
#   cliff_mask.bin    801x801 bytes, zstd: how far each point of the height map lies on a wall
#   cliffs.json       schema, map, input hashes, sizes, file hashes
#
#   godot --headless --path sketches/core-loop --script res://tools/park_cliff_bake.gd -- --map=park_dam
#
# --only=x0,z0,x1,z1 (metres) bakes one place for a quick look and leaves the rest of the park as plain ground.

const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const CliffMesher := preload("res://tools/cliff_mesher.gd")

const BAKE_SCHEMA := "scrapkeep-cliff-bake/1"
const PARK_DIR := "res://src/world/park"
const OUT_DIR := "res://assets/park"
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const TILES := 40
const NEAR_M := 70.0
const CONCRETE := 2
const THREADS := 7
const TOOL_FILES := [
	"res://tools/park_cliff_bake.gd",
	"res://tools/cliff_mesher.gd",
	"res://src/world/park/cliff_shape.gd",
]


func _initialize() -> void:
	var only := Rect2()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			var part := arg.trim_prefix("--only=").split_floats(",")
			only = Rect2(part[0], part[1], part[2] - part[0], part[3] - part[1])
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--map="):
			continue
		var map_id := arg.trim_prefix("--map=")
		var started := Time.get_ticks_msec()
		var problem := bake(map_id, only)
		if not problem.is_empty():
			printerr("park_cliff_bake: %s failed: %s" % [map_id, problem])
			quit(1)
			return
		print("park_cliff_bake: %s in %.1f s" % [map_id, (Time.get_ticks_msec() - started) / 1000.0])
	quit(0)


static func bake(map_id: String, only := Rect2()) -> String:
	var dir := "%s/%s" % [OUT_DIR, map_id]
	var ground := read_ground(dir)
	if ground == null:
		return "no baked ground in %s" % dir
	var kind: Dictionary = CliffShape.ROCKS[CliffShape.rock_of(map_id)]
	var tiles := PackedInt32Array()
	for index in TILES * TILES:
		var tile := Rect2(Vector2(index % TILES, index / TILES) * CliffMesher.TILE_M - Vector2.ONE * CliffShape.HALF, Vector2.ONE * CliffMesher.TILE_M)
		if not only.has_area() or only.intersects(tile):
			tiles.append(index)
	var near := near_tiles(dir + "/graph.bin")
	var built: Array = []
	built.resize(tiles.size())
	var job := WorkerThreadPool.add_group_task(func(at: int) -> void:
		var mesher := CliffMesher.new(ground, kind, map_id.hash() & 0xffff)
		var x := tiles[at] % TILES
		var z := tiles[at] / TILES
		var fineness := 0 if near[tiles[at]] == 1 else 1
		var mixed := false
		for side: Vector2i in [Vector2i(x - 1, z), Vector2i(x + 1, z), Vector2i(x, z - 1), Vector2i(x, z + 1)]:
			if side.x >= 0 and side.y >= 0 and side.x < TILES and side.y < TILES and near[side.y * TILES + side.x] != near[tiles[at]]:
				mixed = true
		if mesher.build(x, z, fineness, mixed):
			built[at] = mesher
	, built.size(), THREADS, false, "park cliffs %s" % map_id)
	WorkerThreadPool.wait_for_group_task_completion(job)
	var meshes: Array[ArrayMesh] = []
	var places := PackedVector3Array()
	var corners := 0
	var triangles := 0
	for index in built.size():
		if built[index] == null:
			continue
		corners += built[index].points.size()
		triangles += built[index].faces.size() / 3
		meshes.append(built[index].mesh())
		places.append(built[index].corner)
	var pack := Resource.new()
	pack.set_meta(&"tiles", meshes)
	pack.set_meta(&"places", places)
	var wrong := ResourceSaver.save(pack, dir + "/cliffs.res", ResourceSaver.FLAG_COMPRESS)
	if wrong != OK:
		return "cannot write cliffs.res: %s" % error_string(wrong)
	var file := FileAccess.open_compressed(dir + "/cliff_mask.bin", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return "cannot write cliff_mask.bin"
	var mask := ground.hem
	if only.has_area():
		mask = mask.duplicate()
		var baked := {}
		for index in tiles:
			baked[index] = true
		for k in mask.size():
			var spot := Vector2i(k % CliffShape.SIDE, k / CliffShape.SIDE) * int(CliffShape.STEP) / int(CliffMesher.TILE_M)
			if not baked.has(mini(spot.y, TILES - 1) * TILES + mini(spot.x, TILES - 1)):
				mask[k] = 0
	file.store_buffer(mask)
	file.close()
	var files := {}
	for name: String in ["cliffs.res", "cliff_mask.bin"]:
		files[name] = FileAccess.get_sha256(dir + "/" + name)
	var info := {
		"schema": BAKE_SCHEMA, "map": map_id, "park_sha256": FileAccess.get_sha256("%s/%s.json" % [PARK_DIR, map_id]),
		"bake_json_sha256": FileAccess.get_sha256(dir + "/bake.json"), "tool_sha256": tool_sha256(),
		"tiles": meshes.size(), "vertices": corners, "triangles": triangles, "files": files,
	}
	var note := FileAccess.open(dir + "/cliffs.json", FileAccess.WRITE)
	note.store_string(JSON.stringify(info, "  ", true) + "\n")
	note.close()
	print("park_cliff_bake: %s has %d tiles, %d vertices, %d triangles, %.1f MB" % [map_id, meshes.size(), corners, triangles,
		FileAccess.get_file_as_bytes(dir + "/cliffs.res").size() / 1048576.0])
	return ""


# Tiles close to one of the lines the map is built around.
static func near_tiles(path: String) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(TILES * TILES)
	var graph = ParkGraph.read(path)
	for node in graph.node_count():
		if graph.node_flags[node] & ParkGraph.LINE == 0:
			continue
		var at: Vector3 = graph.position(node)
		for dz: float in [-NEAR_M, 0.0, NEAR_M]:
			for dx: float in [-NEAR_M, 0.0, NEAR_M]:
				var x := floori((at.x + dx + CliffShape.HALF) / CliffMesher.TILE_M)
				var z := floori((at.z + dz + CliffShape.HALF) / CliffMesher.TILE_M)
				if x >= 0 and z >= 0 and x < TILES and z < TILES:
					out[z * TILES + x] = 1
	return out


# Poured concrete and holes keep the plain ground.
static func read_ground(dir: String) -> CliffShape.Ground:
	var file := FileAccess.open_compressed(dir + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return null
	var heights := file.get_buffer(CliffShape.SIDE * CliffShape.SIDE * 4).to_float32_array()
	file.close()
	var skip := FileAccess.get_file_as_bytes(dir + "/holes.bin")
	var surface := FileAccess.get_file_as_bytes(dir + "/surface.bin")
	for k in surface.size():
		if surface[k] == CONCRETE:
			skip[k] = 1
	return CliffShape.Ground.make(heights, skip)


static func tool_sha256() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for path in TOOL_FILES:
		ctx.update(FileAccess.get_file_as_bytes(path))
	return ctx.finish().hex_encode()
