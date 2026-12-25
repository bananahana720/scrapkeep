extends SkeletonModifier3D


const PilotLiveliness := preload("res://src/presentation/pilot_liveliness.gd")
const Reactions := preload("res://src/presentation/pilot_reactions.gd")

const SHARES := {"spine_02": 0.2, "neck": 0.3, "head": 0.5}
const BODY := "pelvis"
const WITH_BODY := [BODY, "spine_02", "neck", "head"]
const REACH := deg_to_rad(120.0)
const FIRST_AFTER := 3.0
const EVERY := 7.0
const HOLD := 1.2
const BACK_HOLD := 0.9
# After a look back that somebody held: the way forward again and half a second with the eyes on the road.
const AHEAD_S := 0.9
const TURN_RATE := 5.0
const RETURN_RATE := 9.0

var turn := 0.0

var _peek := Vector3(0.0, REACH, 0.0)
var _snap := 1.0
var _sniff := 0.0
var _pilot: Node
var _side := 0.0
var _wait := FIRST_AFTER
var _held := 0.0
var _back_left := 0.0
var _held_back := false
var _ahead_left := 0.0
# How far the whole body has turned with the head, for a pilot whose head alone hardly shows.
var _body := 0.0
var _body_yaw := 0.0
var _liveliness: SkeletonModifier3D


static func seat(pilot: Node, class_id := "") -> SkeletonModifier3D:
	var found := pilot.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return null
	var skel := found[0] as Skeleton3D
	var live_rig := PilotLiveliness.attach(pilot, class_id)
	var glance: SkeletonModifier3D = (load("res://src/presentation/pilot_glance.gd") as GDScript).new()
	glance.name = "PilotGlance"
	glance._liveliness = live_rig
	glance._pilot = pilot
	var row: Dictionary = live_rig.profile()
	glance._peek = row.get("peek", Vector3(0.0, REACH, 0.0))
	glance._snap = row.get("head_snap", 1.0)
	glance._sniff = row.get("sniff", 0.0)
	glance._body_yaw = row.get("body_yaw", 0.0)
	skel.add_child(glance)
	return glance


func liveliness() -> SkeletonModifier3D:
	if _liveliness != null and is_instance_valid(_liveliness):
		return _liveliness
	var skeleton := get_skeleton()
	if skeleton == null:
		return null
	_liveliness = skeleton.get_node_or_null(PilotLiveliness.NODE_NAME) as SkeletonModifier3D
	return _liveliness


# Over the shoulder at the back of the ball, rolling or not.
func look_back() -> void:
	_back_left = BACK_HOLD


# The same for as long as it is asked for, and then forward again, which nothing interrupts.
func hold_back(on: bool) -> void:
	if _held_back and not on:
		_ahead_left = AHEAD_S
	_held_back = on


func observe(still: bool, eye: Vector3, delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var live := liveliness()
	if live != null and live.is_reduced_motion():
		turn = 0.0
		still = false
		_back_left = 0.0
		_held_back = false
		_ahead_left = 0.0
	if _held_back or _back_left > 0.0:
		_back_left = maxf(0.0, _back_left - delta)
		_side = 1.0
		_held = 0.0
	elif not still or _ahead_left > 0.0:
		_ahead_left = maxf(0.0, _ahead_left - delta)
		_wait = FIRST_AFTER
		_held = 0.0
		_side = 0.0
	elif _side == 0.0:
		_wait -= delta
		if _wait <= 0.0:
			var at := skeleton.global_transform.affine_inverse() * eye
			_side = signf(at.x) if at.z > 0.0 and absf(at.x) > 0.01 else (1.0 if at.z > 0.0 else 0.0)
			if _side != 0.0:
				# The deck can replace the expression driver when motion is toggled.
				var face = Reactions.driver_of(_pilot)
				if face != null:
					face.trigger("peek")
			_wait = EVERY
			_held = 0.0
	else:
		_held += delta
		if _held >= HOLD:
			_side = 0.0
	var rate := TURN_RATE * _snap if _side != 0.0 else RETURN_RATE
	turn = lerpf(turn, _side, 1.0 - exp(-rate * delta))
	_body = lerpf(_body, 1.0 if _held_back else 0.0, 1.0 - exp(-rate * delta))
	if absf(turn) < 0.001 and _side == 0.0:
		turn = 0.0
		_body = 0.0
	if live != null and live.has_method("observe_frame"):
		live.call("observe_frame", still, eye, delta, turn)


# Turns the bones now, for whoever poses the skeleton by hand.
func step_now() -> void:
	_process_modification()


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or turn == 0.0:
		return
	var live := liveliness()
	var weight: float = live.driving_weight() if live != null else 1.0
	if weight <= 0.001:
		return
	for bone_name in SHARES if _body_yaw == 0.0 else WITH_BODY:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var parent := skeleton.get_bone_parent(bone)
		var upright := Vector3.UP
		if parent >= 0:
			upright = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion().inverse() * Vector3.UP
		var yaw := _body * _body_yaw if bone_name == BODY else turn * _peek.y * float(SHARES[bone_name])
		var twist := Quaternion(upright.normalized(), -yaw * weight)
		var pose := twist * skeleton.get_bone_pose_rotation(bone)
		if bone_name == "head":
			# A pair of short sniffs as the nose clears the shoulder.
			var sniff := sin(clampf((_held - 0.35) * 3.0, 0.0, 2.0) * PI)
			var pitch := _peek.x + _sniff * sniff * sniff
			var tilt := Vector3(pitch * absf(turn), 0.0, _peek.z * turn) * weight
			var axes := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
			pose *= axes.inverse() * Quaternion.from_euler(tilt) * axes
		skeleton.set_bone_pose_rotation(bone, pose)
