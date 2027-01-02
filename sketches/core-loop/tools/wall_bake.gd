extends SceneTree

# Bakes ground and wall rock into a .res from a height formula, with the canyon's own cliff mesher:
#
#   ground          one mesh, left out where the rock stands in front of it
#   tiles, places   the drawn rock, one mesh per 40 m tile
#   fallen          piece of the rubble kit -> where it lies, along the foot of the walls
#
#   godot --headless --path sketches/core-loop --script res://tools/wall_bake.gd -- [name ...]
#
# Names are the rows of sets() below; none means all. The crater's heights are kept for
# tools/crater_land.py.

const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const CliffMesher := preload("res://tools/cliff_mesher.gd")
const CraterLand := preload("res://src/presentation/crater_land.gd")
const EndingPlaces := preload("res://src/presentation/ending_places.gd")

const STEP := 2.0
const THREADS := 4
# Tiles whose near edge is within this of the middle are cut finer.
const NEAR_M := 185.0
const ROUGH_M := 0.22


# height: metres at (x, z). half: side of the baked square over two. level: the height outside it.
# rock: the mesher's kind. near: tiles closer than this are cut finer. clear: no fallen rock within it
# of the middle.
func _sets() -> Dictionary:
	var sets := {"crater": {"out": "res://assets/crater/rim.res", "height": CraterLand.height, "half": CraterLand.HALF,
		"level": CraterLand.TABLE_Y, "rock": "sandstone", "near": NEAR_M, "clear": CraterLand.WALL_FROM - 1.0, "rough": ROUGH_M}}
	for place: String in EndingPlaces.ROWS:
		var row: Dictionary = EndingPlaces.ROWS[place]
		if row.has("walls"):
			sets[place] = {"out": EndingPlaces.WALLS % row["walls"], "height": func(x: float, z: float) -> float:
				return EndingPlaces.height(place, x, z),
				"half": EndingPlaces.HALF, "level": 0.0, "rock": row["rock"], "near": 90.0, "clear": 30.0, "rough": 0.0}
	return sets


func _initialize() -> void:
	var sets := _sets()
	var names := OS.get_cmdline_user_args()
	var wrong: int = OK
	for key: String in sets:
		if names.is_empty() or key in names:
			wrong = maxi(wrong, _bake(key, sets[key]))
	quit(0 if wrong == OK else 1)


func _bake(key: String, row: Dictionary) -> Error:
	var started := Time.get_ticks_msec()
	var side := CliffShape.SIDE
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	var half: float = row["half"]
	var height: Callable = row["height"]
	for j in side:
		for i in side:
			var x := i * CliffShape.STEP - CliffShape.HALF
			var z := j * CliffShape.STEP - CliffShape.HALF
			heights[j * side + i] = height.call(x, z) if maxf(absf(x), absf(z)) <= half else row["level"]
	if key == "crater":
		var keep := ProjectSettings.globalize_path("res://").path_join("../../artifacts/local/crater")
		DirAccess.make_dir_recursive_absolute(keep)
		var file := FileAccess.open(keep.path_join("heights.f32"), FileAccess.WRITE)
		file.store_buffer(heights.to_byte_array())
		file.close()
	var skip := PackedByteArray()
	skip.resize((side - 1) * (side - 1))
	var ground := CliffShape.Ground.make(heights, skip)
	var pack := Resource.new()
	var counts := _bake_rock(ground, pack, row)
	var mask := ground.mask()
	pack.set_meta(&"ground", _ground_mesh(heights, mask, half, row["rough"]))
	pack.set_meta(&"fallen", _fallen(ground, row))
	var out: String = row["out"]
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var wrong := ResourceSaver.save(pack, out, ResourceSaver.FLAG_COMPRESS)
	print("wall_bake %s: %s, %d tiles, %d rock triangles, %.1f MB in %.1f s" % [key, error_string(wrong), counts.x, counts.y,
		FileAccess.get_file_as_bytes(out).size() / 1048576.0, (Time.get_ticks_msec() - started) / 1000.0])
	return wrong


func _bake_rock(ground: CliffShape.Ground, pack: Resource, row: Dictionary) -> Vector2i:
	var across := int(CliffShape.HALF * 2.0 / CliffMesher.TILE_M)
	var tiles: Array[Vector3i] = []
	var half: float = row["half"]
	for z in across:
		for x in across:
			var tile := Rect2(Vector2(x, z) * CliffMesher.TILE_M - Vector2.ONE * CliffShape.HALF, Vector2.ONE * CliffMesher.TILE_M)
			if not Rect2(-Vector2.ONE * half, Vector2.ONE * half * 2.0).intersects(tile):
				continue
			var near := Vector2.ZERO.distance_to(Vector2.ZERO.clamp(tile.position, tile.end))
			tiles.append(Vector3i(x, z, 1 if near < row["near"] else 2))
	var built: Array = []
	built.resize(tiles.size())
	var kind: Dictionary = CliffShape.ROCKS[row["rock"]]
	var job := WorkerThreadPool.add_group_task(func(at: int) -> void:
		var tile := tiles[at]
		var mesher := CliffMesher.new(CliffShape.new(ground, kind, CraterLand.SEED))
		var mixed := tiles.any(func(other: Vector3i) -> bool:
			return other.z != tile.z and absi(other.x - tile.x) + absi(other.y - tile.y) == 1)
		if mesher.build(tile.x, tile.y, tile.z, mixed):
			built[at] = mesher
	, built.size(), THREADS, false, "crater rim")
	WorkerThreadPool.wait_for_group_task_completion(job)
	var meshes: Array[ArrayMesh] = []
	var places := PackedVector3Array()
	var triangles := 0
	for mesher in built:
		if mesher == null:
			continue
		triangles += mesher.faces.size() / 3
		meshes.append(CliffMesher.mesh_of([mesher], mesher.corner))
		places.append(mesher.corner)
	pack.set_meta(&"tiles", meshes)
	pack.set_meta(&"places", places)
	return Vector2i(meshes.size(), triangles)


func _ground_mesh(heights: PackedFloat32Array, mask: PackedByteArray, half: float, lumps: float) -> ArrayMesh:
	var rough := FastNoiseLite.new()
	rough.seed = CraterLand.SEED
	rough.frequency = 0.16
	rough.fractal_octaves = 3
	var side := int(half * 2.0 / STEP) + 1
	var from := int((CliffShape.HALF - half) / CliffShape.STEP)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for j in side:
		var z := -half + j * STEP
		for i in side:
			var x := -half + i * STEP
			var y := heights[(j + from) * CliffShape.SIDE + i + from]
			# Flat where the far land meets it.
			var edge := smoothstep(half - 20.0, half, maxf(absf(x), absf(z)))
			st.add_vertex(Vector3(x, y + lumps * rough.get_noise_2d(x, z) * (1.0 - edge), z))
	for j in side - 1:
		for i in side - 1:
			var hidden := 0
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				if mask[(j + from + corner.y) * CliffShape.SIDE + i + from + corner.x] >= CliffShape.BARE:
					hidden += 1
			if hidden == 4:
				continue
			var a := j * side + i
			for index in [a, a + 1, a + side, a + 1, a + side + 1, a + side]:
				st.add_index(index)
	st.generate_normals()
	var kit := ImporterMesh.new()
	kit.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	return kit.get_mesh()


# Blocks and scree where the walls meet the ground, more and bigger close under the face.
func _fallen(ground: CliffShape.Ground, row: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = CraterLand.SEED
	var out := {}
	var side := CliffShape.SIDE
	var half: float = row["half"]
	var height: Callable = row["height"]
	var from := int((CliffShape.HALF - half) / CliffShape.STEP)
	for j in range(from, side - from):
		for i in range(from, side - from):
			var k := j * side + i
			if ground.hem[k] != 1 or rng.randf() > 0.16:
				continue
			var x := i * CliffShape.STEP - CliffShape.HALF + rng.randf_range(-1.5, 1.5)
			var z := j * CliffShape.STEP - CliffShape.HALF + rng.randf_range(-1.5, 1.5)
			# Never within the reach of a rolling ball, nor on the way home.
			if Vector2(x, z).length() < row["clear"]:
				continue
			var roll := rng.randf()
			var piece := "stone_" + "abcd"[rng.randi() % 4]
			var size := rng.randf_range(0.7, 2.2)
			if roll < 0.08:
				piece = "block_" + "abcd"[rng.randi() % 4]
				size = rng.randf_range(0.7, 1.7)
			elif roll < 0.2:
				piece = "scree_" + "abc"[rng.randi() % 3]
				size = rng.randf_range(0.6, 1.3)
			var normal := Vector3(-ground.gx[k], 1.0, -ground.gz[k]).normalized()
			var basis := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, rng.randf() * TAU)
			if not out.has(piece):
				out[piece] = [] as Array[Transform3D]
			out[piece].append(Transform3D(basis.scaled_local(Vector3.ONE * size), Vector3(x, height.call(x, z), z)))
	return out
