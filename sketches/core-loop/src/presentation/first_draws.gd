extends Node

# On a computer that has never run the game, the driver compiles every material at its first
# draw, up to seconds each, and that draw waits. This renders an empty view of its own beside
# the covered park. Any rendered view makes the engine ask for the pipelines of everything
# standing in any world, so they compile together on all worker threads while nothing waits.
# It renders only from the first mark on: loads and building use the same threads, and asked for
# piece by piece the compiles would stand in front of every one of them.
# A mesh is worse than that: loaded off the main thread, it holds its loader until its pipelines
# are compiled, and scripts load one after another, so each new kind of mesh used to stop them all.
# Asked for from the main thread nobody waits, and all kinds compile together (ask_meshes).
# Physics uses those threads too: its jobs pile up behind the compiles until none is left, and
# then the whole game waits. Nothing has to move under the cover, so physics rests from the first
# mesh asked for until a mark has settled. Rays still find the ground that is laid meanwhile.
# The first room with a light of its own (a ReflectionProbe) makes the engine ask for more
# pipelines for every surface in the game. A small one in the empty view asks for them early.

const SimClock := preload("res://src/core/sim_clock.gd")
const OwnJobs := preload("res://src/core/own_jobs.gd")
const PROBE_US := 2000
# A free worker answers within a frame or two.
const BUSY_MS := 500
const MESHES_PATH := "res://assets/generated/first_meshes.tres"
# A material's shader is read at its first mesh, so all at once would hold the picture for a second.
const ASK_US := 4000
# A probe is found in one frame, drawn in the next, and what it needs is asked for after that.
const ROOM_FRAMES := 3
const ROOM_LAYER := 20

# The title crew has been compiled, so other views may be drawn too.
var title_open := false
var _view: SubViewport
var _room: ReflectionProbe
var _lock := Mutex.new()
var _freed := {}
# Pipelines are asked for while a frame is drawn, so a mark counts from the next one.
var _frames_to_ask := 1
var _marked := false
var _meshes: Array[RID] = []
# Their materials keep the shaders, and those keep the pipelines, until the real models are here.
var _first: Resource
var _probes: Array[int] = []
var _leaving := false
var _line := -1
var _line_since := 0


func _ready() -> void:
	name = "FirstDraws"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.size = Vector2i(64, 64)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var camera := Camera3D.new()
	# Ambient occlusion decides which depth passes the pipelines are asked for.
	camera.environment = Environment.new()
	camera.environment.ssao_enabled = true
	_view.add_child(camera)
	_room = ReflectionProbe.new()
	_room.interior = true
	_room.visible = false
	_view.add_child(_room)
	add_child(_view)
	# Views stood in here are asked for and never drawn. One the probe drew would hold the picture
	# until every pipeline in the queue before its own is compiled.
	camera.cull_mask = 1 << (ROOM_LAYER - 1)
	_room.layers = camera.cull_mask
	_room.cull_mask = 0
	set_process(false)
	RenderingServer.frame_post_draw.connect(func(): _frames_to_ask -= 1)


func ask_meshes(first: Resource) -> void:
	_first = first
	_rest_physics(true)
	set_process(true)


# The tree's pause rests physics as well, and wakes it itself when it ends. Woken here under an open card,
# the ball would roll away behind it.
func _rest_physics(rest: bool) -> void:
	PhysicsServer3D.set_active(not rest and not get_tree().paused)


func asking() -> bool:
	return _first != null and _meshes.size() < _first.surfaces.size()


func _ask_some() -> void:
	var from := Time.get_ticks_usec()
	while asking() and Time.get_ticks_usec() - from < ASK_US:
		var surface: Dictionary = _first.surfaces[_meshes.size()].duplicate()
		surface.material = _first.materials[_meshes.size()].get_rid()
		_meshes.append(RenderingServer.mesh_create_from_surfaces([surface]))


# For a view the player meets later. Whoever built it has to keep its materials.
func stand(view: Node3D) -> void:
	_view.add_child(view)


# Everything standing now counts for the next settled(). `rooms` says that a room is among it.
func mark(rooms := false) -> void:
	_marked = true
	_room.visible = rooms
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_frames_to_ask = ROOM_FRAMES if rooms else 1
	_freed = {}
	_rest_physics(true)
	set_process(true)


# The engine does not say when a pipeline is done. Its queue is first in, first out, so once
# every worker thread has answered a probe queued behind the pipelines, none still compiles one.
# A thread inside a long job of the game's own compiles nothing either and cannot answer.
func settled() -> bool:
	if _frames_to_ask > 0:
		return false
	var own := OwnJobs.threads()
	_lock.lock()
	var freed := _freed.size() + own.filter(func(thread: int) -> bool: return not _freed.has(thread)).size()
	_lock.unlock()
	if freed >= OS.get_processor_count():
		_collect()
		_marked = false
		_rest_physics(false)
		return true
	if _probes.all(WorkerThreadPool.is_task_completed):
		_collect()
		for i in OS.get_processor_count():
			_probes.append(WorkerThreadPool.add_task(_answer.bind(_lock, _freed), true, "FirstDraws"))
	return false


# Whether compiles hold the worker threads. Whoever gives up waiting now gets the rest of them in one standing frame.
func holds_workers() -> bool:
	if _line != -1 and WorkerThreadPool.is_task_completed(_line):
		WorkerThreadPool.wait_for_task_completion(_line)
		_line = -1
	if _line == -1 and not _leaving:
		_line = WorkerThreadPool.add_task(_stand_in_line, true, "FirstDraws")
		_line_since = SimClock.display_msec()
	return _line != -1 and SimClock.display_msec() - _line_since > BUSY_MS


static func _stand_in_line() -> void:
	pass


static func _answer(lock: Mutex, freed: Dictionary) -> void:
	lock.lock()
	freed[OS.get_thread_caller_id()] = true
	lock.unlock()
	OS.delay_usec(PROBE_US)


func _collect() -> void:
	if _line != -1 and _leaving:
		WorkerThreadPool.wait_for_task_completion(_line)
		_line = -1
	for id in _probes:
		WorkerThreadPool.wait_for_task_completion(id)
	_probes.clear()


# A probe can still stand behind a long compile. Leave once it has answered.
func finish() -> void:
	_leaving = true
	_rest_physics(false)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(true)


func _process(_delta: float) -> void:
	if asking() and not _leaving:
		_ask_some()
	if _leaving:
		if _probes.all(WorkerThreadPool.is_task_completed) and (_line == -1 or WorkerThreadPool.is_task_completed(_line)):
			_collect()
			queue_free()
	elif _marked:
		# Whoever set the mark may be gone, and physics must not stay off with it.
		settled()
	set_process(_leaving or _marked or asking())


func _exit_tree() -> void:
	_leaving = true
	_rest_physics(false)
	_collect()
	for mesh in _meshes:
		RenderingServer.free_rid(mesh)
