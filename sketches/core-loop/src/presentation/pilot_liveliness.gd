class_name PilotLiveliness
extends SkeletonModifier3D


const SPECIES_PROFILES := preload("res://src/presentation/pilot_motion.gd").SEATS
const PilotAntics := preload("res://src/presentation/pilot_antics.gd")
const PilotGearKit := preload("res://src/presentation/pilot_gear_kit.gd")
const PilotGestures := preload("res://src/presentation/pilot_gestures.gd")
const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
const PilotVault := preload("res://src/presentation/pilot_vault.gd")
const Mecha := preload("res://src/presentation/mecha_motion.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const WeaponRecoil := preload("res://src/presentation/weapon_recoil.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")

const NODE_NAME := "PilotLiveliness"

const DEFAULT_PROFILE := {"breath_hz": 0.40, "ear_gain": 1.0, "crest_gain": 0.8, "goggles_gain": 0.8, "tail_gain": 0.9, "head_snap": 1.0}

const MAX_LOOK_YAW_RAD := deg_to_rad(20.0)
const MAX_LOOK_PITCH_RAD := deg_to_rad(12.0)
const MAX_BANK_RAD := deg_to_rad(20.0)
const MAX_LEAN_RAD := deg_to_rad(16.0)
const MAX_RECOIL_RAD := deg_to_rad(18.0)
const GFORCE_MULT := 1.22
const STEP_SMOOTH := 0.0
const STEP_30 := 30.0
# Pilots move smoothly, ears and tails too. The machines keep their steps.
const STEP_HZ := STEP_SMOOTH
# How far the levers slide towards the pilot for each radian that a shot pushes the hands.
const YOKE_GIVE_M := 0.35
const FIXED_SUBSTEP := 1.0 / 360.0
const DOME_CLEARANCE_RADIUS_M := 0.94
const VERLET_CHAINS := {
	"tail.01": {"stiffness": 58.0, "damping": 7.5, "drive": 1.05, "max_rad": 0.42, "tip_m": 0.24, "child": "tail.02"},
	"tail.02": {"stiffness": 46.0, "damping": 6.4, "drive": 1.35, "max_rad": 0.52, "tip_m": 0.18, "parent_chain": "tail.01"},
	"ear.L": {"stiffness": 76.0, "damping": 8.4, "drive": 0.92, "max_rad": 0.36, "tip_m": 0.18},
	"ear.R": {"stiffness": 76.0, "damping": 8.4, "drive": 0.92, "max_rad": 0.36, "tip_m": 0.18},
	"crest": {"stiffness": 82.0, "damping": 8.8, "drive": 0.90, "max_rad": 0.34, "tip_m": 0.18},
	"curl.L": {"stiffness": 64.0, "damping": 7.2, "drive": 1.12, "max_rad": 0.38, "tip_m": 0.18},
	"curl.R": {"stiffness": 64.0, "damping": 7.2, "drive": 1.12, "max_rad": 0.38, "tip_m": 0.18},
	"goggles": {"stiffness": 135.0, "damping": 13.5, "drive": 0.45, "max_rad": 0.08, "tip_m": 0.09},
}

# How much of its parent's turn a loose part leaves behind before its spring brings it after.
const HANGS_BACK := {"tail.01": 0.55, "tail.02": 0.50, "ear.L": 0.60, "ear.R": 0.60, "crest": 0.45}
# A turn reaches the loose parts over this time, so that no frame rate gives them a harder tug.
const TUG_S := 0.012
# A new clip may move the head far in one picture. That is a cut, not a whip.
const MAX_TUG_RAD := 0.30
# A reaction moves ears and tail itself. The springs go on beneath it at this share.
const IN_REACTION := 0.75

# How far an arm follows the yoke, and a hand that throws a lever: that one gets there wherever the clip has left it.
const FOLLOWS := Vector2(0.628318, 0.733038)
const REACHES := Vector2(1.0472, 1.0472)
# So long before the throw the hand sets out from where the clip has it.
const SETS_OUT_S := 0.12
var gforce_mult := GFORCE_MULT
var pilot_class := "pylon_engineer"
var liveliness_weight := 1.0
var glance_blend := 0.0
var reduced_motion_override := -1
var step_hz := STEP_HZ
var secondary_mode := "verlet"

var _phase := 0.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _bank := 0.0
var _bank_vel := 0.0
# How much further the upper body bows forward than speed alone makes it, in radians.
var bow := 0.0
var _lean := 0.0
var _lean_vel := 0.0
var _bounce := 0.0
var _bounce_vel := 0.0
var _recoil := 0.0
var _recoil_vel := 0.0
var _shot := WeaponRecoil.new()
var _secondary_lag := 0.0
var _secondary_vel := 0.0
var _throttle := 0.0
var _pedal_phase := 0.0
var _substep_accum := 0.0
var _substep_count := 0
var _step_clock := 0.0
var _step_bucket := -1
var _held_verlet := {}
var _has_held := false

var _verlet_pos := {}
var _verlet_prev := {}
var _tug: Dictionary[String, Vector2] = {}
var _parent_was: Dictionary[String, Quaternion] = {}
var _last_dome_radius_m := 0.0
var _spring_sim: Node = null

var _has_prev_xf := false
var _prev_origin := Vector3.ZERO
var _prev_forward := Vector3.FORWARD
var _prev_vel := Vector3.ZERO

var _animator: AnimationPlayer
var _vault: PilotVault
var _cable_side := 0.0
var _handles: Dictionary[StringName, Dictionary] = {}
var _controls := {}
var _control_rest := {}


static func attach(pilot: Node, class_id := "") -> SkeletonModifier3D:
	if pilot == null:
		return null
	var found := pilot.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return null
	var skel := found[0] as Skeleton3D
	var existing := skel.get_node_or_null(NODE_NAME) as SkeletonModifier3D
	if existing != null:
		if class_id != "":
			existing.set("pilot_class", class_id)
		return existing
	var rig: SkeletonModifier3D = (load("res://src/presentation/pilot_liveliness.gd") as GDScript).new()
	rig.name = NODE_NAME
	rig._animator = pilot.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if class_id != "":
		rig.set("pilot_class", class_id)
	skel.add_child(rig)
	skel.move_child(rig, 0)
	rig.set_process(false)
	return rig


func is_reduced_motion() -> bool:
	if reduced_motion_override == 1:
		return true
	if reduced_motion_override == 0:
		return false
	return PilotAntics.reduced_motion or MotionPrefs.reduced_motion


func effective_step_hz(rate := step_hz) -> float:
	if is_reduced_motion() or rate <= 0.0:
		return 0.0
	return rate


func profile() -> Dictionary:
	return SPECIES_PROFILES.get(pilot_class, DEFAULT_PROFILE)


func bind_travel(player, events, face) -> void:
	if _vault != null or not SPECIES_PROFILES.has(pilot_class):
		return
	var state = player.get("state")
	if state == null:
		return
	_vault = PilotVault.new(self, state, events, face, Callable(player, &"drive_heading"), profile())
	SignalLifetime.listen(self, events.harpoon_bit, _take_strain.bind(Callable(player, &"shown_position")))
	set_process(true)


func _take_strain(_enemy: Node3D, at: Vector3, position_of: Callable) -> void:
	var skel := get_skeleton()
	if skel == null or not position_of.is_valid():
		return
	var line: Vector3 = at - position_of.call()
	_cable_side = clampf(1.5 * line.normalized().dot(skel.global_basis.x.normalized()), -1.0, 1.0)


# Keep the launch and contact poses at render cadence even when horde
# updates stagger the cockpit controls over several frames.
func _process(delta: float) -> void:
	if _vault == null:
		return
	if is_reduced_motion():
		_vault.reset()
	else:
		_vault.step(delta, driving_weight() > 0.99)


func bind_cockpit_controls(controls: Dictionary) -> void:
	_controls.clear()
	_control_rest.clear()
	for key in controls:
		var node = controls[key]
		if node is Node3D and is_instance_valid(node):
			_controls[String(key)] = node
			_control_rest[String(key)] = (node as Node3D).transform


func cockpit_control(key: String) -> Node3D:
	var node = _controls.get(key)
	return node as Node3D if node is Node3D and is_instance_valid(node) else null


func reset_state() -> void:
	if _vault != null:
		_vault.reset()
	_cable_side = 0.0
	_phase = 0.0
	_look_yaw = 0.0
	_look_pitch = 0.0
	_bank = 0.0
	_bank_vel = 0.0
	_lean = 0.0
	_lean_vel = 0.0
	_bounce = 0.0
	_bounce_vel = 0.0
	_recoil = 0.0
	_recoil_vel = 0.0
	_shot.fade(1.0)
	_secondary_lag = 0.0
	_secondary_vel = 0.0
	_throttle = 0.0
	_pedal_phase = 0.0
	_substep_accum = 0.0
	_substep_count = 0
	_step_clock = 0.0
	_step_bucket = -1
	_held_verlet.clear()
	_verlet_pos.clear()
	_verlet_prev.clear()
	_tug.clear()
	_parent_was.clear()
	_last_dome_radius_m = 0.0
	if _spring_sim != null and is_instance_valid(_spring_sim) and _spring_sim.has_method("reset"):
		_spring_sim.call("reset")
	_has_held = false
	_has_prev_xf = false
	_apply_cockpit_controls(0.0)


func setup_spring_bone_prototype(enable: bool) -> Node:
	var skel := get_skeleton()
	if skel == null:
		return null
	var existing := skel.get_node_or_null("PilotSpringBones")
	if not enable:
		if existing != null:
			skel.remove_child(existing)
			existing.queue_free()
		_spring_sim = null
		secondary_mode = "verlet"
		return null
	secondary_mode = "spring_bone"
	if existing != null and is_instance_valid(existing):
		_spring_sim = existing
		return existing
	var sim := SpringBoneSimulator3D.new()
	sim.name = "PilotSpringBones"
	skel.add_child(sim)
	var colliders: Array[NodePath] = []
	for spec in [
		{"name": "HeadCol", "bone": "head", "radius": 0.15, "height": 0.34, "offset": Vector3(0.0, 0.08, 0.0)},
		{"name": "TorsoCol", "bone": "spine_02", "radius": 0.21, "height": 0.46, "offset": Vector3(0.0, 0.06, 0.0)},
		{"name": "SeatCol", "bone": "pelvis", "radius": 0.24, "height": 0.48, "offset": Vector3(0.0, -0.04, 0.04)},
	]:
		var bi := skel.find_bone(String(spec.bone))
		if bi < 0:
			continue
		var cap := SpringBoneCollisionCapsule3D.new()
		cap.name = String(spec.name)
		cap.bone_name = String(spec.bone)
		cap.radius = float(spec.radius)
		cap.height = float(spec.height)
		cap.position_offset = spec.offset
		sim.add_child(cap)
		colliders.append(sim.get_path_to(cap))
	var chain_specs := [
		{"root": "tail.01", "end": "tail.02", "extend": false, "len": 0.0, "stiff": 0.48, "drag": 0.16, "grav": 0.15, "rad": 0.04},
		{"root": "ear.L", "end": "ear.L", "extend": true, "len": 0.16, "stiff": 0.62, "drag": 0.18, "grav": 0.10, "rad": 0.03},
		{"root": "ear.R", "end": "ear.R", "extend": true, "len": 0.16, "stiff": 0.62, "drag": 0.18, "grav": 0.10, "rad": 0.03},
		{"root": "crest", "end": "crest", "extend": true, "len": 0.16, "stiff": 0.66, "drag": 0.20, "grav": 0.08, "rad": 0.03},
		{"root": "curl.L", "end": "curl.L", "extend": true, "len": 0.15, "stiff": 0.56, "drag": 0.16, "grav": 0.14, "rad": 0.03},
		{"root": "curl.R", "end": "curl.R", "extend": true, "len": 0.15, "stiff": 0.56, "drag": 0.16, "grav": 0.14, "rad": 0.03},
		{"root": "goggles", "end": "goggles", "extend": true, "len": 0.08, "stiff": 0.90, "drag": 0.28, "grav": 0.02, "rad": 0.02},
	]
	var valid_chains := []
	for cs in chain_specs:
		if skel.find_bone(String(cs.root)) >= 0 and skel.find_bone(String(cs.end)) >= 0:
			valid_chains.append(cs)
	sim.set_setting_count(valid_chains.size())
	for i in valid_chains.size():
		var cs: Dictionary = valid_chains[i]
		sim.set_root_bone_name(i, String(cs.root))
		sim.set_end_bone_name(i, String(cs.end))
		sim.set_extend_end_bone(i, bool(cs.extend))
		if bool(cs.extend):
			sim.set_end_bone_length(i, float(cs.len))
		sim.set_stiffness(i, float(cs.stiff))
		sim.set_drag(i, float(cs.drag))
		sim.set_gravity(i, float(cs.grav))
		sim.set_radius(i, float(cs.rad))
		sim.set_collision_count(i, colliders.size())
		for ci in colliders.size():
			sim.set_collision_path(i, ci, colliders[ci])
	_spring_sim = sim
	return sim


func step_motion(
	delta: float,
	local_velocity: Vector3 = Vector3.ZERO,
	turn_rate_rad_s: float = 0.0,
	aim_local_dir: Vector3 = Vector3.FORWARD,
	vertical_accel: float = 0.0,
	glance_amount: float = 0.0
) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	if dt <= 0.0:
		return
	glance_blend = clampf(absf(glance_amount), 0.0, 1.0)
	if is_reduced_motion() or liveliness_weight <= 0.001:
		_decay_to_zero(dt)
		_apply_cockpit_controls(0.0)
		return

	var prof := profile()
	var look_scale := 1.0 - glance_blend * 0.85
	var aim_flat := Vector3(aim_local_dir.x, 0.0, aim_local_dir.z)
	var target_yaw := 0.0
	if aim_flat.length_squared() > 0.01:
		target_yaw = clampf(atan2(-aim_local_dir.x, maxf(-aim_local_dir.z, 0.15)), -MAX_LOOK_YAW_RAD, MAX_LOOK_YAW_RAD)
	target_yaw = clampf(target_yaw + clampf(-turn_rate_rad_s * 0.16, -0.30, 0.30), -MAX_LOOK_YAW_RAD, MAX_LOOK_YAW_RAD) * look_scale
	var target_pitch := clampf(aim_local_dir.y * 0.35 + clampf(local_velocity.y * 0.025, -0.20, 0.20), -MAX_LOOK_PITCH_RAD, MAX_LOOK_PITCH_RAD) * look_scale
	var snap_rate := 10.0 * float(prof.head_snap)

	var g_mult := clampf(gforce_mult, 0.5, 1.55)
	var speed_fwd := clampf(-local_velocity.z, -24.0, 28.0)
	var lateral_g := clampf((turn_rate_rad_s * maxf(absf(speed_fwd) * 0.085, 0.38) + local_velocity.x * 0.062) * g_mult, -2.5, 2.5)
	var target_bank := clampf(lateral_g * 0.22, -MAX_BANK_RAD, MAX_BANK_RAD)
	var target_lean := clampf((speed_fwd * 0.012 - vertical_accel * 0.009) * g_mult, -MAX_LEAN_RAD, MAX_LEAN_RAD)
	var bounce_target := clampf(-vertical_accel * 0.004, -0.18, 0.18)
	var speed_norm := clampf(local_velocity.length() / 16.0, 0.0, 1.0)

	_substep_accum += dt
	var hz := effective_step_hz(step_hz)
	while _substep_accum >= FIXED_SUBSTEP - 1e-6:
		_substep_accum = maxf(_substep_accum - FIXED_SUBSTEP, 0.0)
		_step_fixed_substep(FIXED_SUBSTEP, prof, target_yaw, target_pitch, snap_rate, target_bank, target_lean, bounce_target, speed_norm, hz)

	if _spring_sim != null and is_instance_valid(_spring_sim) and secondary_mode == "spring_bone":
		_spring_sim.set_external_force(Vector3(-lateral_g * 0.65, -vertical_accel * 0.08, _recoil * 1.4))

	_apply_cockpit_controls(liveliness_weight)


func _step_fixed_substep(
	h: float,
	prof: Dictionary,
	target_yaw: float,
	target_pitch: float,
	snap_rate: float,
	target_bank: float,
	target_lean: float,
	bounce_target: float,
	speed_norm: float,
	hz: float
) -> void:
	_substep_count += 1
	_phase = fmod(_phase + h * TAU * float(prof.breath_hz), TAU * 8.0)
	var look_k := 1.0 - exp(-snap_rate * h)
	_look_yaw = lerpf(_look_yaw, target_yaw, look_k)
	_look_pitch = lerpf(_look_pitch, target_pitch, look_k)

	var bank_acc := (target_bank - _bank) * 78.0 - _bank_vel * 12.0
	_bank_vel += bank_acc * h
	_bank = clampf(_bank + _bank_vel * h, -MAX_BANK_RAD, MAX_BANK_RAD)

	var lean_acc := (target_lean - _lean) * 66.0 - _lean_vel * 11.0
	_lean_vel += lean_acc * h
	_lean = clampf(_lean + _lean_vel * h, -MAX_LEAN_RAD, MAX_LEAN_RAD)

	var bounce_acc := (bounce_target - _bounce) * 95.0 - _bounce_vel * 12.0
	_bounce_vel += bounce_acc * h
	_bounce = clampf(_bounce + _bounce_vel * h, -0.25, 0.25)

	var recoil_acc := (0.0 - _recoil) * 165.0 - _recoil_vel * 16.0
	_recoil_vel += recoil_acc * h
	_recoil = clampf(_recoil + _recoil_vel * h, -MAX_RECOIL_RAD, MAX_RECOIL_RAD)

	_shot.step(h)
	var sec_drive := _bank * 0.85 + _bounce * 1.4 - _pushed_back() * 0.9
	var sec_acc := (sec_drive - _secondary_lag) * 82.0 - _secondary_vel * 9.0
	_secondary_vel += sec_acc * h
	_secondary_lag = clampf(_secondary_lag + _secondary_vel * h, -0.55, 0.55)

	_throttle = lerpf(_throttle, speed_norm, 1.0 - exp(-8.0 * h))
	_pedal_phase = fmod(_pedal_phase + h * (1.5 + speed_norm * 7.5), TAU)

	_step_verlet_chains(h, prof)

	if hz <= 0.0:
		_step_clock = 0.0
		_step_bucket = -1
		_latch_held_secondary()
	else:
		var interval := maxi(int(round(360.0 / hz)), 1)
		var bucket := (_substep_count - 1) / interval
		_step_clock = float(_substep_count) * h
		if not _has_held or bucket != _step_bucket:
			_step_bucket = bucket
			_latch_held_secondary()


func _latch_held_secondary() -> void:
	for chain_name in VERLET_CHAINS:
		_held_verlet[chain_name] = _verlet_pos.get(chain_name, Vector2.ZERO)
	_has_held = true


func _step_verlet_chains(h: float, prof: Dictionary) -> void:
	var breath := _breath_signal()
	var sway := sin(_phase * 0.5 + 0.9) * deg_to_rad(1.6)
	var ear_g := float(prof.get("ear_gain", 1.0))
	var crest_g := float(prof.get("crest_gain", 0.8))
	var gog_g := float(prof.get("goggles_gain", 0.8))
	var tail_g := float(prof.get("tail_gain", 0.9))

	for chain_name in VERLET_CHAINS:
		var spec: Dictionary = VERLET_CHAINS[chain_name]
		var pos: Vector2 = _verlet_pos.get(chain_name, Vector2.ZERO)
		var prev: Vector2 = _verlet_prev.get(chain_name, pos)
		var target := Vector2.ZERO
		match chain_name:
			"tail.01":
				target = Vector2((_bounce * 0.25 - _pushed_back() * 0.20) * tail_g, (sin(_phase * 1.5) * deg_to_rad(5.5) - _bank * 0.72) * tail_g)
			"tail.02":
				var p1: Vector2 = _verlet_pos.get("tail.01", Vector2.ZERO)
				target = Vector2((_bounce * 0.35 - _pushed_back() * 0.28) * tail_g + p1.x * 0.35, (sin(_phase * 1.5 - 0.55) * deg_to_rad(6.5) - _bank * 0.88) * tail_g + p1.y * 0.35)
			"ear.L":
				target = Vector2((_bounce * 0.55 - _pushed_back() * 0.45) * ear_g, ((_secondary_lag * 0.65 + breath * deg_to_rad(3.0)) + _bank * 0.35) * ear_g)
			"ear.R":
				target = Vector2((_bounce * 0.55 - _pushed_back() * 0.45) * ear_g, (-(_secondary_lag * 0.65 + breath * deg_to_rad(3.0)) + _bank * 0.35) * ear_g)
			"crest":
				target = Vector2((_secondary_lag * 0.50 + absf(_pushed_back()) * 0.85 + breath * deg_to_rad(2.5)) * crest_g, sway * crest_g * 0.5)
			"curl.L":
				target = Vector2((_bounce * 0.32 - _pushed_back() * 0.28) * ear_g, (_secondary_lag * 0.45 + sway + _bank * 0.25) * ear_g)
			"curl.R":
				target = Vector2((_bounce * 0.32 - _pushed_back() * 0.28) * ear_g, (-_secondary_lag * 0.45 + sway + _bank * 0.25) * ear_g)
			"goggles":
				target = Vector2(clampf((_bounce * 0.22 - _pushed_back() * 0.16) * gog_g, -deg_to_rad(2.5), deg_to_rad(2.5)), 0.0)

		var tug: Vector2 = _tug.get(chain_name, Vector2.ZERO)
		if tug != Vector2.ZERO:
			# The part stays where it was while its parent turns on: both places shift, its own speed does not.
			var share := tug * (1.0 - exp(-h / TUG_S))
			_tug[chain_name] = tug - share
			pos -= share
			prev -= share

		var vel := (pos - prev) / h
		var k := float(spec.stiffness)
		var d := float(spec.damping)
		var acc := (target - pos) * k - vel * d
		var next := pos + (pos - prev) + acc * (h * h)
		var max_r := float(spec.max_rad)
		if next.length() > max_r:
			next = next.normalized() * max_r
		_verlet_prev[chain_name] = pos
		_verlet_pos[chain_name] = next


# Reads how far a clip, a gesture or a vault has turned each parent since the last picture. Steering and recoil come after
# this: the springs know them already, and exactly so at every frame rate.
func _feel_parents(skel: Skeleton3D) -> void:
	for chain_name: String in HANGS_BACK:
		var bone := skel.find_bone(chain_name)
		var parent := skel.get_bone_parent(bone) if bone >= 0 else -1
		if parent < 0:
			continue
		var now := skel.get_bone_global_pose(parent).basis.get_rotation_quaternion()
		if _parent_was.has(chain_name):
			var turn := now * _parent_was[chain_name].inverse()
			if turn.w < 0.0:
				turn = -turn
			var way := Vector3(turn.x, turn.y, turn.z) * 2.0
			var side := way.y if chain_name.begins_with("tail") else way.z
			var left: Vector2 = _tug.get(chain_name, Vector2.ZERO)
			var hang: float = HANGS_BACK[chain_name]
			_tug[chain_name] = (left + Vector2(way.x, side) * hang).limit_length(MAX_TUG_RAD)
		_parent_was[chain_name] = now


func observe_frame(still: bool, _eye_world: Vector3, delta: float, glance_turn: float = 0.0) -> void:
	var skel := get_skeleton()
	if skel == null or delta <= 0.0:
		return
	var xf := skel.global_transform
	var fwd := (-xf.basis.z).normalized()
	var local_vel := Vector3.ZERO
	var turn_rate := 0.0
	var vert_acc := 0.0
	if _has_prev_xf and delta > 0.0005:
		var world_vel := (xf.origin - _prev_origin) / delta
		local_vel = xf.basis.orthonormalized().inverse() * world_vel
		var yaw_cross := _prev_forward.cross(fwd).y
		var yaw_dot := clampf(_prev_forward.dot(fwd), -1.0, 1.0)
		turn_rate = clampf(atan2(yaw_cross, yaw_dot) / delta, -8.0, 8.0)
		vert_acc = clampf((world_vel.y - _prev_vel.y) / delta, -40.0, 40.0)
		_prev_vel = world_vel
	else:
		_prev_vel = Vector3.ZERO
	_prev_origin = xf.origin
	_prev_forward = fwd
	_has_prev_xf = true
	if still:
		local_vel *= 0.15
		turn_rate *= 0.2
	step_motion(delta, local_vel, turn_rate, Vector3.FORWARD, vert_acc, glance_turn)


func trigger_recoil(strength: float = 1.0) -> void:
	if is_reduced_motion():
		return
	var s := clampf(strength, 0.0, 2.0)
	_recoil_vel += 2.6 * s
	_secondary_vel -= 1.8 * s


## `way` is where the shot goes, in the world.
func trigger_shot(weapon: String, way: Vector3, power := 1.0) -> void:
	var skel := get_skeleton()
	if is_reduced_motion() or skel == null:
		return
	_shot.shot(weapon, skel.global_basis.inverse() * way, power)


func trigger_landing(impact: float = 1.0) -> void:
	if is_reduced_motion():
		return
	var s := clampf(impact, 0.0, 2.0)
	_bounce_vel -= 2.4 * s
	_lean_vel += 1.4 * s
	_secondary_vel += 2.0 * s


func trigger_reaction(event_or_clip: String) -> bool:
	var row := PilotReactions.impulse_for(event_or_clip)
	if row.is_empty():
		return false
	if is_reduced_motion():
		return true
	_recoil_vel += float(row.get("recoil", 0.0))
	_bounce_vel += float(row.get("bounce", 0.0))
	_lean_vel += float(row.get("lean", 0.0))
	_secondary_vel += float(row.get("secondary", 0.0))
	return true


func snapshot() -> Dictionary:
	return {
		"pilot_class": pilot_class,
		"reduced_motion": is_reduced_motion(),
		"secondary_mode": secondary_mode,
		"phase": _phase,
		"breath_signal": _breath_signal(),
		"look_yaw": _look_yaw,
		"look_pitch": _look_pitch,
		"bank": _bank,
		"lean": _lean,
		"bounce": _bounce,
		"recoil": _recoil,
		"shot_hands": _shot.hands,
		"shot_chest": _shot.chest,
		"shot_head": _shot.head,
		"secondary_lag": _secondary_lag,
		"throttle": _throttle,
		"substep_count": _substep_count,
		"max_dome_radius_m": _last_dome_radius_m,
	}


func max_secondary_dome_radius(skel: Skeleton3D = null) -> float:
	var target_skel := skel if skel != null else get_skeleton()
	if target_skel == null:
		return 0.0
	var ref_node: Node3D = _dome_reference_node(target_skel)
	var ref_inv := ref_node.global_transform.affine_inverse() if ref_node != null and ref_node.is_inside_tree() else target_skel.global_transform.affine_inverse()
	var max_r := 0.0
	for chain_name in VERLET_CHAINS:
		var bi := target_skel.find_bone(String(chain_name))
		if bi < 0:
			continue
		var gpose := target_skel.get_bone_global_pose(bi)
		var tip_world := (target_skel.global_transform * gpose) * Vector3(0.0, float(VERLET_CHAINS[chain_name].tip_m), 0.0)
		var tip_pod := ref_inv * tip_world
		max_r = maxf(max_r, tip_pod.length())
	_last_dome_radius_m = max_r
	return max_r


func _dome_reference_node(skel: Skeleton3D) -> Node3D:
	var cur: Node = skel
	while cur != null:
		if cur is Node3D and (cur.name == "HeroPod" or cur.name.begins_with("Audit60Hz") or cur.name == "PlayBall"):
			return cur as Node3D
		if cur is Node3D and cur.get_node_or_null("CraftCockpitRig") != null:
			return cur as Node3D
		cur = cur.get_parent()
	return skel


func _apply_dome_cleared_chain(skel: Skeleton3D, chain_name: String, pitch_rad: float, side_rad: float, w: float, roll_axis: bool) -> void:
	var bi := skel.find_bone(chain_name)
	if bi < 0:
		return
	var saved_rot := skel.get_bone_pose_rotation(bi)
	_apply_world_axis_rotation(skel, chain_name, Vector3.BACK if roll_axis else Vector3.UP, side_rad * w)
	_apply_world_axis_rotation(skel, chain_name, Vector3.RIGHT, pitch_rad * w)
	var ref_node := _dome_reference_node(skel)
	if ref_node == null or not skel.is_inside_tree():
		return
	var tip_m := float(VERLET_CHAINS.get(chain_name, {}).get("tip_m", 0.16))
	var tip_world := (skel.global_transform * skel.get_bone_global_pose(bi)) * Vector3(0.0, tip_m, 0.0)
	var tip_pod := ref_node.global_transform.affine_inverse() * tip_world
	if tip_pod.length() > DOME_CLEARANCE_RADIUS_M:
		skel.set_bone_pose_rotation(bi, saved_rot)
		var scale := clampf((DOME_CLEARANCE_RADIUS_M - 0.02) / maxf(tip_pod.length(), 0.01), 0.0, 0.85)
		_apply_world_axis_rotation(skel, chain_name, Vector3.BACK if roll_axis else Vector3.UP, side_rad * w * scale)
		_apply_world_axis_rotation(skel, chain_name, Vector3.RIGHT, pitch_rad * w * scale)


func _pushed_back() -> float:
	return _recoil + _shot.chest.x


func _breath_signal() -> float:
	return sin(_phase) * 0.72 + sin(_phase * 2.0 + 0.6) * 0.28


func _decay_to_zero(dt: float) -> void:
	var k := 1.0 - exp(-14.0 * dt)
	_look_yaw = lerpf(_look_yaw, 0.0, k)
	_look_pitch = lerpf(_look_pitch, 0.0, k)
	_bank = lerpf(_bank, 0.0, k)
	_bank_vel = 0.0
	_lean = lerpf(_lean, 0.0, k)
	_lean_vel = 0.0
	_bounce = lerpf(_bounce, 0.0, k)
	_bounce_vel = 0.0
	_recoil = lerpf(_recoil, 0.0, k)
	_recoil_vel = 0.0
	_shot.fade(k)
	_secondary_lag = lerpf(_secondary_lag, 0.0, k)
	_secondary_vel = 0.0
	_throttle = lerpf(_throttle, 0.0, k)
	for chain_name in VERLET_CHAINS:
		var pos: Vector2 = _verlet_pos.get(chain_name, Vector2.ZERO)
		pos = pos.lerp(Vector2.ZERO, k)
		_verlet_pos[chain_name] = pos
		_verlet_prev[chain_name] = pos
		_held_verlet[chain_name] = pos


func _apply_cockpit_controls(weight: float) -> void:
	if _controls.is_empty():
		return
	for key in _controls:
		var node: Node3D = _controls[key]
		if not is_instance_valid(node):
			continue
		var rest: Transform3D = _control_rest[key]
		if weight <= 0.001 or is_reduced_motion():
			node.transform = rest
			continue
		match key:
			"yoke":
				var roll := clampf(_bank * 0.48 * weight, -deg_to_rad(10.0), deg_to_rad(10.0))
				if _vault != null:
					roll += _vault.yoke_roll() * weight
				var pitch := clampf((_lean * 0.35 + _recoil * 0.45 + _shot.hands.x * 0.6) * weight, -deg_to_rad(8.0), deg_to_rad(9.0))
				node.transform = rest * Transform3D(Basis.from_euler(Vector3(pitch, _shot.hands.y * weight, roll)), Vector3(0.0, 0.0, _shot.hands.x * YOKE_GIVE_M * weight))
			"throttle":
				var throw_x := -(_throttle * deg_to_rad(32.0) + _recoil * 0.35) * weight
				node.transform = rest * Transform3D(Basis(Vector3.RIGHT, throw_x), Vector3.ZERO)
			"pedal_l":
				var p_l := (sin(_pedal_phase) * 0.14 * _throttle + maxf(-_bounce, 0.0) * 0.45) * weight
				node.transform = rest * Transform3D(Basis(Vector3.RIGHT, p_l), Vector3.ZERO)
			"pedal_r":
				var p_r := (-sin(_pedal_phase) * 0.14 * _throttle + maxf(-_bounce, 0.0) * 0.45) * weight
				node.transform = rest * Transform3D(Basis(Vector3.RIGHT, p_r), Vector3.ZERO)


func _apply_world_axis_rotation(skel: Skeleton3D, bone_name: String, world_axis: Vector3, angle: float) -> void:
	if absf(angle) < 1e-5:
		return
	var bone := skel.find_bone(bone_name)
	if bone < 0:
		return
	var parent := skel.get_bone_parent(bone)
	var axis := world_axis.normalized()
	if parent >= 0:
		axis = (skel.get_bone_global_pose(parent).basis.get_rotation_quaternion().inverse() * axis).normalized()
	var q := Quaternion(axis, angle)
	skel.set_bone_pose_rotation(bone, q * skel.get_bone_pose_rotation(bone))


# It turns no further than `most`: at the elbow, at the shoulder.
func _couple_arm_to_grip(skel: Skeleton3D, upper_name: String, lower_name: String, hand_name: String, grip_world: Vector3, blend: float, most := FOLLOWS) -> void:
	var u_idx := skel.find_bone(upper_name)
	var l_idx := skel.find_bone(lower_name)
	var h_idx := skel.find_bone(hand_name)
	if u_idx < 0 or l_idx < 0 or h_idx < 0 or not skel.is_inside_tree():
		return
	var skel_inv := skel.global_transform.affine_inverse()
	var target_skel := skel_inv * grip_world
	var u_pos := skel.get_bone_global_pose(u_idx).origin
	var l_pos := skel.get_bone_global_pose(l_idx).origin
	var h_pos := skel.get_bone_global_pose(h_idx).origin
	var len_u := u_pos.distance_to(l_pos)
	var len_l := l_pos.distance_to(h_pos)
	if len_u < 0.01 or len_l < 0.01:
		return

	var cur_dist := u_pos.distance_to(h_pos)
	var want_dist := clampf(u_pos.distance_to(target_skel), absf(len_u - len_l) + 0.01, (len_u + len_l) * 0.992)
	var cos_cur := clampf((len_u * len_u + len_l * len_l - cur_dist * cur_dist) / (2.0 * len_u * len_l), -1.0, 1.0)
	var cos_want := clampf((len_u * len_u + len_l * len_l - want_dist * want_dist) / (2.0 * len_u * len_l), -1.0, 1.0)
	var d_elbow := clampf((acos(cos_want) - acos(cos_cur)) * blend, -most.x, most.x)
	var v_ul := (l_pos - u_pos).normalized()
	var v_lh := (h_pos - l_pos).normalized()
	var hinge_axis := v_ul.cross(v_lh)
	if hinge_axis.length_squared() > 1e-6 and absf(d_elbow) > 1e-4:
		_apply_world_axis_rotation(skel, lower_name, -hinge_axis.normalized(), d_elbow)

	u_pos = skel.get_bone_global_pose(u_idx).origin
	h_pos = skel.get_bone_global_pose(h_idx).origin
	var cur_dir := h_pos - u_pos
	var want_dir := target_skel - u_pos
	if cur_dir.length_squared() < 1e-5 or want_dir.length_squared() < 1e-5:
		return
	var cur_n := cur_dir.normalized()
	var want_n := want_dir.normalized()
	var dot_v := clampf(cur_n.dot(want_n), -1.0, 1.0)
	if dot_v > 0.99995:
		return
	var rot_axis := cur_n.cross(want_n)
	if rot_axis.length_squared() < 1e-8:
		return
	var angle := clampf(acos(dot_v) * blend, -most.y, most.y)
	_apply_world_axis_rotation(skel, upper_name, rot_axis.normalized(), angle)


# Driving yields the upper body to a gesture. The flight poses join at
# the lap bar, so neither end of that handoff goes through the yoke.
func driving_weight() -> float:
	if not is_instance_valid(_animator):
		return 1.0
	if not _animator.is_playing():
		# Between the end of a clip and the next one he keeps the pose it ended on.
		return 0.0 if _animator.assigned_animation in PilotReactions.ENDS_ON_RIDE else 1.0
	var clip := _animator.current_animation
	if clip == PilotReactions.BASES.idle.clip:
		return 1.0
	var elapsed := _animator.current_animation_position
	var remaining := _animator.current_animation_length - elapsed
	if clip in [PilotReactions.BASES.flight.clip, PilotReactions.ROWS.ultimate_peak.clip, PilotReactions.RECOVER.clip]:
		elapsed = INF
	if clip in PilotReactions.ENDS_ON_RIDE:
		remaining = INF
	return 1.0 - smoothstep(0.0, PilotReactions.BASE_BLEND, minf(elapsed, remaining))


func step_now() -> void:
	_process_modification()


func bind_handle(clip: StringName, handle: Node3D, contact: float) -> void:
	if handle != null:
		_handles[clip] = {"grip": handle, "contact": contact}


func _hold_handle(skel: Skeleton3D) -> void:
	if not is_instance_valid(_animator) or not _handles.has(_animator.current_animation):
		return
	var action: Dictionary = _handles[_animator.current_animation]
	var elapsed := _animator.current_animation_position - float(action.contact)
	var hold := smoothstep(-SETS_OUT_S, 0.0, elapsed) * (1.0 - smoothstep(Mecha.THROW_S, 2.0 * Mecha.THROW_S, elapsed))
	if hold > 0.001 and is_instance_valid(action.grip):
		_couple_arm_to_grip(skel, "upper_arm.R", "lower_arm.R", "hand.R", action.grip.global_position, hold, REACHES)


func _pose_driving(skel: Skeleton3D, w: float, grip: Vector2) -> void:
	var breath := _breath_signal() * w
	var sway := sin(_phase * 0.5 + 0.9) * deg_to_rad(1.6) * w

	var spine1_pitch := clampf((breath * deg_to_rad(2.2) - _lean * 0.22 + _bounce * 0.30 + _recoil * 0.90 + _shot.chest.x * 0.8) * w, -deg_to_rad(12.0), deg_to_rad(18.0))
	var spine2_pitch := clampf((breath * deg_to_rad(3.2) - _lean * 0.25 + _bounce * 0.38 + _recoil * 1.15 + _shot.chest.x) * w, -deg_to_rad(12.0), deg_to_rad(20.0)) - bow * w
	var spine1_roll := clampf((_bank * 0.36 + sway * 0.5 + _shot.chest.z * 0.5) * w, -deg_to_rad(10.0), deg_to_rad(10.0))
	var spine2_roll := clampf((_bank * 0.44 + sway + _shot.chest.z * 0.5) * w, -deg_to_rad(11.0), deg_to_rad(11.0))

	_apply_world_axis_rotation(skel, "spine_01", Vector3.RIGHT, spine1_pitch)
	_apply_world_axis_rotation(skel, "spine_01", Vector3.BACK, spine1_roll)
	_apply_world_axis_rotation(skel, "spine_02", Vector3.RIGHT, spine2_pitch)
	_apply_world_axis_rotation(skel, "spine_02", Vector3.BACK, spine2_roll)
	_apply_world_axis_rotation(skel, "spine_02", Vector3.UP, _shot.chest.y * w)
	# The head stays where it was for a moment and then comes after.
	var nod := (_shot.head - _shot.chest) * w

	var neck_yaw := _look_yaw * 0.38 * w
	var head_yaw := _look_yaw * 0.62 * w + nod.y
	var neck_pitch := clampf((-breath * deg_to_rad(1.2) + _look_pitch * 0.40 + _recoil * 0.50) * w, -deg_to_rad(5.0), deg_to_rad(16.0))
	var head_pitch := clampf((-breath * deg_to_rad(1.6) + _look_pitch * 0.55 + _bounce * 0.18 + _recoil * 0.68) * w + nod.x * 1.4, -deg_to_rad(8.0), deg_to_rad(18.0))
	var head_roll := (-_bank * 0.26) * w + nod.z

	_apply_world_axis_rotation(skel, "neck", Vector3.UP, neck_yaw)
	_apply_world_axis_rotation(skel, "neck", Vector3.RIGHT, neck_pitch)
	_apply_world_axis_rotation(skel, "head", Vector3.UP, head_yaw)
	_apply_world_axis_rotation(skel, "head", Vector3.RIGHT, head_pitch)
	_apply_world_axis_rotation(skel, "head", Vector3.BACK, head_roll)

	var sh_lift := (breath * deg_to_rad(2.2) + (_recoil + absf(_shot.hands.x)) * 0.35) * w
	_apply_world_axis_rotation(skel, "shoulder.L", Vector3.BACK, sh_lift)
	_apply_world_axis_rotation(skel, "shoulder.R", Vector3.BACK, -sh_lift)
	var yoke_node = _controls.get("yoke")
	if yoke_node is Node3D and is_instance_valid(yoke_node) and (yoke_node as Node3D).is_inside_tree():
		var yxf := (yoke_node as Node3D).global_transform
		_couple_arm_to_grip(skel, "upper_arm.L", "lower_arm.L", "hand.L", yxf * PilotGearKit.YOKE_GRIP_LOCAL_L, 0.98 * w * grip.x)
		_couple_arm_to_grip(skel, "upper_arm.R", "lower_arm.R", "hand.R", yxf * PilotGearKit.YOKE_GRIP_LOCAL_R, 0.98 * w * grip.y)
	else:
		_apply_world_axis_rotation(skel, "upper_arm.L", Vector3.RIGHT, (-(_recoil + _shot.hands.x) * 0.35) * w)
		_apply_world_axis_rotation(skel, "upper_arm.R", Vector3.RIGHT, (-(_recoil + _shot.hands.x) * 0.35) * w)


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null or liveliness_weight <= 0.001:
		return
	_hold_handle(skel)
	if is_reduced_motion():
		_tug.clear()
		_parent_was.clear()
		return
	var w := liveliness_weight * driving_weight()
	var grip := Vector2.ONE
	if _vault != null:
		var cheering := is_instance_valid(_animator) and _animator.current_animation == "big_cheer"
		grip = _vault.pose(skel, liveliness_weight if cheering else w, cheering)
		if is_instance_valid(_animator) and _animator.current_animation != PilotReactions.BASES.idle.clip:
			PilotGestures.pose(skel, _animator, profile(), liveliness_weight, _cable_side)
	_feel_parents(skel)
	if w > 0.001:
		_pose_driving(skel, w, grip)

	if secondary_mode == "spring_bone":
		max_secondary_dome_radius(skel)
		return

	# Fingers hold what the clip gives them, and the glasses sit tight: those two wait for the drive.
	var loose := liveliness_weight * lerpf(IN_REACTION, 1.0, driving_weight())
	var v_tail1: Vector2 = _held_verlet.get("tail.01", _verlet_pos.get("tail.01", Vector2.ZERO)) if _has_held else _verlet_pos.get("tail.01", Vector2.ZERO)
	var v_tail2: Vector2 = _held_verlet.get("tail.02", _verlet_pos.get("tail.02", Vector2.ZERO)) if _has_held else _verlet_pos.get("tail.02", Vector2.ZERO)
	var v_ear_l: Vector2 = _held_verlet.get("ear.L", _verlet_pos.get("ear.L", Vector2.ZERO)) if _has_held else _verlet_pos.get("ear.L", Vector2.ZERO)
	var v_ear_r: Vector2 = _held_verlet.get("ear.R", _verlet_pos.get("ear.R", Vector2.ZERO)) if _has_held else _verlet_pos.get("ear.R", Vector2.ZERO)
	var v_crest: Vector2 = _held_verlet.get("crest", _verlet_pos.get("crest", Vector2.ZERO)) if _has_held else _verlet_pos.get("crest", Vector2.ZERO)
	var v_curl_l: Vector2 = _held_verlet.get("curl.L", _verlet_pos.get("curl.L", Vector2.ZERO)) if _has_held else _verlet_pos.get("curl.L", Vector2.ZERO)
	var v_curl_r: Vector2 = _held_verlet.get("curl.R", _verlet_pos.get("curl.R", Vector2.ZERO)) if _has_held else _verlet_pos.get("curl.R", Vector2.ZERO)
	var v_gog: Vector2 = _held_verlet.get("goggles", _verlet_pos.get("goggles", Vector2.ZERO)) if _has_held else _verlet_pos.get("goggles", Vector2.ZERO)

	_apply_dome_cleared_chain(skel, "ear.L", v_ear_l.x, v_ear_l.y, loose, true)
	_apply_dome_cleared_chain(skel, "ear.R", v_ear_r.x, v_ear_r.y, loose, true)
	_apply_dome_cleared_chain(skel, "crest", v_crest.x, v_crest.y, loose, true)
	_apply_dome_cleared_chain(skel, "curl.L", v_curl_l.x, v_curl_l.y, w, true)
	_apply_dome_cleared_chain(skel, "curl.R", v_curl_r.x, v_curl_r.y, w, true)
	_apply_dome_cleared_chain(skel, "goggles", v_gog.x, v_gog.y, w, false)
	# The fur can extend well past the last joint. Limit only the
	# outward arc of each curl, after spring overshoot.
	var yaw: Vector2 = profile().get("yaw_limit", Vector2(-PI, PI))
	_apply_dome_cleared_chain(skel, "tail.01", v_tail1.x, clampf(v_tail1.y, yaw.x, yaw.y), loose, false)
	_apply_dome_cleared_chain(skel, "tail.02", v_tail2.x, clampf(v_tail2.y, yaw.x, yaw.y), loose, false)
	max_secondary_dome_radius(skel)
