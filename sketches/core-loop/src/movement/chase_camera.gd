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
const ROOM_PACE := 20.0
const ROOM_HASTE := [1.0, 2.0, 4.0]
const ROOM_BLINDS := 2
# A shorter way in one picture is no jump.
const ROOM_JUMP_M := 2.0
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
const SpringStep := preload("res://src/core/spring_step.gd")
const CameraTuning := preload("res://src/movement/camera_tuning.gd")
const FightFraming := preload("res://src/movement/fight_framing.gd")
const SENSITIVITY := 0.0022
const STICK_YAW := 2.6
const STICK_PITCH := 1.6
const AIM_ASSIST_SLOW := 0.8
const FALL_SPEED := -8.0
const BIAS_LIMIT := 0.21
const SIDE_IN_RATE := 18.0
const SIDE_OUT_RATE := 3.0
const ROOM_GATE_RATE := 3.0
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
# Only the picture's lens meets what is on this layer: the drawn outline of something it must not be inside of. The ball
# and the aim know nothing of it.
const HULL_BIT := 1 << 21
# Which way round a hull the lens stands changes only when the other side is this much nearer.
const HULL_SIDE := 0.2
const PROBE_RADIUS := 0.3
const CAM_FLOOR_CLEARANCE := 0.35
const CAM_FLOOR_NORMAL_MIN := 0.35
# Where the ground behind the ball leaves no room for the usual picture, the lens keeps over the
# ground, the picture opens as far as OPEN_FOV, and only then the ball slides out at the bottom.
const OPEN_FOV := 80.0
const OPEN_GAIN := 0.65
const OPEN_PACE := 90.0
const CLOSE_PACE := 55.0
const LAND_STEPS := 8
const LAND_NEAR_M := 1.9
const LAND_WAYS := 9
const LAND_STEEP := 1.4
const LAND_MISS_COST := 3.0
const LAND_NEAR_COST := 0.6
const LAND_COVER_COST := 2.0
const LAND_SOFT := 0.06
const LAND_GIVE := 0.6
const LAND_FAR := 1.2
const LAND_CLOSE_M := 1.45
const LAND_AIM_FREE := 0.02
# From here on a rise behind the ball is a wall, fully so at the second: tan(50 degrees) and tan(65 degrees).
const WALL_FROM := 1.19
const WALL_FULL := 2.14
const WALL_FEEL_M := 0.42
const DROP_LOW_M := 1.8
const DROP_FULL_M := 3.2
# Sine of the view's angle from where the lens goes into a bank of 26 degrees. On one of 45 it does so from BANK_LOOK on,
# and it stays until the view is BANK_LOOK_KEEPS lower.
const DROP_LOOK := 0.07
# Share of the climb that lets the lens in, and that keeps it there.
const DROP_SHAPE := Vector2(0.5, 0.25)
const DROP_PACE := 7.0
# On ground a ball rides the lens stays over the ground while a quarter of the ball at most is under the picture's lower edge
# from there. A lens in the ground would have a band of dark stone along that edge for as long. This is the share of the
# angle the ball fills: 0.3 of the angle is a quarter of the face. The first lets the lens into the ground, and the second
# takes it out.
const DROP_OUT := Vector2(0.3, 0.25)
# A view that swings up or down fast lets it in sooner and at once, or the ball would be gone before the lens is down.
const DROP_SWINGS := 0.13
# So long it has to be so from one picture on, and never for one alone: on a slow machine the ball goes a metre from one
# picture to the next, and one of them can be wrong. The first picture after a cut decides at once.
const DROP_SURE_S := 0.03
# How high over the ball's foot the ground has to be to hold a lens that looks level, and so much less keeps it.
const DROP_LENS_M := 3.4
const DROP_KEEPS_M := 0.4
# So long the lens stays in the ground or over it once it has changed, while the ball is in the picture from there.
const DROP_HOLDS_S := 0.5
# What lies behind a bank is stone within this time. A lens deeper than the first stands in a wall and not in a bank, until
# it is less deep than the second, and neither for less than DROP_HOLDS_S.
const STONE_S := 0.12
const STONE_DEEP_M := Vector2(3.7, 3.3)
# A built floor is at least so high over the ground.
const SLAB_OVER_M := 0.1
# A ball whose middle is higher over the ground than this flies, and its lens with it.
const FLIES_M := 1.4
# With the view up from 7 degrees on, fully from 19, a hump this low is enough, and so is one that falls again before it
# reaches the lens: a ramp the ball has just left.
const HUMP_LOOK := Vector2(0.12, 0.32)
const HUMP_LOW_M := 0.9
const HUMP_FULL_M := 1.7
const HUMP_OVER_M := 0.9
# Looking up higher than 51 degrees the lens is too low to stand in one. It leaves it at 54.
const HUMP_MOST := Vector2(0.78, 0.81)
# A view that turns up or down faster than this, in radians a second, takes the lens along as much faster.
const DROP_TURN := 0.7
const BANK_LOOK := -0.1
const BANK_LOOK_KEEPS := 0.05
# How steep the ground has to climb behind the ball: 26 degrees to let the lens in, under 24 it comes out again.
const BANK_IN := 0.49
const BANK_OUT := 0.44
# A built ramp counts as ground where the lens comes this near its top from above, or is under it by no more than this.
const RAMP_FEEL_M := 0.45
const RAMP_HIGH_M := 9.0
const RAMP_LEVEL := 0.6
const RAMP_OVER_M := 0.3
# Iron in this group is solid all through and answers surface(x, z), the world height of its top or -INF.
const FILLED_RAMP := &"filled_ramp"
# How far the line from the ball to the lens is over the ground when that ground begins to go, and when it is gone.
const PASS_FROM_M := 0.55
const PASS_FULL_M := 0.1
const PASS_RATE := 30.0
# Rock that stands nearer than this share of the way to the ball stands before it. It opens when it covers the crosshair
# or so many of the spots in RIB_SPOTS, and closes when it has covered neither for a while. The ball has its own window.
const RIB_SHARE := 0.88
const RIB_MANY := 4
const RIB_STEEP := 0.7
const RIB_RATE := 20.0
const RIB_LINGERS_S := 0.15
const RIB_SPOTS: Array[Vector2] = [Vector2(-0.6, 0.55), Vector2(0.6, -0.1), Vector2(-0.3, 0.2), Vector2(0.6, 0.55), Vector2(-0.6, -0.1), Vector2(0.3, 0.2)]
# So fast the lens goes through a rib that parts it from its next place.
const RIB_PACE := 30.0
# The most a sheer wall's face leans up, as the height of its normal.
const SHEER := 0.3
const SEAM_M := 0.1
# Ground that asks for this much more lift than the picture allows stands before the ball.
const COVERED_M := 0.3
# A lens that has to come closer to the ball than this share of its distance cuts it off instead.
const COVERED_NEAR := 0.85
const LAND_LOST_COST := 2.5
const FOLLOW_PACE := 11.0
const PUSH_PACE := 17.0
const STEP_PACE := 16.0
const SLIDE_STEPS := 6
const PUSH_TRIES := 5
const PUSH_FEEL_M := 0.1
const SHAKE_M := 0.63  # The farthest two pictures of a full shake lie apart.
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
enum LensWay {FREE, ROOM, SIDE, LAND}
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


class OcclusionState extends RefCounted:
	enum RockContact {CLEAR, LOW, BURIED, EXITING}
	enum TerrainRelief {OPEN, RAMP, HUMP, BANK_DROP, HUMP_DROP}

	var way: LensWay = LensWay.FREE
	var rock: RockContact = RockContact.CLEAR
	var relief: TerrainRelief = TerrainRelief.OPEN
	var lens_lags := false
	var lens_roofed := false
	var in_wall := false
	var wall_age := INF
	var sheer := false
	var walled := false
	var drop_low := INF
	var drop_age := INF
	var room_had := false
	var room_lags := false
	var room_blinds := 0

	func in_rock() -> bool:
		return rock == RockContact.BURIED or rock == RockContact.EXITING

	func lens_low() -> bool:
		return rock == RockContact.LOW or rock == RockContact.BURIED

	func rock_active() -> bool:
		return rock != RockContact.CLEAR

	func is_ramp() -> bool:
		return relief == TerrainRelief.RAMP

	func is_drop() -> bool:
		return relief == TerrainRelief.BANK_DROP or relief == TerrainRelief.HUMP_DROP

	func is_humped() -> bool:
		return relief == TerrainRelief.HUMP or relief == TerrainRelief.HUMP_DROP

	func clear_rock() -> void:
		rock = RockContact.CLEAR

	func mark_in_rock(buried: bool) -> void:
		var low := lens_low()
		if buried:
			rock = RockContact.BURIED if low else RockContact.EXITING
		else:
			rock = RockContact.LOW if low else RockContact.CLEAR

	func update_rock(over: float, sees_ball: bool) -> void:
		var low := over < CAM_FLOOR_CLEARANCE - 0.01
		var buried := over < 0.0 or (in_rock() and (low or not sees_ball))
		if buried:
			rock = RockContact.BURIED if low else RockContact.EXITING
		else:
			rock = RockContact.LOW if low else RockContact.CLEAR

	func step_wall(dt: float, deep: float) -> void:
		wall_age += dt
		var limit := STONE_DEEP_M.y if in_wall else STONE_DEEP_M.x
		if wall_age >= DROP_HOLDS_S and in_wall != (deep >= limit):
			in_wall = not in_wall
			wall_age = 0.0

	func leave_ramp() -> void:
		if relief == TerrainRelief.RAMP:
			relief = TerrainRelief.OPEN

	func set_humped(flag: bool) -> void:
		var drop := is_drop()
		if flag:
			relief = TerrainRelief.HUMP_DROP if drop else TerrainRelief.HUMP
		else:
			relief = TerrainRelief.BANK_DROP if drop else TerrainRelief.OPEN

	func needs_ball_check(dt: float, is_ramp_now: bool, wants_drop: bool) -> bool:
		drop_age += dt
		var drops := not is_ramp_now and wants_drop
		return drops != is_drop() and not is_ramp_now and drop_age < DROP_HOLDS_S

	func commit_relief(is_ramp_now: bool, wants_drop: bool, allow_flip: bool) -> void:
		var drop := is_drop()
		var drops := not is_ramp_now and wants_drop
		if drops != drop and (is_ramp_now or drop_age >= DROP_HOLDS_S or allow_flip):
			drop = not drop
			drop_age = 0.0
		if is_ramp_now:
			relief = TerrainRelief.RAMP
		elif is_humped():
			relief = TerrainRelief.HUMP_DROP if drop else TerrainRelief.HUMP
		else:
			relief = TerrainRelief.BANK_DROP if drop else TerrainRelief.OPEN

	func begin_over_probe() -> Array:
		var saved := [relief, walled]
		if relief == TerrainRelief.BANK_DROP:
			relief = TerrainRelief.OPEN
		elif relief == TerrainRelief.HUMP_DROP:
			relief = TerrainRelief.HUMP
		walled = false
		return saved

	func end_over_probe(saved: Array) -> void:
		relief = saved[0]
		walled = saved[1]

	func reset() -> void:
		way = LensWay.FREE
		rock = RockContact.CLEAR
		relief = TerrainRelief.OPEN
		lens_lags = false
		lens_roofed = false
		in_wall = false
		wall_age = INF
		sheer = false
		drop_low = INF
		drop_age = INF
		room_lags = false


var target
var tuning
# The feel values. Every camera reads the same copy, so a change counts from the next picture on.
var values: CameraTuning = CameraTuning.live()
var yaw := PI
var pitch := -0.30
var stick_sensitivity := STICK_YAW
var mouse_sensitivity := SENSITIVITY
var invert_y := false
var mouse_invert_y := false
# Degrees the player adds to the height of the picture. The aim runs through its middle and stays where it is.
var view_add := 0.0
var aim_assist := 0.5

var shoulder_target := 0.0
var shoulder_blend := 0.0
var motion_scale := 1.0
## The one switch, MotionPrefs', under the name the picture's helpers ask the lens for.
var reduced_motion: bool:
	get: return MotionPrefs.reduced_motion
	set(on): MotionPrefs.reduced_motion = on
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
var _shake_t := 0.0
var _shake_from := Vector2(0.9, 2.6)
var _punch := 0.0
var _punch_decay := 0.0
var _kick := Vector3.ZERO
var _kick_vel := Vector3.ZERO
var _wpn_pos := Vector3.ZERO
var _wpn_pos_vel := Vector3.ZERO
var _wpn_rot := Vector2.ZERO
var _wpn_rot_vel := Vector2.ZERO
var _wpn_stiff := 420.0
var _wpn_damp := 22.0
var _wpn_side_sign := 1.0
var _base_fov := values.fov_rest
var _sight_fov := values.fov_rest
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
# The same place in the player's yaw alone, for a lens the ground holds.
var _land_eye := Vector3.INF
var _occ := OcclusionState.new()
var _opened := 0.0  # Degrees the picture is wider than it would be without the ground.
var _tilt := 0.0  # How far up the last picture looked.
var _passes := 0.0  # How far the ground before the lens is gone while the lens goes through it.
var _rib := 0.0  # How far the rock between the lens and the ball is gone.
var _rib_rests := 0.0
var _rib_turn := 0
var _rib_seen: Array[bool] = [false, false, false, false, false, false]
var _stone := 0.0  # How far the sky and the far land behind that bank are stone.
var _room_seam := Vector3.ZERO
var _room_settle := 0.0
var _query := PhysicsShapeQueryParameters3D.new()
var _lens_query := PhysicsShapeQueryParameters3D.new()
# The side of a hull the lens last stood on: 1 right, -1 left, 0 none yet.
var _hull_side := 0.0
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
var _framing := FightFraming.new()
var _outside := 1.0  # 0 in a room, where the lens has a place of its own, 1 outside, and eased between the two.
var _side_room := 1.0  # How much of the way beside the ball is free for the lens.
# How long this picture lasts. The final picture pass eases by the same step as the chase itself.
var _picture_s := 0.0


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


static func lens_hull(points: PackedVector3Array) -> StaticBody3D:
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var shape := CollisionShape3D.new()
	shape.shape = hull
	var body := StaticBody3D.new()
	body.name = "LensHull"
	body.collision_layer = HULL_BIT
	body.collision_mask = 0
	body.add_child(shape)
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
	_lens_query.shape = probe
	_lens_query.collision_mask = arm.collision_mask | HULL_BIT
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
	# Movement may not know a page's script, so it asks by name.
	var wishes: Object = store
	stick_sensitivity = store.stick_sensitivity()
	mouse_sensitivity = store.mouse_sensitivity()
	invert_y = store.invert_y()
	mouse_invert_y = bool(wishes.call("mouse_invert_y"))
	aim_assist = store.aim_assist()
	view_add = float(wishes.call("shown", "view_add"))
	for action in ["cl_look_left", "cl_look_right", "cl_look_up", "cl_look_down"]:
		if InputMap.has_action(action):
			InputMap.action_set_deadzone(action, store.stick_deadzone())


func look(relative: Vector2) -> void:
	if _glance_subject != null:
		_glance_drift += relative.length()
		if _glance_drift > GLANCE_BREAK_PX:
			_glance_subject = null
	_turn(relative * Vector2(1.0, -1.0 if mouse_invert_y else 1.0) * mouse_sensitivity)


func _turn(angle: Vector2) -> void:
	if angle != Vector2.ZERO:
		_look_hold = values.look_hold_s
	yaw -= angle.x
	pitch = clampf(pitch - angle.y, -PI * 0.5, PI * 0.5)


# Whether the player has turned the view within the last moment.
func looking() -> bool:
	return _look_hold > 0.0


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
	forget_lens()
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
	_wpn_pos = Vector3.ZERO
	_wpn_pos_vel = Vector3.ZERO
	_wpn_rot = Vector2.ZERO
	_wpn_rot_vel = Vector2.ZERO
	_glance_subject = null
	_framing.clear()
	_side_room = 1.0
	_outside = 1.0
	if is_inside_tree():
		reset_physics_interpolation()
		if arm != null and arm.is_inside_tree():
			arm.reset_physics_interpolation()
		if cam != null and cam.is_inside_tree():
			cam.reset_physics_interpolation()


# The next picture starts afresh and is not eased from the last one.
func forget_lens() -> void:
	_room_eye = Vector3.INF
	_land_eye = Vector3.INF
	_occ.reset()
	_stone = 0.0
	_passes = 0.0
	_rib = 0.0
	_rib_rests = 0.0
	_opened = 0.0
	_room_seam = Vector3.ZERO
	_room_settle = 0.0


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
	at -= (worse / (2.0 * ROOM_FEEL_M) * ROOM_SLIDE).limit_length(ROOM_SLIDE_MAX) * _picture_step()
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
	_room_wide = lerpf(_room_wide, clampf(needed, 0.0, ROOM_WIDE_DEG - minf(view_add, 0.0)), 1.0 - exp(-ROOM_WIDE_RATE * _picture_step()))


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
	return 0.0 if reduced_motion else motion_scale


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
	_punch = clampf(_punch + amount * _comfort_scale(), -values.fov_punch_most, values.fov_punch_most)
	_punch_decay = absf(_punch) / maxf(0.01, time)


func kick(direction: Vector3, amount: float) -> void:
	var impulse := direction.normalized() * amount * _comfort_scale() if direction.length_squared() > 0.0001 else Vector3.ZERO
	_kick = _kicks_together(_kick, impulse, values.kick_most)
	if float(FEEL_PRESETS[feel_mode]["kick_spring"]) > 0.0:
		_kick_vel = _kicks_together(_kick_vel, impulse * values.kick_speed, values.kick_most * values.kick_speed)


# Two kicks at once. The stronger one is felt whole, and the weaker adds only what is left up to `most`.
static func _kicks_together(running: Vector3, new: Vector3, most: float) -> Vector3:
	if (running + new).length() <= most:
		return running + new
	var strong := new if new.length() >= running.length() else running
	var weak := running + new - strong
	var spare := most * most - strong.length_squared()
	if spare <= 0.0:
		return strong
	# How much of the weaker one fits: the length of strong + weak * share is just `most`.
	var a := weak.length_squared()
	var b := strong.dot(weak)
	return strong + weak * ((sqrt(b * b + a * spare) - b) / a)


func weapon_kick_offset() -> Vector3:
	return _wpn_pos


func weapon_kick_angles() -> Vector2:
	return _wpn_rot


func recoil_kick_curve(back_m: float, up_m: float, side_m: float, pitch_deg: float, roll_deg: float,
		fov_deg: float, fov_s: float, stiffness: float, damping: float, alternate_side := false) -> void:
	var comfort := _comfort_scale()
	if comfort <= 0.0:
		return
	var s := _wpn_side_sign if alternate_side else 1.0
	if alternate_side:
		_wpn_side_sign = -_wpn_side_sign
	_wpn_stiff = clampf(stiffness, 80.0, 900.0)
	_wpn_damp = clampf(damping, 6.0, 50.0)
	# Local camera axes: +Z is back, +Y is up, +X is right.
	var kick_v := Vector3(side_m * s, up_m, back_m) * comfort
	_wpn_pos = (_wpn_pos + kick_v * 0.45).limit_length(0.55)
	_wpn_pos_vel += kick_v * 10.0
	var p_rad := deg_to_rad(clampf(pitch_deg, -2.0, 2.0)) * comfort
	var r_rad := deg_to_rad(clampf(roll_deg * s, -3.5, 3.5)) * comfort
	_wpn_rot.x = clampf(_wpn_rot.x + p_rad * 0.45, -0.06, 0.06)
	_wpn_rot.y = clampf(_wpn_rot.y + r_rad * 0.45, -0.09, 0.09)
	_wpn_rot_vel += Vector2(p_rad, r_rad) * 10.0
	if absf(fov_deg) > 0.01:
		punch_fov(fov_deg, maxf(fov_s, 0.04))


func step_weapon_kick(delta: float) -> void:
	if _comfort_scale() <= 0.0:
		_wpn_pos = Vector3.ZERO
		_wpn_pos_vel = Vector3.ZERO
		_wpn_rot = Vector2.ZERO
		_wpn_rot_vel = Vector2.ZERO
		return
	if _wpn_pos.length_squared() < 1e-8 and _wpn_pos_vel.length_squared() < 1e-8 \
			and _wpn_rot.length_squared() < 1e-8 and _wpn_rot_vel.length_squared() < 1e-8:
		_wpn_pos = Vector3.ZERO
		_wpn_pos_vel = Vector3.ZERO
		_wpn_rot = Vector2.ZERO
		_wpn_rot_vel = Vector2.ZERO
		return
	var m := SpringStep.over(_wpn_stiff, _wpn_damp, delta)
	var was := _wpn_pos
	var turned := _wpn_rot
	_wpn_pos = was * m.x + _wpn_pos_vel * m.y
	_wpn_pos_vel = was * m.z + _wpn_pos_vel * m.w
	_wpn_rot = turned * m.x + _wpn_rot_vel * m.y
	_wpn_rot_vel = turned * m.z + _wpn_rot_vel * m.w


func shake(amount: float, time := 0.4) -> void:
	amount *= _comfort_scale()
	if amount > _shake:
		_shake = amount
		_shake_decay = amount / maxf(0.05, time)


func _roll_framing(speed: float) -> float:
	if _locked or _boss_reach or reduced_motion:
		return 0.0
	var level := 1.0 - smoothstep(0.4, 0.9, absf(pitch))
	return smoothstep(3.0, 12.0, speed) * level * (1.0 - shoulder_blend)


# Whether the player shoots and whether a fight is on. Only the picture answers; the line of the shot stays where it is.
func follow_fight(shooting: bool, fighting: bool) -> void:
	_framing.tell(shooting, fighting)


func _framed(share: float) -> float:
	return 0.0 if reduced_motion else share * values.fight_view * smoothstep(0.0, 1.0, _outside) * (1.0 - shoulder_blend)


# While the player shoots the lens stands beside the ball and not behind it, so the ball does not cover what they shoot at.
# A wall there keeps it nearer.
func _beside_ball(pivot: Vector3, right: Vector3, shoot: float, delta: float) -> Vector3:
	if shoot <= 0.0 or not is_inside_tree():
		_side_room = 1.0
		return Vector3.ZERO
	var way := right * values.shoot_side_m + Vector3.UP * values.shoot_up_m
	var space := get_world_3d().direct_space_state
	_query.transform = Transform3D(Basis.IDENTITY, pivot)
	_query.motion = Vector3.ZERO
	var share := 0.0
	# A cast that starts inside something finds nothing in its way.
	if space.get_rest_info(_query).is_empty():
		_query.motion = way
		var free := space.cast_motion(_query)
		share = free[0] if free.size() > 0 else 1.0
	_side_room = lerpf(_side_room, share, 1.0 - exp(-(SIDE_IN_RATE if share < _side_room else SIDE_OUT_RATE) * delta))
	return way * shoot * _side_room


# Follow the open side of an approaching bank before velocity turns at contact.
# Ignore level ground and a head-on wall with no clear exit.
func _bank_exit(ball: Vector3, travel: Vector3, right: Vector3) -> float:
	if not is_inside_tree() or room() != null or travel.dot(-yaw_basis().z) < 6.0:
		return 0.0
	var heading := travel.normalized()
	var reach := minf(travel.length() * values.exit_look_s, 14.2)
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
	if speed > values.look_ahead_from:
		var share := clampf((speed - values.look_ahead_from) / (values.look_ahead_full - values.look_ahead_from), 0.0, 1.0)
		lead = (velocity / speed) * (values.look_ahead_m * smoothstep(0.0, 1.0, share) * (1.0 - shoulder_blend))
	_sight_lead = _sight_lead.lerp(lead, 1.0 - exp(-values.look_ahead_rate * delta))
	var anchor := _inside(ball + Vector3.UP * 0.8 + _sight_lead + shoulder * shoulder_blend)
	var follow := 1.0 - exp(-lerpf(values.follow_slow, values.follow_fast, fraction) * delta)
	_sight.global_position = _sight.global_position.lerp(anchor, lerpf(follow, 1.0, shoulder_blend * 0.5))
	_sight.rotation = Vector3(0.0, yaw, 0.0)


func _place_arm(rig: ChaseArm, length_m: float, bias: float, ease: float, profile_ease: float, delta: float) -> void:
	var pivot := rig.global_position
	rig.bias = lerpf(rig.bias, clampf(bias, -BIAS_LIMIT, BIAS_LIMIT), profile_ease)
	var tight := _tight_target(pivot, pitch + rig.bias)
	rig.tight = tight if tight < rig.tight else lerpf(rig.tight, tight, profile_ease)
	var lift := maxf(-TIGHT_LIFT * rig.tight, MAX_ARM_PITCH - (pitch + rig.bias))
	rig.spring_length = lerpf(rig.spring_length, lerpf(length_m, values.shoulder_arm, shoulder_blend), maxf(ease, shoulder_blend * 0.25))
	var angle := minf(pitch + rig.bias + lift, -MAX_ARM_PITCH)
	var contact := _boss_contact_lift(pivot, angle, rig.spring_length, _contact_subject)
	rig.lift = lerpf(rig.lift, contact, 1.0 - exp(-CONTACT_LIFT_RATE * delta))
	rig.lift = minf(rig.lift, angle - MAX_ARM_PITCH)
	rig.rotation = Vector3(angle - rig.lift, 0.0, 0.0)


func _picture_step() -> float:
	return _picture_s if _picture_s > 0.0 else get_process_delta_time()


func _process(delta: float) -> void:
	if target == null:
		return
	_picture_s = delta
	# Nothing in a room can shorten the arms, so the lens slides along a wall and never jumps in.
	var solid := 0 if room() != null else WORLD_BIT | CAMERA_BODY_BIT
	arm.collision_mask = solid
	_sight_arm.collision_mask = solid
	# Godot scales _process delta by frame-start Engine.time_scale; cap the unscaled step when slow-mo begins.
	_step_glance(minf(delta / maxf(Engine.time_scale, 0.01), GLANCE_STEP_CAP))
	var velocity: Vector3 = target.state.velocity
	var fraction := SpeedTier.fraction(velocity.length(), tuning.f("cruise"))
	shoulder_blend = move_toward(shoulder_blend, clampf(shoulder_target, 0.0, 1.0), values.shoulder_rate * delta)

	var ball: Vector3 = target.shown_position()
	var right := yaw_basis().x
	var shoulder := right * values.shoulder_side + Vector3.UP * values.shoulder_up
	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	var flat_speed := flat_vel.length()
	_follow_sight(delta, ball, flat_vel, shoulder, fraction)
	_framing.step(delta)
	_outside = move_toward(_outside, 0.0 if room() != null else 1.0, ROOM_GATE_RATE * delta)
	var shoot := _framed(_framing.shoot)
	var fight := _framed(_framing.fight)
	var rolling := _roll_framing(flat_speed)
	# What leads the lens into a turn would slide the crosshair over the picture, so it rests while the player shoots.
	var leading := rolling * (1.0 - shoot)
	# At cruise, the pivot needs to catch the ball before it can lead the turn.
	var follow_rate := lerpf(values.follow_slow, values.follow_fast, fraction) + values.roll_follow * rolling
	var follow := 1.0 - exp(-follow_rate * delta)
	var lead_target := Vector3.ZERO
	if not reduced_motion:
		var lead := values.look_ahead_m * smoothstep(values.look_ahead_from, values.look_ahead_full, flat_speed)
		lead_target = flat_vel.normalized() * lerpf(lead, values.roll_lead_m, leading) * (1.0 - shoulder_blend)
	var lead_rate := lerpf(values.look_ahead_rate, values.roll_lead_rate, leading)
	# Slide the pivot into the exit. Yaw also drives steering, so leave it to the player.
	var automatic := leading > 0.0 and _look_hold <= 0.0 and not glancing() and shoulder_target <= 0.0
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
		var weight := leading * smoothstep(0.12, 0.44, absf(turn)) * _comfort_scale()
		lead_target += right * signf(turn) * values.turn_lead_m * weight
		lead_rate += 8.0 * weight
		if target.state.carving and target.state.grounded:
			carve = signf(turn) * weight
		var side := _bank_exit(ball, flat_vel, right)
		# Begin the slide farther out and ease progressively into and out of the exit lead.
		var exit_rate := 1.0 / (values.exit_approach_s if absf(side) > absf(_exit_side) else values.exit_release_s)
		_exit_side = move_toward(_exit_side, side, exit_rate * delta)
		var exit_weight := absf(_exit_side) * leading * _comfort_scale()
		lead_target += right * (signf(_exit_side) * values.exit_lead_m - lead_target.dot(right)) * exit_weight
		lead_rate += 1.2 * exit_weight
	else:
		_exit_side = 0.0
	_look_ahead = _look_ahead.lerp(lead_target, maxf(1.0 - exp(-lead_rate * delta), shoulder_blend))
	var aside := _subject_offset(ball, right)
	aside += _beside_ball(ball + Vector3.UP * 0.8 + aside, right, shoot, delta)
	var anchor: Vector3 = _inside(ball + Vector3.UP * 0.8 + _look_ahead + shoulder * shoulder_blend + aside)
	global_position = global_position.lerp(anchor, lerpf(follow, 1.0, shoulder_blend * 0.5))
	var ease := 1.0 - exp(-values.zoom_rate * delta)
	var speed_arm := lerpf(values.rest_arm, values.fast_arm, fraction)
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
	speed_arm = lerpf(speed_arm, lerpf(values.rest_arm, values.roll_arm, fraction), rolling)
	# Keep launch clearance snappy through the opening gate instead of lagging back.
	speed_arm += 0.48 * load_gain
	bias_target = lerpf(bias_target, -values.roll_lift, rolling)
	# A fight is seen from farther back and higher up, and the lens stays up there while the player shoots.
	speed_arm += values.fight_out_m * fight
	bias_target -= values.fight_lift * maxf(fight, shoot) * (1.0 - rolling)
	_place_arm(arm, speed_arm, bias_target, ease, profile_ease, delta)
	_punch = move_toward(_punch, 0.0, _punch_decay * delta)
	var feel: Dictionary = FEEL_PRESETS[feel_mode]
	var high_speed_breathe := values.fov_breathe * smoothstep(0.35, 1.0, fraction)
	_sight_fov = lerpf(_sight_fov, lerpf(values.fov_rest, values.fov_fast + high_speed_breathe, fraction), ease)
	var fast_fov := values.fov_fast + (float(feel["fov_fast_add"]) + high_speed_breathe) * _comfort_scale()
	_base_fov = lerpf(_base_fov, lerpf(values.fov_rest, fast_fov, fraction), ease)

	var accel := (velocity - _previous_velocity) / maxf(delta, 0.0001)
	_previous_velocity = velocity
	var forward_accel := accel.dot(-yaw_basis().z)
	var surge_target := clampf(forward_accel * values.surge_gain, -1.2, 3.0) * rolling * _comfort_scale()
	_surge_fov = lerpf(_surge_fov, surge_target, 1.0 - exp(-values.surge_rate * delta))
	var roll_cap := float(feel["roll_cap"])
	var bank := -accel.dot(right) * float(feel["roll_gain"]) - carve * roll_cap * 0.88
	var bank_rate: float = values.roll_rate
	# Ignore shallow ripples and lean strongly into carves and canyon banks.
	var bank_weight := rolling * _comfort_scale()
	if target.state.grounded:
		var slope: float = target.state.contact_normal.dot(right)
		bank -= signf(slope) * pow(absf(slope), 0.62) * roll_cap * 0.99 * bank_weight
	else:
		bank_rate = lerpf(bank_rate, values.air_roll_rate, bank_weight)
	_roll = lerpf(_roll, clampf(bank, -roll_cap, roll_cap), 1.0 - exp(-bank_rate * delta))
	_bank_kick = lerpf(_bank_kick, 0.0, 1.0 - exp(-float(feel["bank_return"]) * delta))

	_shake = maxf(_shake, clampf(target.state.impact / 30.0, 0.0, 1.2) * _comfort_scale())
	_shake = minf(maxf(0.0, _shake - delta * maxf(_shake_decay, 2.4)), shake_cap)
	var kick_spring := float(feel["kick_spring"])
	if kick_spring > 0.0:
		var kick_damp := float(feel["kick_damp"])
		var m := SpringStep.over(kick_spring, kick_damp, delta)
		var was := _kick
		_kick = was * m.x + _kick_vel * m.y
		_kick_vel = was * m.z + _kick_vel * m.w
		if _kick.length_squared() < 0.00001 and _kick_vel.length_squared() < 0.0001:
			_kick = Vector3.ZERO
			_kick_vel = Vector3.ZERO
	else:
		_kick = _kick.lerp(Vector3.ZERO, 1.0 - exp(-float(feel["kick_return"]) * delta))
	step_weapon_kick(delta)
	if _shake > 0.0 and _shake_t <= 0.0:
		_shake_from = Vector2(_shake_rng.randf(), _shake_rng.randf()) * TAU
	_shake_t = _shake_t + delta if _shake > 0.0 else 0.0
	var jitter := Vector3(_tremble(_shake_t, _shake_from.x), _tremble(_shake_t, _shake_from.y), 0.0) * _shake * 0.22
	cam.position = jitter + cam.get_parent().global_basis.inverse() * _kick + weapon_kick_offset()
	# Turned in a little, the lens has the crosshair in the middle of the picture for a target at shoot_meet_m.
	var turned_in := atan(values.shoot_side_m * _side_room * shoot / values.shoot_meet_m)
	cam.rotation = Vector3(pitch - arm.rotation.x + weapon_kick_angles().x, turned_in, clampf(_roll + _bank_kick + weapon_kick_angles().y, -roll_cap, roll_cap) + jitter.x * 0.1)
	if room() != null:
		cam.global_position = _inside(cam.global_position)
	else:
		_keep_above_floor()
	cam.sight.position = Vector3.ZERO
	if room() != null:
		cam.sight.global_position = _inside(cam.sight.global_position)
	if room() == null:
		_room_wide = lerpf(_room_wide, 0.0, ease)
	cam.fov = minf(_base_fov + _fov_add + _punch + _surge_fov, values.fov_cap) + view_add + _room_wide
	cam.sight.fov = minf(_sight_fov + _fov_add, values.fov_cap) + view_add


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


# A place between -1 and 1 that wanders smoothly: three swings that never meet again. It asks the clock and not the
# picture, so a shake covers the same way at 60 and at 120 pictures a second.
static func _tremble(t: float, from: float) -> float:
	return (sin(TAU * 11.0 * t + from) + 0.6 * sin(TAU * 17.0 * t + from * 2.3) + 0.3 * sin(TAU * 25.0 * t + from * 3.7)) / 1.9


static func _seeded_shake_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5CA1E
	return rng


# Final picture pass, after shake and any boss dolly. Only the presentation
# with foreground cutaways can pull back through an obstruction. Leave the
# spring arms (including the shot origin) and both aim bases alone.
# `cut_rock` hears of a lens that stands in the rock of a wall, how deep, and where the ball is.
func frame_pod(floor_at := Callable(), cut_rock := Callable(), previous := Vector3.INF) -> void:
	if target == null or cam == null or not cam.current:
		forget_lens()
		return
	var ball: Vector3 = target.shown_position()
	# Under a roof the ground answers with the roof's top. That is no ground for a lens still below it either.
	var ground := floor_at
	if ground.is_valid() and (_occ.lens_roofed or float(ground.call(ball.x, ball.z)) > ball.y):
		floor_at = Callable()
	_occ.walled = _occ.lens_low()
	var way := _frame_ball(ball, floor_at, previous)
	_ease_room(ball, floor_at)
	if way != LensWay.ROOM:
		# The step out of a room is the room's own to walk off.
		if _occ.way != LensWay.ROOM and _room_seam == Vector3.ZERO and not _occ.room_lags:
			_occ.lens_lags = _occ.lens_lags or way != _occ.way
			_follow_lens(ball, floor_at, way)
		if not _occ.in_rock():
			cam.global_position = _over_ground(cam.global_position, ball, floor_at) if floor_at.is_valid() else _over_slab(cam.global_position, ball)
		var over := _over(cam.global_position, floor_at)
		var sees := not (_occ.in_rock() and over >= CAM_FLOOR_CLEARANCE - 0.01) or _sees(cam.global_position, ball)
		_occ.update_rock(over, sees)
		_open_downward(ball)
	else:
		_occ.clear_rock()
		_opened = 0.0
	_occ.way = way
	_tilt = asin(clampf(-cam.global_basis.z.y, -1.0, 1.0))
	_passes = move_toward(_passes, _pass_share(ball, floor_at), PASS_RATE * _picture_step())
	# The picture's corners go behind the face before the lens does, so the cut hears of it a little earlier.
	_rib_rests = RIB_LINGERS_S if _rib_before(ball, floor_at) else _rib_rests - _picture_step()
	_rib = move_toward(_rib, 1.0 if _rib_rests > 0.0 else 0.0, RIB_RATE * _picture_step())
	var open := _rib > 0.0 or _passes > 0.0
	var deep := -_over(cam.global_position, floor_at)
	_occ.step_wall(_picture_step(), deep)
	var behind := (_occ.in_rock() if _occ.in_wall else _occ.is_drop()) or _stone > 0.0 and deep > -PROBE_RADIUS
	_stone = move_toward(_stone, 1.0 if behind else 0.0, _picture_step() / STONE_S)
	if (_occ.rock_active() or open) and cut_rock.is_valid():
		# Behind an open rib or open ground is nothing. The cut has to be whole in the first picture of it.
		cut_rock.call(cam.global_position, ball, maxf(deep, 0.0 if open else -INF))
	_occ.lens_roofed = ground.is_valid() and _under_roof(cam.global_position, ball, ground)
	_room_eye = cam.global_basis.inverse() * (cam.global_position - ball)
	_land_eye = yaw_basis().inverse() * (cam.global_position - ball)


# A lens on its way through the ground would have it right across the picture. Presentation takes that ground away
# before the lens gets there: 0 none of it, 1 all of it.
func passes_ground() -> float:
	return _passes


# Whether the lens is meant to stand in the ground of a bank or behind the edge of a drop, and not over it.
func wants_bank() -> bool:
	return _occ.is_drop()


# Ground is not drawn from below, so a lens in a bank would see the sky and the far land through it. How far they are
# stone there: 0 not at all, 1 fully. It stays until the lens is out of the ground, so nothing blinks.
func stone_behind() -> float:
	return _stone


# Whether the lens stands so deep in the ground that this is a wall and no bank.
func stands_in_wall() -> bool:
	return _occ.in_wall


# At the end of a wall its last rib stands between the lens and the ball, and nothing the lens can do in time leads round
# it. That rock opens round the crosshair and the ball, down to the ball's foot: 0 it is whole, 1 it is open.
func passes_rib() -> float:
	return _rib


# Two spots a picture are enough, for a rock wide enough to matter covers them for longer.
func _rib_before(ball: Vector3, floor_at: Callable) -> bool:
	var eye := cam.global_position
	var axes := cam.global_basis
	var depth := -(axes.inverse() * (ball - eye)).z * RIB_SHARE
	if not floor_at.is_valid() or depth < 1.0:
		return false
	var half := tan(deg_to_rad(cam.fov) * 0.5) * depth
	var wide := half * cam.get_viewport().get_visible_rect().size.aspect()
	for i in 2:
		_rib_turn = (_rib_turn + 1) % RIB_SPOTS.size()
		var spot := RIB_SPOTS[_rib_turn]
		_rib_seen[_rib_turn] = _is_rock(eye, eye - axes.z * depth + axes.x * spot.x * wide + axes.y * spot.y * half, floor_at)
	return _rib_seen.count(true) >= RIB_MANY or _is_rock(eye, eye - axes.z * depth, floor_at)


# Whether a wall's rock is the first thing on a line. A lens in the rock looks out of it freely, as it is drawn.
func _is_rock(from: Vector3, to: Vector3, floor_at: Callable) -> bool:
	_floor_ray.from = from
	_floor_ray.to = to
	_floor_ray.hit_back_faces = false
	var hit := get_world_3d().direct_space_state.intersect_ray(_floor_ray)
	_floor_ray.hit_back_faces = true
	return not hit.is_empty() and (hit.normal as Vector3).y < RIB_STEEP and _over(hit.position, floor_at) < 0.5


# The ground goes as it comes between the lens and the ball, on the way in and on the way out. On a plain bank it never
# does, and the ground stays.
func _pass_share(ball: Vector3, floor_at: Callable) -> float:
	if not floor_at.is_valid() or not (_occ.is_drop() or _occ.in_rock() or _passes > 0.0):
		return 0.0
	var eye := cam.global_position
	var least := INF
	for share: float in [0.2, 0.4, 0.6, 0.8]:
		least = minf(least, _over(ball.lerp(eye, share), floor_at))
	# A lens deep in the rock has nothing before it that is drawn.
	return (1.0 - smoothstep(PASS_FULL_M, PASS_FROM_M, least)) * smoothstep(-0.6, -0.2, _over(eye, floor_at))


# Whether the last picture's lens has the whole ball in the picture, with no ground before it but what is open.
func _ball_shown(ball: Vector3) -> bool:
	if not _land_eye.is_finite():
		return false
	var eye := ball + yaw_basis() * _land_eye
	return _whole_from(eye, ball) and (_passes > 0.5 or _sees(eye, ball))


# Whether the picture is high enough for the whole ball from there.
func _whole_from(eye: Vector3, ball: Vector3) -> bool:
	var local := cam.global_basis.inverse() * (ball - eye)
	return absf(local.y) + ROOM_BALL_R < -local.z * tan(deg_to_rad(cam.fov) * 0.5)


# Whether nothing solid stands between the lens and the ball, its sides and its top. Where it does, the drawn rock opens there.
func sees_ball() -> bool:
	if target == null:
		return false
	@warning_ignore("unsafe_method_access")
	var ball: Vector3 = target.shown_position()
	var aside := cam.global_basis.x * ROOM_BALL_R * 1.1
	for at: Vector3 in [ball, ball + aside, ball - aside, ball + cam.global_basis.y * ROOM_BALL_R * 1.1]:
		if not _sees(cam.global_position, at):
			return false
	return true


func _sees(at: Vector3, ball: Vector3) -> bool:
	_floor_ray.from = ball
	_floor_ray.to = at
	return get_world_3d().direct_space_state.intersect_ray(_floor_ray).is_empty()


# Lower than the ground's answer and yet in plain sight of the ball: a roof, not a lens in the ground.
func _under_roof(at: Vector3, ball: Vector3, ground: Callable) -> bool:
	if at.y >= float(ground.call(at.x, at.z)):
		return false
	# One line alone can slip through the seam between two pieces of ground.
	var aside := cam.global_basis.x * SEAM_M
	return _sees(at, ball) and _sees(at + aside, ball + aside)


# A room and the open air hold the lens in different places. The step between them is walked off
# after the change, in the lens's own directions, so the player looks round freely meanwhile.
func _ease_room(ball: Vector3, floor_at: Callable) -> void:
	var view := cam.global_basis
	var held := room() != null
	var at := cam.global_position
	var delta := _picture_step()
	if held != _occ.room_had and _room_eye.is_finite():
		_room_settle = ROOM_SETTLE_S
	_occ.room_had = held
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
	_walk_through_mouth(ball)


# The wall of a room can hold the lens metres from where it was as the ball goes in or out. Over such a jump the lens goes
# at a pace instead, as long as a ball it could see at the end stays in sight. A ball that came out hidden waits a picture
# or two for the lens at its fastest.
func _walk_through_mouth(ball: Vector3) -> void:
	var walks := _occ.room_lags
	_occ.room_lags = false
	if not walks:
		_occ.room_blinds = 0
	if not _room_eye.is_finite() or (_room_seam == Vector3.ZERO and not walks):
		return
	var view := cam.global_basis
	var goal := view.inverse() * (cam.global_position - ball)
	if not walks and _room_eye.distance_to(goal) < ROOM_JUMP_M:
		return
	var in_sight := _sees(cam.global_position, ball)
	for haste: float in ROOM_HASTE:
		var next := _room_eye.move_toward(goal, ROOM_PACE * haste * _picture_step())
		if next == goal:
			return
		var at := ball + view * next
		if not in_sight or _sees(at, ball):
			_occ.room_lags = true
			cam.global_position = at
			return
	_occ.room_blinds += 1
	var fastest: float = ROOM_PACE * ROOM_HASTE[-1] * _picture_step()
	if room() == null and _occ.room_blinds <= ROOM_BLINDS and _room_eye.distance_to(goal) < fastest * ROOM_BLINDS + ROOM_JUMP_M and not _sees(ball + view * _room_eye, ball):
		_occ.room_lags = true
		cam.global_position = ball + view * _room_eye.move_toward(goal, fastest)


# Outside a room the lens goes to its new place at FOLLOW_PACE at most, so nothing the ground or a wall does
# can make the picture step. Over the ground the place turns with the player's yaw alone, otherwise with the view.
# In the open only a step no kick or shake explains is held back, as when the arm meets the floor between two ticks.
func _follow_lens(ball: Vector3, floor_at: Callable, way: LensWay) -> void:
	var along := _look_pace() * _land_eye.length() if (_occ.in_rock() or _occ.is_drop()) and _land_eye.is_finite() else 0.0
	# In the rock the ball is seen through it. There nothing pushes the lens, and it comes out by itself. It turns
	# with the player's yaw alone, or a look up would swing it under the ground before the wall.
	if _occ.in_rock() and _land_eye.is_finite():
		cam.global_position = (ball + yaw_basis() * _land_eye).move_toward(cam.global_position, (FOLLOW_PACE + along) * _picture_step())
		return
	var frame := yaw_basis() if way == LensWay.LAND else cam.global_basis
	var last := _land_eye if way == LensWay.LAND else _room_eye
	# In an arena a ramp's top is part of the way too, or the lens would be on it in one picture.
	var at := cam.global_position if floor_at.is_valid() else _over_ground(cam.global_position, ball, floor_at)
	var goal := frame.inverse() * (at - ball)
	# Slower than in the rock: here the place turns with the view, and a view of 45 degrees a second adds up to 6 m/s.
	var pace := (DROP_PACE if _occ.is_drop() else FOLLOW_PACE) + along
	var most := pace * _picture_step()
	if way == LensWay.FREE and not _occ.lens_lags:
		most = maxf(most, STEP_PACE * _picture_step() + _shake * SHAKE_M + _kick.length())
	_occ.lens_lags = last.is_finite() and last.distance_to(goal) > most
	# A place in the ground is left the same way whether the lens lags or not, or it would hop between the two.
	if not _occ.lens_lags and (way != LensWay.LAND or at.y >= _ground_under(at, ball, floor_at) + CAM_FLOOR_CLEARANCE):
		cam.global_position = at
		return
	# A wall the ball rolls towards pushes the lens before it. The lens goes on to its place with the pace that leaves.
	var stay := ball + frame * (last if last.is_finite() else goal)
	var walled := _occ.walled
	# With a place before a sheer wall that wall pushes too, or the ball would take the lens along into the rock.
	_occ.walled = walled and not (way == LensWay.SIDE and _occ.sheer)
	var pushed := _out_of_ground(stay, ball, floor_at)
	if walled and not _occ.walled and not _whole_from(pushed, ball):
		_occ.walled = true
		pushed = _out_of_ground(stay, ball, floor_at)
	var spent := (pushed - stay) / _picture_step()
	var on := spent.dot(pushed.direction_to(at))
	var left := clampf(sqrt(maxf(on * on + PUSH_PACE * PUSH_PACE - spent.length_squared(), 0.0)) - on, 0.0, pace)
	var next := _out_of_ground(pushed.move_toward(at, left * _picture_step()), ball, floor_at)
	# In the rock of a wall the ball is seen through it, and nothing stands in the way.
	cam.global_position = next if _over(next, floor_at) < 0.0 or _over(at, floor_at) < 0.0 else _slide(next, at, ball, floor_at)
	if not floor_at.is_valid():
		cam.global_position = _no_farther(stay, cam.global_position)
	else:
		cam.global_position = _through_rib(stay, cam.global_position, ball, floor_at)


# In an arena the next place that sees the ball can lie metres off, past a ramp or a beam. The lens goes there and
# never jumps.
func _no_farther(stay: Vector3, to: Vector3) -> Vector3:
	return stay.move_toward(to, PUSH_PACE * _picture_step())


# In a park a rib of a wall can part the lens from the next place that sees the ball. The rib is open meanwhile, and the
# lens goes through its rock as it does through a wall's. Ground that is no wall still holds it up.
func _through_rib(stay: Vector3, to: Vector3, ball: Vector3, floor_at: Callable) -> Vector3:
	var at := stay.move_toward(to, maxf(RIB_PACE, target.state.velocity.length()) * _picture_step())
	if at == to:
		return to
	at.y = maxf(at.y, _ground_along(ball, at, floor_at)[LAND_STEPS - 1] + CAM_FLOOR_CLEARANCE)
	_occ.mark_in_rock(_over(at, floor_at) < 0.0)
	return at


# How much faster than DROP_TURN the view turned up or down since the last picture.
func _look_pace() -> float:
	var tilt := asin(clampf(-cam.global_basis.z.y, -1.0, 1.0))
	return maxf(absf(tilt - _tilt) / _picture_step() - DROP_TURN, 0.0)


func _over(at: Vector3, floor_at: Callable) -> float:
	return at.y - float(floor_at.call(at.x, at.z)) if floor_at.is_valid() else INF


# The nearest place over the ground: straight up from level ground and straight out of a wall.
func _out_of_ground(at: Vector3, ball: Vector3, floor_at: Callable) -> Vector3:
	if not floor_at.is_valid() or float(floor_at.call(ball.x, ball.z)) > ball.y:
		return at
	for i in PUSH_TRIES:
		var under := _ground_under(at, ball, floor_at) + CAM_FLOOR_CLEARANCE - at.y
		if under <= 0.001:
			break
		var ground := float(floor_at.call(at.x, at.z))
		var falls := Vector2(ground - float(floor_at.call(at.x + PUSH_FEEL_M, at.z)), ground - float(floor_at.call(at.x, at.z + PUSH_FEEL_M)))
		var out := Vector3(falls.x / PUSH_FEEL_M, 1.0, falls.y / PUSH_FEEL_M)
		at += out * (under / out.length_squared())
	# Never into the ball.
	var from := at - ball
	var flat := Vector2(from.x, from.z).length()
	return at if from.length() >= LAND_CLOSE_M else Vector3(at.x, ball.y + sqrt(maxf(LAND_CLOSE_M * LAND_CLOSE_M - flat * flat, 0.0)), at.z)


# The first place on the way from `from` to `to` that the ball sees and that needs no more lift than one step of the
# lens. A ball that rolls towards a wall carries the lens into it, and a lift would throw the lens up the wall.
func _slide(from: Vector3, to: Vector3, ball: Vector3, floor_at: Callable) -> Vector3:
	var most := FOLLOW_PACE * _picture_step()
	var first := _over_ground(from, ball, floor_at)
	if _free_place(first, from, ball, most):
		return first
	var taken := 0.0
	var free := 1.0
	for i in SLIDE_STEPS:
		var middle := (taken + free) * 0.5
		var raw := from.lerp(to, middle)
		if _free_place(_over_ground(raw, ball, floor_at), raw, ball, most):
			free = middle
		else:
			taken = middle
	return _over_ground(from.lerp(to, free), ball, floor_at)


func _free_place(at: Vector3, raw: Vector3, ball: Vector3, most: float) -> bool:
	_floor_ray.from = ball
	_floor_ray.to = at
	return at.y - raw.y <= most and get_world_3d().direct_space_state.intersect_ray(_floor_ray).is_empty()


# `at`, lifted over the ground and any built floor there.
func _over_ground(at: Vector3, ball: Vector3, floor_at: Callable) -> Vector3:
	var low := _slab(at, ball, floor_at)
	if floor_at.is_valid() and float(floor_at.call(ball.x, ball.z)) < ball.y:
		low = maxf(low, _ground_under(at, ball, floor_at))
	return Vector3(at.x, maxf(at.y, low + CAM_FLOOR_CLEARANCE), at.z)


# `at`, lifted over the built floor the ball is on or above. What stands higher is a ramp, and the lens glides up it.
func _over_slab(at: Vector3, ball: Vector3) -> Vector3:
	return Vector3(at.x, maxf(at.y, minf(_slab(at, ball), ball.y - ROOM_BALL_R) + CAM_FLOOR_CLEARANCE), at.z)


# Opens the picture as far as the ball's lower edge asks for. It starts early and opens slower than the
# view turns, so there is no angle at which it jumps. Neither way it goes faster than its pace. The aim
# is another camera and never widens with it.
func _open_downward(ball: Vector3) -> void:
	var widest := maxf(OPEN_FOV, cam.fov)
	var asked := rad_to_deg(2.0 * _low_edge(cam.global_position - ball))
	var plain := cam.fov
	var step := _picture_step()
	var wide := widest - OPEN_GAIN * (widest - asked)
	if _land_eye.is_finite():
		wide = clampf(wide, plain + _opened - CLOSE_PACE * step, plain + _opened + OPEN_PACE * step)
	cam.fov = clampf(wide, plain, widest)
	_opened = cam.fov - plain


# How far under the middle of the picture the ball's lower edge lies, for a lens at `from` the ball.
func _low_edge(from: Vector3) -> float:
	var seen := cam.global_basis.inverse() * -from
	return atan2(-seen.y, -seen.z) + asin(minf(ROOM_BALL_R / maxf(from.length(), 0.01), 1.0))


# The top of a built floor under `at`, -INF where there is none. One higher than the ball is a roof or a wall.
func _slab(at: Vector3, ball: Vector3, floor_at := Callable()) -> float:
	_floor_ray.from = Vector3(at.x, maxf(at.y, ball.y) + 1.3, at.z)
	_floor_ray.to = Vector3(at.x, at.y - CAM_FLOOR_CLEARANCE, at.z)
	var hit := get_world_3d().direct_space_state.intersect_ray(_floor_ray)
	if hit.is_empty() or (hit.normal as Vector3).y < CAM_FLOOR_NORMAL_MIN or (hit.position as Vector3).y > ball.y + 0.5:
		return -INF
	# The hump the lens may stand in is no floor either, though a ball that comes off it is higher.
	if _occ.is_drop() and _occ.is_humped() and _over(hit.position, floor_at) < SLAB_OVER_M:
		return -INF
	return (hit.position as Vector3).y


# How high the ground lets a lens stand, as metres over the ball, at LAND_STEPS even steps from the ball to
# `desired` and as flat as the lens can be there. Empty where no ground is known or the ball is under it.
func _land(ball: Vector3, desired: Vector3, floor_at: Callable) -> PackedFloat64Array:
	var land := PackedFloat64Array()
	var slab := _slab(desired, ball, floor_at)
	var known := floor_at.is_valid()
	var last := float(floor_at.call(ball.x, ball.z)) if known else -INF
	if last > ball.y or not known and slab == -INF:
		return land
	var gap := maxf(Vector2(desired.x - ball.x, desired.z - ball.z).length() / LAND_STEPS, 0.01)
	var grounds := _ground_along(ball, desired, floor_at) if known else PackedFloat64Array()
	for i in range(1, LAND_STEPS + 1):
		var ground := grounds[i - 1] if known else slab
		var steep := minf(absf(ground - last) / gap, 1.5) if known else 0.0
		last = ground
		ground += CAM_FLOOR_CLEARANCE * sqrt(1.0 + steep * steep)
		# A built floor reaches all the way to the ball unless it stands up like a step.
		if i == LAND_STEPS or slab < ball.y - 0.5:
			ground = maxf(ground, slab + CAM_FLOOR_CLEARANCE)
		if _occ.is_ramp():
			ground = maxf(ground, _ramp_over(ball.lerp(desired, float(i) / LAND_STEPS), floor_at))
		land.append(ground - ball.y)
	return land


# The ground from the ball to `at` without its walls. Nobody can look over a wall: a lens before one keeps its
# distance and stands in the rock, which the game does not draw from behind. Only ground that climbs less counts.
func _ground_along(ball: Vector3, at: Vector3, floor_at: Callable) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var way := Vector3(at.x - ball.x, 0.0, at.z - ball.z) / LAND_STEPS
	var gap := maxf(way.length(), 0.01)
	var last := float(floor_at.call(ball.x, ball.z))
	var wall := 0.0
	var foot := 0.0
	for i in range(1, LAND_STEPS + 1):
		var x := ball.x + way.x * i
		var z := ball.z + way.z * i
		var ground := float(floor_at.call(x, z))
		var rise := ground - last
		if rise <= 0.0:
			wall = maxf(wall + rise, 0.0)
			foot = 0.0
		else:
			# On and behind a wall nothing counts any more, nor does the bit of its foot before it.
			var steep := rise / gap
			var share := smoothstep(0.5, 2.0, wall)
			if share < 1.0 and steep > 0.1 and steep < WALL_FULL:
				# Behind a rise that drops off here is no wall.
				var climb := _climb(x, z, floor_at)
				if climb.x * way.x + climb.y * way.z > 0.0:
					steep = maxf(steep, climb.length() * smoothstep(0.1, 0.3, steep))
			share = maxf(share, smoothstep(WALL_FROM, WALL_FULL, steep))
			if i > 1:
				out[i - 2] -= foot * share
			wall += (rise + foot) * share
			foot = rise * (1.0 - share)
		last = ground
		out.append(ground - wall)
		_occ.walled = _occ.walled or wall > 0.01
	if _occ.is_drop():
		var level := float(floor_at.call(ball.x, ball.z))
		for i in LAND_STEPS:
			out[i] = minf(out[i], level)
		_occ.walled = true
	return out


# THE PLAYER NEVER SEES BLACK, NEVER SEES GREY GROUND ACROSS THE PICTURE, AND NEVER LOSES THE BALL.
# A bank or the edge of a drop behind the ball leaves a view that looks up no such place over the ground. There that
# ground counts as a wall and the lens stands in it, for the game does not draw ground from below. It does so fully or
# not at all: a lens halfway would have the ground before the ball. Level ground, gentle banks and views down stay as
# they are.
func _short_drop(ball: Vector3, desired: Vector3, floor_at: Callable) -> bool:
	var look := -cam.global_basis.z.y
	var held := _occ.is_humped()
	_occ.set_humped(false)
	var low := _occ.drop_low
	_occ.drop_low = -1.0
	if not floor_at.is_valid() or look < BANK_LOOK:
		return false
	var foot := float(floor_at.call(ball.x, ball.z))
	# At speed the lens stands to one side of the view.
	var turn := yaw_basis()
	var back := turn.z * values.rest_arm + turn.x * turn.x.dot(desired - ball)
	var way := Vector2(back.x, back.z).normalized()
	var high := float(floor_at.call(ball.x + way.x * values.rest_arm, ball.z + way.y * values.rest_arm)) - foot
	# The more the player looks up, the lower the lens stands and the less ground holds it.
	var up := smoothstep(HUMP_LOOK.x, HUMP_LOOK.y, look)
	var top := high
	if up > 0.0:
		for i in range(1, 4):
			top = maxf(top, float(floor_at.call(ball.x + way.x * values.rest_arm * 0.25 * i, ball.z + way.y * values.rest_arm * 0.25 * i)) - foot)
	var humped := top > high + HUMP_OVER_M and look < (HUMP_MOST.y if held else HUMP_MOST.x)
	_occ.set_humped(humped)
	var drop := _occ.is_drop()
	if not humped or foot + high <= desired.y - (DROP_KEEPS_M if drop else 0.0):
		top = high
	var climbs := smoothstep(lerpf(DROP_LOW_M, HUMP_LOW_M, up), lerpf(DROP_FULL_M, HUMP_FULL_M, up), lerpf(high, top, up))
	# Where the lens would come out over the ground again it does not go in, or what lies before the ball stayed open.
	var flies := maxf(ball.y - foot - FLIES_M, 0.0) if humped else 0.0
	if climbs <= 0.0 or high - flies < DROP_LENS_M - values.rest_arm * look - (DROP_KEEPS_M if drop else 0.0):
		return false
	var last := foot
	var most := 0.0
	var gap := values.rest_arm * 0.25
	for i in range(1, 5):
		var here := float(floor_at.call(ball.x + way.x * gap * i, ball.z + way.y * gap * i))
		most = maxf(most, (here - last) / gap)
		last = here
	# A bank is as steep as it is, whichever way the player looks along it.
	var mid := Vector2(ball.x, ball.z) + way * gap * 2.0
	var side := way.orthogonal() * gap
	var across := (float(floor_at.call(mid.x + side.x, mid.y + side.y)) - float(floor_at.call(mid.x - side.x, mid.y - side.y))) / (2.0 * gap)
	most = sqrt(most * most + across * across)
	# The steeper the bank, the earlier the ball would be lost.
	var begins := lerpf(DROP_LOOK, BANK_LOOK + BANK_LOOK_KEEPS, smoothstep(0.55, 0.95, most))
	var keeps := BANK_LOOK_KEEPS if drop else 0.0
	if look <= begins - keeps or most <= (BANK_OUT if drop else BANK_IN) or climbs * (1.0 - smoothstep(WALL_FROM, WALL_FULL, most)) <= (DROP_SHAPE.y if drop else DROP_SHAPE.x):
		return false
	# On ground a ball rides, a level or low view stays over the ground as long as the ball is in the picture from there.
	if look > DROP_LOOK - keeps:
		return true
	if _fits_over(ball, desired, floor_at):
		return false
	_occ.drop_low = low + _picture_step() if low >= 0.0 else 0.0
	return drop or _occ.drop_low >= DROP_SURE_S or _look_pace() > 0.0


# Whether a lens over the bank has the ball in the picture, opened as far as it goes. A wall is no ground to stay over.
func _fits_over(ball: Vector3, desired: Vector3, floor_at: Callable) -> bool:
	var held := _occ.is_drop()
	var saved := _occ.begin_over_probe()
	var land := _land(ball, desired, floor_at)
	# A view that swings fast needs the lens on its way before the ball leaves the picture.
	var swings := _look_pace() > 0.0
	var fits := not (land.is_empty() or _occ.walled and swings)
	if fits:
		var from := _give_way(desired - ball, land)
		var under := _low_edge(from) - deg_to_rad(maxf(OPEN_FOV, cam.fov)) * 0.5
		fits = under <= 2.0 * asin(minf(ROOM_BALL_R / from.length(), 1.0)) * (DROP_OUT.y if held else DROP_SWINGS if swings else DROP_OUT.x)
	_occ.end_over_probe(saved)
	return fits


# How steep the ground climbs at a place, and which way.
func _climb(x: float, z: float, floor_at: Callable) -> Vector2:
	return Vector2(float(floor_at.call(x + WALL_FEEL_M, z)) - float(floor_at.call(x - WALL_FEEL_M, z)),
		float(floor_at.call(x, z + WALL_FEEL_M)) - float(floor_at.call(x, z - WALL_FEEL_M))) / (2.0 * WALL_FEEL_M)


# The ground a lens at `at` has to stay over. In an arena and under a roof none is known, and a built floor alone holds
# the lens up (_slab).
func _ground_under(at: Vector3, ball: Vector3, floor_at: Callable) -> float:
	if not floor_at.is_valid():
		return -INF
	var ground := float(floor_at.call(at.x, at.z))
	if _occ.is_ramp():
		ground = maxf(ground, _ramp_over(at, floor_at) - CAM_FLOOR_CLEARANCE)
	if not _occ.walled or ground + CAM_FLOOR_CLEARANCE <= at.y:
		return ground
	return _ground_along(ball, at, floor_at)[LAND_STEPS - 1]


# A built ramp is a hollow skin: a lens wholly inside touches nothing and has the ramp's underside right across the
# picture. Nothing opens it, so its top is ground to stay over, and never a wall or a bank to stand in.
func _ramp_near(ball: Vector3, desired: Vector3, floor_at: Callable) -> bool:
	if not floor_at.is_valid() or _ramp_over(ball, floor_at) > -INF:
		return false
	return _ramp_over(desired, floor_at) > -INF or _land_eye.is_finite() and _ramp_over(ball + yaw_basis() * _land_eye, floor_at) > -INF


# How high the lens has to be at `at` to stay out of a built ramp there, -INF where none is. Going up from inside one
# meets its skin from behind. A roof or a beam overhead shows its front.
func _ramp_over(at: Vector3, floor_at: Callable) -> float:
	# From over the natural ground, or a lens low in that would meet it first.
	var from := maxf(at.y - RAMP_FEEL_M, float(floor_at.call(at.x, at.z)) + RAMP_OVER_M)
	_floor_ray.from = Vector3(at.x, from, at.z)
	_floor_ray.to = Vector3(at.x, maxf(at.y, from) + RAMP_HIGH_M, at.z)
	var filled := _filled_over(at, from)
	if filled > -INF:
		return filled
	var space := get_world_3d().direct_space_state
	var top := space.intersect_ray(_floor_ray)
	if top.is_empty() or absf((top.normal as Vector3).y) < RAMP_LEVEL:
		return -INF
	_floor_ray.hit_back_faces = false
	var front := space.intersect_ray(_floor_ray)
	_floor_ray.hit_back_faces = true
	if not front.is_empty() and (front.position as Vector3).y < (top.position as Vector3).y + 0.01:
		return -INF
	return (top.position as Vector3).y + CAM_FLOOR_CLEARANCE / absf((top.normal as Vector3).y)


# The same for iron that is solid all through. No line from inside it meets its skin, so the iron tells its own height.
func _filled_over(at: Vector3, from: float) -> float:
	var best := -INF
	for iron: Node in get_tree().get_nodes_in_group(FILLED_RAMP):
		var top: float = iron.surface(at.x, at.z)
		if top < from or top > maxf(at.y, from) + RAMP_HIGH_M:
			continue
		# Past the iron's edge there is no slope to read.
		var falls := Vector2(top - iron.surface(at.x + PUSH_FEEL_M, at.z), top - iron.surface(at.x, at.z + PUSH_FEEL_M)) / PUSH_FEEL_M
		var steep := falls.length() if falls.is_finite() else 0.0
		best = maxf(best, top + CAM_FLOOR_CLEARANCE * sqrt(1.0 + steep * steep))
	return best


# The lens at its usual distance, raised until the ground neither buries it nor stands before the ball.
func _raised(offset: Vector3, land: PackedFloat64Array) -> Vector3:
	var rise := -INF
	for i in LAND_STEPS:
		rise = maxf(rise, land[i] / (i + 1.0))
	return Vector3(offset.x, maxf(offset.y, rise * LAND_STEPS), offset.z)


# The best place where the ball cannot stay whole. From the ball outward the lens may go as far as the
# ground leaves the sight free, farther the steeper it looks down. The good ways are mixed by how good
# they are, so the lens glides from one to the next as the ground rolls by.
func _give_way(offset: Vector3, land: PackedFloat64Array) -> Vector3:
	var raised := _raised(offset, land)
	var limit := deg_to_rad(maxf(OPEN_FOV, cam.fov)) * 0.5
	var miss := _low_edge(raised) - limit
	# A steep wall would send the raised lens up far away from the ball. That lens gives way sooner.
	var far := smoothstep(LAND_FAR, 1.7, raised.length() / maxf(offset.length(), 0.01))
	if miss <= 0.0 and far <= 0.0:
		return raised
	var out := Vector3(offset.x, 0.0, offset.z)
	var reach := maxf(out.length(), 0.01)
	# Where the ground climbs behind the ball, a nearer lens keeps more of the ball than a higher one. There the
	# share that is lost counts, on level ground the angle.
	var climbs := smoothstep(0.05, 0.25, atan2(raised.y, reach))
	var lost := clampf(miss / (2.0 * asin(minf(ROOM_BALL_R / raised.length(), 1.0))), 0.0, 1.0)
	out = out / reach if reach > 0.05 else yaw_basis().z
	var lowest := clampf(atan2(offset.y, reach), -0.1, LAND_STEEP)
	var places: Array[Vector2] = []
	var costs := PackedFloat64Array()
	var least := INF
	var longest := maxf(reach, LAND_NEAR_M)
	for k in LAND_WAYS:
		var rise := lerpf(lowest, LAND_STEEP, float(k) / (LAND_WAYS - 1))
		var free := _sight_reach(tan(rise), land, reach)
		var length := clampf(free / cos(rise), LAND_NEAR_M, longest)
		var lens := out * cos(rise) * length + Vector3.UP * sin(rise) * length
		var edge := _low_edge(lens)
		var ball_wide := asin(minf(ROOM_BALL_R / maxf(length, 0.01), 1.0))
		var over := maxf(0.0, edge - limit)
		var cost := over * lerpf(LAND_MISS_COST, 0.5, climbs)
		cost += clampf(over / (2.0 * ball_wide), 0.0, 1.0) * LAND_LOST_COST * climbs
		cost += maxf(0.0, 1.0 - free / cos(rise) / reach) * LAND_NEAR_COST + maxf(0.0, ball_wide * 2.0 - edge) * LAND_COVER_COST
		places.append(Vector2(rise, length))
		costs.append(cost)
		least = minf(least, cost)
	var mean := Vector2.ZERO
	var total := 0.0
	for k in LAND_WAYS:
		var weight := exp((least - costs[k]) / LAND_SOFT)
		mean += places[k] * weight
		total += weight
	mean /= total
	var rise := mean.x
	# The crosshair stays free: the arm stands up until the ball's top edge is under the middle of the picture.
	var short := LAND_AIM_FREE - _top_edge(out, rise, mean.y, land, reach)
	if climbs > 0.0 and short > 0.0:
		var stands := PI * 0.5
		var covers := rise
		var spare := _top_edge(out, stands, mean.y, land, reach) - LAND_AIM_FREE
		for i in SLIDE_STEPS:
			var middle := (covers + stands) * 0.5
			var edge := _top_edge(out, middle, mean.y, land, reach) - LAND_AIM_FREE
			if edge < 0.0:
				covers = middle
				short = -edge
			else:
				stands = middle
				spare = edge
		rise = lerpf(rise, lerpf(covers, stands, short / maxf(short + spare, 0.0001)), climbs)
	var length := maxf(minf(mean.y, _arm_free(rise, land, reach)), LAND_NEAR_M)
	var best := out * cos(rise) * length + Vector3.UP * sin(rise) * length
	return raised.lerp(best, maxf(maxf(smoothstep(0.0, LAND_GIVE, miss), far), smoothstep(0.0, 0.5, lost) * climbs))


# How far under the middle of the picture the ball's upper edge lies, for an arm that climbs at `rise`.
func _top_edge(out: Vector3, rise: float, longest: float, land: PackedFloat64Array, reach: float) -> float:
	var length := maxf(minf(longest, _arm_free(rise, land, reach)), LAND_NEAR_M)
	return _low_edge(out * cos(rise) * length + Vector3.UP * sin(rise) * length) - 2.0 * asin(minf(ROOM_BALL_R / length, 1.0))


# How long an arm that climbs at `rise` can be before it meets the ground.
func _arm_free(rise: float, land: PackedFloat64Array, reach: float) -> float:
	return _sight_reach(tan(minf(rise, 1.55)), land, reach) / maxf(cos(rise), 0.02)


# How far along the ground a sight line climbing by `climb` metres a metre stays free, `reach` at most.
func _sight_reach(climb: float, land: PackedFloat64Array, reach: float) -> float:
	var gap := reach / LAND_STEPS
	var before := minf(2.0 * land[0] - land[1], 0.0)
	for i in LAND_STEPS:
		var under := land[i] - climb * gap * (i + 1)
		if under > 0.0:
			return gap * (i + (0.0 if before >= 0.0 else before / (before - under)))
		before = under
	return reach


# Answers which rule placed the lens.
func _frame_ball(ball: Vector3, floor_at: Callable, previous: Vector3) -> LensWay:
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
		cam.global_position = _inside(_in_picture(ball, desired))
		return LensWay.ROOM
	if _room_slip != Vector3.ZERO:
		_room_slip *= exp(-ROOM_LET_GO * _picture_step())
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
	var is_ramp_now := _ramp_near(ball, desired, floor_at)
	if not is_ramp_now:
		_occ.leave_ramp()
	var drops := not is_ramp_now and _short_drop(ball, desired, floor_at)
	var flip := _occ.needs_ball_check(_picture_step(), is_ramp_now, drops) and not _ball_shown(ball)
	_occ.commit_relief(is_ramp_now, drops, flip)
	var land := _land(ball, desired, floor_at)
	var gives := Vector3.INF
	var lifted := false
	var covered := false
	var buried := floor_at.is_valid() and (_occ.is_ramp() or desired.y < float(floor_at.call(desired.x, desired.z)))
	if not land.is_empty():
		var raised := _raised(desired - ball, land)
		if _low_edge(raised) <= deg_to_rad(maxf(OPEN_FOV, cam.fov)) * 0.5 and raised.length() <= LAND_FAR * desired.distance_to(ball):
			lifted = raised.y > desired.y - ball.y + 0.001
			desired = ball + raised
			buried = _over(desired, floor_at) < 0.0
		else:
			gives = ball + _give_way(desired - ball, land)
			if _occ.is_ramp():
				cam.global_position = gives
				return LensWay.LAND
			# Beyond a hump the lens can hang in the free air and still not see the ball.
			covered = _occ.is_humped() and not buried and raised.y > desired.y - ball.y + COVERED_M and gives.distance_to(ball) > COVERED_NEAR * desired.distance_to(ball) and not _sees(desired, ball)
			buried = buried or not floor_at.is_valid()
	cam.global_position = desired
	var space := get_world_3d().direct_space_state
	_lens_query.motion = Vector3.ZERO
	_lens_query.transform = Transform3D(Basis.IDENTITY, desired)
	var clear := space.intersect_shape(_lens_query, 1).is_empty()
	if floor_at.is_valid() and (not clear or buried):
		var exit := _cliff_exit(ball, desired, half, floor_at, buried, previous)
		if exit.is_finite():
			cam.global_position = exit
			return LensWay.SIDE
	if buried:
		cam.global_position = gives if gives.is_finite() else desired
		return LensWay.LAND if lifted or gives.is_finite() else LensWay.FREE
	if covered and gives.is_finite():
		cam.global_position = gives
		return LensWay.LAND
	if clear:
		return LensWay.LAND if lifted else LensWay.FREE
	# Round a hull there is no place that keeps the ball: what it belongs to opens. Beyond it the ball would be a dot.
	if _hull_at(space) != null:
		return LensWay.LAND if lifted else LensWay.FREE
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
			_lens_query.transform.origin = probe
			if space.intersect_shape(_lens_query, 1).is_empty() \
					and not (floor_at.is_valid() and probe.y < maxf(float(floor_at.call(probe.x, probe.z)) + CAM_FLOOR_CLEARANCE, _ramp_over(probe, floor_at))):
				cam.global_position = probe
				return LensWay.SIDE
	# With no free probe, keep the framed picture. The compressed arm
	# can be inside the pod, so it cannot serve as the final fallback.
	if gives.is_finite():
		cam.global_position = gives
	return LensWay.LAND if gives.is_finite() else LensWay.FREE


# A channel's wall is a skin too: a lens wholly behind it touches nothing. Moves the eye only, never the aim.
func stay_in_channel() -> void:
	if channel.is_valid() and target != null and cam != null and cam.current:
		cam.global_position = channel.call(cam.global_position, target.shown_position(), -cam.global_basis.z)


# The hull the lens is in at the place it is asked about.
func _hull_at(space: PhysicsDirectSpaceState3D) -> Node3D:
	_lens_query.collision_mask = HULL_BIT
	var found := space.intersect_shape(_lens_query, 1)
	_lens_query.collision_mask = arm.collision_mask | HULL_BIT
	return found[0].collider if not found.is_empty() else null


# A height map is a skin. The spring sphere can be wholly behind it and
# report no overlap. Work in camera space so every point between a safe
# corner and the requested picture still fits the pod at the same bearing.
# INF where no such picture exists: then the lens gives way over the ground.
func _cliff_exit(ball: Vector3, desired: Vector3, half: float, floor_at: Callable, buried: bool, previous: Vector3) -> Vector3:
	_occ.sheer = false
	var space := get_world_3d().direct_space_state
	var axes := cam.global_basis
	var hull := _hull_at(space)
	# The sphere touches a grazing wall before the centre ray does.
	var hit := {} if buried else space.get_rest_info(_lens_query)
	if hit.is_empty():
		_floor_ray.from = ball
		_floor_ray.to = desired
		hit = space.intersect_ray(_floor_ray)
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var face: Vector3 = hit.get("point", hit.get("position", desired))
	if hull != null:
		normal = ((desired - hull.global_position) * Vector3(1, 0, 1)).normalized()
	elif not buried and face.y > float(floor_at.call(face.x, face.z)) + CAM_FLOOR_CLEARANCE:
		return Vector3.INF  # Leave non-terrain solids to the regular overlap probes.
	var lean := normal.dot(axes.x)
	var side := 1.0 if lean >= 0.0 else -1.0
	if hull != null:
		side = _hull_side if _hull_side != 0.0 and absf(lean) < HULL_SIDE else side
		_hull_side = side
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
	var first := near if oblique == 0.0 else edge
	var second := edge if oblique == 0.0 else near
	_occ.sheer = hull == null and normal.y < SHEER
	var places: Array[Vector3] = [first, second, opposite, near + across * 2.25, near - across * 2.25,
			ball + (high + across) * 4.6, ball + (high - across) * 4.6, ball + high * 4.6,
			ball + (back + across) * 4.5, ball + (back - across) * 4.5]
	var beside := 0
	if hull != null:
		# Round a hull the lens keeps its distance from the ball and gives way to the side, no farther than it has to.
		var at := axes.inverse() * (desired - ball)
		for way: float in [side, -side]:
			places.insert(beside, desired + axes.x * (0.85 * way * at.z * half - at.x))
			beside += 1
	for i in places.size():
		var point := places[i]
		if point.y - float(floor_at.call(point.x, point.z)) < CAM_FLOOR_CLEARANCE:
			continue
		_lens_query.transform.origin = point
		if not space.intersect_shape(_lens_query, 1).is_empty():
			continue
		# Leave only the lateral shift needed to clear the face. Neighbouring
		# triangles can have opposite normals even on a straight canyon.
		var start := point
		if i >= beside and point != near and oblique < 1.0:
			_lens_query.motion = near - point
			start = point.lerp(near, clampf(space.cast_motion(_lens_query)[0] - 0.01, 0.0, 1.0 - oblique))
			_lens_query.transform.origin = start
		_lens_query.motion = desired - start
		var fraction := space.cast_motion(_lens_query)[0]
		_lens_query.motion = Vector3.ZERO
		var stop := start.lerp(desired, fraction)
		if stop.y < float(floor_at.call(stop.x, stop.z)):
			return point
		# At a seam the nearest clear point can change abruptly. Ease
		# small jumps only if the intermediate picture is also legal.
		var travel := previous.distance_to(stop - ball)
		var step := 14.0 * _picture_step()
		if travel > step and travel < 2.0:
			var eased := previous.move_toward(stop - ball, step)
			var view := axes.inverse() * eased
			var extent := view.z * half
			if extent >= 4.5 and extent <= 24.0 and absf(view.x) <= extent * 0.85 and absf(view.y) <= extent * 0.45:
				_lens_query.transform.origin = ball + eased
				if space.intersect_shape(_lens_query, 1).is_empty() and ball.y + eased.y > float(floor_at.call(ball.x + eased.x, ball.z + eased.z)):
					return ball + eased
		return stop
	return Vector3.INF
