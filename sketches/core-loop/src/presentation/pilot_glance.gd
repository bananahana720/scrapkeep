extends SkeletonModifier3D


const PilotLiveliness := preload("res://src/presentation/pilot_liveliness.gd")

const SHARES := {"spine_02": 0.2, "neck": 0.3, "head": 0.5}
const REACH := deg_to_rad(120.0)
const FIRST_AFTER := 3.0
const EVERY := 7.0
const HOLD := 1.2
const TURN_RATE := 5.0
const RETURN_RATE := 9.0

var turn := 0.0

var _still := false
var _side := 0.0
var _wait := FIRST_AFTER
var _held := 0.0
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


func observe(still: bool, eye: Vector3, delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if not still:
		_wait = FIRST_AFTER
		_held = 0.0
		_side = 0.0
	elif _side == 0.0:
		_wait -= delta
		if _wait <= 0.0:
			var at := skeleton.global_transform.affine_inverse() * eye
			_side = signf(at.x) if at.z > 0.0 and absf(at.x) > 0.01 else (1.0 if at.z > 0.0 else 0.0)
			_wait = EVERY
			_held = 0.0
	else:
		_held += delta
		if _held >= HOLD:
			_side = 0.0
	var rate := TURN_RATE if _side != 0.0 else RETURN_RATE
	turn = lerpf(turn, _side, 1.0 - exp(-rate * delta))
	if absf(turn) < 0.001 and _side == 0.0:
		turn = 0.0
	var live := liveliness()
	if live != null and live.has_method("observe_frame"):
		live.call("observe_frame", still, eye, delta, turn)


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or turn == 0.0:
		return
	var live := liveliness()
	var weight: float = live.driving_weight() if live != null else 1.0
	if weight <= 0.001:
		return
	for bone_name in SHARES:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var parent := skeleton.get_bone_parent(bone)
		var upright := Vector3.UP
		if parent >= 0:
			upright = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion().inverse() * Vector3.UP
		var twist := Quaternion(upright.normalized(), -turn * REACH * weight * float(SHARES[bone_name]))
		skeleton.set_bone_pose_rotation(bone, twist * skeleton.get_bone_pose_rotation(bone))
