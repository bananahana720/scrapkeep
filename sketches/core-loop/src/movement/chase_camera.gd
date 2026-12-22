extends Node3D

# In a closed room the lens slides to where the ball is best seen: the ball's outline inside
# ROOM_FRAME of the half picture, no wall before it, no nearer than ROOM_CLEAR_M, and close to its
# usual place for the rest.
const ROOM_FRAME := 0.7
const ROOM_BALL_R := 1.0
const ROOM_FRAME_COST := 10.0
const ROOM_HIDDEN_COST := 4.0
const ROOM_AWAY_COST := 0.002
const ROOM_SLIDE := 30.0
const ROOM_SLIDE_MAX := 40.0
const ROOM_FEEL_M := 0.35
const ROOM_AHEAD_S := 0.15
const ROOM_NEAR_M := 3.0
const ROOM_CLEAR_M := 7.0
const ROOM_CROWD_COST := 4.0
const ROOM_LET_GO := 4.0
const ROOM_SEAM := 4.0
# The arms feel the rock again only from their next physics step, so the eye waits for them.
const ROOM_SETTLE_S := 0.05
# On the ceiling, with the view turned far to a side or steeply down, no place in the room has the
# whole ball in the picture. The picture opens just far enough to keep it inside ROOM_EDGE of the half.
const ROOM_EDGE := 0.87
const ROOM_WIDE_DEG := 28.0
const ROOM_WIDE_RATE := 25.0
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SENSITIVITY := 0.0022
const STICK_YAW := 2.6
const STICK_PITCH := 1.6
const AIM_ASSIST_SLOW := 0.8
const SHOULDER_ARM := 4.2
const SHOULDER_SIDE := 1.5
const SHOULDER_UP := 0.7
const SHOULDER_RATE := 12.0
const KICK_RETURN := 14.0
const MAX_PUNCH := 20.0
const FOV_CAP := 88.0
const FOV_REST := 65.0
const FOV_FAST := 85.0
const FOV_BREATHE_MAX := 3.0
const LOOK_AHEAD_MAX_M := 1.65
const LOOK_AHEAD_SPEED_START := 6.0
const LOOK_AHEAD_SPEED_FULL := 36.0
const LOOK_AHEAD_RATE := 4.5
const REST_ARM := 7.5
const ROLL_ARM := 8.1
const ROLL_LIFT := 0.09
const ROLL_LEAD_M := 2.1
const ROLL_LEAD_RATE := 7.0
const TURN_LEAD_M := 0.96
const EXIT_LEAD_M := 2.22
const EXIT_LOOK_S := 0.89
const EXIT_APPROACH_S := 0.28
const EXIT_RELEASE_S := 0.58
const LOOK_HOLD := 0.65
const ROLL_FOLLOW_GAIN := 13.5
const FALL_SPEED := -8.0
const BIAS_LIMIT := 0.21
const PROFILE_EASE := 5.0
const GLANCE_SECONDS := 0.9
const GLANCE_PITCH := -0.16
const GLANCE_BREAK_PX := 6.0
const GLANCE_BREAK_STICK := 0.25
const GLANCE_IN_VIEW := 0.7
const GLANCE_STEP_CAP := 0.05
const TIGHT_ARM := 4.0
const TIGHT_FULL := 1.5
const TIGHT_LIFT := 0.6
const MAX_ARM_PITCH := -1.5
const WORLD_BIT := 1
const CAMERA_BODY_BIT := 8
const PROBE_RADIUS := 0.3
const CAM_FLOOR_CLEARANCE := 0.35
const CAM_FLOOR_NORMAL_MIN := 0.35
const LIFT_GAIN := 0.3
const CONTACT_RANGE := 40.0
const CONTACT_FADE_START := 35.0
const CONTACT_BOW_FAR := 17.0
const CONTACT_BOW_NEAR := 10.0
const CONTACT_PERCH_FAR := -0.03
const CONTACT_PERCH_NEAR := -1.42
const CONTACT_LIFT_MAX := 0.4
const CONTACT_FLOOR_PINNED := 0.55
const CONTACT_FLOOR_FREE := 0.8
const CONTACT_LIFT_RATE := 16.0
const PROFILES := {
	"falling": {"arm": 12.0, "pitch_bias": -0.21, "fov_add": 6.0, "shake_cap": 1.2},
	"locked": {"arm": 12.0, "pitch_bias": -0.21, "fov_add": 3.0, "shake_cap": 1.2},
	"boss": {"arm": 12.0, "pitch_bias": 0.07, "fov_add": 0.0, "shake_cap": 0.6},
}
const FEEL_PRESETS := {
	"comic": {"kick_return": 11.0, "kick_spring": 240.0, "kick_damp": 15.0, "roll_gain": 0.0030, "roll_cap": 0.17, "fov_fast_add": 0.0, "bank_return": 10.0},
	"snap": {"kick_return": 18.0, "kick_spring": 0.0, "kick_damp": 0.0, "roll_gain": 0.0026, "roll_cap": 0.15, "fov_fast_add": 0.0, "bank_return": 14.0},
	"overdrive": {"kick_return": 22.0, "kick_spring": 0.0, "kick_damp": 0.0, "roll_gain": 0.0034, "roll_cap": 0.19, "fov_fast_add": 4.0, "bank_return": 16.0},
}

# The two arms follow the same obstruction rules. Only the rendered view
# closes the gap at speed, lifts over drops and looks into the turn.
class ChaseArm extends SpringArm3D:
	var rest := Node3D.new()
	var bias := 0.0
	var tight := 0.0
	var lift := 0.0

	func _init(probe: Shape3D) -> void:
		shape = probe
		spring_length = 8.0
		margin = 0.25
		collision_mask = WORLD_BIT | CAMERA_BODY_BIT
		add_child(rest)

	func reset_pose(angle: float) -> void:
		collision_mask = WORLD_BIT | CAMERA_BODY_BIT
		rotation = Vector3(angle, 0.0, 0.0)
		tight = 0.0
		lift = 0.0


class ChaseView extends Camera3D:
	var sight := Camera3D.new()


var target
var tuning
var yaw := PI
var pitch := -0.30
var stick_sensitivity := STICK_YAW
var mouse_sensitivity := SENSITIVITY
var invert_y := false
var aim_assist := 0.5

var shoulder_target := 0.0
var shoulder_blend := 0.0
var motion_scale := 1.0
var reduced_motion := false
var feel_mode := "snap"

var arm: ChaseArm
var cam: ChaseView

# A channel the ball rides in takes the eye, the ball and where the eye looks, and gives the eye back inside its walls.
var channel := Callable()

var _roll := 0.0
var _bank_kick := 0.0
var _previous_velocity := Vector3.ZERO
var _shake := 0.0
var _shake_rng := _seeded_shake_rng()
var _shake_decay := 2.4
var _punch := 0.0
var _punch_decay := 0.0
var _kick := Vector3.ZERO
var _kick_vel := Vector3.ZERO
var _base_fov := FOV_REST
var _sight_fov := FOV_REST
var _surge_fov := 0.0
var _locked := false
var _boss_reach := false
var _framing_subject: Node3D
var _pitch_bias: float:
	get: return arm.bias if arm != null else 0.0
var _sight: Node3D
var _sight_arm: ChaseArm
var _sight_lead := Vector3.ZERO
var _contact_subject: Node3D
# A closed space the lens must stay inside. It answers hold_lens(point) with the nearest place
# in the room, and lets go smoothly past its ends.
var _room: Node3D
var _room_slip := Vector3.ZERO
var _room_wide := 0.0
# Where the lens stood in the last picture, seen from the ball in its own directions, whether a
# room held it then, and what is left of the step between the two ways of holding it.
var _room_eye := Vector3.INF
var _room_had := false
var _room_seam := Vector3.ZERO
var _room_settle := 0.0
var _query := PhysicsShapeQueryParameters3D.new()
var _fov_add := 0.0
var _glance_subject: Node3D
var _glance_seconds := 0.0
var _glance_age := 0.0
var _glance_from := Vector2.ZERO
var _glance_drift := 0.0
var _look_ahead := Vector3.ZERO
var _look_hold := 0.0
var _wall_ray := PhysicsRayQueryParameters3D.new()
var _floor_ray := PhysicsRayQueryParameters3D.new()
var _exit_side := 0.0


# Enemy arrivals and targeting share the unshaken sight line. A standalone
# camera already supplies its own sight line.
static func sight_view(view: Camera3D) -> Camera3D:
	return view.sight if view is ChaseView else view


static func camera_body() -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = CAMERA_BODY_BIT
	body.collision_mask = 0
	return body


func setup(target_ref, tuning_ref) -> void:
	target = target_ref
	tuning = tuning_ref
	var probe := SphereShape3D.new()
	probe.radius = PROBE_RADIUS
	arm = ChaseArm.new(probe)
	add_child(arm)
	_sight = Node3D.new()
	# A top-level child shares the camera's lifetime without inheriting its lead.
	_sight.top_level = true
	add_child(_sight)
	_sight_arm = ChaseArm.new(probe)
	_sight.add_child(_sight_arm)
	_query.shape = probe
	_query.collision_mask = arm.collision_mask
	_wall_ray.collision_mask = WORLD_BIT
	_floor_ray.collision_mask = WORLD_BIT
	# SpringArm3D rewrites its direct child's transform each physics tick.
	# Keep the picture's kick, shake and bank one node farther down.
	cam = ChaseView.new()
	cam.fov = 65.0
	# Cover the diagonal of a 1,600 m park and the far side of its landmark.
	cam.far = 2400.0
	cam.current = true
	arm.rest.add_child(cam)
	cam.sight.far = cam.far
	cam.sight.fov = cam.fov
	_sight_arm.rest.add_child(cam.sight)
	global_position = target.shown_position()
	_sight.global_position = global_position
	# The camera is placed per frame from the ball's shown (interpolated) position, so
	# the renderer must not interpolate it a second time.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func apply_look_settings(store) -> void:
	stick_sensitivity = store.stick_sensitivity()
	mouse_sensitivity = store.mouse_sensitivity()
	invert_y = store.invert_y()
	aim_assist = store.aim_assist()
	for action in ["cl_look_left", "cl_look_right", "cl_look_up", "cl_look_down"]:
		if InputMap.has_action(action):
			InputMap.action_set_deadzone(action, store.stick_deadzone())


func look(relative: Vector2) -> void:
	if _glance_subject != null:
		_glance_drift += relative.length()
		if _glance_drift > GLANCE_BREAK_PX:
			_glance_subject = null
	_turn(relative * mouse_sensitivity)


func _turn(angle: Vector2) -> void:
	if angle != Vector2.ZERO:
		_look_hold = LOOK_HOLD
	yaw -= angle.x
	pitch = clampf(pitch - angle.y, -PI * 0.5, PI * 0.5)


func look_stick(stick: Vector2, delta: float, on_target := false) -> void:
	if stick.length() > GLANCE_BREAK_STICK:
		_glance_subject = null
	var shaped := Vector2(pow(stick.x, 3.0), pow(stick.y, 3.0))
	if on_target:
		shaped *= 1.0 - assist_friction()
	var pitch_rate := STICK_PITCH * (stick_sensitivity / STICK_YAW)
	var pitch_sign := -1.0 if invert_y else 1.0
	_turn(shaped * Vector2(stick_sensitivity, pitch_rate * pitch_sign) * delta)


func assist_friction() -> float:
	return clampf(aim_assist, 0.0, 1.0) * AIM_ASSIST_SLOW


func yaw_basis() -> Basis:
	return Basis(Vector3.UP, yaw)


func snap(heading: Vector3, pitch_value := -0.30) -> void:
	var flat := Vector3(heading.x, 0.0, heading.z)
	if flat.length_squared() > 0.0001:
		yaw = atan2(-flat.x, -flat.z)
	pitch = pitch_value
	# A retry or return to Camp can land before the old room gets another step.
	_room = null
	_room_slip = Vector3.ZERO
	_room_wide = 0.0
	_room_eye = Vector3.INF
	_room_seam = Vector3.ZERO
	_room_settle = 0.0
	global_position = target.shown_position() + Vector3.UP * 0.8
	rotation = Vector3(0.0, yaw, 0.0)
	if arm != null:
		arm.reset_pose(pitch)
		_sight.global_position = global_position
		_sight.rotation = rotation
		_sight_arm.reset_pose(pitch)
		cam.sight.position = Vector3.ZERO
		cam.sight.rotation = Vector3.ZERO
	_sight_lead = Vector3.ZERO
	_previous_velocity = target.state.velocity
	_look_ahead = Vector3.ZERO
	_look_hold = 0.0
	_exit_side = 0.0
	_surge_fov = 0.0
	_kick = Vector3.ZERO
	_kick_vel = Vector3.ZERO
	_bank_kick = 0.0
	_glance_subject = null
	if is_inside_tree():
		reset_physics_interpolation()
		if arm != null and arm.is_inside_tree():
			arm.reset_physics_interpolation()
		if cam != null and cam.is_inside_tree():
			cam.reset_physics_interpolation()


func glance_at(subject: Node3D, seconds := GLANCE_SECONDS) -> void:
	if subject == null or seconds <= 0.0 or _comfort_scale() <= 0.0 or in_view(subject.global_position):
		return
	_glance_subject = subject
	_glance_seconds = seconds
	_glance_age = 0.0
	_glance_drift = 0.0
	_glance_from = Vector2(yaw, pitch)


func glancing() -> bool:
	return _glance_subject != null


func in_view(point: Vector3) -> bool:
	return _in_view_from(point, _sight.global_position)


func _in_view_from(point: Vector3, pivot: Vector3) -> bool:
	var to := point - pivot
	var forward := -yaw_basis().z
	var view := get_viewport().get_visible_rect().size
	var half := atan(tan(deg_to_rad(cam.sight.fov) * 0.5) * view.x / maxf(view.y, 1.0))
	return absf(Vector2(forward.x, forward.z).angle_to(Vector2(to.x, to.z))) < half * GLANCE_IN_VIEW


func shows(point: Vector3) -> bool:
	if cam == null or not cam.is_inside_tree() or cam.is_position_behind(point):
		return false
	return get_viewport().get_visible_rect().has_point(cam.unproject_position(point))


func arm_reading() -> Dictionary:
	var wanted := arm.spring_length
	var out := {"wanted": snappedf(wanted, 0.01), "hit": snappedf(arm.get_hit_length(), 0.01), "body": null, "easing": false}
	if not is_inside_tree() or arm.get_hit_length() >= wanted - 0.01:
		return out
	var space := get_world_3d().direct_space_state
	var dir: Vector3 = arm.global_basis * Vector3.BACK
	var reach := wanted + arm.margin
	_query.transform = Transform3D(Basis.IDENTITY, arm.global_position)
	_query.motion = dir * reach
	var fractions := space.cast_motion(_query)
	if fractions.size() < 2 or fractions[0] >= 1.0:
		out["easing"] = true
		return out
	_query.transform = Transform3D(Basis.IDENTITY, arm.global_position + dir * reach * fractions[1])
	_query.motion = Vector3.ZERO
	var rest := space.get_rest_info(_query)
	if rest.is_empty():
		return out
	var body = instance_from_id(int(rest["collider_id"]))
	if body is Node:
		out["body"] = String(body.get_path()) if body.is_inside_tree() else String(body.name)
	return out


func _step_glance(delta: float) -> void:
	if _glance_subject == null:
		return
	if not is_instance_valid(_glance_subject) or not _glance_subject.is_inside_tree():
		_glance_subject = null
		return
	_glance_age += delta
	var f := smoothstep(0.0, 1.0, _glance_age / _glance_seconds)
	var to := _glance_subject.global_position - _sight.global_position
	if Vector2(to.x, to.z).length_squared() > 1.0:
		yaw = lerp_angle(_glance_from.x, atan2(-to.x, -to.z), f)
	pitch = lerpf(_glance_from.y, GLANCE_PITCH, f)
	if _glance_age >= _glance_seconds:
		_glance_subject = null


func set_lock(point) -> void:
	_locked = point != null


func set_boss_reach(on: bool) -> void:
	_boss_reach = on


# A tall machine with its target at ground level needs room above the
# shell. This shifts only the picture pivot, never the shot or drive axes.
func frame_above_ball(subject: Node3D) -> void:
	_framing_subject = subject


func _subject_offset(ball: Vector3, right: Vector3) -> Vector3:
	if not is_instance_valid(_framing_subject):
		return Vector3.ZERO
	var offset := _framing_subject.global_position - ball
	var flat := Vector2(offset.x, offset.z).length()
	var share := (1.0 - smoothstep(44.0, 65.0, flat)) * (1.0 - shoulder_blend)
	# Looking up at the hook can put the lens below the shell. Keep
	# the same shoulder all the way around so the eye stays beside it.
	return (Vector3.UP * 2.2 + right * 3.25) * share


func set_contact_subject(subject: Node3D) -> void:
	_contact_subject = subject


func clear_contact_subject(subject: Node3D) -> void:
	if _contact_subject == subject:
		_contact_subject = null


func _tight_target(pivot: Vector3, arm_pitch: float) -> float:
	if room() != null:
		return 0.0
	var free := _free_arm(pivot, arm_pitch)
	if free >= TIGHT_ARM:
		return 0.0
	if _free_arm(pivot, maxf(arm_pitch - TIGHT_LIFT, MAX_ARM_PITCH)) < free + LIFT_GAIN:
		return 0.0
	return clampf((TIGHT_ARM - free) / (TIGHT_ARM - TIGHT_FULL), 0.0, 1.0)


func _free_arm(pivot: Vector3, arm_pitch: float, reach := TIGHT_ARM, ignore_floor := true) -> float:
	if not is_inside_tree():
		return reach
	var space := get_world_3d().direct_space_state
	var dir: Vector3 = yaw_basis() * Basis(Vector3.RIGHT, arm_pitch) * Vector3.BACK
	_query.transform = Transform3D(Basis.IDENTITY, pivot)
	_query.motion = dir * reach
	var fractions := space.cast_motion(_query)
	if fractions.size() < 2 or fractions[0] >= 1.0:
		return reach
	if not ignore_floor:
		return fractions[0] * reach
	_query.transform = Transform3D(Basis.IDENTITY, pivot + dir * reach * fractions[1])
	_query.motion = Vector3.ZERO
	var rest := space.get_rest_info(_query)
	if not rest.is_empty() and (rest["normal"] as Vector3).y > BallState.MAX_SLOPE_DOT:
		return reach
	return fractions[0] * reach


func _boss_contact_lift(pivot: Vector3, arm_pitch: float, reach: float, subject: Node3D) -> float:
	if subject == null or shoulder_target > 0.0 or shoulder_blend > 0.0:
		return 0.0
	var distance := pivot.distance_to(subject.global_position)
	if distance >= CONTACT_RANGE or (distance >= CONTACT_BOW_FAR and not _in_view_from(subject.global_position, pivot)):
		return 0.0
	var near_bow := 1.0 - smoothstep(CONTACT_BOW_NEAR, CONTACT_BOW_FAR, distance)
	var normal_reach := _free_arm(pivot, arm_pitch, reach, false)
	var floor_press := (1.0 - smoothstep(CONTACT_FLOOR_PINNED, CONTACT_FLOOR_FREE, normal_reach / reach)) if arm_pitch > 0.0 else 0.0
	floor_press *= 1.0 - smoothstep(CONTACT_FADE_START, CONTACT_RANGE, distance)
	var perch := lerpf(CONTACT_PERCH_FAR, CONTACT_PERCH_NEAR, near_bow)
	var lift := minf(maxf(0.0, arm_pitch - perch), CONTACT_LIFT_MAX) * maxf(floor_press, near_bow)
	if lift <= 0.0 or _free_arm(pivot, arm_pitch - lift, reach, false) < normal_reach - LIFT_GAIN:
		return 0.0
	return lift


func set_room(closed: Node3D) -> void:
	_room = closed


func room() -> Node3D:
	return _room if is_instance_valid(_room) else null


# Only the lens moves. The way the player is looking is never touched, on the ceiling or off it.
func _inside(point: Vector3) -> Vector3:
	var closed := room()
	return point if closed == null else closed.hold_lens(point)


# Slides the lens a little way toward the better picture, judged for the ball now and where it is
# about to be, because the wall turns while the lens moves. With reduced motion its usual place is
# near the middle of the room, so the ball goes round and the picture does not.
func _in_picture(ball: Vector3, desired: Vector3) -> Vector3:
	var view := cam.global_basis
	var place: Vector3 = room().hold_lens(desired, 1.0) if _comfort_scale() <= 0.0 else desired
	var usual := view.inverse() * (place - ball)
	var wanted := view.inverse() * (desired - ball)
	var at := wanted + _room_slip
	var soon: Vector3 = room().hold_lens(ball + target.state.velocity * ROOM_AHEAD_S)
	var worse := Vector3.ZERO
	for axis in 3:
		var step := Vector3.ZERO
		step[axis] = ROOM_FEEL_M
		for seen: Vector3 in [ball, soon]:
			worse[axis] += _lens_cost(seen, at + step, usual) - _lens_cost(seen, at - step, usual)
	at -= (worse / (2.0 * ROOM_FEEL_M) * ROOM_SLIDE).limit_length(ROOM_SLIDE_MAX) * get_process_delta_time()
	at.z = maxf(at.z, ROOM_NEAR_M)
	var lens: Vector3 = room().hold_lens(ball + view * at)
	# Half of what the wall took back is forgotten, so the lens never winds up behind it.
	_room_slip = at.lerp(view.inverse() * (lens - ball), 0.5) - wanted
	_open_picture(view.inverse() * (ball - lens))
	return lens


func _open_picture(seen: Vector3) -> void:
	var view := get_viewport().get_visible_rect().size
	var tall := maxf(absf(seen.y) + ROOM_BALL_R, (absf(seen.x) + ROOM_BALL_R) * view.y / view.x) / maxf(-seen.z, 0.5)
	var needed := rad_to_deg(2.0 * atan(tall / ROOM_EDGE)) - (cam.fov - _room_wide)
	_room_wide = lerpf(_room_wide, clampf(needed, 0.0, ROOM_WIDE_DEG), 1.0 - exp(-ROOM_WIDE_RATE * get_process_delta_time()))


func _lens_cost(ball: Vector3, at: Vector3, usual: Vector3) -> float:
	return _room_cost(ball, room().hold_lens(ball + cam.global_basis * at)) + (at - usual).length_squared() * ROOM_AWAY_COST


func _room_cost(ball: Vector3, lens: Vector3) -> float:
	var hidden: float = room().hides(ball, lens)
	var crowd := maxf(0.0, 1.0 - ball.distance_to(lens) / ROOM_CLEAR_M)
	return _room_miss(ball, lens) + hidden * hidden * ROOM_HIDDEN_COST + crowd * crowd * ROOM_CROWD_COST


# How far the ball's outline reaches past the part of the picture kept for it, seen from `lens`.
func _room_miss(ball: Vector3, lens: Vector3) -> float:
	var seen := cam.global_basis.inverse() * (ball - lens)
	var frame := maxf(-seen.z, 0.5) * tan(deg_to_rad(cam.fov) * 0.5)
	var view := get_viewport().get_visible_rect().size
	var up := maxf(0.0, (absf(seen.y) + ROOM_BALL_R) / frame - ROOM_FRAME)
	var side := maxf(0.0, (absf(seen.x) + ROOM_BALL_R) / (frame * view.x / view.y) - ROOM_FRAME)
	return (up * up + side * side) * ROOM_FRAME_COST


func active_profiles() -> Array:
	var rows := []
	if target != null and not target.state.grounded and target.state.velocity.y < FALL_SPEED:
		rows.append("falling")
	if _locked:
		rows.append("locked")
	if _boss_reach:
		rows.append("boss")
	return rows


func aim_origin() -> Vector3:
	return cam.sight.global_position


func aim_forward() -> Vector3:
	return -cam.sight.global_basis.z


func _comfort_scale() -> float:
	return 0.0 if (reduced_motion or MotionPrefs.reduced_motion) else motion_scale


func look_ahead_offset() -> Vector3:
	return _look_ahead


func set_feel_mode(mode: String) -> void:
	feel_mode = mode if FEEL_PRESETS.has(mode) else "snap"
	if float(FEEL_PRESETS[feel_mode]["kick_spring"]) <= 0.0:
		_kick_vel = Vector3.ZERO


func kick_offset() -> Vector3:
	return _kick


func fov_punch() -> float:
	return _punch


func roll_angle() -> float:
	return _roll + _bank_kick


func bank_kick(amount: float) -> void:
	var cap: float = float(FEEL_PRESETS[feel_mode]["roll_cap"])
	_bank_kick = clampf(_bank_kick + amount * _comfort_scale(), -cap, cap)


func shake_amplitude() -> float:
	return _shake


func punch_fov(amount: float, time: float) -> void:
	_punch = clampf(_punch + amount * _comfort_scale(), -MAX_PUNCH, MAX_PUNCH)
	_punch_decay = absf(_punch) / maxf(0.01, time)


func kick(direction: Vector3, amount: float) -> void:
	var impulse := direction.normalized() * amount * _comfort_scale() if direction.length_squared() > 0.0001 else Vector3.ZERO
	_kick += impulse
	if float(FEEL_PRESETS[feel_mode]["kick_spring"]) > 0.0:
		_kick_vel += impulse * 4.5


func shake(amount: float, time := 0.4) -> void:
	amount *= _comfort_scale()
	if amount > _shake:
		_shake = amount
		_shake_decay = amount / maxf(0.05, time)


func _roll_framing(speed: float) -> float:
	if _locked or _boss_reach or reduced_motion or MotionPrefs.reduced_motion:
		return 0.0
	var level := 1.0 - smoothstep(0.4, 0.9, absf(pitch))
	return smoothstep(3.0, 12.0, speed) * level * (1.0 - shoulder_blend)


# Follow the open side of an approaching bank before velocity turns at contact.
# Ignore level ground and a head-on wall with no clear exit.
func _bank_exit(ball: Vector3, travel: Vector3, right: Vector3) -> float:
	if not is_inside_tree() or room() != null or travel.dot(-yaw_basis().z) < 6.0:
		return 0.0
	var heading := travel.normalized()
	var reach := minf(travel.length() * EXIT_LOOK_S, 14.2)
	_wall_ray.from = ball
	_wall_ray.to = ball + heading * reach
	var face := get_world_3d().direct_space_state.intersect_ray(_wall_ray)
	if face.is_empty():
		return 0.0
	var normal: Vector3 = face.normal
	if absf(normal.y) >= 0.84 or normal.is_zero_approx():
		return 0.0
	var tangent := heading.slide(Vector3(normal.x, 0.0, normal.z).normalized())
	var side := tangent.dot(right)
	var bank := (1.0 - smoothstep(0.68, 0.84, absf(normal.y))) * smoothstep(0.14, 0.38, absf(side))
	return signf(side) * bank * (1.0 - smoothstep(0.24, 1.0, ball.distance_to(face.position) / reach))


func _follow_sight(delta: float, ball: Vector3, velocity: Vector3, shoulder: Vector3, fraction: float) -> void:
	var speed := velocity.length()
	var lead := Vector3.ZERO
	if speed > LOOK_AHEAD_SPEED_START:
		var share := clampf((speed - LOOK_AHEAD_SPEED_START) / (LOOK_AHEAD_SPEED_FULL - LOOK_AHEAD_SPEED_START), 0.0, 1.0)
		lead = (velocity / speed) * (LOOK_AHEAD_MAX_M * smoothstep(0.0, 1.0, share) * (1.0 - shoulder_blend))
	_sight_lead = _sight_lead.lerp(lead, 1.0 - exp(-LOOK_AHEAD_RATE * delta))
	var anchor := _inside(ball + Vector3.UP * 0.8 + _sight_lead + shoulder * shoulder_blend)
	var follow := 1.0 - exp(-lerpf(6.0, 15.0, fraction) * delta)
	_sight.global_position = _sight.global_position.lerp(anchor, lerpf(follow, 1.0, shoulder_blend * 0.5))
	_sight.rotation = Vector3(0.0, yaw, 0.0)


func _place_arm(rig: ChaseArm, length_m: float, bias: float, ease: float, profile_ease: float, delta: float) -> void:
	var pivot := rig.global_position
	rig.bias = lerpf(rig.bias, clampf(bias, -BIAS_LIMIT, BIAS_LIMIT), profile_ease)
	var tight := _tight_target(pivot, pitch + rig.bias)
	rig.tight = tight if tight < rig.tight else lerpf(rig.tight, tight, profile_ease)
	var lift := maxf(-TIGHT_LIFT * rig.tight, MAX_ARM_PITCH - (pitch + rig.bias))
	rig.spring_length = lerpf(rig.spring_length, lerpf(length_m, SHOULDER_ARM, shoulder_blend), maxf(ease, shoulder_blend * 0.25))
	var angle := minf(pitch + rig.bias + lift, -MAX_ARM_PITCH)
	var contact := _boss_contact_lift(pivot, angle, rig.spring_length, _contact_subject)
	rig.lift = lerpf(rig.lift, contact, 1.0 - exp(-CONTACT_LIFT_RATE * delta))
	rig.lift = minf(rig.lift, angle - MAX_ARM_PITCH)
	rig.rotation = Vector3(angle - rig.lift, 0.0, 0.0)


func _process(delta: float) -> void:
	if target == null:
		return
	# Nothing in a room can shorten the arms, so the lens slides along a wall and never jumps in.
	var solid := 0 if room() != null else WORLD_BIT | CAMERA_BODY_BIT
	arm.collision_mask = solid
	_sight_arm.collision_mask = solid
	# Godot scales _process delta by frame-start Engine.time_scale; cap the unscaled step when slow-mo begins.
	_step_glance(minf(delta / maxf(Engine.time_scale, 0.01), GLANCE_STEP_CAP))
	var velocity: Vector3 = target.state.velocity
	var fraction := SpeedTier.fraction(velocity.length(), tuning.f("cruise"))
	shoulder_blend = move_toward(shoulder_blend, clampf(shoulder_target, 0.0, 1.0), SHOULDER_RATE * delta)

	var ball: Vector3 = target.shown_position()
	var right := yaw_basis().x
	var shoulder := right * SHOULDER_SIDE + Vector3.UP * SHOULDER_UP
	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	var flat_speed := flat_vel.length()
	_follow_sight(delta, ball, flat_vel, shoulder, fraction)
	var rolling := _roll_framing(flat_speed)
	# At cruise, the pivot needs to catch the ball before it can lead the turn.
	var follow_rate := lerpf(6.0, 15.0, fraction) + ROLL_FOLLOW_GAIN * rolling
	var follow := 1.0 - exp(-follow_rate * delta)
	var lead_target := Vector3.ZERO
	if not reduced_motion and not MotionPrefs.reduced_motion:
		var lead := LOOK_AHEAD_MAX_M * smoothstep(LOOK_AHEAD_SPEED_START, LOOK_AHEAD_SPEED_FULL, flat_speed)
		lead_target = flat_vel.normalized() * lerpf(lead, ROLL_LEAD_M, rolling) * (1.0 - shoulder_blend)
	var lead_rate := lerpf(LOOK_AHEAD_RATE, ROLL_LEAD_RATE, rolling)
	# Slide the pivot into the exit. Yaw also drives steering, so leave it to the player.
	var automatic := rolling > 0.0 and _look_hold <= 0.0 and not glancing() and shoulder_target <= 0.0
	_look_hold = maxf(0.0, _look_hold - delta)
	var load_gain := 0.0
	var carve := 0.0
	if automatic:
		if target.has_method("heft"):
			load_gain = smoothstep(1.0, 3.2, target.heft()) * rolling * _comfort_scale()
		var turn := flat_vel.dot(right) / flat_speed
		if target.state.grounded:
			var bank_side: float = target.state.contact_normal.dot(right)
			if bank_side * turn > 0.0:
				turn += bank_side * 0.27
		var weight := rolling * smoothstep(0.12, 0.44, absf(turn)) * _comfort_scale()
		lead_target += right * signf(turn) * TURN_LEAD_M * weight
		lead_rate += 8.0 * weight
		if target.state.carving and target.state.grounded:
			carve = signf(turn) * weight
		var side := _bank_exit(ball, flat_vel, right)
		# Begin the slide farther out and ease progressively into and out of the exit lead.
		var exit_rate := 1.0 / (EXIT_APPROACH_S if absf(side) > absf(_exit_side) else EXIT_RELEASE_S)
		_exit_side = move_toward(_exit_side, side, exit_rate * delta)
		var exit_weight := absf(_exit_side) * rolling * _comfort_scale()
		lead_target += right * (signf(_exit_side) * EXIT_LEAD_M - lead_target.dot(right)) * exit_weight
		lead_rate += 1.2 * exit_weight
	else:
		_exit_side = 0.0
	_look_ahead = _look_ahead.lerp(lead_target, maxf(1.0 - exp(-lead_rate * delta), shoulder_blend))
	var anchor: Vector3 = _inside(ball + Vector3.UP * 0.8 + _look_ahead + shoulder * shoulder_blend + _subject_offset(ball, right))
	global_position = global_position.lerp(anchor, lerpf(follow, 1.0, shoulder_blend * 0.5))
	var ease := 1.0 - exp(-4.0 * delta)
	var speed_arm := lerpf(REST_ARM, 10.5, fraction)
	var rows := active_profiles()
	var bias_target := 0.0
	var add_target := 0.0
	var shake_cap := INF
	for row in rows:
		var profile: Dictionary = PROFILES[row]
		speed_arm = maxf(speed_arm, profile["arm"])
		bias_target += profile["pitch_bias"]
		add_target = maxf(add_target, profile["fov_add"])
		shake_cap = minf(shake_cap, profile["shake_cap"])
	var profile_ease := 1.0 - exp(-PROFILE_EASE * delta)
	_fov_add = lerpf(_fov_add, add_target, profile_ease)
	if not is_instance_valid(_contact_subject):
		_contact_subject = null
	_place_arm(_sight_arm, speed_arm, bias_target, ease, profile_ease, delta)
	cam.sight.rotation = Vector3(pitch - _sight_arm.rotation.x, 0.0, 0.0)
	# Apply chase framing to the picture after resolving the sight line.
	rotation = Vector3(0.0, yaw, 0.0)
	speed_arm = lerpf(speed_arm, lerpf(REST_ARM, ROLL_ARM, fraction), rolling)
	# Keep launch clearance snappy through the opening gate instead of lagging back.
	speed_arm += 0.48 * load_gain
	bias_target = lerpf(bias_target, -ROLL_LIFT, rolling)
	_place_arm(arm, speed_arm, bias_target, ease, profile_ease, delta)
	_punch = move_toward(_punch, 0.0, _punch_decay * delta)
	var feel: Dictionary = FEEL_PRESETS[feel_mode]
	var high_speed_breathe := FOV_BREATHE_MAX * smoothstep(0.35, 1.0, fraction)
	_sight_fov = lerpf(_sight_fov, lerpf(FOV_REST, FOV_FAST + high_speed_breathe, fraction), ease)
	var fast_fov := FOV_FAST + (float(feel["fov_fast_add"]) + high_speed_breathe) * _comfort_scale()
	_base_fov = lerpf(_base_fov, lerpf(FOV_REST, fast_fov, fraction), ease)

	var accel := (velocity - _previous_velocity) / maxf(delta, 0.0001)
	_previous_velocity = velocity
	var forward_accel := accel.dot(-yaw_basis().z)
	var surge_target := clampf(forward_accel * 0.08, -1.2, 3.0) * rolling * _comfort_scale()
	_surge_fov = lerpf(_surge_fov, surge_target, 1.0 - exp(-5.5 * delta))
	var roll_cap := float(feel["roll_cap"])
	var bank := -accel.dot(right) * float(feel["roll_gain"]) - carve * roll_cap * 0.88
	var bank_rate := 11.5
	# Ignore shallow ripples and lean strongly into carves and canyon banks.
	var bank_weight := rolling * _comfort_scale()
	if target.state.grounded:
		var slope: float = target.state.contact_normal.dot(right)
		bank -= signf(slope) * pow(absf(slope), 0.62) * roll_cap * 0.99 * bank_weight
	else:
		bank_rate = lerpf(bank_rate, 3.0, bank_weight)
	_roll = lerpf(_roll, clampf(bank, -roll_cap, roll_cap), 1.0 - exp(-bank_rate * delta))
	_bank_kick = lerpf(_bank_kick, 0.0, 1.0 - exp(-float(feel["bank_return"]) * delta))

	_shake = maxf(_shake, clampf(target.state.impact / 30.0, 0.0, 1.2) * _comfort_scale())
	_shake = minf(maxf(0.0, _shake - delta * maxf(_shake_decay, 2.4)), shake_cap)
	var kick_spring := float(feel["kick_spring"])
	if kick_spring > 0.0:
		var kick_damp := float(feel["kick_damp"])
		var h := minf(delta, 0.05)
		_kick_vel += (-kick_spring * _kick - kick_damp * _kick_vel) * h
		_kick += _kick_vel * h
		if _kick.length_squared() < 0.00001 and _kick_vel.length_squared() < 0.0001:
			_kick = Vector3.ZERO
			_kick_vel = Vector3.ZERO
	else:
		_kick = _kick.lerp(Vector3.ZERO, 1.0 - exp(-float(feel["kick_return"]) * delta))
	var jitter := Vector3(_shake_rng.randf_range(-1.0, 1.0), _shake_rng.randf_range(-1.0, 1.0), 0.0) * _shake * 0.22
	cam.position = jitter + cam.get_parent().global_basis.inverse() * _kick
	cam.rotation = Vector3(pitch - arm.rotation.x, 0.0, clampf(_roll + _bank_kick, -roll_cap, roll_cap) + jitter.x * 0.1)
	if room() != null:
		cam.global_position = _inside(cam.global_position)
	else:
		_keep_above_floor()
	cam.sight.position = Vector3.ZERO
	if room() != null:
		cam.sight.global_position = _inside(cam.sight.global_position)
	if room() == null:
		_room_wide = lerpf(_room_wide, 0.0, ease)
	cam.fov = minf(_base_fov + _fov_add + _punch + _surge_fov, FOV_CAP) + _room_wide
	cam.sight.fov = minf(_sight_fov + _fov_add, FOV_CAP)


# Lift only the resolved camera position off ground/road slabs and occluding crests
# after shake & kick. Never modifies player yaw, pitch, or aim direction.
func _keep_above_floor() -> void:
	if not is_inside_tree() or cam == null or arm == null:
		return
	var pos := cam.global_position
	var pivot := arm.global_position
	var space := get_world_3d().direct_space_state
	_floor_ray.from = Vector3(pos.x, maxf(pivot.y, pos.y) + 1.5, pos.z)
	_floor_ray.to = Vector3(pos.x, pos.y - 0.5, pos.z)
	var hit := space.intersect_ray(_floor_ray)
	if not hit.is_empty():
		var normal: Vector3 = hit.normal
		var hit_y: float = hit.position.y
		if normal.y >= CAM_FLOOR_NORMAL_MIN and hit_y <= pivot.y + 0.5:
			pos.y = maxf(pos.y, hit_y + CAM_FLOOR_CLEARANCE)
	# Lift cleanly over foreground terrain crests that clip the lower pod silhouette.
	var low_pivot := pivot - Vector3.UP * 0.65
	_floor_ray.from = low_pivot
	_floor_ray.to = pos
	var crest := space.intersect_ray(_floor_ray)
	if not crest.is_empty() and (crest.normal as Vector3).y >= CAM_FLOOR_NORMAL_MIN:
		var hit_pos: Vector3 = crest.position
		var t := clampf(low_pivot.distance_to(hit_pos) / maxf(low_pivot.distance_to(pos), 0.01), 0.2, 1.0)
		var need_y := low_pivot.y + (hit_pos.y + CAM_FLOOR_CLEARANCE - low_pivot.y) / t
		pos.y = maxf(pos.y, minf(need_y, pos.y + 2.5))
	if pos.y != cam.global_position.y:
		cam.global_position = pos


static func _seeded_shake_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5CA1E
	return rng


# Final picture pass, after shake and any boss dolly. Only the presentation
# with foreground cutaways can pull back through an obstruction. Leave the
# spring arms (including the shot origin) and both aim bases alone.
func frame_pod(floor_at := Callable(), cut_rock := Callable(), previous := Vector3.INF) -> void:
	if target == null or cam == null or not cam.current:
		_room_eye = Vector3.INF
		return
	var ball: Vector3 = target.shown_position()
	_frame_ball(ball, floor_at, cut_rock, previous)
	_ease_room(ball, floor_at)


# A room and the open air hold the lens in different places. The step between them is walked off
# after the change, in the lens's own directions, so the player looks round freely meanwhile.
func _ease_room(ball: Vector3, floor_at: Callable) -> void:
	var view := cam.global_basis
	var held := room() != null
	var at := cam.global_position
	var delta := get_process_delta_time()
	if held != _room_had and _room_eye.is_finite():
		_room_settle = ROOM_SETTLE_S
	_room_had = held
	if _room_settle > 0.0 and _room_eye.is_finite():
		_room_settle -= delta
		_room_seam = _room_eye - view.inverse() * (at - ball)
	if _room_seam != Vector3.ZERO:
		_room_seam *= exp(-ROOM_SEAM * delta)
		if _room_seam.length_squared() < 0.0001:
			_room_seam = Vector3.ZERO
		var motion := view * _room_seam
		if held:
			cam.global_position = _inside(at + motion)
		else:
			_query.transform = Transform3D(Basis.IDENTITY, at)
			_query.motion = motion
			var free := get_world_3d().direct_space_state.cast_motion(_query)
			at += motion * (free[0] if free.size() > 0 else 0.0)
			if floor_at.is_valid():
				at.y = maxf(at.y, minf(cam.global_position.y, float(floor_at.call(at.x, at.z)) + CAM_FLOOR_CLEARANCE))
			cam.global_position = at
	_room_eye = view.inverse() * (cam.global_position - ball)


func _frame_ball(ball: Vector3, floor_at: Callable, cut_rock: Callable, previous: Vector3) -> void:
	var local := cam.to_local(ball)
	var half := tan(deg_to_rad(cam.fov) * 0.5)
	var depth := clampf(-local.z, 4.6 / half, 24.0 / half)
	if room() != null:
		depth = maxf(depth, arm.spring_length)
	var frame := depth * half
	var shift := Vector3(clampf(-local.x, -frame * 0.85, frame * 0.85),
		clampf(-local.y, -frame * 0.38, frame * 0.42), depth)
	var rest := cam.global_position
	var desired := ball + cam.global_basis * shift
	if room() != null:
		var lens := _inside(_in_picture(ball, desired))
		if room().cuts_foreground():
			# Rolling round the outside of a half turn can pinch the lens
			# against the ball. Slide it just far enough to keep the ball
			# in frame. The bore fades along this sightline, never the aim.
			var offset := cam.global_basis.inverse() * (lens - ball)
			offset.z = maxf(offset.z, ROOM_NEAR_M)
			var edge := maxf(0.0, offset.z * half * 0.94 - ROOM_BALL_R)
			var size := get_viewport().get_visible_rect().size
			offset.y = clampf(offset.y, -edge, edge)
			offset.x = clampf(offset.x, -edge * size.aspect(), edge * size.aspect())
			lens = ball + cam.global_basis * offset
		cam.global_position = lens
		return
	if _room_slip != Vector3.ZERO:
		_room_slip *= exp(-ROOM_LET_GO * get_process_delta_time())
		if _room_slip.length_squared() < 0.0001:
			_room_slip = Vector3.ZERO
		desired += cam.global_basis * _room_slip
	if not desired.is_equal_approx(rest):
		cam.global_position = desired
		_keep_above_floor()
		# A world-up correction on a bank can put the shell below the
		# frame or move the lens through it when looking up. Keep the
		# corrected eye in the same cone as every other candidate.
		shift = cam.global_basis.inverse() * (cam.global_position - ball)
		shift.z = clampf(shift.z, 4.5 / half, 24.0 / half)
		frame = shift.z * half
		shift.y = clampf(shift.y, -frame * 0.45, frame * 0.45)
		shift.x = clampf(shift.x, -frame * 0.85, frame * 0.85)
		desired = ball + cam.global_basis * shift
		cam.global_position = desired
	var space := get_world_3d().direct_space_state
	_query.motion = Vector3.ZERO
	_query.transform = Transform3D(Basis.IDENTITY, desired)
	var clear := space.intersect_shape(_query, 1).is_empty()
	var buried := floor_at.is_valid() and desired.y < float(floor_at.call(desired.x, desired.z))
	if floor_at.is_valid() and (not clear or buried):
		var exit := _cliff_exit(ball, desired, half, floor_at, buried, cut_rock, previous)
		if exit.is_finite():
			cam.global_position = exit
			return
	if clear:
		return
	# A sphere cast ignores initial overlaps. Check the destination itself,
	# including a moving hull arriving between physics and presentation.
	for step in range(1, 13):
		var offset := float(step) * 0.65
		for direction in [cam.global_basis.z, cam.global_basis.z + Vector3.UP, -cam.global_basis.z]:
			var probe: Vector3 = desired + direction * offset
			var offset_local := cam.global_basis.inverse() * (probe - ball)
			var extent := offset_local.z * half
			if extent < 4.5 or extent > 24.0 or absf(offset_local.y) > extent * 0.45 or absf(offset_local.x) > extent * 0.85:
				continue
			_query.transform.origin = probe
			if space.intersect_shape(_query, 1).is_empty():
				if floor_at.is_valid() and probe.y < float(floor_at.call(probe.x, probe.z)):
					probe = _cliff_exit(ball, probe, half, floor_at, true, cut_rock, previous)
				cam.global_position = probe
				return
	# With no free probe, keep the framed picture. The compressed arm
	# can be inside the pod, so it cannot serve as the final fallback.
	cam.global_position = desired


# A channel's wall is a skin too: a lens wholly behind it touches nothing. Moves the eye only, never the aim.
func stay_in_channel() -> void:
	if channel.is_valid() and target != null and cam != null and cam.current:
		cam.global_position = channel.call(cam.global_position, target.shown_position(), -cam.global_basis.z)


# A height map is a skin. The spring sphere can be wholly behind it and
# report no overlap. Work in camera space so every point between a safe
# corner and the requested picture still fits the pod at the same bearing.
func _cliff_exit(ball: Vector3, desired: Vector3, half: float, floor_at: Callable, buried: bool, cut_rock: Callable, previous: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var axes := cam.global_basis
	# The sphere touches a grazing wall before the centre ray does.
	var hit := {} if buried else space.get_rest_info(_query)
	if hit.is_empty():
		_floor_ray.from = ball
		_floor_ray.to = desired
		hit = space.intersect_ray(_floor_ray)
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var face: Vector3 = hit.get("point", hit.get("position", desired))
	if not buried and face.y > float(floor_at.call(face.x, face.z)) + CAM_FLOOR_CLEARANCE:
		return Vector3.INF  # Leave non-terrain solids to the regular overlap probes.
	var side := 1.0 if normal.dot(axes.x) >= 0.0 else -1.0
	var back := axes.z / half
	var high := back + axes.y * 0.45
	var across := axes.x * (0.85 * side)
	var near := ball + high * 4.5
	var edge := near + across * 4.5
	# When facing away from the wall try the centre first. Sweeping
	# from a shoulder can stop on a different rib of the same wall.
	# For a glancing hit start at the edge to avoid a long sweep
	# nearly parallel to the face.
	var oblique := smoothstep(0.55, 0.9, absf(normal.dot(axes.x)))
	var opposite := near - across * 4.5
	var edge_gap := 0.0
	var opposite_gap := 0.0
	var first := near if oblique == 0.0 else edge
	var second := edge if oblique == 0.0 else near
	for point: Vector3 in [first, second, opposite, near + across * 2.25, near - across * 2.25,
			ball + (high + across) * 4.6, ball + (high - across) * 4.6, ball + high * 4.6]:
		var gap := point.y - float(floor_at.call(point.x, point.z))
		if point == edge:
			edge_gap = gap
		elif point == opposite:
			opposite_gap = gap
		if gap < CAM_FLOOR_CLEARANCE:
			continue
		_query.transform.origin = point
		if not space.intersect_shape(_query, 1).is_empty():
			continue
		# Leave only the lateral shift needed to clear the face. Neighbouring
		# triangles can have opposite normals even on a straight canyon.
		var start := point
		if point != near and oblique < 1.0:
			_query.motion = near - point
			start = point.lerp(near, clampf(space.cast_motion(_query)[0] - 0.01, 0.0, 1.0 - oblique))
			_query.transform.origin = start
		_query.motion = desired - start
		var fraction := space.cast_motion(_query)[0]
		_query.motion = Vector3.ZERO
		var stop := start.lerp(desired, fraction)
		if stop.y < float(floor_at.call(stop.x, stop.z)):
			return point
		# At a seam the nearest clear point can change abruptly. Ease
		# small jumps only if the intermediate picture is also legal.
		var travel := previous.distance_to(stop - ball)
		var step := 14.0 * get_process_delta_time()
		if travel > step and travel < 2.0:
			var eased := previous.move_toward(stop - ball, step)
			var view := axes.inverse() * eased
			var extent := view.z * half
			if extent >= 4.5 and extent <= 24.0 and absf(view.x) <= extent * 0.85 and absf(view.y) <= extent * 0.45:
				_query.transform.origin = ball + eased
				if space.intersect_shape(_query, 1).is_empty() and ball.y + eased.y > float(floor_at.call(ball.x + eased.x, ball.z + eased.z)):
					return ball + eased
		return stop
	# Looking up at a retracting hook can put every shoulder below a
	# flat floor. Spend the lower framing margin before cutting rock.
	# The distance to the bottom plane must exceed one shell radius.
	# A 5.2 m half-frame keeps the projected height under 25%.
	if axes.z.y < 0.0:
		var margin := 1.05 * sqrt(1.0 + half * half)
		var raised := ball + back * 5.2 + axes.y * (5.2 - margin)
		var ground := float(floor_at.call(raised.x, raised.z))
		if raised.y >= ground + CAM_FLOOR_CLEARANCE:
			_query.transform.origin = raised
			if space.intersect_shape(_query, 1).is_empty():
				_query.motion = desired - raised
				var safe := raised.lerp(desired, space.cast_motion(_query)[0])
				_query.motion = Vector3.ZERO
				if safe.y >= float(floor_at.call(safe.x, safe.z)):
					return safe
				return raised
	# Straight out from a sheer wall there may be no viable picture.
	# Ease across the blocked arc instead of snapping between shoulders.
	var clearance := normal.dot(edge - face)
	var lean := smoothstep(0.0, 0.32, absf(normal.dot(axes.x)))
	var centre := ball + (back + axes.y * 0.25) * 4.6
	var eye := centre.lerp(near.lerp(edge, lean), smoothstep(-2.85, PROBE_RADIUS, clearance))
	# On broken banks a single triangle can point across the canyon.
	# Use the actual height difference across the framing window there.
	# Keep the contact plane for cliffs whose top is far above both eyes.
	var bank := smoothstep(-12.0, -6.0, minf(edge_gap, opposite_gap))
	if bank > 0.0:
		var slope := clampf((edge_gap - opposite_gap) / 2.5, -1.0, 1.0)
		var shoulder := near + across * (4.5 * slope)
		var reach := smoothstep(-3.5, PROBE_RADIUS, maxf(edge_gap, opposite_gap))
		eye = eye.lerp(centre.lerp(shoulder, reach), bank)
	# Every exit was blocked. Ease the offset in the current framing
	# window, even if a turn puts the last eye just outside its edge.
	if previous.is_finite():
		var view := axes.inverse() * previous
		var extent := clampf(view.z * half, 4.5, 24.0)
		view.z = extent / half
		view.x = clampf(view.x, -extent * 0.85, extent * 0.85)
		view.y = clampf(view.y, -extent * 0.45, extent * 0.45)
		var prior := axes * view
		if prior.distance_to(previous) < 1.0:
			eye = ball + prior.move_toward(eye - ball, 16.0 * get_process_delta_time())
	if cut_rock.is_valid():
		cut_rock.call(eye, ball, float(floor_at.call(eye.x, eye.z)) - eye.y)
	return eye
