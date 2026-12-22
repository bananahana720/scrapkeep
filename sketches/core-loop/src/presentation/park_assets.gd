extends Node

# Packages in assets/park/<map>/warm_<pack>.json contain arrays of res:// paths.
# Hold the active and upcoming park only. The resource cache shares their dependencies.
const BuildBudget := preload("res://src/core/build_budget.gd")

var _stages
var _wanted := {}
var _held := {}
var _pending: Array[String] = []
var _reading := ""
var _samples: Array[Mesh] = []
var _sample: MeshInstance3D


static func paths(map_id: String) -> Array[String]:
	var result: Array[String] = []
	var folder := "res://assets/park/" + map_id
	if map_id.is_empty() or not DirAccess.dir_exists_absolute(folder):
		return result
	for name in DirAccess.get_files_at(folder):
		if not name.match("warm_*.json"):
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


func start(stages, events) -> void:
	_stages = stages
	process_mode = Node.PROCESS_MODE_ALWAYS
	events.stage_entered.connect(_entered)
	_plan(1, 1)


func _entered(stage: int, _retry: bool) -> void:
	_plan(stage, mini(stage + 1, _stages.COUNT))


func _plan(first: int, last: int) -> void:
	_wanted.clear()
	for index in range(first, last + 1):
		for path in paths(_stages.of(index).get("map", "")):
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
	if not _reading.is_empty() and ResourceLoader.load_threaded_get_status(_reading) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		var asset := ResourceLoader.load_threaded_get(_reading)
		if asset == null:
			push_error("Could not prepare " + _reading)
		elif _wanted.has(_reading):
			_held[_reading] = asset
			_collect(asset)
		_reading = ""
	if _reading.is_empty() and not _pending.is_empty():
		var path := _pending.pop_front() as String
		if ResourceLoader.load_threaded_request(path) == OK:
			_reading = path
		else:
			push_error("Could not request " + path)
	if not _samples.is_empty() and not get_viewport().disable_3d and BuildBudget.has_room():
		var began := Time.get_ticks_usec()
		_sample = MeshInstance3D.new()
		_sample.layers = 0
		_sample.mesh = _samples.pop_back()
		add_child(_sample)
		BuildBudget.record(Time.get_ticks_usec() - began)
	if ready_for_use():
		set_process(false)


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
	if not _reading.is_empty():
		ResourceLoader.load_threaded_get(_reading)
		_reading = ""
