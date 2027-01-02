extends SceneTree

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const T := preload("res://tests/support/t.gd")

# C3: the chase camera's situation rows. The camera is built on a stand-in target and
# stepped with a fixed delta; nothing reads the clock.

const DT := 1.0 / 60.0
const FALL_V := -9.0
# One frame of the pitch bias may move this much at most: the full swing times the ease.
const BIAS_STEP := 0.21 * (1.0 - exp(-ChaseCamera.PROFILE_EASE * DT)) + 0.0005

var _t = T.new("camera_profiles_test")


class Tuning:
	func f(_key: String) -> float:
		return 20.0


class Target:
	var state := BallState.new()
	var at := Vector3.ZERO
	var mass := 1.0

	func heft() -> float:
		return mass

	func shown_position() -> Vector3:
		return at


func _process(_delta: float) -> bool:
	_fov_cap()
	_falling()
	_boss()
	_lock()
	_combined()
	for hz in [30, 60, 90, 120]:
		_roll(hz)
		_bank(hz)
		_turn_exit(hz)
		_carve(hz)
	_roll_exits()
	quit(_t.verdict())
	return true


func _rig() -> Array:
	# One switch calms every camera, so each new rig starts with it off.
	MotionPrefs.reduced_motion = false
	var target := Target.new()
	var cam := ChaseCamera.new()
	root.add_child(cam)
	cam.setup(target, Tuning.new())
	cam.snap(Vector3.FORWARD)
	return [cam, target]


func _step(cam, frames: int, delta := DT) -> void:
	for i in frames:
		cam.target.at += cam.target.state.velocity * delta
		cam._process(delta)


func _drive(cam: ChaseCamera, velocity: Vector3, hz: int, frames: int) -> Vector2:
	cam.target.state.velocity = velocity
	_step(cam, frames, 1.0 / hz)
	# This rig steps between physics ticks. Put the mount at the unobstructed end
	# of the arm to measure the actual camera projection.
	var mount := cam.cam.get_parent() as Node3D
	mount.position = Vector3.BACK * cam.arm.spring_length
	return cam.cam.unproject_position(cam.target.shown_position()) / root.get_visible_rect().size


func _roll(hz: int) -> void:
	var cam: ChaseCamera = _rig()[0]
	cam.target.state.grounded = true
	var aim := cam.aim_forward()
	var heading := cam.yaw_basis()
	var cruise := Vector3.FORWARD * 16.0
	var centre := _drive(cam, cruise, hz, hz * 2)
	var size := root.get_visible_rect().size
	var top := cam.cam.unproject_position(cam.target.shown_position() + cam.cam.global_basis.y) / size
	var radius := centre.y - top.y
	_t.check("%d Hz the shell clears the reticle and the bottom bar" % hz,
		top.y > 0.55 and centre.y + radius < 0.865, "centre %s, radius %.3f" % [centre, radius])
	_t.check("%d Hz the rolling ball fills about a fifth of the picture" % hz, radius * 2.0 >= 0.19, "diameter %.3f" % (radius * 2.0))
	var cruise_fov := cam.cam.fov
	var distance := cam.cam.global_position.distance_to(cam.target.shown_position())
	var sprint := _drive(cam, cruise * 2.0, hz, hz * 2)
	var sprint_distance := cam.cam.global_position.distance_to(cam.target.shown_position())
	_t.check("%d Hz the camera opens up and pulls back at speed" % hz,
		cam.cam.fov > cruise_fov + 3.0 and sprint_distance > distance and sprint.y > 0.62, "fov %.2f, centre %s" % [cam.cam.fov, sprint])
	var right := _drive(cam, cruise + Vector3.RIGHT * 8.0, hz, hz)
	var left := _drive(cam, cruise + Vector3.LEFT * 8.0, hz, roundi(hz * 0.45))
	_t.check("%d Hz both turns leave room in the direction of travel" % hz, right.x < 0.48 and left.x > 0.52, "right %s, left %s" % [right, left])
	_t.check("%d Hz following a turn preserves aim and steering" % hz, cam.aim_forward().is_equal_approx(aim) and cam.yaw_basis().is_equal_approx(heading))
	cam.target.state.grounded = false
	var drop := _drive(cam, cruise + Vector3.DOWN * 22.0, hz, hz)
	_t.check("%d Hz a running drop keeps the ball in the lower third and close" % hz,
		drop.y > 0.64 and drop.y < 0.80 and cam.cam.global_position.distance_to(cam.target.shown_position()) < 9.0, "centre %s" % drop)
	cam.free()


func _bank(hz: int) -> void:
	var cam: ChaseCamera = _rig()[0]
	var aim := cam.aim_forward()
	var velocity := Vector3.FORWARD * 18.0
	cam.target.state.grounded = true
	cam.target.state.contact_normal = Vector3(-0.8, 0.6, 0.0)
	_drive(cam, velocity, hz, hz)
	var bank := cam.roll_angle()
	_t.check("%d Hz the lens banks with a steep wall without turning the reticle" % hz,
		bank > 0.07 and bank < 0.15 and cam.aim_forward().is_equal_approx(aim), "bank %.4f" % bank)
	cam.target.state.grounded = false
	cam.target.state.contact_normal = Vector3.UP
	_drive(cam, velocity, hz, roundi(hz * 0.1))
	_t.check("%d Hz a short skip retains some bank" % hz, cam.roll_angle() > bank * 0.55 and cam.roll_angle() < bank)
	cam.target.state.grounded = true
	_drive(cam, velocity, hz, hz)
	_t.near("%d Hz level ground brings the horizon back" % hz, cam.roll_angle(), 0.0, 0.001)
	cam.free()


func _roll_exits() -> void:
	var cam: ChaseCamera = _rig()[0]
	var velocity := Vector3.FORWARD * 18.0
	_drive(cam, velocity, 90, 90)
	cam.shoulder_target = 1.0
	_drive(cam, velocity, 90, 8)
	_t.check("the mounted view takes over all the lead", cam.look_ahead_offset().is_zero_approx())
	cam.shoulder_target = 0.0
	cam.set_lock(Vector3.FORWARD)
	_drive(cam, velocity, 90, 180)
	_t.near("a lock keeps its reach at speed", cam.arm.spring_length, 12.0, 0.01)
	cam.set_lock(null)
	cam.reduced_motion = true
	cam.target.state.grounded = true
	cam.target.state.contact_normal = Vector3(-0.8, 0.6, 0.0)
	_drive(cam, velocity, 90, 180)
	_t.near("reduced motion keeps the horizon level on a slope", cam.roll_angle(), 0.0, 0.001)
	_t.check("reduced motion settles without turn lead or arm lift", cam.look_ahead_offset().length() < 0.001 and absf(cam.arm.rotation.x - cam.pitch) < 0.001)
	cam.free()


func _turn_exit(hz: int) -> void:
	var cam: ChaseCamera = _rig()[0]
	var dt := 1.0 / hz
	var label := "%d Hz " % hz
	cam.target.state.grounded = true
	_drive(cam, Vector3(3.0, 0.0, -17.0), hz, hz)
	var entry := cam.look_ahead_offset().x
	var aim := cam.aim_forward()
	var basis := cam.yaw_basis()
	cam.target.state.contact_normal = Vector3(-0.6, 0.8, 0.0)
	var exit := _drive(cam, Vector3(-3.0, 0.0, -10.0), hz, roundi(0.2 * hz))
	_t.check(label + "the view opens to the exit within a fifth of a second", entry > 0.0 and exit.x > 0.53, str(exit))
	var path := Vector3(-7.0, 0.0, -12.0)
	var turn := _drive(cam, path, hz, hz)
	var auto := cam.look_ahead_offset().x
	_t.check(label + "automatic follow leaves room without losing the rider", turn.x > 0.58 and turn.x < 0.67, str(turn))
	_t.check(label + "only the follow point moves", cam.aim_forward().is_equal_approx(aim) and cam.yaw_basis().is_equal_approx(basis))
	cam.look(Vector2(0.0, 5.0))
	_step(cam, roundi(hz * 0.5), dt)
	var manual := cam.look_ahead_offset().x
	_t.check(label + "moving the mouse gives back the extra look-ahead", manual > auto + 0.7)
	_step(cam, hz, dt)
	_t.near(label + "automatic follow eases back after release", cam.look_ahead_offset().x, auto, 0.01)
	for i in hz:
		cam.look_stick(Vector2(0.0, 0.12), dt)
		_step(cam, 1, dt)
	_t.near(label + "even a small continuous stick adjustment keeps control", cam.look_ahead_offset().x, manual, 0.05)
	cam.snap(Vector3.FORWARD)
	_drive(cam, path, hz, roundi(hz * 0.4))
	_t.near(label + "a fresh chase forgets the last look input", cam.look_ahead_offset().x, auto, 0.04)
	cam.free()


func _carve(hz: int) -> void:
	var cam: ChaseCamera = _rig()[0]
	var label := "%d Hz " % hz
	var state: BallState = cam.target.state
	var velocity := Vector3(11.0, 0.0, -17.0)
	state.grounded = true
	_drive(cam, velocity, hz, hz)
	var rest := cam.arm.spring_length
	var aim := cam.aim_forward()
	state.carving = true
	cam.target.mass = 3.2
	_drive(cam, velocity, hz, hz)
	_t.check(label + "a loaded drift opens the arm and holds a bank", cam.arm.spring_length > rest + 0.40
		and cam.roll_angle() < -0.06 and cam.aim_forward().is_equal_approx(aim))
	_drive(cam, Vector3(-velocity.x, 0.0, velocity.z), hz, hz)
	_t.check(label + "the bank follows a reversal", cam.roll_angle() > 0.06)
	for i in hz:
		cam.look_stick(Vector2(0.0, 0.12), 1.0 / hz)
		_step(cam, 1, 1.0 / hz)
	_t.check(label + "stick input takes back both the arm and bank", absf(cam.arm.spring_length - rest) < 0.04
		and absf(cam.roll_angle()) < 0.001)
	cam.reduced_motion = true
	_step(cam, hz, 1.0 / hz)
	_t.near(label + "reduced motion suppresses a sustained carve", cam.roll_angle(), 0.0, 0.001)
	cam.free()


func _fov_cap() -> void:
	var rig := _rig()
	var cam = rig[0]
	_step(cam, 60)
	_t.near("C3-1 at rest the lens is 65", cam.cam.fov, 65.0, 0.01)
	rig[1].state.velocity = Vector3(0.0, 0.0, -60.0)
	cam.punch_fov(100.0, 100.0)
	var worst := 0.0
	for i in 120:
		cam._process(DT)
		worst = maxf(worst, cam.cam.fov)
	_t.check("C3-1 top speed with the largest punch stays at or under 88", worst <= ChaseCamera.CameraTuning.live().fov_cap, "peak %.3f" % worst)
	_t.check("C3-1 the cap is reached, so the clamp is what holds it", worst >= 87.9, "peak %.3f" % worst)
	cam.free()


func _falling() -> void:
	var rig := _rig()
	var cam = rig[0]
	var state = rig[1].state
	_step(cam, 30)
	var yaw_before: float = cam.yaw
	var pitch_before: float = cam.pitch
	var aim_before: Vector3 = cam.aim_forward()
	state.grounded = false
	state.velocity = Vector3(0.0, -8.0, 0.0)
	_step(cam, 5)
	_t.eq("C3-2 exactly -8 m/s is not falling", cam.active_profiles(), [])
	state.grounded = true
	state.velocity = Vector3(0.0, -20.0, 0.0)
	_step(cam, 5)
	_t.eq("C3-2 grounded is not falling", cam.active_profiles(), [])
	state.grounded = false
	state.velocity = Vector3(0.0, FALL_V, 0.0)
	var previous: float = cam._pitch_bias
	var worst_step := 0.0
	for i in 120:
		cam._process(DT)
		worst_step = maxf(worst_step, absf(cam._pitch_bias - previous))
		previous = cam._pitch_bias
	_t.eq("C3-2 below -8 m/s airborne is falling", cam.active_profiles(), ["falling"])
	_t.check("C3-2 the arm pitches down", cam._pitch_bias < -0.2, "bias %.3f" % cam._pitch_bias)
	_t.check("C3-2 no frame snaps the pitch", worst_step <= BIAS_STEP, "largest step %.4f, allowed %.4f" % [worst_step, BIAS_STEP])
	_t.check("C3-2 the arm lengthens to 12", absf(cam.arm.spring_length - 12.0) < 0.05, "arm %.3f" % cam.arm.spring_length)
	_t.eq("C3-2 pitch and yaw are unchanged in the fall", [cam.pitch, cam.yaw], [pitch_before, yaw_before])
	_t.check("C3-2 aim is identical in the fall", cam.aim_forward().is_equal_approx(aim_before), "before %s during %s" % [aim_before, cam.aim_forward()])
	state.grounded = true
	state.velocity = Vector3.ZERO
	worst_step = 0.0
	for i in 180:
		cam._process(DT)
		worst_step = maxf(worst_step, absf(cam._pitch_bias - previous))
		previous = cam._pitch_bias
	_t.check("C3-2 the pitch returns after landing without a snap", absf(cam._pitch_bias) < 0.005 and worst_step <= BIAS_STEP, "bias %.4f, largest step %.4f" % [cam._pitch_bias, worst_step])
	_t.eq("C3-2 pitch and yaw are unchanged after landing", [cam.pitch, cam.yaw], [pitch_before, yaw_before])
	_t.check("C3-2 aim_forward matches before and after", cam.aim_forward().is_equal_approx(aim_before), "before %s after %s" % [aim_before, cam.aim_forward()])
	cam.free()


func _boss() -> void:
	var rig := _rig()
	var cam = rig[0]
	_step(cam, 120)
	var speed_arm: float = cam.arm.spring_length
	cam.set_boss_reach(true)
	_step(cam, 240)
	_t.check("C3-3 boss reach takes the arm to 12 m", absf(cam.arm.spring_length - 12.0) < 0.05, "arm %.3f from %.3f" % [cam.arm.spring_length, speed_arm])
	cam.shake(1.2)
	cam._process(DT)
	_t.check("C3-3 shake is capped at 0.6", cam._shake <= 0.6 + 0.0001 and cam._shake > 0.5, "shake %.3f" % cam._shake)
	cam.set_boss_reach(false)
	_step(cam, 240)
	_t.check("C3-3 releasing returns to the speed arm", absf(cam.arm.spring_length - speed_arm) < 0.05, "arm %.3f, speed arm %.3f" % [cam.arm.spring_length, speed_arm])
	cam.shake(1.2)
	cam._process(DT)
	_t.check("C3-3 the cap lifts with the row", cam._shake > 1.0, "shake %.3f" % cam._shake)
	cam.free()


func _lock() -> void:
	var rig := _rig()
	var cam = rig[0]
	_step(cam, 60)
	var yaw: float = cam.yaw
	var fov_before: float = cam.cam.fov
	cam.set_lock(Vector3(5.0, 2.0, -30.0))
	_step(cam, 120)
	_t.check("C3-4 lock widens the lens", cam.cam.fov > fov_before + 2.9, "fov %.2f from %.2f" % [cam.cam.fov, fov_before])
	_t.near("C3-4 lock lifts the arm (its pitch bias)", cam._pitch_bias, -0.21, 0.002)
	_t.check("C3-4 lock reaches the arm out to 12 m", cam.arm.spring_length > 11.5, "%.2f" % cam.arm.spring_length)
	_t.eq("C3-4 yaw is untouched", cam.yaw, yaw)
	cam.set_lock(null)
	_step(cam, 240)
	_t.eq("C3-4 null releases the row", cam.active_profiles(), [])
	_t.check("C3-4 lens and pitch return", absf(cam.cam.fov - fov_before) < 0.05 and absf(cam._pitch_bias) < 0.002, "fov %.2f, bias %.4f" % [cam.cam.fov, cam._pitch_bias])
	cam.free()


func _combined() -> void:
	var rig := _rig()
	var cam = rig[0]
	var state = rig[1].state
	state.velocity = Vector3(0.0, FALL_V, 0.0)
	cam.set_lock(Vector3.ONE)
	_step(cam, 400)
	_t.eq("C3-5 falling and locked are both active", cam.active_profiles(), ["falling", "locked"])
	_t.check("C3-5 arm is the largest", absf(cam.arm.spring_length - 12.0) < 0.05, "arm %.3f" % cam.arm.spring_length)
	_t.near("C3-5 fov add is the largest (6)", cam._fov_add, 6.0, 0.02)
	_t.near("C3-5 pitch bias is the sum (-0.21 - 0.21), held at the -0.21 limit", cam._pitch_bias, -0.21, 0.002)
	cam.shake(2.0)
	cam._process(DT)
	_t.check("C3-5 shake cap is the smallest (1.2)", cam._shake <= 1.2001, "shake %.3f" % cam._shake)
	cam.set_boss_reach(true)
	_step(cam, 400)
	_t.near("C3-5 three rows sum the bias (-0.35), held at the -0.21 limit", cam._pitch_bias, -0.21, 0.002)
	cam.shake(2.0)
	cam._process(DT)
	_t.check("C3-5 the boss row lowers the cap to 0.6", cam._shake <= 0.6001, "shake %.3f" % cam._shake)
	state.velocity = Vector3.ZERO
	state.grounded = true
	cam.set_lock(null)
	_step(cam, 400)
	_t.near("C3-5 boss alone leaves its own bias", cam._pitch_bias, 0.07, 0.002)
	cam.free()
