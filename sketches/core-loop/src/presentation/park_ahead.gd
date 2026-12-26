extends Node

# Does work of the next park's entry while this one is played: its files (entry_files.gd), the stones on its ropes and the
# loose end its Warden throws, and his dress: the iron and the ink hull of his meshes, and his paint. Each is kept where the
# entry looks for it, so what is not done when the ball comes is done then, as before.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const EntryFiles := preload("res://src/presentation/entry_files.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const IslandBallast := preload("res://src/combat/island_ballast.gd")
const IslandLash := preload("res://src/combat/island_lash.gd")
const WardenIron := preload("res://src/presentation/warden_iron.gd")

const ROOM_USEC := 2000

var _assets: HeroAssets
var _family := ""
var _iron := false
var _stones := false
var _files: Array[String] = []
var _claims := {}
# The entry finds these in the cache as long as they are held.
var _held: Array[Resource] = []
var _jobs: Array[Callable] = []
var _listed := false
var _task := -1
# What the running task leaves behind is kept by this.
var _keep := Callable()


# `spec` is the park's row for him, as its map tells it.
static func begin(parent: Node, assets: HeroAssets, map_id: String, family: String, spec: Dictionary) -> Node:
	var work: Node = load("res://src/presentation/park_ahead.gd").new()
	work.name = "ParkAhead"
	work._stones = map_id in IslandBallast.MAPS
	work._assets = assets
	work._family = family
	work._iron = String(spec.get("mounting", "")) in WardenIron.MOUNTINGS
	work._files.assign(HeroAssets.warden_files(family) + EntryFiles.of(map_id))
	parent.add_child(work)
	return work


func _process(_delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_finish_task()
	if BuildBudget.priority_active() or not BuildBudget.has_room(ROOM_USEC):
		return
	var from := Time.get_ticks_usec()
	if not _files.is_empty() or not _claims.is_empty():
		_read_files()
	elif not _listed:
		_list()
	elif _jobs.is_empty():
		set_process(false)
	else:
		_jobs.pop_front().call()
	BuildBudget.record(Time.get_ticks_usec() - from)


func is_done() -> bool:
	return _listed and _jobs.is_empty() and _task < 0


func _exit_tree() -> void:
	if _task >= 0:
		_finish_task()
	BackgroundLoads.drop_claims(_claims)


# One file at a time: whoever needs one now, the arena of this very park too, is not kept waiting behind a long row.
func _read_files() -> void:
	for path: String in _claims.keys():
		if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		var file := BackgroundLoads.take_claimed(_claims, path)
		_held.append(file)
		if path in HeroAssets.warden_files(_family):
			_assets.hold_scene(path, file as PackedScene)
		if file is Shader:
			_jobs.append(_read_shader.bind(file))
	if not _files.is_empty():
		BackgroundLoads.claim(_claims, _files.pop_front())


func _list() -> void:
	_listed = true
	if _stones:
		_jobs.append(_cut_stones)
		_jobs.append(_lay_lash)
		for shader: Shader in [IslandBallast.Rock, IslandBallast.Scan, IslandLash.Paint] + IslandLash.MELTS:
			_jobs.append(_read_shader.bind(shader))
	var slots := {}
	for row in _assets.warden_meshes(_family):
		var mesh := row.mesh as ArrayMesh
		if mesh == null:
			continue
		if _iron:
			_jobs.append(_lay_iron.bind(mesh, row.on_bones))
			_jobs.append(func() -> void: _weld(WardenIron.mesh_of(mesh, row.on_bones) as ArrayMesh))
		else:
			_jobs.append(_weld.bind(mesh))
		for i in mesh.get_surface_count():
			var slot := HeroAssets.slot_of(mesh, i)
			if slot == "glass" or HeroAssets.SLOTS.has(slot):
				slots[slot] = true
	for slot: String in slots:
		_jobs.append(func() -> void: _assets.material(slot))


func _lay_iron(mesh: ArrayMesh, lit: bool) -> void:
	if WardenIron.is_made(mesh, lit):
		return
	var surfaces := WardenIron.read(mesh)
	_keep = WardenIron.keep.bind(mesh, lit, surfaces)
	_task = WorkerThreadPool.add_task(WardenIron.lay.bind(surfaces, lit), false, "warden iron")


func _weld(mesh: ArrayMesh) -> void:
	if InkOutline.has_hull(mesh):
		return
	var surfaces := InkOutline.read(mesh)
	if surfaces.is_empty():
		return
	var sums := {}
	_keep = InkOutline.keep.bind(mesh, surfaces, sums)
	_task = WorkerThreadPool.add_task(_weld_into.bind(surfaces, sums), false, "warden ink")


static func _weld_into(surfaces: Array, sums: Dictionary) -> void:
	sums.merge(InkOutline.weld(surfaces))


# A shader is read when it is first used, 5 to 30 ms each.
func _read_shader(shader: Shader) -> void:
	if BackgroundLoads.lanes() > 0:
		_keep = func() -> void: pass
		_task = WorkerThreadPool.add_task(_read.bind(shader), false, "entry shader")


static func _read(shader: Shader) -> void:
	shader.get_rid()


func _cut_stones() -> void:
	var cut := {}
	_keep = IslandBallast.keep.bind(cut)
	_task = WorkerThreadPool.add_task(IslandBallast.cut_all.bind(cut), false, "island stones")


func _lay_lash() -> void:
	var laid := []
	_keep = func() -> void: IslandLash.keep(IslandLash.LONG_M, IslandLash.STEP_M, laid)
	_task = WorkerThreadPool.add_task(_lay_into.bind(laid), false, "island lash")


static func _lay_into(laid: Array) -> void:
	laid.append_array(IslandLash.strands(IslandLash.LONG_M, IslandLash.STEP_M))


func _finish_task() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_keep.call()
	_keep = Callable()
