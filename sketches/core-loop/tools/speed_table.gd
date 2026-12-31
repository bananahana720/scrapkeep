extends RefCounted

# One line for every picture of a self-play run: how long it took, where, and in which kind of play.
# Everything is kept in packed arrays. A worker writes them at each entrance, so that a run that is stopped keeps the
# parks before, and the rest at the end.

const FrameSplit := preload("res://tools/frame_split.gd")
const HEAD := "t_s,ms,stage,kind,x,z,machines,physics_ms,script_ms,render_cpu_ms,gpu_ms,draws,pipelines"
const KINDS: Array[String] = ["menu", "arrival", "play", "warden", "boss", "after"]
const ARRIVAL_S := 3.0

var path := ""
var seconds := 0.0
var pictures := 0
var _game: Node
var _split: FrameSplit
var _last := -1
var _engaged := false
var _done := false
var _pipelines := 0
var _view: RID
var _pictures: Signal
var _times := PackedFloat32Array()
var _ints := PackedInt32Array()
var _task := -1


func watch(game: Node, file: String) -> void:
	_game = game
	path = file
	# The game puts its own setting back after the start, whatever the command line asked for.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		push_error("speed_table: cannot write %s" % path)
		path = ""
		return
	var _ok := out.store_line("# adapter=%s processors=%d build=%s" % [RenderingServer.get_video_adapter_name(), OS.get_processor_count(),
		"export" if OS.has_feature("template") else "editor"])
	_ok = out.store_line(HEAD)
	out.close()
	_view = game.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_view, true)
	_split = FrameSplit.new()
	_split.watch(game.get_tree())
	var events: Object = game.get("events")
	var _a := events.connect("warden_engaged", func(_stage: int) -> void: _engaged = true)
	var _b := events.connect("stage_cleared", func(_stage: int) -> void: _done = true)
	var _c := events.connect("stage_entered", func(_stage: int, _retry: bool) -> void:
		_engaged = false
		_done = false
		_hand_over())
	_pictures = RenderingServer.frame_post_draw
	if DisplayServer.get_name() == "headless":
		# Nothing is drawn there, so this only tries the table out.
		_pictures = game.get_tree().process_frame
	var _d := _pictures.connect(_on_drawn)


func _kind(state: String, stage_time: float) -> int:
	if _game.get_tree().paused or not state in ["stage", "beacon", "gates", "launch", "boss", "lap"]:
		return 0
	if state == "boss":
		return 4
	if _done or state == "launch" or state == "gates":
		return 5
	if _engaged:
		return 3
	return 1 if stage_time < ARRIVAL_S else 2


func _on_drawn() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	var first := _last < 0
	_last = now
	var split: Dictionary = _split.take(ms)
	var built := 0
	for monitor: Performance.Monitor in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
			Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		built += int(Performance.get_monitor(monitor))
	var new_ones := built - _pipelines
	_pipelines = built
	var run: Object = _game.get("run")
	var flow: Object = _game.get("flow")
	if first or run == null or flow == null:
		return
	var player: Object = _game.get("player")
	var combat: Object = _game.get("combat")
	var at: Vector3 = player.call("shown_position") if player != null else Vector3.ZERO
	var hash_of: Object = combat.get("spatial_hash") if combat != null else null
	var state: String = flow.call("state_name")
	var stage_time: float = run.get("stage_time")
	var physics_ms: float = split["phys_ms"]
	var script_ms: float = split["proc_ms"]
	_times.append_array([now / 1000000.0, ms, at.x, at.z, physics_ms, script_ms,
		RenderingServer.viewport_get_measured_render_time_cpu(_view), RenderingServer.viewport_get_measured_render_time_gpu(_view)])
	_ints.append_array([int(run.get("stage")), _kind(state, stage_time), int(hash_of.call("size")) if hash_of != null else 0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), new_ones])


	if seconds > 0.0 and now > seconds * 1000000.0:
		seconds = 0.0
		print("self-play: the time of the speed table is over")
		_game.get_tree().quit()


# The arrays go to a worker as they are, and new ones begin.
func _hand_over() -> void:
	if path.is_empty() or _ints.is_empty():
		return
	_wait()
	pictures += floori(_ints.size() / 5.0)
	_task = WorkerThreadPool.add_task(_append.bind(path, _times, _ints), false, "speed table")
	_times = PackedFloat32Array()
	_ints = PackedInt32Array()


func _wait() -> void:
	if _task >= 0:
		var _ok := WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


static func _append(to: String, times: PackedFloat32Array, ints: PackedInt32Array) -> void:
	var file := FileAccess.open(to, FileAccess.READ_WRITE)
	if file == null:
		push_error("speed_table: cannot write %s" % to)
		return
	file.seek_end()
	for i in floori(ints.size() / 5.0):
		var t := i * 8
		var n := i * 5
		var _ok := file.store_line("%.3f,%.3f,%d,%s,%.0f,%.0f,%d,%.2f,%.2f,%.2f,%.2f,%d,%d" % [times[t], times[t + 1], ints[n], KINDS[ints[n + 1]],
			times[t + 2], times[t + 3], ints[n + 2], times[t + 4], times[t + 5], times[t + 6], times[t + 7], ints[n + 3], ints[n + 4]])
	file.close()


func finish() -> void:
	if path.is_empty():
		return
	_pictures.disconnect(_on_drawn)
	_hand_over()
	_wait()
	print("self-play: speed table of %d pictures, vsync %d" % [pictures, DisplayServer.window_get_vsync_mode()])
	path = ""
