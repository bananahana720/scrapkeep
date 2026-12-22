extends Node3D

# Draws the loose stones at the feet of a park's walls. tools/park_rubble.gd lays them
# and says which of them may be how big. None of them is solid.

const STONES := "res://assets/models/park/rubble.glb"
const PAINT := "res://assets/park/rubble.gdshader"
const NORMALS := "res://assets/models/park/rubble_normal.webp"
const STEP_M := 0.0256
const DEEP_M := 300.0
const CHUNK_M := 80.0
const BIG_M := 0.35
const BIG_SEEN_M := 340.0
const SMALL_SEEN_M := 75.0

var _path := ""
var _task := -1
var _chunks: Array[Dictionary] = []
var _next := 0
static var _paint: ShaderMaterial


static func chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(int((x + 800.0) / CHUNK_M), int((z + 800.0) / CHUNK_M))


func start(map_id: String, threaded: bool) -> void:
	name = "Rubble"
	_path = "res://assets/park/%s/rubble.bin" % map_id
	if not threaded:
		_read(_path, _chunks)
		while _next < _chunks.size():
			_hang(_chunks[_next])
			_next += 1
		return
	ResourceLoader.load_threaded_request(STONES)
	ResourceLoader.load_threaded_request(NORMALS)
	_task = WorkerThreadPool.add_task(_read.bind(_path, _chunks), false, "park rubble")


func is_ready() -> bool:
	return _task == -1 and _next == _chunks.size()


func _process(_delta: float) -> void:
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task) or ResourceLoader.load_threaded_get_status(STONES) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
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


# Off the main thread: one buffer of places for every kind of stone in every chunk.
static func _read(path: String, chunks: Array[Dictionary]) -> void:
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return
	var rng := RandomNumberGenerator.new()
	for c in file.get_32():
		var key := Vector2i(file.get_8(), file.get_8())
		rng.seed = key.x * 100 + key.y
		var kinds := [rng.randi() % 6, rng.randi() % 6]
		var middle := Vector3((key.x + 0.5) * CHUNK_M - 800.0, 0.0, (key.y + 0.5) * CHUNK_M - 800.0)
		var chunk := {"at": middle, "sets": {}}
		for n in file.get_16():
			var x := file.get_16() * STEP_M - 800.0
			var z := file.get_16() * STEP_M - 800.0
			var y := file.get_16() * STEP_M - DEEP_M
			var size := file.get_16() / 1000.0
			var lie := Basis.from_euler(Vector3((rng.randf() - 0.5) * 0.7, rng.randf() * TAU, (rng.randf() - 0.5) * 0.7))
			if rng.randf() < 0.3:
				lie = lie * Basis(Vector3.RIGHT, PI)
			lie = lie.scaled(Vector3(1.0, lerpf(0.75, 1.15, rng.randf()), 1.0) * size)
			var set_id := Vector2i(1 if size >= BIG_M else 2, kinds[rng.randi() % 2])
			if not chunk.sets.has(set_id):
				chunk.sets[set_id] = PackedFloat32Array()
			chunk.sets[set_id].append_array([lie.x.x, lie.y.x, lie.z.x, x - middle.x, lie.x.y, lie.y.y, lie.z.y, y, lie.x.z, lie.y.z, lie.z.z, z - middle.z])
		chunks.append(chunk)


func _hang(chunk: Dictionary) -> void:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = load(PAINT)
		_paint.set_shader_parameter("fine", load(NORMALS))
	var stones := _stones()
	for set_id: Vector2i in chunk.sets:
		var buffer: PackedFloat32Array = chunk.sets[set_id]
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = stones[set_id.x * 6 + set_id.y - 6]
		many.instance_count = buffer.size() / 12
		many.buffer = buffer
		var view := MultiMeshInstance3D.new()
		view.multimesh = many
		view.material_override = _paint
		view.position = chunk.at
		view.visibility_range_end = BIG_SEEN_M if set_id.x == 1 else SMALL_SEEN_M
		view.visibility_range_end_margin = 10.0
		if set_id.x == 2:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)


static var _meshes: Array[Mesh] = []


# Six stones for the big ones, then the same six with few faces for the small ones.
static func _stones() -> Array[Mesh]:
	if _meshes.is_empty():
		var scene: Node = load(STONES).instantiate()
		for level in ["big", "small"]:
			for view: MeshInstance3D in scene.find_children("*_" + level, "MeshInstance3D", true, false):
				_meshes.append(view.mesh)
		scene.free()
	return _meshes


static func reset_for_tests() -> void:
	_paint = null
	_meshes.clear()
