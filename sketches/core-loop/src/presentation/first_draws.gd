extends Node

# On a computer that has never run the game, the driver compiles every material at its first
# draw, up to seconds each, and that draw waits. This renders an empty view of its own beside
# the covered park. Any rendered view makes the engine ask for the pipelines of everything
# standing in any world, so they compile together on all worker threads while nothing waits.
# It renders from the start, so the driver works while the yard is still being built. That only
# stays smooth while the export ships every shader (tools/code_materials.gd): translating one
# waits behind all the compiles.
# Physics uses the same threads: its jobs pile up behind the compiles until none is left, and
# then the whole game waits. Nothing has to move under the cover, so physics rests meanwhile.

const PROBE_US := 2000

# The title crew has been compiled, so other views may be drawn too.
var title_open := false
var _view: SubViewport
var _lock := Mutex.new()
var _freed := {}
# Pipelines are asked for while a frame is drawn, so a mark counts from the next one.
var _asked := false
var _probes: Array[int] = []
var _leaving := false


func _ready() -> void:
	name = "FirstDraws"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.size = Vector2i(64, 64)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera := Camera3D.new()
	camera.cull_mask = 0
	# Ambient occlusion decides which depth passes the pipelines are asked for.
	camera.environment = Environment.new()
	camera.environment.ssao_enabled = true
	_view.add_child(camera)
	add_child(_view)
	PhysicsServer3D.set_active(false)
	set_process(false)
	RenderingServer.frame_post_draw.connect(func(): _asked = true)


# Everything standing now counts for the next settled().
func mark() -> void:
	_asked = false
	_freed = {}
	PhysicsServer3D.set_active(false)
	set_process(true)


# The engine does not say when a pipeline is done. Its queue is first in, first out, so once
# every worker thread has answered a probe queued behind the pipelines, none still compiles one.
func settled() -> bool:
	if not _asked:
		return false
	_lock.lock()
	var freed := _freed.size()
	_lock.unlock()
	if freed >= OS.get_processor_count():
		_collect()
		PhysicsServer3D.set_active(true)
		return true
	if _probes.all(WorkerThreadPool.is_task_completed):
		_collect()
		for i in OS.get_processor_count():
			_probes.append(WorkerThreadPool.add_task(_answer.bind(_lock, _freed), true, "FirstDraws"))
	return false


static func _answer(lock: Mutex, freed: Dictionary) -> void:
	lock.lock()
	freed[OS.get_thread_caller_id()] = true
	lock.unlock()
	OS.delay_usec(PROBE_US)


func _collect() -> void:
	for id in _probes:
		WorkerThreadPool.wait_for_task_completion(id)
	_probes.clear()


# A probe can still stand behind a long compile. Leave once it has answered.
func finish() -> void:
	_leaving = true
	PhysicsServer3D.set_active(true)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(true)


func _process(_delta: float) -> void:
	# Whoever set the mark may be gone, and physics must not stay off with it.
	if not _leaving:
		set_process(not settled())
	elif _probes.all(WorkerThreadPool.is_task_completed):
		_collect()
		queue_free()


func _exit_tree() -> void:
	PhysicsServer3D.set_active(true)
	_collect()
