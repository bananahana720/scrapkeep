extends SceneTree

# Bakes the drawn rock of a park's steep walls from its baked ground (third-stage
# bake, beside tools/park_region_bake.gd) into assets/park/<map_id>/:
#
#   cliffs.res        one mesh per 40 m tile with a wall in it, with its coarser levels,
#                     finer along the lines a ball takes
#   cliff_mask.bin    801x801 bytes, zstd: where the ground is left out, see CliffShape.Ground.mask()
#   rubble.bin        the stones at the foot of the walls, zstd, see tools/park_rubble.gd
#   cliffs.json       schema, map, input hashes, sizes, file hashes
#
#   godot --headless --path sketches/core-loop --script res://tools/park_cliff_bake.gd -- --map=park_dam
#
# --only=x0,z0,x1,z1 (metres) bakes one place for a quick look and leaves the rest of the park as plain ground.
# --stones lays only the stones anew, beside the rock that is already baked, and keeps the old tool hash.

const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const CragShape := preload("res://src/world/park/crag_shape.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const CliffMesher := preload("res://tools/cliff_mesher.gd")
const ParkSpill := preload("res://src/world/park/park_spill.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const ParkRubble := preload("res://tools/park_rubble.gd")
const Rubble := preload("res://src/world/park/rubble.gd")

const BAKE_SCHEMA := "scrapkeep-cliff-bake/1"
const PARK_DIR := "res://src/world/park"
const OUT_DIR := "res://assets/park"
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const TILES := 40
# This many tiles a side go into one mesh.
const JOINED := 2
# A tile this close to a line a ball takes is of the first fineness, or of the second.
const NEAR_M := [70.0, 210.0]
const CONCRETE := 2
# Models that bring their own rock, and how many metres it runs out past the box of their row.
# The ground they stand on stays plain below them.
const OWN_ROCK := {"landmark_sinkhole": 10.0, "tailwater_window": 10.0, "pit_haul_lane": 10.0}
# A face that is one step of the height map and has its model in front, as x, z, width, depth in its row's own turn.
const OWN_FACE := {"landmark_dam": Rect2(-160.0, -34.0, 320.0, 18.0)}
# The same as OWN_ROCK for a wall somebody built.
const OWN_WALL_M := 2.0
const THREADS := 7
# The rock of a park in the sky ends this deep, in the cloud.
const CLOUD_FOOT_Y := -70.0
# In the order of GREEN in tools/park_crags.py.
const GREEN: Array[String] = ["ledge_grass", "ledge_bush", "pine", "pine_low"]
# The Python of tools/park_crags.py, with the versions that carved the stone in the repository.
const PYTHON_SETUP := "uv venv --python 3.13 artifacts/local/park-python && uv pip install --python artifacts/local/park-python numpy==2.5.5 scipy==1.18.1 numba==0.68.1 scikit-image==0.26.0 zstandard==0.26.0 fast-simplification==0.2.0 && export PARK_PYTHON=\"$PWD/artifacts/local/park-python/bin/python\""
const TOOL_FILES := [
	"res://tools/park_cliff_bake.gd",
	"res://tools/cliff_mesher.gd",
	"res://tools/park_crags.py",
	"res://tools/park_rubble.gd",
	"res://src/world/park/rubble.gd",
	"res://src/world/park/cliff_shape.gd",
	"res://src/world/park/ground_squares.gd",
	"res://src/world/park/crag_shape.gd",
	"res://src/core/rock_beds.gd",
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
		var problem := relay_stones(map_id) if OS.get_cmdline_user_args().has("--stones") else bake(map_id, only)
		if not problem.is_empty():
			printerr("park_cliff_bake: %s failed: %s" % [map_id, problem])
			quit(1)
			return
		print("park_cliff_bake: %s in %.1f s" % [map_id, (Time.get_ticks_msec() - started) / 1000.0])
	quit(0)


static func bake(map_id: String, only := Rect2()) -> String:
	var dir := "%s/%s" % [OUT_DIR, map_id]
	var ground := _ground_of(map_id)
	if ground == null:
		return "no baked ground in %s" % dir
	var kind: Dictionary = CliffShape.ROCKS[CliffShape.rock_of(map_id)]
	var outline := outline_of(map_id, ground)
	var tiles := PackedInt32Array()
	for index in TILES * TILES:
		var tile := Rect2(Vector2(index % TILES, index / TILES) * CliffMesher.TILE_M - Vector2.ONE * CliffShape.HALF, Vector2.ONE * CliffMesher.TILE_M)
		if not only.has_area() or only.intersects(tile):
			tiles.append(index)
	var level := fineness_of_tiles(dir + "/graph.bin")
	var built: Array = []
	built.resize(tiles.size())
	var job := WorkerThreadPool.add_group_task(func(at: int) -> void:
		var x := tiles[at] % TILES
		var z := tiles[at] / TILES
		var fineness := level[tiles[at]]
		var apart_m := CliffMesher.TILE_M / float(CliffMesher.FINENESS[fineness][0])
		var salt := map_id.hash() & 0xffff
		var rock := CliffShape.coarse(kind, apart_m)
		var mesher := CliffMesher.new(CragShape.new(ground, rock, salt, outline) if outline != null else CliffShape.new(ground, rock, salt))
		var mixed := false
		for side: Vector2i in [Vector2i(x - 1, z), Vector2i(x + 1, z), Vector2i(x, z - 1), Vector2i(x, z + 1)]:
			if side.x >= 0 and side.y >= 0 and side.x < TILES and side.y < TILES and level[side.y * TILES + side.x] != fineness:
				mixed = true
		if mesher.build(x, z, fineness, mixed):
			built[at] = mesher
	, built.size(), THREADS, false, "park cliffs %s" % map_id)
	WorkerThreadPool.wait_for_group_task_completion(job)
	var meshes: Array[ArrayMesh] = []
	var places := PackedVector3Array()
	var corners := 0
	var triangles := 0
	var blocks := {}
	var plants := {}
	for index in built.size():
		if built[index] == null:
			continue
		corners += built[index].points.size()
		triangles += built[index].faces.size() / 3
		var block := Vector2i(tiles[index] % TILES, tiles[index] / TILES) / JOINED
		if not blocks.has(block):
			blocks[block] = []
		blocks[block].append(built[index])
	if outline != null:
		var decks := carve_decks(map_id, outline, only)
		if decks.is_empty():
			return "no decks from tools/park_crags.py"
		plants = decks.plants
		for block: Vector2i in decks.stone:
			corners += decks.stone[block].points.size()
			triangles += decks.stone[block].faces.size() / 3
			if not blocks.has(block):
				blocks[block] = []
			blocks[block].append(decks.stone[block])
	for block: Vector2i in blocks:
		var from := Vector3(block.x, 0.0, block.y) * JOINED * CliffMesher.TILE_M - Vector3(CliffShape.HALF, 0.0, CliffShape.HALF)
		meshes.append(CliffMesher.mesh_of(blocks[block], from))
		places.append(from)
	var pack := Resource.new()
	pack.set_meta(&"tiles", meshes)
	pack.set_meta(&"places", places)
	if not plants.is_empty():
		pack.set_meta(&"plants", plants)
	var wrong := ResourceSaver.save(pack, dir + "/cliffs.res", ResourceSaver.FLAG_COMPRESS)
	if wrong != OK:
		return "cannot write cliffs.res: %s" % error_string(wrong)
	var file := FileAccess.open_compressed(dir + "/cliff_mask.bin", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return "cannot write cliff_mask.bin"
	var mask := outline.mask(ground) if outline != null else ground.mask()
	if only.has_area():
		var baked := {}
		for index in tiles:
			baked[index] = true
		for k in mask.size():
			var spot := Vector2i(k % CliffShape.SIDE, k / CliffShape.SIDE) * int(CliffShape.STEP) / int(CliffMesher.TILE_M)
			if not baked.has(mini(spot.y, TILES - 1) * TILES + mini(spot.x, TILES - 1)):
				mask[k] = 0
	file.store_buffer(mask)
	file.close()
	var stones := _lay_stones(map_id, ground)
	if stones < 0:
		return "cannot write rubble.bin"
	var files := {}
	for name: String in ["cliffs.res", "cliff_mask.bin", "rubble.bin"]:
		files[name] = FileAccess.get_sha256(dir + "/" + name)
	var info := {
		"schema": BAKE_SCHEMA, "map": map_id, "park_sha256": FileAccess.get_sha256("%s/%s.json" % [PARK_DIR, map_id]),
		"bake_json_sha256": FileAccess.get_sha256(dir + "/bake.json"), "turned_sha256": FileAccess.get_sha256(dir + "/turned.bin") if FileAccess.file_exists(dir + "/turned.bin") else "missing",
		"tool_sha256": "one place only" if only.has_area() else tool_sha256(),
		"tiles": meshes.size(), "vertices": corners, "triangles": triangles, "stones": stones, "files": files,
	}
	_write_note(dir, info)
	print("park_cliff_bake: %s has %d tiles, %d vertices, %d triangles, %d stones, %.1f MB" % [map_id, meshes.size(), corners, triangles, stones,
		FileAccess.get_file_as_bytes(dir + "/cliffs.res").size() / 1048576.0])
	return ""


# The stone under the decks of a park in the sky, one piece for every block of tiles, and what grows on its ledges:
# { species: [Transform3D] }.
static func carve_decks(map_id: String, outline: CragShape.Outline, only: Rect2) -> Dictionary:
	var to := OS.get_user_data_dir().path_join("crags_%s" % map_id)
	DirAccess.make_dir_recursive_absolute(to)
	for map: Array in [["cloth", outline.cloth_at], ["slopes", outline.slopes]]:
		var file := FileAccess.open("%s/%s.bin" % [to, map[0]], FileAccess.WRITE)
		file.store_buffer(map[1])
		file.close()
	var line := FileAccess.open(to + "/line.bin", FileAccess.WRITE)
	var graph = ParkGraph.read("%s/%s/graph.bin" % [OUT_DIR, map_id])
	for node in graph.node_count():
		if graph.node_flags[node] & ParkGraph.LINE != 0:
			line.store_float(graph.px[node])
			line.store_float(graph.pz[node])
	line.close()
	var python := OS.get_environment("PARK_PYTHON")
	var args := [ProjectSettings.globalize_path("res://tools/park_crags.py"), map_id, "--work=" + to]
	if only.has_area():
		args.append("--box=%f,%f,%f,%f" % [only.position.x, only.position.y, only.end.x, only.end.y])
	var said := []
	if OS.execute(python if not python.is_empty() else "python3", args, said, true) != 0:
		printerr("%s\npark_cliff_bake: tools/park_crags.py failed, see above. If it misses a package, run this once in the top folder of the checkout (it needs uv) and bake again from the same shell:\n\n%s\n" % ["\n".join(said), PYTHON_SETUP])
		return {}
	print("\n".join(said).strip_edges())
	var out := {}
	var file := FileAccess.open(to + "/decks.bin", FileAccess.READ)
	for n in file.get_32():
		var block := Vector2i(file.get_32(), file.get_32())
		var count := file.get_32()
		var corners := file.get_32()
		var piece := CliffMesher.new(null)
		piece.points = file.get_buffer(count * 12).to_vector3_array()
		piece.normals = file.get_buffer(count * 12).to_vector3_array()
		piece.shade = file.get_buffer(count * 4).to_float32_array()
		piece.bare = file.get_buffer(count * 4).to_float32_array()
		piece.tone = file.get_buffer(count * 4).to_float32_array()
		piece.streak = file.get_buffer(count * 4).to_float32_array()
		piece.faces = file.get_buffer(corners * 4).to_int32_array()
		out[block] = piece
	var plants := {}
	for n in file.get_32():
		var row := file.get_buffer(24).to_float32_array()
		var species: String = GREEN[int(row[5])]
		if not plants.has(species):
			plants[species] = []
		plants[species].append(Transform3D(Basis.from_euler(Vector3(0.0, row[3], 0.0)).scaled(Vector3.ONE * row[4]), Vector3(row[0], row[1], row[2])))
	return {"stone": out, "plants": plants}


static func relay_stones(map_id: String) -> String:
	var dir := "%s/%s" % [OUT_DIR, map_id]
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "/cliffs.json"))
	var ground := _ground_of(map_id)
	if ground == null or info == null:
		return "no baked ground and rock in %s" % dir
	var stones := _lay_stones(map_id, ground)
	if stones < 0:
		return "cannot write rubble.bin"
	for name: String in ["tiles", "vertices", "triangles"]:
		info[name] = int(info[name])
	info.stones = stones
	info.files["rubble.bin"] = FileAccess.get_sha256(dir + "/rubble.bin")
	_write_note(dir, info)
	print("park_cliff_bake: %s has %d stones" % [map_id, stones])
	return ""


# How many stones it laid, below zero when it cannot write them.
static func _lay_stones(map_id: String, ground: CliffShape.Ground) -> int:
	var dir := "%s/%s" % [OUT_DIR, map_id]
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
	var skip := read_skip(dir)
	# A cell that touches the box even with one corner counts.
	for row: Dictionary in park.park_rows:
		if ParkRecipes.lines_ground(row):
			_leave_out(skip, row, _box(row, CliffShape.STEP * 0.75))
	if park.has("air"):
		# No floor under the rim, only sky.
		for k in skip.size():
			if ground.heights[k + k / (CliffShape.SIDE - 1)] < CragShape.SKY_Y:
				skip[k] = 1
	var roads := ParkRubble.roads_of(dir) if park.get("road_stones", false) else PackedFloat32Array()
	var stones := ParkRubble.new(ground, skip, map_id).lay(ParkSpill.rows_of(park), Rubble.has_stands(park), roads)
	var file := FileAccess.open_compressed(dir + "/rubble.bin", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return -1
	file.store_buffer(ParkRubble.pack(stones))
	file.close()
	return stones.size()


static func _write_note(dir: String, info: Dictionary) -> void:
	var note := FileAccess.open(dir + "/cliffs.json", FileAccess.WRITE)
	note.store_string(JSON.stringify(info, "  ", true) + "\n")
	note.close()


# The park's baked ground, with the rock kept flat behind what is built onto it.
static func _ground_of(map_id: String) -> CliffShape.Ground:
	var ground := read_ground("%s/%s" % [OUT_DIR, map_id])
	if ground == null:
		return null
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [PARK_DIR, map_id]))["park_rows"]:
		if String(row.recipe) != "" and row.at is Array and not ParkRecipes.rock_over_ground(row):
			ground.keep_calm(Vector2(row.at[0], row.at[1]), ParkRecipes.floor_of(row), float(row.yaw_deg))
	return ground


# Where the tops of a park in the sky end, null for a park with land all round.
static func outline_of(map_id: String, ground: CliffShape.Ground) -> CragShape.Outline:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [PARK_DIR, map_id]))
	if not park.has("air"):
		return null
	var cloth := PackedByteArray()
	cloth.resize(CliffShape.SIDE * CliffShape.SIDE)
	var slung: Array = ParkDefs.SURFACES[map_id].get("canvas", [])
	for row: Dictionary in park.park_rows:
		if not slung.has(String(row.id)):
			continue
		var frame := ParkStamps.frame(row)
		frame.length += 2.0
		frame.width += 2.0
		for k in cloth.size():
			if ParkStamps.inside(frame, (k % CliffShape.SIDE) * CliffShape.STEP - CliffShape.HALF, (k / CliffShape.SIDE) * CliffShape.STEP - CliffShape.HALF):
				cloth[k] = 1
	var outline := CragShape.Outline.make(ground.heights, cloth, CLOUD_FOOT_Y)
	outline.take_slopes(ground.mask())
	return outline


static func fineness_of_tiles(path: String) -> PackedInt32Array:
	var away := PackedFloat32Array()
	away.resize(TILES * TILES)
	away.fill(INF)
	var graph = ParkGraph.read(path)
	for node in graph.node_count():
		if graph.node_flags[node] & ParkGraph.LINE == 0:
			continue
		var at := Vector2(graph.px[node], graph.pz[node]) + Vector2.ONE * CliffShape.HALF
		for tile in away.size():
			var low := Vector2(tile % TILES, tile / TILES) * CliffMesher.TILE_M
			away[tile] = minf(away[tile], at.distance_to(at.clamp(low, low + Vector2.ONE * CliffMesher.TILE_M)))
	var out := PackedInt32Array()
	for metres in away:
		out.append(0 if metres < NEAR_M[0] else 1 if metres < NEAR_M[1] else 2)
	return out


# Poured concrete, holes and the ground under OWN_ROCK and built walls stay as they are.
static func read_ground(dir: String) -> CliffShape.Ground:
	var file := FileAccess.open_compressed(dir + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return null
	var heights := file.get_buffer(CliffShape.SIDE * CliffShape.SIDE * 4).to_float32_array()
	file.close()
	return CliffShape.Ground.make(heights, read_skip(dir), GroundSquares.read(dir))


# One byte per cell, not zero where no rock is drawn.
static func read_skip(dir: String) -> PackedByteArray:
	var skip := FileAccess.get_file_as_bytes(dir + "/holes.bin")
	var surface := FileAccess.get_file_as_bytes(dir + "/surface.bin")
	for k in surface.size():
		if surface[k] == CONCRETE:
			skip[k] = 1
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [PARK_DIR, dir.get_file()]))
	for row: Dictionary in park.park_rows + [park.landmark]:
		if OWN_ROCK.has(String(row.recipe)):
			_leave_out(skip, row, _box(row, OWN_ROCK[String(row.recipe)]))
		elif OWN_FACE.has(String(row.recipe)):
			_leave_out(skip, row, OWN_FACE[String(row.recipe)])
		elif row.at is Array and ParkRecipes.wall_of_its_own(row):
			_leave_out(skip, row, _box(row, OWN_WALL_M))
		elif ParkRecipes.lines_ground(row) and String(row.recipe).begins_with("liner_"):
			_leave_out(skip, row, _box(row, CliffShape.STEP * 0.75))
	return skip


static func _box(row: Dictionary, margin: float) -> Rect2:
	var size := ParkRecipes.floor_of(row)
	return Rect2(size * -0.5, size).grow(margin)


static func _leave_out(skip: PackedByteArray, row: Dictionary, box: Rect2) -> void:
	var side := CliffShape.SIDE - 1
	for k in skip.size():
		var off := (Vector2(k % side + 0.5, k / side + 0.5) * CliffShape.STEP - Vector2.ONE * CliffShape.HALF - Vector2(row.at[0], row.at[1])).rotated(deg_to_rad(row.yaw_deg))
		if box.has_point(off):
			skip[k] = 1


static func tool_sha256() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for path in TOOL_FILES:
		ctx.update(FileAccess.get_file_as_bytes(path))
	return ctx.finish().hex_encode()
