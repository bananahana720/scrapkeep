extends Node

# Packages in assets/park/<map>/warm_<pack>.json contain arrays of res:// paths.
# Hold the active and upcoming park only. The resource cache shares their dependencies.
const PictureLayers := preload("res://src/core/picture_layers.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")

const ENTRY := "warm_entry.json"

var _stages
var _waiting := 0
var _wanted := {}
var _held := {}
var _pending: Array[String] = []
var _reading := ""
# A shader is read when it is first used, 5 to 30 ms each: on a worker, once its file is there.
var _shader: Shader
var _task := -1
var _samples: Array[Mesh] = []
var _sample: MeshInstance3D
# On a first start the samples do not wait for an open view: they stand together behind the
# cover until every pipeline is there. In play each would stop the picture.
var _covered := false
var _standing: Array[MeshInstance3D] = []
var _opening := {}


# ENTRY names what the entry of a park and its machines read, for whoever has the time to read it ahead.
static func paths(map_id: String, entry := true) -> Array[String]:
	var result: Array[String] = []
	var folder := "res://assets/park/" + map_id
	if map_id.is_empty() or not DirAccess.dir_exists_absolute(folder):
		return result
	for name in DirAccess.get_files_at(folder):
		if not name.match("warm_*.json") or (name == ENTRY and not entry):
			continue
		var file := folder.path_join(name)
		var entries = JSON.parse_string(FileAccess.get_file_as_string(file))
		if not entries is Array:
			push_error("Expected a park asset list in " + file)
			continue
		for path in entries:
			if not path is String or not path.begins_with("res://") or not ResourceLoader.exists(path):
				push_error("Invalid park asset in %s: %s" % [file, path])
			elif path not in result:
				result.append(path)
	return result


# `waiting` is the park a saved run goes on in: it comes first.
func start(stages, events, waiting := 0) -> void:
	_stages = stages
	_waiting = waiting
	process_mode = Node.PROCESS_MODE_ALWAYS
	events.stage_entered.connect(_entered)
	_plan([waiting, 1] if waiting > 1 else [1], waiting)
	_opening = _wanted.duplicate()


func ask_covered() -> void:
	if not _covered:
		_covered = true
		set_process(true)


func is_asked() -> bool:
	return _samples.is_empty() and not _opening.has(_reading) and not _pending.any(func(path: String) -> bool: return _opening.has(path))


func end_covered() -> void:
	_covered = false
	for sample in _standing:
		sample.queue_free()
	_standing.clear()


func _entered(stage: int, _retry: bool) -> void:
	_plan(range(stage, mini(stage + 1, _stages.COUNT) + 1), _waiting)


# A new run reads the first park alone: it would only be later with more to read.
func _plan(parks: Array, waiting := 0) -> void:
	_wanted.clear()
	for index: int in parks:
		for path in paths(_stages.of(index).get("map", ""), index > 1 or index == waiting):
			_wanted[path] = true
	for path in _held.keys():
		if not _wanted.has(path):
			_held.erase(path)
	_pending.clear()
	for path in _wanted:
		if path != _reading and not _held.has(path):
			_pending.append(path)
	set_process(true)


func assigned_count() -> int:
	return _wanted.size()


func ready_for_use() -> bool:
	return _pending.is_empty() and _reading.is_empty() and _samples.is_empty() and _sample == null


func _process(_delta: float) -> void:
	if _sample != null:
		_sample.queue_free()
		_sample = null
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task):
			_finish_task()
			_keep(_shader)
			_shader = null
	elif not _reading.is_empty() and BackgroundLoads.status(_reading) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		var asset := BackgroundLoads.take(_reading)
		if asset is Shader and BackgroundLoads.lanes() > 0:
			_shader = asset
			_task = WorkerThreadPool.add_task(_read_shader.bind(_shader), false, "entry shader")
		else:
			_keep(asset)
	if _reading.is_empty() and not _pending.is_empty():
		var path := _pending.pop_front() as String
		BackgroundLoads.request(path)
		_reading = path
	if _covered:
		while not _samples.is_empty():
			_standing.append(_stand_next())
	elif not _samples.is_empty() and not get_viewport().disable_3d and BuildBudget.has_room():
		var began := Time.get_ticks_usec()
		_sample = _stand_next()
		BuildBudget.record(Time.get_ticks_usec() - began)
	if ready_for_use():
		set_process(false)


static func _read_shader(shader: Shader) -> void:
	shader.get_rid()


func _finish_task() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


func _keep(asset: Resource) -> void:
	if asset == null:
		push_error("Could not prepare " + _reading)
	elif _wanted.has(_reading):
		_held[_reading] = asset
		_collect(asset)
	_reading = ""


func _stand_next() -> MeshInstance3D:
	var sample := MeshInstance3D.new()
	PictureLayers.put(sample, 0)
	sample.mesh = _samples.pop_back()
	add_child(sample)
	return sample


func _collect(asset: Resource) -> void:
	if asset is PackedScene:
		# Use the imported mesh without instantiating scripts, animation or physics.
		var state := (asset as PackedScene).get_state()
		for i in state.get_node_count():
			for j in state.get_node_property_count(i):
				if state.get_node_property_name(i, j) == &"mesh":
					var mesh = state.get_node_property_value(i, j)
					if mesh is Mesh and mesh not in _samples:
						_samples.append(mesh)
	elif asset is Mesh:
		_samples.append(asset)
	elif asset is Shader or asset is Material:
		var mat: Material = asset as Material
		if asset is Shader:
			var shader_mat := ShaderMaterial.new()
			shader_mat.shader = asset
			mat = shader_mat
		if mat is BaseMaterial3D or (mat is ShaderMaterial and mat.shader != null and mat.shader.get_mode() == Shader.MODE_SPATIAL):
			var sample := BoxMesh.new()
			sample.material = mat
			_samples.append(sample)


func _exit_tree() -> void:
	if _task >= 0:
		_finish_task()
	elif not _reading.is_empty():
		BackgroundLoads.drop(_reading)
		_reading = ""
