extends RefCounted

# How the hand on its post calls its strikes. Each call has a move of its whole body, so it reads from the far end of
# the bowl, whichever fingers are left: it nods to point, rises wide open and shuts into a fist to close two sides, swings round to sweep and
# rocks back to fetch the jar. It winds up, holds still, and snaps as the marks appear. The body goes first and each
# joint of a finger follows a little later.

const Phrase := preload("res://src/world/events/perch_phrase.gd")

const WIND_S := 0.24
const SNAP_S := Phrase.TELL_S
const SNAPPED_S := 0.09
const SECONDS := 0.8
const LAG_S := 0.035
# The body turns on the rim of the cup it sits in.
const RIM := Vector3(0.0, 2.6, 0.0)
# Pitch towards the ball, turn and rise, wound up and snapped.
const BODY := {
	Phrase.POINT: [Vector3(0.45, 0.35, 0.9), Vector3(-0.42, 0.0, 0.2)],
	Phrase.GATE: [Vector3(0.35, 0.0, 2.6), Vector3(-0.35, 0.0, 1.6)],
	Phrase.SWEEP: [Vector3(0.0, 0.95, 0.7), Vector3(-0.12, -0.95, 0.7)],
	Phrase.JAR: [Vector3(-0.3, 0.0, 0.0), Vector3(0.55, 0.0, 1.0)],
}
# How far the fingers stretch out of their grip, and how far they are lowered at the root (raised below 0), wound up
# and snapped.
const STRETCH := {Phrase.POINT: [1.0, 1.0], Phrase.GATE: [1.0, 0.0], Phrase.SWEEP: [0.9, 1.0], Phrase.JAR: [0.2, 1.0]}
const LOWER := {Phrase.POINT: [-0.7, 0.35], Phrase.GATE: [0.3, 0.35], Phrase.SWEEP: [0.15, 0.15], Phrase.JAR: [0.4, -0.5]}
# The gate spreads them wide and then shuts them into a fist: so far each joint curls beyond the grip.
const SPREAD := 0.55
const FIST := 0.8
# The one that points. It is the last one he loses.
const INDEX := 0
const FINGERS := 4
const JOINTS := 3


# From rest (0) to wound up (1) and to snapped (2), then back to rest: the share of the two poses at this moment.
static func shares(age: float) -> Vector2:
	if age <= 0.0 or age >= SECONDS:
		return Vector2.ZERO
	if age < SNAP_S:
		return Vector2(smoothstep(0.0, WIND_S, age), 0.0)
	var snap := smoothstep(0.0, SNAPPED_S, age - SNAP_S)
	var back := smoothstep(SNAP_S + SNAPPED_S + 0.05, SECONDS, age)
	return Vector2(1.0 - snap, snap) * (1.0 - back)


static func _mix(pair: Array, share: Vector2) -> float:
	return float(pair[0]) * share.x + float(pair[1]) * share.y


# The whole body's move, before it is turned to face the ball.
static func body(what: int, age: float) -> Transform3D:
	if not BODY.has(what):
		return Transform3D.IDENTITY
	var share := shares(age)
	var move: Vector3 = BODY[what][0] * share.x + BODY[what][1] * share.y
	var turn := Basis(Vector3.UP, move.y) * Basis(Vector3.RIGHT, move.x)
	return Transform3D(turn, RIM + Vector3.UP * move.z - turn * RIM)


# Lifts the fingers that are left off the cup. He loses them from the last one on.
static func fingers(what: int, age: float, skeleton: Skeleton3D, lost: int) -> void:
	if not BODY.has(what):
		return
	for finger in FINGERS - lost:
		if what == Phrase.POINT and finger != INDEX:
			continue
		var side := (finger - 1.5) / 1.5
		for joint in JOINTS:
			var bone := skeleton.find_bone("Finger%d_%d" % [finger, joint])
			var share := shares(age - LAG_S * joint)
			if bone < 0 or share == Vector2.ZERO:
				continue
			if joint == 0:
				var spread := side * SPREAD * _mix([1.0, 0.0], share) if what == Phrase.GATE else 0.0
				var held := skeleton.get_bone_pose_rotation(bone)
				var up := Quaternion(Vector3.RIGHT, _mix(LOWER[what], share)) * Quaternion(Vector3.UP, spread)
				skeleton.set_bone_pose_rotation(bone, up * held)
			else:
				var gripped := skeleton.get_bone_pose_rotation(bone)
				var straight := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
				var curl := Quaternion(Vector3.RIGHT, FIST * share.y if what == Phrase.GATE else 0.0)
				skeleton.set_bone_pose_rotation(bone, curl * gripped.slerp(straight, _mix(STRETCH[what], share)))
