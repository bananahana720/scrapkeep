extends Node3D

# Draws the loose stones at the feet of a park's walls. tools/park_rubble.gd lays them
# and says which of them may be how big. None of them is solid.

const KIT := "res://assets/models/rubble/%s_%s.glb"
const WORLD := {"park_pit": "w2", "park_sinkhole": "w2", "park_islands": "w3", "park_crown": "w3"}
const PAINT := "res://assets/park/rubble.gdshader"
const STEP_M := 0.0256
const DEEP_M := 300.0
const CHUNK_M := 80.0
# What tools/park_rubble.gd picks from, by number. Stones that small use the same models with fewer faces.
const KINDS := ["block_a", "block_b", "block_c", "block_d", "stone_a", "stone_b", "stone_c", "stone_d", "scree_a", "scree_b", "scree_c"]
const BLOCKS := 0
const STONES := 4
const SCREE := 8
const SMALL_M := 0.35
const SEEN_M := 340.0
const SMALL_SEEN_M := 75.0

var _path := ""
var _world := "w1"
var _task := -1
var _chunks: Array[Dictionary] = []
var _next := 0
var _waiting: Array[String] = []
static var _paint: ShaderMaterial


static func chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(int((x + 800.0) / CHUNK_M), int((z + 800.0) / CHUNK_M))


func start(map_id: String, threaded: bool) -> void:
	name = "Rubble"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_path = "res://assets/park/%s/rubble.bin" % map_id
	_world = WORLD.get(map_id, "w1")
	if not ResourceLoader.exists(KIT % [_world, "stone_a"]):
		_world = "w1"
	if not threaded:
		_read(_path, _chunks)
		while _next < _chunks.size():
			_hang(_chunks[_next])
			_next += 1
		return
	for kind: String in KINDS:
		for level in _levels(kind):
			_waiting.append(KIT % [_world, kind + level])
			ResourceLoader.load_threaded_request(_waiting[-1])
	_task = WorkerThreadPool.add_task(_read.bind(_path, _chunks), false, "park rubble")


func is_ready() -> bool:
	return _task == -1 and _next == _chunks.size()


func _process(_delta: float) -> void:
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		for path in _waiting:
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
		for path in _waiting:
			_model(path)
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
		ResourceLoader.load_threaded_get(path)
	_waiting.clear()


# Every stone tools/park_rubble.gd laid, in the order of the chunks.
static func read_stones(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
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
	for stone in read_stones(path):
		var key := chunk_of(stone.x, stone.z)
		if not by_key.has(key):
			by_key[key] = {"at": Vector3((key.x + 0.5) * CHUNK_M - 800.0, 0.0, (key.y + 0.5) * CHUNK_M - 800.0), "sets": {}}
			chunks.append(by_key[key])
		var chunk: Dictionary = by_key[key]
		var tilt := 0.06 if stone.kind >= SCREE else 0.34
		var lie := Basis.from_euler(Vector3((rng.randf() - 0.5) * tilt, stone.yaw, (rng.randf() - 0.5) * tilt))
		lie = lie.scaled(Vector3(1.0, lerpf(0.8, 1.2, rng.randf()), 1.0) * stone.size)
		var set_id := Vector2i(stone.kind, 1 if stone.size < SMALL_M else 0)
		if not chunk.sets.has(set_id):
			chunk.sets[set_id] = PackedFloat32Array()
		chunk.sets[set_id].append_array([lie.x.x, lie.y.x, lie.z.x, stone.x - chunk.at.x, lie.x.y, lie.y.y, lie.z.y, stone.y, lie.x.z, lie.y.z, lie.z.z, stone.z - chunk.at.z])


func _hang(chunk: Dictionary) -> void:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = load(PAINT)
	for set_id: Vector2i in chunk.sets:
		var buffer: PackedFloat32Array = chunk.sets[set_id]
		var small := set_id.y == 1
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _model(KIT % [_world, KINDS[set_id.x] + _levels(KINDS[set_id.x])[set_id.y]])
		many.instance_count = buffer.size() / 12
		many.buffer = buffer
		var view := MultiMeshInstance3D.new()
		view.multimesh = many
		view.material_override = _paint
		view.position = chunk.at
		view.visibility_range_end = SMALL_SEEN_M if small else SEEN_M
		view.visibility_range_end_margin = 10.0
		if small:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)


# The endings of a kind's files: for stones of some size, and for small ones where a kind has them.
static func _levels(kind: String) -> Array[String]:
	return ["_lod1", "_lod2"] if kind.begins_with("stone") else ["_lod1"]


static var _models := {}


# The model shrunk or grown so that its longest side is one metre.
static func _model(path: String) -> Mesh:
	if not _models.has(path):
		var scene: Node = load(path).instantiate()
		var view: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var kit := SurfaceTool.new()
		kit.append_from(view.mesh, 0, Transform3D(Basis.from_scale(Vector3.ONE / view.mesh.get_aabb().get_longest_axis_size()), Vector3.ZERO))
		_models[path] = kit.commit()
		scene.free()
	return _models[path]


static func reset_for_tests() -> void:
	_paint = null
	_models.clear()
