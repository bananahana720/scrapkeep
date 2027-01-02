extends RefCounted
# Somebody on two legs: one skin on a bone for each part, whose origins lie in the joints, so a whole body is one draw
# (tools/blender/world_four/build_world4_crews.py and build_stokers.py). A load, which comes and goes, is a piece of its own. Whoever draws them says
# how the body is held and what the hands hold; this finds knees and elbows, keeps the head level and lets each part follow the
# one before it a little later.
# Angles: yaw to the left, lean forward and roll to the left are positive.

const TwoFeet := preload("res://src/presentation/two_feet.gd")

const SIDES := ["L", "R"]
# From the ball of the foot to the ankle, and from what a hand holds to its wrist.
const ANKLE := Vector3(0.0, 0.15, 0.13)
const WRIST_M := 0.15
# A free hand comes no nearer to its shoulder than this: an elbow does not fold flat.
const NEAREST_M := 0.36
# The pin of the right elbow, seen from the chest: the arm never points along it. The left one is its mirror. Whoever is wide
# has an "elbow" of their own, which goes out more.
const ELBOW := Vector3(0.85, 0.40, -0.35)
# A leg in the air folds up to this share of its length, the knee bent by 110 degrees.
const FOLDS := 0.57
# No joint of a limb that nothing holds turns faster, radians a second: hip and shoulder, knee, elbow, and a wrist or an ankle.
const LEG_RATE := 27.0
const KNEE_RATE := 34.0
const ARM_RATE := 17.0
const ELBOW_RATE := 24.0
const END_RATE := 33.0
# A leg is never quite straight.
const STRAIGHT := 0.992
# The rim of a wide belly stays so far over the ground, however low they duck.
const CLEAR_M := 0.03
# A hand of somebody who lies on it keeps so far from it.
const BESIDE_M := 0.20
# A foot in the air that is late stays so far over the ground.
const LATE_M := 0.04
# How far the boot goes on before the ball of the foot, and behind it.
const TOE_M := 0.15
const HEEL_M := 0.27
# Nobody gets as far as this between two pictures.
const JUMP_M := 4.0
# How fast hips, chest and head get to where they are wanted, a second. Later parts are slower.
const HIPS_RATE := 15.0
const CHEST_RATE := 11.0
const HEAD_RATE := 9.0
const HAND_RATE := 13.0
const LAMP_STIFF := 90.0
const LAMP_DAMP := 3.5

# What a body measures, metres. `hip` and `shoulder`: half the width, then the height over the ground of the hips' origin and over
# the foot of the chest. `chest` and `head` are heights over the hips' origin and over the chest's. `rim`, if the belly has one: how
# wide it is, and how far under the hips' origin.
var size := {}
var feet := TwoFeet.new()
# On the ground under the body, or wherever it has been thrown.
var root := Transform3D.IDENTITY
var tall := 1.0
# --- how it is wanted, set before every show_now() ---
var crouch := 0.0
var shift := Vector3.ZERO
var lean := 0.0
var roll := 0.0
var hips_yaw := 0.0
var chest_yaw := 0.0
var look_yaw := 0.0
var look_pitch := 0.0
var look_roll := 0.0
# Where the hands are, from the foot of the chest and turned with its yaw only.
var hands: Array[Vector3] = [Vector3(-0.5, 0.1, -0.25), Vector3(0.5, 0.1, -0.25)]
# What the hands have hold of, in the root's metres, which way it runs, and how much they hold it.
var holds: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var along: Array[Vector3] = [Vector3.RIGHT, Vector3.RIGHT]
var grips: Array[float] = [0.0, 0.0]
# What both hands have hold of: its grip and the way it points (-z), laid out like `hands`. The right hand is `hand_m` further on.
var tool := Transform3D.IDENTITY
var has_tool := false
var hand_m := 0.6
# Where it is now, in the root's metres.
var held := Transform3D.IDENTITY
# How much faster than usual everything follows, for a throw.
var quick := 1.0
# 1 while nothing carries it: feet hang where `dangles` says, from the hips.
var loose := 0.0
# The height of the ground it lies on: hands and feet that hang do not go under it.
var floor_y := 0.0
var dangles: Array[Vector3] = [Vector3(-0.22, -0.5, 0.0), Vector3(0.22, -0.5, 0.0)]
# --- how it is held now ---
var hips := Transform3D.IDENTITY
var chest := Transform3D.IDENTITY
var head := Transform3D.IDENTITY
# The chest's place without its lean and roll: `hands` and tools are laid out from here.
var torso := Transform3D.IDENTITY
var _delta := 0.0
# Put down somewhere: in the next picture it is as it is wanted at once.
var _fresh := true
var _in_air: Array[bool] = [false, false]
# Where each foot was in the last picture.
var _went: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
# How each part of a limb was turned against the part before it.
var _turned: Dictionary[String, Quaternion] = {}
# Where each part is, in the root's metres, and what shows it there: a bone, or a piece of its own.
var _laid: Dictionary[String, Transform3D] = {}
var _bones: Dictionary[String, int] = {}
var _pieces: Dictionary[String, Node3D] = {}
var _skeleton: Skeleton3D
# What hangs on a part, and where on it.
var _hung: Dictionary[String, Node3D] = {}
var _hung_at: Dictionary[String, Transform3D] = {}
var _lamp_tilt := Vector2.ZERO
var _lamp_swing := Vector2.ZERO
var _was := Vector3.ZERO
var _speed := Vector3.ZERO
# What the wanted values have come to.
var _low := 0.0
var _aside := Vector3.ZERO
var _hip_yaw := 0.0
var _hip_lean := 0.0
var _hip_roll := 0.0
var _yaw := 0.0
var _lean := 0.0
var _roll := 0.0
var _look := Vector3.ZERO
var _tool := Transform3D.IDENTITY
var _free: Array[Vector3] = [Vector3(-0.5, 0.1, -0.25), Vector3(0.5, 0.1, -0.25)]


func dress(model: Node3D, prefix: String, measures: Dictionary, on: Node3D) -> void:
	size = measures
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in _skeleton.get_bone_count():
		_bones[_skeleton.get_bone_name(i)] = i
		lay(_skeleton.get_bone_name(i), Transform3D.IDENTITY)
	_take(_skeleton, on)
	for piece_of: MeshInstance3D in model.find_children(prefix + "_*", "MeshInstance3D", true, false):
		var part := String(piece_of.name).trim_prefix(prefix + "_")
		_pieces[part] = piece_of
		_take(piece_of, on)
		lay(part, Transform3D.IDENTITY)
	model.free()


static func _take(found: Node3D, on: Node3D) -> void:
	for node: Node in [found] + found.get_children():
		node.owner = null
	found.get_parent().remove_child(found)
	found.transform = Transform3D.IDENTITY
	on.add_child(found)


# What of it is drawn by itself.
func piece(part: String) -> MeshInstance3D:
	return _pieces.get(part)


func place_of(part: String) -> Transform3D:
	return _laid[part]


func lay(part: String, where: Transform3D) -> void:
	_laid[part] = where
	if _bones.has(part):
		_skeleton.set_bone_pose(_bones[part], where)
	else:
		_pieces[part].transform = where
	if _hung.has(part):
		_hung[part].transform = where * _hung_at[part]


# `thing` goes along with a part from now on.
func hang(part: String, thing: Node3D) -> void:
	_hung[part] = thing
	_hung_at[part] = thing.transform
	_skeleton.get_parent().add_child(thing)
	thing.transform = _laid[part] * thing.transform


# How fast it goes, smoothed, in the metres it walks in.
func velocity() -> Vector3:
	return _speed


func stand_at(at: Vector3, face: float, ground: Callable) -> void:
	root = Transform3D(Basis(Vector3.UP, face).scaled(Vector3.ONE * tall), at)
	_was = at
	_speed = Vector3.ZERO
	_fresh = true
	_in_air = [false, false]
	_lamp_tilt = Vector2.ZERO
	_lamp_swing = Vector2.ZERO
	feet.place(at, face, size.rests, ground)
	_went = [feet.spot[0], feet.spot[1]]


# Notes how fast `at` moves. Steps of the rules and pictures do not fall together, so it is smoothed. Whoever was put down
# somewhere else stands there.
func feel(delta: float, at: Vector3, face: float, ground: Callable) -> void:
	if at.distance_squared_to(_was) > JUMP_M * JUMP_M:
		stand_at(at, face, ground)
	var now := (at - _was) / maxf(delta, 0.0001)
	_was = at
	_speed = _speed.lerp(now, 1.0 - exp(-delta * 16.0))


static func _near(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


func show_now(delta: float) -> void:
	if _fresh:
		_fresh = false
		delta = 1.0
	_delta = delta
	_follow(delta)
	_hold_trunk()
	if has_tool:
		_hold_tool(delta)
	for i in 2:
		_leg(i)
	for i in 2:
		_arm(i)
	_swing(delta)


func _follow(delta: float) -> void:
	var first := _near(HIPS_RATE * minf(quick, 2.0), delta)
	var second := _near(CHEST_RATE * quick, delta)
	var last := _near(HEAD_RATE * minf(quick, 1.6), delta)
	_low = lerpf(_low, crouch, first)
	_aside = _aside.lerp(shift, first)
	_hip_yaw = lerpf(_hip_yaw, hips_yaw, first)
	_hip_lean = lerpf(_hip_lean, lean * 0.45, first)
	_hip_roll = lerpf(_hip_roll, roll * 0.4, first)
	_yaw = lerpf(_yaw, chest_yaw, second)
	_lean = lerpf(_lean, lean, second)
	_roll = lerpf(_roll, roll, second)
	_look = _look.lerp(Vector3(look_pitch, look_yaw, look_roll), last)
	var arms := _near(HAND_RATE * quick, delta)
	for i in 2:
		_free[i] = _free[i].lerp(hands[i], arms)


func _hold_trunk() -> void:
	var high: float = size.hip.y
	var at := Vector3(_aside.x, high - _low, _aside.z)
	hips = Transform3D(Basis.from_euler(Vector3(-_hip_lean, _hip_yaw, _hip_roll)), at)
	if loose < 0.5:
		# As low as the feet on the ground need it.
		for i in 2:
			if feet.down[i]:
				var ankle := _ankle(i)
				var joint := hips * _hip(i)
				var flat := Vector2(ankle.x - joint.x, ankle.z - joint.z).length()
				var leg: float = (size.thigh + size.shin) * STRAIGHT
				var most := ankle.y + sqrt(maxf(leg * leg - flat * flat, 0.01))
				if joint.y > most:
					hips.origin.y -= joint.y - most
		if size.has("rim"):
			var rim: Vector2 = size.rim
			var tips := sqrt(maxf(0.0, 1.0 - hips.basis.y.y * hips.basis.y.y))
			hips.origin.y = maxf(hips.origin.y, CLEAR_M + rim.y + rim.x * tips)
	var foot := hips * Vector3(0.0, size.chest, 0.0)
	torso = Transform3D(Basis(Vector3.UP, _yaw), foot)
	chest = Transform3D(Basis.from_euler(Vector3(-_lean, _yaw, _roll)), foot)
	# It takes most of the lean and all of the turn back: whoever works looks ahead.
	head = Transform3D(Basis.from_euler(Vector3(-_lean * 0.2 + _look.x, _look.y, _roll * 0.25 + _look.z)), chest * Vector3(0.0, size.head, 0.0))
	lay("Hips", hips)
	lay("Chest", chest)
	lay("Head", head)


func _hold_tool(delta: float) -> void:
	_tool = _tool.interpolate_with(tool, _near(HAND_RATE * quick, delta))
	held = torso * _tool
	holds[0] = held.origin
	holds[1] = held * Vector3(0.0, 0.0, -hand_m)
	along[0] = held.basis.x
	along[1] = -held.basis.z


func _hip(i: int) -> Vector3:
	return Vector3(size.hip.x * (2 * i - 1), -0.02, 0.0)


func shoulder(i: int) -> Vector3:
	return chest * Vector3(size.shoulder.x * (2 * i - 1), size.shoulder.y, 0.0)


# The foot in the root's metres.
func _foot(i: int) -> Transform3D:
	var under := root.affine_inverse()
	var stands := Transform3D(under.basis * Basis(Vector3.UP, feet.yaw[i]), under * feet.spot[i])
	if loose > 0.0:
		var hangs := Transform3D(hips.basis * Basis(Vector3.RIGHT, -0.5), _over_the_floor(hips * dangles[i], 0.10))
		stands = stands.interpolate_with(hangs, loose) if loose < 1.0 else hangs
	# It turns over its toe when the heel comes up, and over the heel while the toe is up: neither goes into the ground.
	var tips := Basis(Vector3.RIGHT, -feet.heel[i])
	var edge := Vector3(0.0, 0.0, -TOE_M if feet.heel[i] > 0.0 else HEEL_M)
	return Transform3D(stands.basis.orthonormalized() * tips, stands * (edge - tips * edge))


func _over_the_floor(p: Vector3, by: float) -> Vector3:
	var there := root * p
	there.y = maxf(there.y, floor_y + by)
	return root.affine_inverse() * there


func _ankle(i: int) -> Vector3:
	return _foot(i) * ANKLE


func _leg(i: int) -> void:
	var foot := _foot(i)
	if loose <= 0.0 and feet.down[i]:
		if _in_air[i]:
			# It stands where the leg has come to, and is not pulled to where it was wanted.
			var off := root.basis * (_swing_leg(i, foot, true) * ANKLE - foot * ANKLE)
			feet.spot[i] += Vector3(off.x, 0.0, off.z)
			foot = _foot(i)
		_in_air[i] = false
		foot = _swing_leg(i, foot, false)
	else:
		_in_air[i] = true
		foot = _swing_leg(i, foot, true)
	_went[i] = feet.spot[i]
	lay("Foot" + SIDES[i], foot)


# Lays thigh and shin for a foot that is wanted there, and gives where the foot is then. `free` when nothing holds it.
func _swing_leg(i: int, foot: Transform3D, free: bool) -> Transform3D:
	var wanted := foot
	var from := hips * _hip(i)
	var to := foot * ANKLE
	var near: float = FOLDS * (size.thigh + size.shin)
	if (loose > 0.0 or feet.flying) and from.distance_to(to) < near:
		var gives := (to - from).normalized() * near - (to - from)
		foot.origin += gives
		to += gives
	var way := (to - from).normalized()
	# A knee turns about a pin across the hips, the toes a little outwards.
	var pin := across(hips.basis * Vector3(1.0, 0.0, 0.18 * (2 * i - 1)), way)
	var knee := bend(from, to, size.thigh, size.shin, pin.cross(way))
	var thigh := bone(from, knee, pin)
	var shin := bone(knee, to, pin)
	var bent := thigh.basis.inverse() * shin.basis
	var tread := shin.basis.inverse() * foot.basis
	thigh.basis = _joint("Thigh" + SIDES[i], hips.basis, hips.basis.inverse() * thigh.basis, LEG_RATE, free)
	shin.origin = thigh * Vector3(0.0, -size.thigh, 0.0)
	shin.basis = _joint("Shin" + SIDES[i], thigh.basis, bent, KNEE_RATE, free)
	foot.basis = _joint("Foot" + SIDES[i], shin.basis, tread, END_RATE, free)
	lay("Thigh" + SIDES[i], thigh)
	lay("Shin" + SIDES[i], shin)
	# A foot in the air goes with the leg, and so does one that is farther off than the leg is long.
	if free or shin.origin.distance_to(to) > size.shin:
		foot.origin = shin * Vector3(0.0, -size.shin, 0.0) - foot.basis * ANKLE
		if loose <= 0.0:
			# One that comes late is not dragged along the ground, by the toe or by the heel.
			var late := Vector2(foot.origin.x - wanted.origin.x, foot.origin.z - wanted.origin.z).length()
			# Nor is one that steps round under a body that turns on the spot.
			if not feet.walking:
				var goes := feet.spot[i] - _went[i]
				late = maxf(late, Vector2(goes.x, goes.z).length())
			foot.origin.y += maxf(0.0, _sole(wanted) + minf(late, LATE_M) - _sole(foot))
	return foot


# How high the lower end of a boot is.
static func _sole(foot: Transform3D) -> float:
	return minf((foot * Vector3(0.0, 0.0, -TOE_M)).y, (foot * Vector3(0.0, 0.0, HEEL_M)).y)


# How a part of a limb is turned, `to` against the part `before` it. While nothing holds the limb, its joint turns no faster than
# muscles take it, whatever is asked of it.
func _joint(part: String, before: Basis, to: Basis, rate: float, free: bool) -> Basis:
	var want := to.get_rotation_quaternion()
	if free and _turned.has(part):
		var turn := _turned[part].angle_to(want)
		var most := rate * _delta
		if turn > most:
			want = _turned[part].slerp(want, most / turn)
	_turned[part] = want
	return before * Basis(want)


func _arm(i: int) -> void:
	var side := 2 * i - 1
	var from := shoulder(i)
	var to := torso * _free[i]
	if loose > 0.0:
		to = _over_the_floor(to, 0.08)
		if size.has("rim"):
			# Not through the belly to get off the floor, but beside it.
			var beside := torso.affine_inverse() * to
			var off := Vector2(beside.x, beside.z)
			var most: float = size.rim.x + BESIDE_M
			if off.length() < most:
				off = off.normalized() * most
				to = torso * Vector3(off.x, beside.y, off.y)
	var bar := chest.basis.x
	var out: Vector3 = size.get("elbow", ELBOW)
	var hold := smoothstep(0.0, 1.0, grips[i])
	if hold > 0.0:
		to = to.lerp(holds[i], hold)
		bar = bar.slerp(along[i].normalized(), hold) if bar.dot(along[i]) > -0.9 else along[i].normalized()
	var way := (to - from).normalized()
	if hold < 1.0:
		to = from + way * maxf(from.distance_to(to), NEAREST_M)
	var wrist := to - way * WRIST_M
	var pin := across(chest.basis * Vector3(out.x, out.y * side, out.z * side), way)
	var elbow := bend(from, wrist, size.upper, size.fore, way.cross(pin))
	var back := (elbow - to).normalized()
	var z := (back - bar * back.dot(bar)).normalized()
	var hand := Transform3D(Basis(bar, z.cross(bar), z), to)
	wrist = to + z * WRIST_M * 0.55 + back * WRIST_M * 0.45
	way = (wrist - from).normalized()
	pin = across(pin, way)
	elbow = bend(from, wrist, size.upper, size.fore, way.cross(pin))
	var upper := bone(from, elbow, pin)
	var fore := bone(elbow, wrist, pin)
	var bent := upper.basis.inverse() * fore.basis
	var turns := fore.basis.inverse() * hand.basis
	var palm := hand.basis.inverse() * (wrist - to)
	var free := hold < 1.0
	upper.basis = _joint("Upper" + SIDES[i], chest.basis, chest.basis.inverse() * upper.basis, ARM_RATE, free)
	fore.origin = upper * Vector3(0.0, -size.upper, 0.0)
	fore.basis = _joint("Fore" + SIDES[i], upper.basis, bent, ELBOW_RATE, free)
	hand.basis = _joint("Hand" + SIDES[i], fore.basis, turns, END_RATE, free)
	if free:
		hand.origin = fore * Vector3(0.0, -size.fore, 0.0) - hand.basis * palm
	lay("Upper" + SIDES[i], upper)
	lay("Fore" + SIDES[i], fore)
	lay("Hand" + SIDES[i], hand)


# The part of a pin that stands across `way`. Which way a joint bends hangs on it alone, so no limb turns over at once.
static func across(pin: Vector3, way: Vector3) -> Vector3:
	return (pin - way * pin.dot(way)).normalized()


# Where the middle joint of a limb is that reaches from `from` to `to` and bends towards `out`.
static func bend(from: Vector3, to: Vector3, upper: float, lower: float, out: Vector3) -> Vector3:
	var way := to - from
	var far := clampf(way.length(), absf(upper - lower) + 0.01, (upper + lower) * 0.9995)
	way = way.normalized()
	var beside := (out - way * out.dot(way)).normalized()
	var on := (far * far + upper * upper - lower * lower) / (2.0 * far)
	return from + way * on + beside * sqrt(maxf(upper * upper - on * on, 0.0))


# A piece that hangs down from its joint, laid from `from` towards `to`.
static func bone(from: Vector3, to: Vector3, right: Vector3) -> Transform3D:
	var up := (from - to).normalized()
	var x := (right - up * right.dot(up)).normalized()
	return Transform3D(Basis(x, up, x.cross(up)), from)


# What hangs from it comes late and swings on.
func _swing(delta: float) -> void:
	if not (_laid.has("Lamp") or _laid.has("Skirt")):
		return
	var pull := root.basis.inverse() * _speed
	var beat := sin(TAU * feet.phase) if feet.walking else 0.0
	var wanted := Vector2(clampf(pull.z * 0.035, -0.45, 0.45), clampf(-pull.x * 0.035, -0.45, 0.45) + beat * 0.12)
	var part := minf(delta, 0.03)
	_lamp_swing += ((wanted - _lamp_tilt) * LAMP_STIFF - _lamp_swing * LAMP_DAMP) * part
	_lamp_tilt = (_lamp_tilt + _lamp_swing * part).limit_length(0.9)
	if _laid.has("Lamp"):
		lay("Lamp", Transform3D(Basis.from_euler(Vector3(_lamp_tilt.x, 0.0, _lamp_tilt.y)), chest * Vector3(size.lamp)))
	if _laid.has("Skirt"):
		lay("Skirt", Transform3D(Basis.from_euler(Vector3(_lamp_tilt.x * 0.2 - _hip_lean * 0.3, _hip_yaw, _lamp_tilt.y * 0.45 + _hip_roll * 0.5)), hips * Vector3(0.0, size.chest - 0.02, 0.0)))


# Rows of [seconds, value, value ...] to values at `t`, without a corner at any row.
static func keyed(rows: Array, t: float, into: PackedFloat32Array) -> void:
	var last := rows.size() - 1
	var n := 0
	var a: Array = rows[0]
	var b: Array = rows[1]
	while n < last - 1 and t > b[0]:
		n += 1
		a = b
		b = rows[n + 1]
	var long: float = b[0] - a[0]
	var u: float = clampf((t - a[0]) / long, 0.0, 1.0)
	for k in into.size():
		var from: float = a[k + 1]
		var to: float = b[k + 1]
		var leaves := 0.0 if n == 0 else _slope(rows[n - 1], a, b, k + 1) * long
		var arrives := 0.0 if n == last - 1 else _slope(a, b, rows[n + 2], k + 1) * long
		var uu := u * u
		var uuu := uu * u
		into[k] = from * (2.0 * uuu - 3.0 * uu + 1.0) + leaves * (uuu - 2.0 * uu + u) + to * (3.0 * uu - 2.0 * uuu) + arrives * (uuu - uu)


# How fast a value goes through a row. Where it turns round there it stands, so that nothing swings past a row.
static func _slope(a: Array, b: Array, c: Array, k: int) -> float:
	var before: float = (b[k] - a[k]) / (b[0] - a[0])
	var after: float = (c[k] - b[k]) / (c[0] - b[0])
	if before * after <= 0.0:
		return 0.0
	return 2.0 * before * after / (before + after)
