extends SceneTree

# A ball on a built floor where nobody knows the ground: in an arena, and under a roof. The floor still holds the lens
# up, and the camera asks no ground that is not there. The ball rolls from open land into the arena and out again, and
# the view looks up all the while.
# PLANT --plant-asks-nothing -> [into an arena and out: no script error]

const T := preload("res://tests/support/t.gd")
const Chase := preload("res://src/movement/chase_camera.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const State := preload("res://src/movement/ball_state.gd")
const PART_S := 0.5
const ROLLS := 12.0
# Metres a second the picture may move against the ball, as in camera_rock_test.
const PACE := 18.0
const ROOF_TOP := 20.0

var t := T.new("camera_no_ground_test")
var errors := Errors.new()


class Errors extends Logger:
	var said := PackedStringArray()

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == Logger.ERROR_TYPE_SCRIPT:
			said.append((rationale if rationale != "" else code).left(90))


class Ball:
	var at := Vector3.UP
	var state := State.new()

	func shown_position() -> Vector3:
		return at


# Counts the pictures in which a built floor holds the lens and no ground is known.
class Watched extends Chase:
	var held := 0

	func _follow_lens(ball: Vector3, floor_at: Callable, way: LensWay) -> void:
		held += int(way == LensWay.LAND and not floor_at.is_valid())
		super(ball, floor_at, way)


# The planted fault: the ground is asked for its height although there is none.
class Asks extends Watched:
	func _ground_under(at: Vector3, _ball: Vector3, floor_at: Callable) -> float:
		return float(floor_at.call(at.x, at.z))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	OS.add_logger(errors)
	var slab := StaticBody3D.new()
	var part := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	part.shape = box
	part.position.y = -0.5
	slab.add_child(part)
	root.add_child(slab)
	await physics_frame
	await physics_frame
	_pass("into an arena and out", Callable())
	_pass("under a roof and out", func(_x: float, _z: float) -> float: return ROOF_TOP)
	OS.remove_logger(errors)
	slab.free()
	quit(t.verdict())


# Half a second on open land, half a second where `inside` answers for the ground, half a second on open land again.
func _pass(label: String, inside: Callable) -> void:
	errors.said.clear()
	var open := func(_x: float, _z: float) -> float: return 0.0
	var held := 0
	var fastest := 0.0
	var low := INF
	var frames := 0
	for hz: int in [60, 90, 120]:
		for degrees: float in [10.0, 30.0, 45.0]:
			var ball := Ball.new()
			ball.state.velocity = Vector3.FORWARD * ROLLS
			ball.state.grounded = true
			var rig := Asks.new() if T.plant_active("--plant-asks-nothing") else Watched.new()
			root.add_child(rig)
			rig.set_process(false)
			rig.setup(ball, Tuning.new())
			rig.cam.make_current()
			rig.snap(Vector3.FORWARD, deg_to_rad(degrees))
			rig.arm.rest.position = Vector3.BACK * rig.arm.spring_length
			var before := Vector3.INF
			var parts := roundi(PART_S * hz)
			for tick in parts * 3:
				ball.at += ball.state.velocity / hz
				rig._process(1.0 / hz)
				var within := tick >= parts and tick < parts * 2
				rig.frame_pod(inside if within else open)
				var eye := rig.cam.global_position
				var local := rig.cam.global_basis.inverse() * (eye - ball.at)
				if tick >= 5:
					fastest = maxf(fastest, local.distance_to(before) * hz)
					low = minf(low, eye.y)
					frames += 1
				before = local
			held += rig.held
			rig.free()
	t.check("%s: the built floor holds the lens where no ground is known" % label, held > 0, "%d pictures" % held)
	t.check("%s: no script error" % label, errors.said.is_empty(), "%d, %s" % [errors.said.size(), errors.said[0] if not errors.said.is_empty() else "none"])
	t.check("%s: the picture never steps" % label, frames > 0 and fastest <= PACE, "%.1f m/s" % fastest)
	t.check("%s: the lens stays over the floor" % label, low >= Chase.CAM_FLOOR_CLEARANCE - 0.05, "%.2f m" % low)
