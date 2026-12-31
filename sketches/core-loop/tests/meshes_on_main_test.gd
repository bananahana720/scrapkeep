# smoke: solo timeout=120s
extends SceneTree

const ParkSchema := preload("res://src/world/park/park_schema.gd")
const PipeLook := preload("res://src/presentation/pipe_look.gd")
const TroughCourse := preload("res://src/world/trough_course.gd")
const TroughTimber := preload("res://src/presentation/trough_timber.gd")
const T := preload("res://tests/support/t.gd")

# Without a screen the engine keeps its list of meshes without a lock. A worker that makes a mesh while the main
# thread makes or frees anything that wears one loses meshes, or stops the game (signal 11), most often where one park
# goes and the next one comes. So a headless game makes the Flume's trough and the plates of the Dam's pipe works on
# the main thread, also when the caller asks for workers.

# Frames without a screen run unpaced, so the cap is large: a worker needs some seconds.
const WAIT_TICKS_MAX := 5000000


class FlatGround extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Quiet extends RefCounted:
	@warning_ignore("unused_signal")
	signal world_fact(id: String, at: Vector3)


class Ball extends RefCounted:
	var state := {"velocity": Vector3.ZERO}

	func ball_position() -> Vector3:
		return Vector3(0.0, 5000.0, 0.0)


class Ctx extends RefCounted:
	var terrain := FlatGround.new()
	var player := Ball.new()
	var root := RefCounted.new()
	var events := Quiet.new()
	var camera = null


class SeenTimber extends TroughTimber:
	static var on_main := 0
	static var beside := 0

	func bake(bents: Array) -> ArrayMesh:
		if OS.get_thread_caller_id() == OS.get_main_thread_id():
			on_main += 1
		else:
			beside += 1
		return super(bents)


var _t := T.new("meshes_on_main_test")
var _lock := Mutex.new()
var _asked_on_main := 0
var _asked_beside := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_t.check("this run has no screen", DisplayServer.get_name() == "headless")
	await _trough()
	for ahead: bool in [false, true]:
		_pipe_works(ahead)
	quit(_t.verdict())


func _trough() -> void:
	var park: Dictionary = ParkSchema.load_park("res://src/world/park/park_flume.json")["data"]
	TroughCourse.set_timber_view(Callable(SeenTimber, "new"))
	var course := TroughCourse.new()
	root.add_child(course)
	course.setup(Ctx.new(), TroughCourse.Trough.row_in(park, "trough_big"), true)
	_t.eq("asking for the trough makes nothing yet, so a park change stays short", SeenTimber.on_main, 0)
	for tick in WAIT_TICKS_MAX:
		if course.ready_to_ride():
			break
		await physics_frame
	_t.check("the trough stands soon after", course.ready_to_ride())
	course.free()
	_t.check("the trough's timber was made", SeenTimber.on_main + SeenTimber.beside > 0)
	_t.eq("no worker made any of the trough's timber", SeenTimber.beside, 0)
	TroughCourse.set_timber_view(Callable())


func _pipe_works(ahead: bool) -> void:
	var rows: Array = ParkSchema.load_park("res://src/world/park/park_dam.json")["data"]["pipe_rows"]
	_asked_on_main = 0
	_asked_beside = 0
	var raised := PipeLook.raise(rows, _ground, ahead)
	raised.finish()
	var name := "made ahead" if ahead else "made at once"
	_t.check("the plates %s were made" % name, _asked_on_main + _asked_beside > 0 and not raised.parts.is_empty())
	_t.eq("no worker made any of the plates %s" % name, _asked_beside, 0)
	raised.drop()


# The plates ask for the ground while they are made, on whatever thread makes them.
func _ground(_x: float, _z: float) -> float:
	_lock.lock()
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_asked_on_main += 1
	else:
		_asked_beside += 1
	_lock.unlock()
	return 0.0
