extends RefCounted
# Where every bone of the glazed Warden is, from a handful of numbers. No clips: the same sums stand it, breathe it, curl it
# into a wheel and sit it down, so any two of them can be mixed. The body looks along +Z; its place on the ground is `at`.
#
# The spine is a chain from its middle to both ends. A joint that curls goes from its resting place to its place on a wheel
# of radius SPINE_M, so a full curl is a round wheel by construction (tools/blender/kilns/glaze_warden.py cuts the shells so).
# Feet stand by two-bone IK and are carried along by the hip when they swing. Angles in radians.

const SPINE_M := 2.42
const WHEEL_M := 3.0
const MIDDLE := &"S3"
const FORE: Array[StringName] = [&"S3", &"S4", &"S5", &"Chest", &"Neck", &"Head"]
const AFT: Array[StringName] = [&"S3", &"S2", &"S1", &"Hips", &"Tail1", &"Tail2", &"Tail3", &"Tail4", &"Tail5"]
const LEGS: Array[StringName] = [&"FrontL", &"FrontR", &"HindL", &"HindR"]
const LOWS: Array[StringName] = [&"FrontLowL", &"FrontLowR", &"HindLowL", &"HindLowR"]
const FEET: Array[StringName] = [&"FrontFootL", &"FrontFootR", &"HindFootL", &"HindFootR"]
const HIPS: Array[StringName] = [&"Chest", &"Chest", &"Hips", &"Hips"]
const MANES: Array[StringName] = [&"Mane1", &"Mane2", &"Mane3", &"Mane4", &"Mane5"]
const MANE_TURN: Array[float] = [0.0, 0.908, -0.908, 1.815, -1.815]
# Joint limits: neck and head to the side together, up, down, the jaw.
const LOOK_SIDE := 1.13
const LOOK_UP := 0.55
const LOOK_DOWN := 0.60
const JAW_OPEN := 0.60
# Where a tucked foot lies beside the hub, seen from the bone that carries its leg.
const TUCK: Array[Vector3] = [Vector3(1.32, -1.62, -0.75), Vector3(-1.32, -1.62, -0.75), Vector3(1.30, -1.66, 0.62), Vector3(-1.30, -1.66, 0.62)]
# Stretched out in the air, fore feet ahead and hind feet behind.
const REACH: Array[Vector3] = [Vector3(1.5, -2.1, 4.3), Vector3(-1.5, -2.1, 4.3), Vector3(1.6, -2.2, -4.6), Vector3(-1.6, -2.2, -4.6)]

# The numbers a pose is made of.
var curl_aft := 0.0
var curl_chest := 0.0
var curl_head := 0.0
# How far the wheel has turned, and how far it leans to its side.
var spin := 0.0
var lean := 0.0
# Metres the body sinks, moves forward and to its left over its feet.
var crouch := 0.0
var forward := 0.0
var sway := 0.0
var lift := 0.0
var pitch := 0.0
# Chest full of air 0..1.
var full := 0.0
var look := 0.0
var nod := 0.0
var jaw := 0.0
var mane := 0.0
var flue_in := 0.0
var tail_side := 0.0
var tail_up := 0.0
# The tail's side one, two, three joints ago: it starts late and stops late.
var tail_late: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
# 1 when it is off the ground with its legs out, 0 on its feet.
var flying := 0.0
var sits := 0.0
# Where each foot is, in the body's own frame on the ground: its ankle. And how far its toes point down.
var foot_at: Array[Vector3] = []
var foot_pitch: Array[float] = [0.0, 0.0, 0.0, 0.0]

var rest: Dictionary[StringName, Vector3] = {}
var shown: Dictionary[StringName, Transform3D] = {}
var _arc: Dictionary[StringName, float] = {}


func setup(rest_at: Dictionary[StringName, Vector3]) -> void:
	rest = rest_at
	for bone: StringName in rest:
		_arc[bone] = rest[bone].z / SPINE_M
	foot_at = []
	for bone: StringName in FEET:
		foot_at.append(rest[bone])


func home(i: int) -> Vector3:
	return rest[FEET[i]]


# Fills `shown` with a transform for every bone, in the frame of the body on the ground.
func solve() -> void:
	look = clampf(look, -LOOK_SIDE, LOOK_SIDE)
	nod = clampf(nod, -LOOK_DOWN, LOOK_UP)
	jaw = clampf(jaw, 0.0, JAW_OPEN)
	var whole := minf(curl_aft, curl_chest)
	var any := maxf(curl_aft, curl_chest)
	var stand: Vector3 = rest[MIDDLE] + Vector3(sway, lift - crouch, forward)
	# Sitting: the hips go down and the chest stays up on straight forelegs.
	var slope := -0.40 * sits + pitch
	stand.y -= 0.66 * sits
	var top := Vector3(0.0, WHEEL_M + lift, 0.0)
	var wheel := Transform3D(Basis(Vector3.BACK, lean) * Basis(Vector3.RIGHT, spin), top) * Transform3D(Basis.IDENTITY, Vector3(0.0, SPINE_M, 0.0))
	wheel.origin += Vector3(sin(lean) * -0.9, (cos(lean) - 1.0) * 0.4, 0.0)
	var standing := Transform3D(Basis(Vector3.RIGHT, slope), stand)
	var k := smoothstep(0.0, 1.0, lerpf(any, whole, 0.5))
	var middle := standing.interpolate_with(wheel, k) if k < 1.0 else wheel
	shown[MIDDLE] = middle
	_chain(FORE, true)
	_chain(AFT, false)
	_swell()
	_head_and_mane()
	for i in 4:
		_leg(i)
	shown[&"Flue"] = _under(&"S4", &"Flue").translated_local(Vector3(0.0, -1.5 * flue_in, 0.0))


func _chain(row: Array[StringName], fore: bool) -> void:
	for i in range(1, row.size()):
		var from := row[i - 1]
		var bone := row[i]
		var c := curl_aft
		if fore:
			c = curl_head if bone == &"Neck" or bone == &"Head" else curl_chest
		var turn: float = _arc[bone] - _arc[from]
		var on_wheel := Vector3(0.0, SPINE_M * (cos(turn) - 1.0), SPINE_M * sin(turn))
		var there: Vector3 = (rest[bone] - rest[from]).lerp(on_wheel, c)
		shown[bone] = shown[from] * Transform3D(_bend(bone, 1.0 - c) * Basis(Vector3.RIGHT, turn * c), there)


# What a joint does of its own while it is not curled.
func _bend(bone: StringName, free: float) -> Basis:
	match bone:
		&"S4", &"S5":
			return Basis.from_euler(Vector3(-0.05 * full + 0.16 * sits, 0.05 * look, 0.0) * free)
		&"Chest":
			return Basis.from_euler(Vector3(-0.08 * full + 0.20 * sits, 0.10 * look, 0.0) * free)
		&"S2", &"S1":
			return Basis.from_euler(Vector3(0.10 * sits, 0.05 * look + 0.05 * tail_side, 0.0) * free)
		&"Hips":
			return Basis.from_euler(Vector3(0.12 * sits, 0.06 * look, 0.0) * free)
		&"Neck":
			return Basis.from_euler(Vector3(-0.42 * nod - pitch * 0.4 + 0.10 * sits, 0.34 * look, 0.0) * free)
		&"Head":
			return Basis.from_euler(Vector3(-0.58 * nod - pitch * 0.4, 0.46 * look, 0.10 * look) * free)
	var i := AFT.find(bone) - 4
	if i >= 0:
		return Basis.from_euler(Vector3(0.17 * tail_up + 0.10 * sits, 0.34 * tail_late[i], 0.0) * free)
	return Basis.IDENTITY


# Breath goes through the barrel from the front to the back.
func _swell() -> void:
	for row: Array in [[&"Chest", 0.10], [&"S5", 0.09], [&"S4", 0.07], [&"S3", 0.04]]:
		var bone: StringName = row[0]
		var grown := 1.0 + float(row[1]) * full
		shown[bone] = shown[bone] * Transform3D(Basis.from_scale(Vector3(grown, grown, 1.0)), Vector3.ZERO)


func _head_and_mane() -> void:
	shown[&"Neck"] = shown[&"Neck"].orthonormalized()
	shown[&"Head"] = shown[&"Head"].orthonormalized()
	shown[&"Jaw"] = _under(&"Head", &"Jaw") * Transform3D(Basis(Vector3.RIGHT, jaw), Vector3.ZERO)
	for i in MANES.size():
		# A blade hinges about the line across it: up and forward when hot, laid back over the neck when cold.
		var out := Vector3(sin(MANE_TURN[i]), cos(MANE_TURN[i]), 0.0)
		var hinge := out.cross(Vector3.BACK).normalized()
		var swing := lerpf(-1.02, 0.30, mane)
		shown[MANES[i]] = _under(&"Neck", MANES[i]) * Transform3D(Basis(hinge, swing), Vector3.ZERO)


func _under(parent: StringName, bone: StringName) -> Transform3D:
	return shown[parent] * Transform3D(Basis.IDENTITY, rest[bone] - rest[parent])


func _leg(i: int) -> void:
	var carrier := shown[HIPS[i]].orthonormalized()
	var fore := i < 2
	var side := 1.0 if i % 2 == 0 else -1.0
	var hip := carrier * (rest[LEGS[i]] - rest[HIPS[i]])
	var tucked := curl_chest if fore else curl_aft
	var planted := Transform3D(Basis(Vector3.RIGHT, foot_pitch[i]), foot_at[i])
	if sits > 0.0 and not fore:
		planted.origin = planted.origin.lerp(home(i) + Vector3(0.35 * side, lift, 1.85), sits)
	var free := shown[MIDDLE].orthonormalized()
	free = Transform3D(free.basis * Basis(Vector3.RIGHT, -0.7 if fore else 0.9), free * REACH[i])
	var folded := Transform3D(carrier.basis * Basis(Vector3.RIGHT, 1.2 if fore else -1.0), carrier * TUCK[i])
	var fold := smoothstep(0.0, 1.0, tucked)
	# Between two places the foot swings round the hip under the body, never through it.
	var at := _swung(carrier, hip, _swung(carrier, hip, planted.origin, free.origin, flying), folded.origin, fold)
	var goal := Transform3D(planted.interpolate_with(free, flying).interpolate_with(folded, fold).basis, at)
	var a: float = rest[LOWS[i]].distance_to(rest[LEGS[i]])
	var b: float = rest[FEET[i]].distance_to(rest[LOWS[i]])
	var line := goal.origin - hip
	var far := clampf(line.length(), absf(a - b) + 0.08, a + b - 0.01)
	line = line.normalized()
	# An elbow points back and a knee points forward, a little outwards. It turns with the leg, so a leg that is stretched out
	# ahead or behind has it below.
	var pole := line.cross(carrier.basis.x).normalized() * (-1.0 if fore else 1.0) + carrier.basis.x * 0.22 * side
	pole = (pole - line * pole.dot(line)).normalized()
	var along := (a * a - b * b + far * far) / (2.0 * far)
	var off := sqrt(maxf(0.0, a * a - along * along))
	var knee := hip + line * along + pole * off
	var ankle := hip + line * far
	shown[LEGS[i]] = Transform3D(_turned(rest[LOWS[i]] - rest[LEGS[i]], knee - hip, pole, fore), hip)
	shown[LOWS[i]] = Transform3D(_turned(rest[FEET[i]] - rest[LOWS[i]], ankle - knee, pole, fore), knee)
	shown[FEET[i]] = Transform3D(goal.basis.orthonormalized(), ankle)


# From one place to the next about the hip: how far it is swung, how long the leg is and how far out it stands, each on its own.
static func _swung(carrier: Transform3D, hip: Vector3, from: Vector3, to: Vector3, k: float) -> Vector3:
	if k <= 0.0:
		return from
	if k >= 1.0:
		return to
	var a := (from - hip) * carrier.basis
	var b := (to - hip) * carrier.basis
	var turn := lerpf(atan2(a.z, -a.y), atan2(b.z, -b.y), k)
	var far := lerpf(Vector2(a.y, a.z).length(), Vector2(b.y, b.z).length(), k)
	return hip + carrier.basis * Vector3(lerpf(a.x, b.x, k), -far * cos(turn), far * sin(turn))


# The turn that takes a bone from its rest line to `now`, with its bending side kept towards the pole.
static func _turned(was: Vector3, now: Vector3, pole: Vector3, fore: bool) -> Basis:
	return _frame(now, pole) * _frame(was, Vector3(0.0, 0.0, -1.0 if fore else 1.0)).inverse()


static func _frame(line: Vector3, pole: Vector3) -> Basis:
	var y := line.normalized()
	var x := y.cross(pole).normalized()
	return Basis(x, y, x.cross(y))
