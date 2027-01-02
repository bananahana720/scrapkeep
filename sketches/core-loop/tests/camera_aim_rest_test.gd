extends SceneTree
# guards: src/movement/chase_camera.gd frame_pod _seeded_shake_rng
# guards: src/presentation/presentation.gd _process
# guards: src/combat/combat.gd _fire

# PLANT --plant-framing-input -> [60 Hz the moving view never steers the sight line]
# PLANT --plant-reticle-centre -> [b5 the reticle follows the shot through parallax]

const Augments := preload("res://src/movement/augments.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Game := preload("res://src/game.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# Shots aim from the sight arm's rest. Chase framing, kick, shake jitter and the comfort
# setting move the picture, never where a shot lands. Part a measures the stand-in rig
# (stepped with a fixed delta); part b measures the real game's camera, context and harpoon aim.

const DT := 1.0 / 60.0
const SETTLE := 60
const KICK := 0.6
const SHAKE := 1.2
const ORIGIN_TOL := 1e-5
const ANGLE_TOL := 1e-4
const LEAK_LIVE := 0.1
const REACH := 40.0
const SHOT_LEAK := 0.01

var _t := T.new("camera_aim_rest_test")
var _game
var _rig_done := false
var _booted := false
var _frames := 0
var _measured := false
var _shots: Array[Dictionary] = []


class Tuning:
	func f(_key: String) -> float:
		return 20.0


class Target:
	var state := BallState.new()

	func shown_position() -> Vector3:
		return Vector3.ZERO


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if not _rig_done:
		_rig_done = true
		_kick_and_shake()
		_comfort_row()
		_roll_and_impact()
		_rolling_sight()
		_mounted_picture()
	return false


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	if not _booted:
		_booted = true
		_game.ctx.calm = true
		_game.flow.press_start()
		_game.flow.choose_class(0)
		return false
	_frames += 1
	if _frames < 30 or not _rig_done or _measured:
		return false
	_measured = true
	_real_game()
	@warning_ignore("missing_await")
	_real_shot()
	return false


func _rig() -> Array:
	var target := Target.new()
	var cam := ChaseCamera.new()
	root.add_child(cam)
	cam.setup(target, Tuning.new())
	cam.snap(Vector3.FORWARD)
	return [cam, target]


func _step(cam, frames: int) -> void:
	for i in frames:
		cam._process(DT)


func _rest(cam) -> Vector3:
	return (ChaseCamera.sight_view(cam.cam).get_parent() as Node3D).global_position


func _kick_and_shake() -> void:
	var calm = _rig()[0]
	var hit = _rig()[0]
	_step(calm, SETTLE)
	_step(hit, SETTLE)
	hit.kick(hit.cam.global_basis.x, KICK)
	hit.shake(SHAKE, 1.0)
	_step(calm, 1)
	_step(hit, 1)
	_t.check("a1 the kick and shake move the lens (leak is live)", hit.cam.position.length() > LEAK_LIVE, "lens offset %.4f m" % hit.cam.position.length())
	var gap: float = hit.aim_origin().distance_to(calm.aim_origin())
	_t.check("a1 aim_origin matches the calm twin", gap < ORIGIN_TOL, "gap %.7f m" % gap)
	_t.check("a1 aim_origin is the sight rest", hit.aim_origin().is_equal_approx(_rest(hit)), "origin %s rest %s" % [hit.aim_origin(), _rest(hit)])
	var angle: float = hit.aim_forward().angle_to(calm.aim_forward())
	_t.check("a1 aim_forward matches the calm twin", angle < ANGLE_TOL, "angle %.7f rad" % angle)
	var worst_gap := 0.0
	var worst_angle := 0.0
	for i in 20:
		_step(calm, 1)
		_step(hit, 1)
		worst_gap = maxf(worst_gap, hit.aim_origin().distance_to(calm.aim_origin()))
		worst_angle = maxf(worst_angle, hit.aim_forward().angle_to(calm.aim_forward()))
	_t.check("a1 aim_origin holds for 20 frames of spring-back", worst_gap < ORIGIN_TOL, "worst %.7f m" % worst_gap)
	_t.check("a1 aim_forward holds for 20 frames of spring-back", worst_angle < ANGLE_TOL, "worst %.7f rad" % worst_angle)
	# The shake keeps its own stream: a shake drawn from the global one let any visual's randf() move a seeded run.
	seed(4242)
	var want := randf()
	seed(4242)
	hit.shake(SHAKE, 1.0)
	_step(hit, 5)
	_t.check("a1 the shake never draws from the global stream", randf() == want, "the global stream advanced")
	calm.free()
	hit.free()


func _comfort_row() -> void:
	var scales := [0.0, 0.5, 1.0]
	var rigs := []
	for scale in scales:
		var cam = _rig()[0]
		cam.motion_scale = scale
		_step(cam, SETTLE)
		cam.kick(cam.cam.global_basis.x, KICK)
		cam.shake(SHAKE, 1.0)
		_step(cam, 1)
		rigs.append(cam)
	for i in rigs.size():
		for j in range(i + 1, rigs.size()):
			var gap: float = rigs[i].aim_origin().distance_to(rigs[j].aim_origin())
			_t.check("a2 aim_origin at Screen shake %s and %s agrees" % [scales[i], scales[j]], gap < ORIGIN_TOL, "gap %.7f m" % gap)
			var angle: float = rigs[i].aim_forward().angle_to(rigs[j].aim_forward())
			_t.check("a2 aim_forward at Screen shake %s and %s agrees" % [scales[i], scales[j]], angle < ANGLE_TOL, "angle %.7f rad" % angle)
	for cam in rigs:
		cam.free()
	# Shake alone, so this line reads the picture and leaves kick scaling to presentation_comfort_test.
	var offsets := []
	for scale in [0.0, 1.0]:
		var cam = _rig()[0]
		cam.motion_scale = scale
		_step(cam, SETTLE)
		cam.shake(SHAKE, 1.0)
		_step(cam, 1)
		offsets.append(cam.cam.position.length())
		cam.free()
	_t.check("a2 the Screen shake row still scales the picture", offsets[1] > offsets[0], "shake lens offset at 1.0 %.4f m, at 0.0 %.4f m" % [offsets[1], offsets[0]])


func _roll_and_impact() -> void:
	var calm_rig := _rig()
	var hit_rig := _rig()
	var calm = calm_rig[0]
	var hit = hit_rig[0]
	_step(calm, SETTLE)
	_step(hit, SETTLE)
	hit_rig[1].state.impact = 36.0
	var swerve: Vector3 = hit.yaw_basis().x * 8.0
	calm_rig[1].state.velocity = swerve
	hit_rig[1].state.velocity = swerve
	_step(calm, 1)
	_step(hit, 1)
	_t.check("a3 the jitter roll is live", hit.cam.rotation.z != calm.cam.rotation.z, "roll hit %.5f calm %.5f" % [hit.cam.rotation.z, calm.cam.rotation.z])
	var angle: float = hit.aim_forward().angle_to(calm.aim_forward())
	_t.check("a3 aim_forward ignores roll and the impact shake", angle < ANGLE_TOL, "angle %.7f rad" % angle)
	var gap: float = hit.aim_origin().distance_to(calm.aim_origin())
	_t.check("a3 aim_origin ignores roll and the impact shake", gap < ORIGIN_TOL, "gap %.7f m" % gap)
	calm.free()
	hit.free()


func _rolling_sight() -> void:
	var standalone := Camera3D.new()
	_t.check("standalone cameras keep their own sight line", ChaseCamera.sight_view(standalone) == standalone)
	standalone.free()
	for hz in [60, 90, 120]:
		var auto: ChaseCamera = _rig()[0]
		var manual: ChaseCamera = _rig()[0]
		var dt := 1.0 / float(hz)
		var label := "%d Hz " % hz
		var sight := ChaseCamera.sight_view(auto.cam)
		var leak := T.plant_active("--plant-framing-input")
		var camera_gap := 0.0
		var ray_gap := 0.0
		var angle_gap := 0.0
		var arrival_gap := 0.0
		for i in 2 * hz:
			var velocity := Vector3(9.0 if i < hz else -9.0, 0.0, -16.0)
			auto.target.state.velocity = velocity
			manual.target.state.velocity = velocity
			# Equal and opposite mouse movement leaves the same heading while
			# suspending the extra lead in the second view.
			manual.look(Vector2(2.0, 0.0))
			manual.look(Vector2(-2.0, 0.0))
			if i == hz:
				auto.set_feel_mode("overdrive")
				auto.kick(Vector3.RIGHT, KICK)
				auto.punch_fov(8.0, 0.3)
			auto._process(dt)
			# The switch for calm motion is one for the whole game: it is on for the second view's step only.
			MotionPrefs.reduced_motion = i >= hz
			manual._process(dt)
			MotionPrefs.reduced_motion = false
			var from := auto.cam.global_position if leak else auto.aim_origin()
			camera_gap = maxf(camera_gap, auto.cam.global_position.distance_to(manual.cam.global_position))
			ray_gap = maxf(ray_gap, from.distance_to(manual.aim_origin()))
			angle_gap = maxf(angle_gap, auto.aim_forward().angle_to(manual.aim_forward()))
			arrival_gap = maxf(arrival_gap, sight.global_position.distance_to(manual.aim_origin()))
			arrival_gap = maxf(arrival_gap, absf(sight.fov - ChaseCamera.sight_view(manual.cam).fov))
		_t.check(label + "the two chase views visibly separate", camera_gap > 0.8, str(camera_gap))
		_t.check(label + "the moving view never steers the sight line",
			ray_gap < ORIGIN_TOL and angle_gap < ANGLE_TOL and auto.yaw_basis() == manual.yaw_basis(),
			"origin %.6f m, direction %.6f rad" % [ray_gap, angle_gap])
		_t.check(label + "arrivals use the steady view through a turn and FOV kick",
			arrival_gap < ORIGIN_TOL and not sight.current and manual.cam.current, str(arrival_gap))
		auto.free()
		manual.free()


func _real_game() -> void:
	var cam = _game.camera
	cam.kick(cam.cam.global_basis.x, KICK)
	cam.shake(SHAKE, 1.0)
	cam._process(DT)
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var ball: Vector3 = _game.player.ball_position()
	var rest := _rest(cam)
	var rendered := (cam.cam.get_parent() as Node3D).global_position
	var lens: Vector3 = cam.cam.global_position
	_t.check("b1 the kick is live in the real rig", lens.distance_to(rendered) > LEAK_LIVE, "lens to rest %.4f m" % lens.distance_to(rendered))
	_t.check("b2 ctx.aim_origin is the sight rest", _game.ctx.aim_origin().is_equal_approx(rest), "origin %s rest %s" % [_game.ctx.aim_origin(), rest])
	var angle: float = _game.ctx.aim_forward().angle_to(-cam.cam.global_basis.z)
	_t.check("b2 ctx.aim_forward is the view direction", angle < ANGLE_TOL, "angle %.7f rad" % angle)
	var forward: Vector3 = _game.ctx.aim_forward()
	var at_origin: Vector3 = Hitscan.aim(space, _game.ctx.aim_origin(), forward, ball, REACH)["point"]
	var at_rest: Vector3 = Hitscan.aim(space, rest, forward, ball, REACH)["point"]
	var at_lens: Vector3 = Hitscan.aim(space, lens, forward, ball, REACH)["point"]
	_t.check("b3 the shot lands where the rest aims", at_origin.is_equal_approx(at_rest), "point %s rest point %s" % [at_origin, at_rest])
	var at_rendered: Vector3 = Hitscan.aim(space, rendered, forward, ball, REACH)["point"]
	_t.check("b3 the shaken lens would have moved the shot", at_lens.distance_to(at_rendered) > SHOT_LEAK, "lens point moved %.4f m" % at_lens.distance_to(at_rendered))
	var source := FileAccess.get_file_as_string("res://src/game.gd")
	_t.check("b4 the harpoon aim reads the camera's aim functions", source.contains("aim_along(camera.aim_origin(), camera.aim_forward())"))
	_t.check("b4 the harpoon aim no longer reads the shaken lens", not source.contains("aim_along(camera.cam.global_position"))
	var reticle = _game.hud.reticle
	reticle._process(0.0)
	var shot: Vector3 = Hitscan.aim(space, rest, forward, _game.player.shown_position(), Augments.AIM_CAST)["point"]
	var pixel: Vector2 = cam.cam.unproject_position(shot)
	var middle: Vector2 = reticle.get_viewport_rect().size * 0.5
	var centre: Vector2 = middle if T.plant_active("--plant-reticle-centre") else reticle.rect().get_center()
	_t.check("b5 the shot is off the moving lens axis", middle.distance_to(pixel) > 2.0, str(pixel))
	_t.check("b5 the reticle follows the shot through parallax", centre.distance_to(pixel) < 0.1, "ring %s shot %s" % [centre, pixel])


@warning_ignore_start("unsafe_method_access", "return_value_discarded")
# The player's own press, with the picture kicked and shaken on the very tick the gun goes off.
func _real_shot() -> void:
	var cam: ChaseCamera = _game.camera
	var source := Intent.Scripted.new()
	_game.player.source = source
	_game.events.shot_fired.connect(_on_shot)
	source.press = {"fire_pressed": true}
	source.hold = {"fire_held": true}
	for i in 120:
		cam.kick(cam.cam.global_basis.x, KICK)
		cam.shake(SHAKE, 1.0)
		await physics_frame
		if not _shots.is_empty():
			break
	var shot: Dictionary = {"rest": INF, "lens": 0.0} if _shots.is_empty() else _shots[0]
	_t.check("b6 the gun aims along the sight, not the shaken lens", shot.rest < ANGLE_TOL * REACH and shot.lens > SHOT_LEAK,
		"aimed %.4f m off the sight line, %.4f m off the lens line" % [shot.rest, shot.lens])
	quit(_t.verdict())


func _on_shot(_weapon: String, _from: Vector3, _to: Vector3) -> void:
	var point: Vector3 = _game.combat.last_shot["point"]
	var cam: ChaseCamera = _game.camera
	_shots.append({"rest": _off_line(point, _rest(cam), _game.ctx.aim_forward()),
		"lens": _off_line(point, cam.cam.global_position, -cam.cam.global_basis.z)})


func _off_line(point: Vector3, from: Vector3, way: Vector3) -> float:
	return (point - from).cross(way.normalized()).length()
@warning_ignore_restore("unsafe_method_access", "return_value_discarded")


func _mounted_picture() -> void:
	for hz in [60, 90, 120]:
		var rig = _rig()[0]
		rig.shoulder_target = 1.0
		for tick in hz:
			rig._process(1.0 / hz)
		var view: Camera3D = rig.cam
		view.make_current()
		var origin: Vector3 = rig.aim_origin()
		var forward: Vector3 = rig.aim_forward()
		var bearing := view.global_basis
		# Plant a fully compressed spring, like the wall mount under a ledge.
		view.global_position = Vector3.ZERO
		rig.frame_pod()
		var local := view.to_local(Vector3.ZERO)
		var half := -local.z * tan(deg_to_rad(view.fov) * 0.5)
		_t.check("%d Hz mounted picture leaves room for the lane and pursuers" % hz,
			half > 4.0 and absf(local.y) < half * 0.5 and absf(local.x) < half)
		_t.check("%d Hz pulling out of the shell preserves the mounted shot" % hz,
			bearing.is_equal_approx(view.global_basis) and origin.is_equal_approx(rig.aim_origin()) and forward.is_equal_approx(rig.aim_forward()))
		rig.free()
