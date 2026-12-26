extends Node

# Does work of the next park's entry while this one is played: the files of its Warden, the stones on its ropes and the
# loose end its Warden throws, and the iron and the ink hull of his meshes. Each is kept where the entry looks for it, so
# what is not done when the ball comes is done then, as before. The files of the park itself are read by park_assets.gd.
# His meshes are read back from the graphics card, which stops the game. So that waits until a picture covers the park, on
# the way to the boss: never in a fight. His paint is made of a picture read back as well, and is left to the entry.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const IslandBallast := preload("res://src/combat/island_ballast.gd")
const IslandLash := preload("res://src/combat/island_lash.gd")
const StoneLine := preload("res://src/world/stone_line.gd")
const Warden := preload("res://src/combat/warden.gd")
const WardenIron := preload("res://src/presentation/warden_iron.gd")

const ROOM_USEC := 2000

var _assets: HeroAssets
var _family := ""
var _iron := false
var _zinc := false
var _dressed := false
var _covered := Callable()
var _unread: Array[Dictionary] = []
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


# `spec` is the park's row for him, as its map tells it. `covered` says whether a picture lies over the park.
static func begin(parent: Node, assets: HeroAssets, map_id: String, family: String, spec: Dictionary, covered: Callable) -> Node:
	var work: Node = load("res://src/presentation/park_ahead.gd").new()
	work.name = "ParkAhead"
	work._stones = map_id in StoneLine.LINES
	work._assets = assets
	work._family = family
	work._covered = covered
	var hangs := String(spec.get("mounting", ""))
	work._iron = hangs in WardenIron.MOUNTINGS
	work._zinc = not work._iron and String(spec.get("variant", "")) == WardenIron.ZINC
	work._dressed = not Warden.wears_works(hangs)
	if work._dressed:
		work._files.assign(HeroAssets.warden_files(family))
	parent.add_child(work)
	return work


func _process(_delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_finish_task()
	if not _unread.is_empty() and _covered.call():
		_read_meshes()
		return
	if BuildBudget.priority_active() or not BuildBudget.has_room(ROOM_USEC):
		return
	var from := Time.get_ticks_usec()
	if not _files.is_empty() or not _claims.is_empty():
		_read_files()
	elif not _listed:
		_list()
	elif _jobs.is_empty():
		set_process(not _unread.is_empty())
	else:
		_jobs.pop_front().call()
	BuildBudget.record(Time.get_ticks_usec() - from)


func is_done() -> bool:
	return _listed and _unread.is_empty() and _jobs.is_empty() and _task < 0


# Everything else is done, or at least named, and his meshes wait for a picture.
func waits_for_cover() -> bool:
	return not _unread.is_empty()


func dresses_warden() -> bool:
	return _dressed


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
	if _dressed:
		_unread = _assets.warden_meshes(_family)


# Everything his dress needs of his meshes, at once: reading them stops the game until the graphics card has caught up.
func _read_meshes() -> void:
	for row in _unread:
		var mesh := row.mesh as ArrayMesh
		if mesh == null:
			continue
		if (_iron or _zinc) and not WardenIron.is_made(mesh, row.on_bones, _zinc):
			_jobs.append(_lay_iron.bind(mesh, row.on_bones, WardenIron.read(mesh)))
		if not InkOutline.has_hull(mesh):
			_jobs.append(_weld.bind(mesh, InkOutline.read(mesh)))
	_unread.clear()


# The iron and its hull in one go: the hull is made of the arrays the iron was made of, not read back from the card.
func _lay_iron(mesh: ArrayMesh, lit: bool, surfaces: Array[Dictionary]) -> void:
	var hull: Array[Dictionary] = []
	var sums := {}
	_keep = func() -> void:
		WardenIron.keep(mesh, lit, surfaces, _zinc)
		if not hull.is_empty():
			InkOutline.keep(WardenIron.mesh_of(mesh, lit, _zinc) as ArrayMesh, hull, sums)
	_task = WorkerThreadPool.add_task(_lay_and_weld.bind(surfaces, lit, _zinc, hull, sums, InkOutline.takes_hull(mesh)), false, "warden iron")


static func _lay_and_weld(surfaces: Array[Dictionary], lit: bool, zinc: bool, hull: Array[Dictionary], sums: Dictionary, with_hull: bool) -> void:
	WardenIron.lay(surfaces, lit, zinc)
	if with_hull:
		for surface in surfaces:
			hull.append({"arrays": surface.arrays.duplicate(), "lods": {}, "blends": []})
		sums.merge(InkOutline.weld(hull))


func _weld(mesh: ArrayMesh, surfaces: Array[Dictionary]) -> void:
	if surfaces.is_empty():
		return
	var sums := {}
	_keep = InkOutline.keep.bind(mesh, surfaces, sums)
	_task = WorkerThreadPool.add_task(_weld_into.bind(surfaces, sums), false, "warden ink")


static func _weld_into(surfaces: Array[Dictionary], sums: Dictionary) -> void:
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
