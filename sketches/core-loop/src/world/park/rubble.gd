extends Node3D

# Draws the loose stones at the feet of a park's walls. tools/park_rubble.gd lays them
# and says which of them may be how big. None of them is solid.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const DetailChain := preload("res://src/core/detail_chain.gd")
const KIT := "res://assets/models/rubble/%s.glb"
# The same models one metre long and with their steps of detail, made by tools/bake_detail.gd.
const CHAINED := "res://assets/models/rubble/levels/%s.res"
const PAINT := "res://assets/park/rubble.gdshader"
const STEP_M := 0.0256
const DEEP_M := 300.0
# The baked files are cut this way too. No batch may be larger than DetailChain.BATCH_M.
const CHUNK_M := 80.0
# What tools/park_rubble.gd picks from, by number: four blocks, four stones, three heaps.
const MODELS := {
	"w1": [
		"w1_block_a_lod1", "w1_block_b_lod1", "w1_block_c_lod1", "w1_block_d_lod1", "w1_stone_a_lod1", "w1_stone_b_lod1",
		"w1_stone_c_lod1", "w1_stone_d_lod1", "w1_scree_a_lod1", "w1_scree_b_lod1", "w1_scree_c_lod1",
	],
	"w2": [
		"w2_block_a_lod1", "w2_block_b_lod1", "w2_block_c_lod1", "w2_block_a_lod1", "w2_block_a_lod2", "w2_block_b_lod2",
		"w2_block_c_lod2", "w2_block_b_lod2", "w2_scree_a_lod1", "w2_scree_b_lod1", "w2_scree_c_lod1",
	],
	"w3": [
		"w3_slab_a_lod1", "w3_slab_b_lod1", "w3_slab_c_lod1", "w3_slab_d_lod1", "w3_slab_a_lod2", "w3_slab_b_lod2",
		"w3_slab_c_lod2", "w3_slab_d_lod2", "w1_scree_a_lod1", "w1_scree_b_lod1", "w1_scree_c_lod1",
	],
}
# Small stones are the same everywhere, only their paint differs.
const SMALL := ["w1_stone_a_lod2", "w1_stone_b_lod2", "w1_stone_c_lod2", "w1_stone_d_lod2"]
const BLOCKS := 0
const STONES := 4
const SCREE := 8
# A slab that sticks out of a wall, by its number, and the square timber under it. Only in a park with "wall_stands".
const SHELF_MODELS := {11: "w3_slab_c_lod1", 13: "w3_slab_a_lod1", 14: "w3_slab_b_lod1", 15: "w3_slab_d_lod1"}
const SHELVES: Array[int] = [11, 13, 14, 15]
const POST := 12
const TIMBER := "res://assets/textures/pbr/w2_timber_post_%s.png"
const SMALL_M := 0.35
# Every small stone is tilted and stretched a little, by no more than this. Blocks lie nearly as they were laid.
const TILT := 0.17
const POST_TILT := 0.16
const TALLEST := 1.2
const SEEN_M := 380.0
const SMALL_SEEN_M := 75.0

var _path := ""
var _world := "w1"
var _task := -1
var _chunks: Array[Dictionary] = []
var _next := 0
var _waiting: Array[String] = []
static var _paint: ShaderMaterial


# Whether this park has slabs on posts along its walls.
static func has_stands(park: Dictionary) -> bool:
	return park.get("wall_stands", false)


static func chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(int((x + 800.0) / CHUNK_M), int((z + 800.0) / CHUNK_M))


func start(map_id: String, threaded: bool, with_stands := false) -> void:
	name = "Rubble"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_path = "res://assets/park/%s/rubble.bin" % map_id
	_world = ParkDefs.RUBBLE.get(map_id, "w1")
	if not threaded:
		_read(_path, _chunks)
		while _next < _chunks.size():
			_hang(_chunks[_next])
			_next += 1
		return
	for model: String in MODELS[_world] + SMALL + (SHELF_MODELS.values() if with_stands else []):
		if not _waiting.has(CHAINED % model):
			_waiting.append(CHAINED % model)
			BackgroundLoads.request(_waiting[-1])
	_task = WorkerThreadPool.add_task(_read.bind(_path, _chunks), false, "park rubble")


func is_ready() -> bool:
	return _task == -1 and _next == _chunks.size()


func _process(_delta: float) -> void:
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		for path in _waiting:
			if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
		for path in _waiting:
			# Held until _model has loaded it again from the cache.
			var held := BackgroundLoads.take(path)
			if held != null:
				_model(path.get_file().get_basename())
		_waiting.clear()
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	var until := Time.get_ticks_usec() + 800
	while _next < _chunks.size() and Time.get_ticks_usec() < until:
		_hang(_chunks[_next])
		_next += 1
	if _next == _chunks.size():
		_chunks.clear()
		_next = 0
		set_process(false)


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for path in _waiting:
		BackgroundLoads.drop(path)
	_waiting.clear()


# Every stone tools/park_rubble.gd laid, in the order of the chunks.
static func read_stones(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if not is_instance_valid(file):
		return out
	for c in file.get_32():
		file.get_16()
		for n in file.get_16():
			var x := file.get_16() * STEP_M - 800.0
			var z := file.get_16() * STEP_M - 800.0
			var y := file.get_16() * STEP_M - DEEP_M
			out.append({"x": x, "y": y, "z": z, "size": file.get_16() / 1000.0, "kind": file.get_8(), "yaw": file.get_8() / 256.0 * TAU})
	return out


# Off the main thread: one buffer of places for every kind of stone in every chunk.
static func _read(path: String, chunks: Array[Dictionary]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var by_key := {}
	for stone: Dictionary in read_stones(path):
		var size: float = stone.size
		var kind: int = stone.kind
		var x: float = stone.x
		var z: float = stone.z
		var little := size < SMALL_M
		var key := Vector3i(int((x + 800.0) / CHUNK_M), int((z + 800.0) / CHUNK_M), int(little))
		if not by_key.has(key):
			by_key[key] = {"at": Vector3((key.x + 0.5) * CHUNK_M - 800.0, 0.0, (key.y + 0.5) * CHUNK_M - 800.0), "sets": {}}
			chunks.append(by_key[key])
		var chunk: Dictionary = by_key[key]
		var sets: Dictionary = chunk.sets
		var at: Vector3 = chunk.at
		var small := kind >= STONES and kind < SCREE
		var tilt := TILT * 2.0 if small else POST_TILT if kind == POST else 0.06
		var lie := Basis.from_euler(Vector3((rng.randf() - 0.5) * tilt, stone.yaw, (rng.randf() - 0.5) * tilt))
		var stretch := lerpf(0.8, TALLEST, rng.randf())
		lie = lie.scaled(Vector3(1.0, stretch if small else 1.0, 1.0) * size)
		var set_id := Vector2i(kind, int(little))
		if not sets.has(set_id):
			sets[set_id] = PackedFloat32Array()
		sets[set_id].append_array([lie.x.x, lie.y.x, lie.z.x, x - at.x, lie.x.y, lie.y.y, lie.z.y, stone.y, lie.x.z, lie.y.z, lie.z.z, z - at.z])


func _hang(chunk: Dictionary) -> void:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = load(PAINT)
	for set_id: Vector2i in chunk.sets:
		var buffer: PackedFloat32Array = chunk.sets[set_id]
		var small := set_id.y == 1
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _post() if set_id.x == POST else _model(SMALL[set_id.x % 4] if small else _name_of(_world, set_id.x))
		many.instance_count = buffer.size() / 12
		many.buffer = buffer
		var view := MultiMeshInstance3D.new()
		view.multimesh = many
		view.material_override = null if set_id.x == POST else _paint
		view.position = chunk.at
		view.visibility_range_end = SMALL_SEEN_M if small else SEEN_M
		view.visibility_range_end_margin = 10.0
		DetailChain.hold_for(view, _largest(buffer))
		if small:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)


# The largest of the stones in a buffer, in metres.
static func _largest(buffer: PackedFloat32Array) -> float:
	var most := 0.0
	for at in range(0, buffer.size(), 12):
		for side in 3:
			most = maxf(most, Vector3(buffer[at + side], buffer[at + side + 4], buffer[at + side + 8]).length())
	return most


static func every_model() -> Array[String]:
	var out: Array[String] = []
	for model: String in MODELS.w1 + MODELS.w2 + MODELS.w3 + SMALL:
		if not out.has(model):
			out.append(model)
	return out


static func _name_of(world: String, kind: int) -> String:
	return SHELF_MODELS[kind] if SHELF_MODELS.has(kind) else MODELS[world][kind]


# How high the underside of a slab one metre long is at a place seen from its middle, INF where there is no slab.
static func underside(kind: int, at: Vector2) -> float:
	var low := INF
	var faces := _model(SHELF_MODELS[kind]).get_faces()
	for k in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(at.x, -1.0, at.y), Vector3.UP, faces[k], faces[k + 1], faces[k + 2])
		if hit != null:
			low = minf(low, hit.y)
	return low


# How far a block lying on level floor can stand out of it, for every metre of its length.
static func rise_of(map_id: String, kind: int) -> float:
	return _model(MODELS[ParkDefs.RUBBLE.get(map_id, "w1")][kind]).get_aabb().end.y + 0.015


static var _models := {}


static func _model(model: String) -> Mesh:
	if not _models.has(model):
		_models[model] = load(CHAINED % model)
	return _models[model]


# The model shrunk or grown so that its longest side is one metre.
static func one_metre(path: String) -> Mesh:
	var scene: Node = load(path).instantiate()
	var view: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var kit := SurfaceTool.new()
	kit.append_from(view.mesh, 0, Transform3D(Basis.from_scale(Vector3.ONE / view.mesh.get_aabb().get_longest_axis_size()), Vector3.ZERO))
	scene.free()
	return kit.commit()


# A square post one metre high with a board on its head and a sill under its foot.
static func _post() -> Mesh:
	if not _models.has("post"):
		var wood := StandardMaterial3D.new()
		wood.albedo_texture = load(TIMBER % "albedo")
		wood.normal_enabled = true
		wood.normal_texture = load(TIMBER % "normal")
		wood.roughness_texture = load(TIMBER % "roughness")
		wood.uv1_triplanar = true
		wood.uv1_scale = Vector3.ONE * 1.7
		var kit := SurfaceTool.new()
		for part: Array in [[Vector3(0.075, 1.0, 0.075), 0.5], [Vector3(0.24, 0.035, 0.11), 0.98], [Vector3(0.16, 0.05, 0.13), 0.02]]:
			var box := BoxMesh.new()
			box.size = part[0]
			kit.append_from(box, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, part[1], 0.0)))
		kit.set_material(wood)
		_models["post"] = kit.commit()
	return _models["post"]


static func reset_for_tests() -> void:
	_paint = null
	_models.clear()
