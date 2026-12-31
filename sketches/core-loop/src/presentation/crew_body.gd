extends RefCounted
# Somebody on two legs, put together from the pieces of a model whose origins lie in its joints
# (tools/blender/world_four/build_world4_crews.py). Whoever draws them says how the body is held and what the hands hold; this
# finds knees and elbows, keeps the head level and lets each part follow the one before it a little later.
# Angles: yaw to the left, lean forward and roll to the left are positive.

const TwoFeet := preload("res://src/presentation/two_feet.gd")

const SIDES := ["L", "R"]
const PARTS := ["Hips", "Chest", "Head"]
const LIMBS := ["Thigh", "Shin", "Upper", "Fore", "Hand", "Foot"]
# From the ball of the foot to the ankle, and from what a hand holds to its wrist.
const ANKLE := Vector3(0.0, 0.15, 0.13)
const WRIST_M := 0.15
# A free hand comes no nearer to its shoulder than this: an elbow does not fold flat.
const NEAREST_M := 0.36
# The pin of the right elbow, seen from the chest: the arm never points along it. The left one is its mirror.
const ELBOW := Vector3(0.85, 0.40, -0.35)
# A leg in the air folds up to this share of its length, the knee bent by 110 degrees.
const FOLDS := 0.57
# Radians a second.
const LIMB_RATE := 33.0
# A leg is never quite straight.
const STRAIGHT := 0.992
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
# the foot of the chest. `chest` and `head` are heights over the hips' origin and over the chest's.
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
var _nodes: Dictionary[String, Node3D] = {}
var _hang: Array[Node3D] = []
var _bell: Node3D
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
	for part: String in PARTS:
		_take(model, prefix, part, on)
	for part: String in LIMBS:
		for l: String in SIDES:
			_take(model, prefix, part + l, on)
	for part: String in ["Lamp", "Skirt", "Shovel", "Load"]:
		if model.find_child("%s_%s" % [prefix, part], true, false) != null:
			_take(model, prefix, part, on)
	model.free()


func _take(model: Node3D, prefix: String, part: String, on: Node3D) -> void:
	var piece: Node3D = model.find_child("%s_%s" % [prefix, part], true, false)
	piece.owner = null
	piece.get_parent().remove_child(piece)
	on.add_child(piece)
	_nodes[part] = piece


func piece(part: String) -> Node3D:
	return _nodes.get(part)


# How fast it goes, smoothed, in the metres it walks in.
func velocity() -> Vector3:
	return _speed


func stand_at(at: Vector3, face: float, ground: Callable) -> void:
	root = Transform3D(Basis(Vector3.UP, face).scaled(Vector3.ONE * tall), at)
	_was = at
	_speed = Vector3.ZERO
	feet.place(at, face, size.rests, ground)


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
	var first := _near(HIPS_RATE * quick, delta)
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
	var foot := hips * Vector3(0.0, size.chest, 0.0)
	torso = Transform3D(Basis(Vector3.UP, _yaw), foot)
	chest = Transform3D(Basis.from_euler(Vector3(-_lean, _yaw, _roll)), foot)
	# It takes most of the lean and all of the turn back: whoever works looks ahead.
	head = Transform3D(Basis.from_euler(Vector3(-_lean * 0.2 + _look.x, _look.y, _roll * 0.25 + _look.z)), chest * Vector3(0.0, size.head, 0.0))
	_nodes["Hips"].transform = hips
	_nodes["Chest"].transform = chest
	_nodes["Head"].transform = head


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
	var hangs: bool = loose > 0.0 or not feet.down[i]
	# Close to the ground it has to be where it lifts and where it comes down.
	var hurry := 1.0 if loose > 0.0 or feet.flying else 1.0 + 0.7 * maxf(1.0 - smoothstep(0.05, 0.25, feet.air(i)), smoothstep(0.55, 0.85, feet.air(i)))
	var low := foot.origin.y
	if hangs:
		foot.basis = _no_faster("Foot" + SIDES[i], foot.basis, hurry)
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
	if hangs:
		thigh.basis = _no_faster("Thigh" + SIDES[i], thigh.basis, hurry)
		knee = thigh * Vector3(0.0, -size.thigh, 0.0)
	var shin := bone(knee, to, pin)
	if hangs:
		shin.basis = _no_faster("Shin" + SIDES[i], shin.basis, hurry)
	_nodes["Thigh" + SIDES[i]].transform = thigh
	_nodes["Shin" + SIDES[i]].transform = shin
	# A foot in the air goes with the leg, and so does one that is farther off than the leg is long.
	if hangs or knee.distance_to(to) > size.shin:
		foot.origin += shin * Vector3(0.0, -size.shin, 0.0) - to
		if loose <= 0.0:
			foot.origin.y = maxf(foot.origin.y, low)
	_nodes["Foot" + SIDES[i]].transform = foot


# A limb that nothing holds turns no faster than muscles take it, whatever is asked of it: seen from the body.
func _no_faster(part: String, to: Basis, hurry := 1.0) -> Basis:
	var was := _nodes[part].basis.get_rotation_quaternion()
	var want := to.get_rotation_quaternion()
	var turn := was.angle_to(want)
	var most := LIMB_RATE * _delta * hurry
	return to if turn <= most else Basis(was.slerp(want, most / turn))


func _arm(i: int) -> void:
	var side := 2 * i - 1
	var from := shoulder(i)
	var to := torso * _free[i]
	if loose > 0.0:
		to = _over_the_floor(to, 0.08)
	var bar := chest.basis.x
	var hold := smoothstep(0.0, 1.0, grips[i])
	if hold > 0.0:
		to = to.lerp(holds[i], hold)
		bar = bar.slerp(along[i].normalized(), hold) if bar.dot(along[i]) > -0.9 else along[i].normalized()
	var way := (to - from).normalized()
	if hold < 1.0:
		to = from + way * maxf(from.distance_to(to), NEAREST_M)
	var wrist := to - way * WRIST_M
	var pin := across(chest.basis * Vector3(ELBOW.x, ELBOW.y * side, ELBOW.z * side), way)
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
	if hold < 1.0:
		upper.basis = _no_faster("Upper" + SIDES[i], upper.basis)
		fore.origin = upper * Vector3(0.0, -size.upper, 0.0)
		fore = bone(fore.origin, wrist, pin)
		fore.basis = _no_faster("Fore" + SIDES[i], fore.basis)
		hand.basis = _no_faster("Hand" + SIDES[i], hand.basis)
		hand.origin += fore * Vector3(0.0, -size.fore, 0.0) - wrist
	_nodes["Upper" + SIDES[i]].transform = upper
	_nodes["Fore" + SIDES[i]].transform = fore
	_nodes["Hand" + SIDES[i]].transform = hand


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
	if not (_nodes.has("Lamp") or _nodes.has("Skirt")):
		return
	var pull := root.basis.inverse() * _speed
	var beat := sin(TAU * feet.phase) if feet.walking else 0.0
	var wanted := Vector2(clampf(pull.z * 0.035, -0.45, 0.45), clampf(-pull.x * 0.035, -0.45, 0.45) + beat * 0.12)
	var part := minf(delta, 0.03)
	_lamp_swing += ((wanted - _lamp_tilt) * LAMP_STIFF - _lamp_swing * LAMP_DAMP) * part
	_lamp_tilt = (_lamp_tilt + _lamp_swing * part).limit_length(0.9)
	if _nodes.has("Lamp"):
		_nodes["Lamp"].transform = Transform3D(Basis.from_euler(Vector3(_lamp_tilt.x, 0.0, _lamp_tilt.y)), head * Vector3(size.lamp))
	if _nodes.has("Skirt"):
		_nodes["Skirt"].transform = Transform3D(Basis.from_euler(Vector3(_lamp_tilt.x * 0.2 - _hip_lean * 0.3, _hip_yaw, _lamp_tilt.y * 0.45 + _hip_roll * 0.5)), hips * Vector3(0.0, size.chest - 0.02, 0.0))


# Rows of [seconds, value, value ...] to values at `t`, without a corner at any row.
static func keyed(rows: Array, t: float, into: PackedFloat32Array) -> void:
	var last := rows.size() - 1
	var n := 0
	while n < last - 1 and t > (rows[n + 1] as Array)[0]:
		n += 1
	var a: Array = rows[n]
	var b: Array = rows[n + 1]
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
