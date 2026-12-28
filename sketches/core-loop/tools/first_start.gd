extends "res://tools/self_play.gd"
## The computer player of a real start, by keys, for tools that compare first starts. Never to be joined.
## STATE clock what the cover, the flow and the shader file do, at every change.
## PIC clock ms steps ms-in-steps canvas mesh surface draw specialization   every picture from the cover's end on; the last
##   five are the pipelines built since the picture before.
## CPU clock cores-busy main-runs main-waits   twice a second, Linux only: shares of the time in which this program keeps
##   cores busy, and in which its main thread runs or stands in line for a core.
const Kinds := [
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
]
const CPU_EVERY_US := 500000


class Edge:
	extends Node
	var log_of: Node
	var last := false

	func _physics_process(_delta: float) -> void:
		if last:
			log_of.in_steps_us += Time.get_ticks_usec() - log_of.step_at
			log_of.steps += 1
		else:
			log_of.step_at = Time.get_ticks_usec()


var step_at := 0
var in_steps_us := 0
var steps := 0
var _pic_at := 0
var _built := [0, 0, 0, 0, 0]
var _told := ""
var _pics := PackedStringArray()
var _cpu_at := 0
var _cpu_was := PackedInt64Array()


func _ready() -> void:
	super()
	for last: bool in [false, true]:
		var edge := Edge.new()
		edge.log_of = self
		edge.last = last
		edge.process_mode = Node.PROCESS_MODE_ALWAYS
		edge.process_physics_priority = 1000000 if last else -1000000
		add_child(edge)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var clock := "%.3f" % Time.get_unix_time_from_system()
	var built := Kinds.map(func(kind: int) -> int: return RenderingServer.get_rendering_info(kind))
	if _pic_at > 0 and game != null and game.flow != null and not game._covers_park():
		var more := range(built.size()).map(func(i: int) -> int: return built[i] - _built[i])
		_pics.append("PIC %s %.1f %d %.1f %d %d %d %d %d" % [clock, (now - _pic_at) / 1000.0, steps, in_steps_us / 1000.0, more[0], more[1], more[2], more[3], more[4]])
	_pic_at = now
	_built = built
	steps = 0
	in_steps_us = 0
	if now - _cpu_at >= CPU_EVERY_US:
		_tell_cpu(clock, now)
	if game == null or game.flow == null:
		return
	var state := "covered=%s flow=%s paused=%s built=%s" % [game._covers_park(), game.flow.state_name(), get_tree().paused, "%s"]
	if state != _told:
		_told = state
		print("STATE %s %s" % [clock, state % str(built)])


func _tell_cpu(clock: String, now: int) -> void:
	var main := _line("/proc/self/schedstat").split(" ")
	var all := _line("/proc/self/stat").get_slice(") ", 1).split(" ")
	if main.size() < 2 or all.size() < 13:
		return
	# Clock ticks of the whole program, a hundredth of a second each; the main thread's own two are nanoseconds.
	var is_now := PackedInt64Array([(int(all[11]) + int(all[12])) * 10000, int(main[0]) / 1000, int(main[1]) / 1000])
	if not _cpu_was.is_empty():
		var span := float(now - _cpu_at)
		_pics.append("CPU %s %.1f %.2f %.2f" % [clock, (is_now[0] - _cpu_was[0]) / span, (is_now[1] - _cpu_was[1]) / span, (is_now[2] - _cpu_was[2]) / span])
	_cpu_was = is_now
	_cpu_at = now
	# Kept back, so that writing costs no picture.
	if _pics.size() > 200:
		print("\n".join(_pics))
		_pics.clear()


func _exit_tree() -> void:
	print("\n".join(_pics))


static func _line(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_line() if file != null else ""
