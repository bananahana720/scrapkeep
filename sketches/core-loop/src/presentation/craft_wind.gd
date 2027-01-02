extends SkeletonModifier3D

# The wind a hand-built pilot rolls into. It blows against the way the ball travels, so backwards and sideways count too:
# all fur lies over, and what hangs loose on the tail bones streams with it. Scarf tails that are shapes of the model
# follow the same curve in craft_mood.gd.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const NODE_NAME := "CraftWind"
const QUIET := 8.0
const FULL := 28.0
const JUMP := 60.0
const RATE := 5.0
# How far the longest hair is carried along, in lengths of that hair, and how much of that is upward.
const FUR := 0.9
const LIFT := 0.35
# What hangs loose goes this much up for each part back. The camera looks down from behind: with less it seems to droop.
const RISE := 1.6
const WAVE_HZ := 2.3
# By the pilot's short name, for each bone: where what it carries lies from its joint, how far the full wind turns it,
# how far it waves, and how late in the wave it is.
const LOOSE := {
	"sable": {
		"tail.01": [Vector3(-0.42, 0.24, 0.0), 0.30, 0.12, 0.0],
		"tail.02": [Vector3(-0.565, 0.437, -0.239), 0.05, 0.08, 1.3],
	},
	"rivet": {
		"tail.01": [Vector3(0.269, 0.309, 0.176), 0.62, 0.30, 0.0],
	},
	"tarn": {
		"tail.01": [Vector3(0.48, 0.38, 0.15), 0.18, 0.08, 0.0],
		"tail.02": [Vector3(0.11, 0.47, -0.11), 0.14, 0.12, 1.3],
	},
	"tally": {
		"tail.01": [Vector3(-0.45, 0.38, 0.17), 0.18, 0.10, 0.0],
		"tail.02": [Vector3(-0.07, 0.33, -0.09), 0.10, 0.14, 1.3],
	},
	"kest": {
		"tail.01": [Vector3(-0.32, 0.18, 0.04), 0.26, 0.10, 0.0],
		"tail.02": [Vector3(-0.24, 0.26, -0.08), 0.14, 0.14, 1.3],
	},
	"patch": {
		"tail.01": [Vector3(-0.34, 0.22, 0.04), 0.24, 0.10, 0.0],
		"tail.02": [Vector3(-0.22, 0.28, -0.14), 0.14, 0.14, 1.3],
	},
}

var _fur: ShaderMaterial
var _loose := {}
var _blow := Vector3.ZERO
var _wave := 0.0
var _was: Vector3
var _started := false


static func seat(pilot: Node3D, stem: String, fur: ShaderMaterial) -> SkeletonModifier3D:
	var skeleton := pilot.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	if skeleton == null:
		return null
	var wind := new()
	wind.name = NODE_NAME
	wind._fur = fur
	for bone: String in LOOSE.get(stem, {}):
		wind._loose[skeleton.find_bone(bone)] = LOOSE[stem][bone]
	skeleton.add_child(wind)
	return wind


# 0 is still air, 1 the full wind.
static func strength(speed: float) -> float:
	return smoothstep(QUIET, FULL, speed)


func shown() -> Dictionary:
	return {"blow": _blow, "drift": _fur.get_shader_parameter("drift") if _fur != null else null}


# By bone, a row of LOOSE.
func loose() -> Dictionary:
	return _loose


func _process(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or delta <= 0.0:
		return
	var now := skeleton.global_position
	var travel := (now - _was) / delta if _started else Vector3.ZERO
	_was = now
	_started = true
	# A ball set down somewhere else has not raced there.
	if travel.length() < JUMP:
		step(delta, skeleton.global_basis.orthonormalized().inverse() * travel)


# `travel` is the ball's velocity as the pilot sees it: ahead is -z.
func step(delta: float, travel: Vector3) -> void:
	var level := Vector3(travel.x, 0.0, travel.z)
	_blow = _blow.lerp(-level.normalized() * strength(level.length()), 1.0 - exp(-RATE * delta))
	_wave = fmod(_wave + delta * WAVE_HZ * TAU, TAU * 100.0)
	if _fur == null:
		return
	var blow := _blow.length()
	var side := Vector3.UP.cross(_blow) * 0.22 * _swing(0.6)
	_fur.set_shader_parameter("drift", (_blow * (1.0 + 0.15 * _swing(0.0)) + side + Vector3.UP * LIFT * blow) * FUR if blow > 0.004 else Vector3.ZERO)


func _swing(late: float) -> float:
	return 0.0 if MotionPrefs.reduced_motion else sin(_wave - late) * 0.7 + sin(_wave * 1.73 - late) * 0.3


func _process_modification() -> void:
	stream()


# Turns the loose bones from the pose they have now.
func stream() -> void:
	var skeleton := get_skeleton()
	var blow := _blow.length()
	if skeleton == null or blow < 0.004:
		return
	for bone: int in _loose:
		var row: Array = _loose[bone]
		var arm: Vector3 = (row[0] as Vector3).normalized()
		var axis := arm.cross((_blow / blow + Vector3.UP * RISE).normalized())
		var turn := Quaternion(Vector3.UP, blow * row[2] * _swing(row[3]))
		if axis.length() > 0.05:
			turn *= Quaternion(axis.normalized(), blow * row[1] * axis.length())
		var parent := skeleton.get_bone_parent(bone)
		var frame := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
		skeleton.set_bone_pose_rotation(bone, frame.inverse() * turn * frame * skeleton.get_bone_pose_rotation(bone))
