extends SceneTree
# smoke: owns=res://src/movement/fight_framing.gd

# The picture goes beside the ball while the player shoots and back when they stop, and farther out in a fight. Where a
# shot lands never moves with it.
# PLANT --plant-behind-ball -> [the ball leaves the crosshair free]
# PLANT --plant-no-wall -> [a wall beside the ball keeps the lens on this side of it]
# PLANT --plant-no-wait -> [a pause between two shots does not move the picture]

const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const CameraTuning := preload("res://src/movement/camera_tuning.gd")
const FightFraming := preload("res://src/movement/fight_framing.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const TARGET_M := 30.0
const WALL_AT := Vector3(1.4, 0.0, 0.0)

var _t := T.new("fight_framing_test")
var _values: CameraTuning = CameraTuning.live()
var _ticks := 0
var _wall: StaticBody3D


class Tuning:
	func f(_key: String) -> float:
		return 20.0


class Target:
	var state := BallState.new()

	func shown_position() -> Vector3:
		return Vector3.ZERO


class Room extends Node3D:
	func hold_lens(point: Vector3, _share := 0.0) -> Vector3:
		return point


func _initialize() -> void:
	_values.fight_view = 1.0
	for hz in RATES:
		_dials(hz)
	_wall = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 12.0, 60.0)
	shape.shape = box
	_wall.add_child(shape)
	_wall.position = Vector3(500.0, 0.0, 0.0)
	root.add_child(_wall)


func _physics_process(_delta: float) -> bool:
	_ticks += 1
	if _ticks == 3:
		for hz in RATES:
			_picture(hz)
		_into_a_room()
		if not T.plant_active("--plant-no-wall"):
			_wall.position = WALL_AT + Vector3.RIGHT * 0.5
	elif _ticks == 6:
		_beside_a_wall()
		_values.restore()
		quit(_t.verdict())
	return false


# In after a third of a second, no overshoot, still over a pause, and gone again.
func _dials(hz: int) -> void:
	var dials := FightFraming.new()
	var step := 1.0 / hz
	var last := 0.0
	var steady := true
	for i in hz >> 1:
		dials.tell(true, not T.plant_active("--plant-no-wait"))
		dials.step(step)
		steady = steady and dials.shoot >= last and dials.shoot <= 1.0
		last = dials.shoot
	_check("the picture goes over without a turn back", steady and last > 0.9, "%d Hz: " % hz + "%.3f" % last)
	var expected := 1.0 - (1.0 + FightFraming.GO_RATE * 0.5) * exp(-FightFraming.GO_RATE * 0.5)
	_check("the way over is the same at every rate", absf(last - expected) < 0.001, "%d Hz: " % hz + "%.4f, expected %.4f" % [last, expected])
	var least := 1.0
	for i in hz * 2:
		dials.tell(false, not T.plant_active("--plant-no-wait"))
		dials.step(step)
		if i > hz >> 1:
			least = minf(least, dials.shoot)
	_check("a pause between two shots does not move the picture", least > 0.98, "%d Hz: " % hz + "fell to %.3f" % least)
	for i in hz * 8:
		dials.step(step)
	_check("after the fight the picture is back", dials.shoot < 0.001 and dials.fight < 0.001, "%d Hz: " % hz + "%.4f %.4f" % [dials.shoot, dials.fight])


func _check(label: String, ok: bool, detail := "") -> void:
	var _ok := _t.check(label, ok, detail)


func _rig() -> ChaseCamera:
	var camera := ChaseCamera.new()
	root.add_child(camera)
	camera.setup(Target.new(), Tuning.new())
	camera.snap(Vector3.FORWARD, 0.0)
	return camera


func _run(camera: ChaseCamera, hz: int, told: bool) -> void:
	for i in hz * 2:
		if told:
			camera.follow_fight(true, true)
		camera._process(1.0 / hz)


# Degrees between the crosshair on something TARGET_M ahead and the middle of the ball, seen from the lens. The spring
# arms only move in physics steps, so the lens is put where they will hold it.
func _seen(camera: ChaseCamera) -> Dictionary:
	var lens := camera.arm.global_transform * Vector3(0.0, 0.0, camera.arm.spring_length)
	var ahead := camera.aim_origin() + camera.aim_forward() * TARGET_M
	var way := (ahead - lens).normalized()
	return {"ball": rad_to_deg(way.angle_to(-lens)), "edge": rad_to_deg(asin(1.0 / lens.length())), "lens": lens,
		"off": rad_to_deg(asin(absf(way.dot(camera.cam.global_basis.x))))}


func _apart(a: ChaseCamera, b: ChaseCamera) -> float:
	var from: Vector3 = _seen(a)["lens"]
	var to: Vector3 = _seen(b)["lens"]
	return from.distance_to(to)


func _picture(hz: int) -> void:
	var plain := _rig()
	var told := _rig()
	_run(plain, hz, false)
	_run(told, hz, not T.plant_active("--plant-behind-ball"))
	var before := _seen(plain)
	var after := _seen(told)
	_check("the ball leaves the crosshair free", after.ball > after.edge + 3.0, "%d Hz: " % hz + "%.1f from its middle, edge at %.1f; behind the ball %.1f and %.1f" % [after.ball, after.edge, before.ball, before.edge])
	_check("the crosshair stays near the middle from side to side", after.off < 1.0, "%d Hz: " % hz + "%.2f degrees" % after.off)
	_check("the shot's line does not move", told.aim_origin().is_equal_approx(plain.aim_origin()) and told.aim_forward().is_equal_approx(plain.aim_forward()), "%d Hz: " % hz + "%s %s" % [told.aim_origin(), plain.aim_origin()])
	_check("the steering does not move", told.yaw == plain.yaw and told.pitch == plain.pitch, "%d Hz" % hz)
	told.reduced_motion = true
	_run(told, hz, true)
	plain.reduced_motion = true
	_run(plain, hz, false)
	_check("with reduced motion the picture stays behind the ball", _apart(told, plain) < 0.01, "%d Hz" % hz)
	told.reduced_motion = false
	_values.fight_view = 0.0
	plain.reduced_motion = false
	_run(told, hz, true)
	_run(plain, hz, false)
	_check("switched off nothing changes", _apart(told, plain) < 0.001, "%d Hz" % hz)
	_values.fight_view = 1.0
	plain.free()
	told.free()


# A room has its own place for the lens. The picture does not turn there in one step.
func _into_a_room() -> void:
	var camera := _rig()
	_run(camera, 90, true)
	var most := 0.0
	var room := Room.new()
	root.add_child(room)
	for closed: Node3D in [room, null]:
		camera.set_room(closed)
		for i in RATES[1]:
			var was := camera.cam.rotation.y
			camera.follow_fight(true, true)
			camera._process(1.0 / RATES[1])
			most = maxf(most, absf(rad_to_deg(camera.cam.rotation.y - was)))
	_check("into a room and out again the picture turns smoothly", most > 0.0 and most < 0.3, "%.2f degrees in one picture" % most)
	camera.free()
	room.free()


func _beside_a_wall() -> void:
	var camera := _rig()
	_run(camera, 90, true)
	var reach := camera.global_position.x + ChaseCamera.PROBE_RADIUS
	_check("a wall beside the ball keeps the lens on this side of it", reach <= WALL_AT.x + 0.05 and reach > 0.9, "reaches %.2f, wall at %.2f" % [reach, WALL_AT.x])
	camera.free()
