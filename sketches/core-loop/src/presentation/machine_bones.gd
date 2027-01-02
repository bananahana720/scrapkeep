# The two loops of a machine's pose: mix it between the pose it comes from and the one it goes to, then put what it
# does by itself on top and set its bones. MachinePoserNative in native/horde_stepper/machine_poser.inc does the same
# ten times as fast and takes this one's place where the library has it. A change belongs in both, and
# machine_bones_native_test holds them against each other.
extends RefCounted

const WINDS := 1
const STRIKES := 2
const HAULS := 4
const PLANTED := 8
const RED := 16
const HUNG := 32
const REELS := 64

# In all that its feet stay on the ground: it gives that back this fast in any other pose.
const UNPLANT := 0.8
const PLANT := 8.0
# The blow: seconds to get there, how long before the hit its foot sets off for each unit of the machine's weight, and
# how much later than the foot the tool sets off in what throws, which has its blow behind it by then.
const STRIKE_S := 0.06
const LEAD_S := 0.024
const FOLLOW_S := 0.03
# In any other move the outermost part starts so late, as a share of the move, and all are there at its end.
const TRAIL := 0.3
# And so far behind the foot it climbs the ratchet, as a share of the warning.
const CLIMB_TRAIL := 0.06
# There, a part swings on by this share of its way and back, once in so many seconds for each unit of weight. One that
# comes down on the ground cannot go through it: it jumps instead.
const SWING_ON := 0.09
const SWING_ON_S := 0.034
const SWING_FADE := 16.0
# A wind-up goes up a ratchet: each tooth is a quick pull and a short stop.
const TEETH := 5.0
const PULL := 0.5
const COCKED := 0.9
# A kind that throws has a pose "release". So far along the wind-up its arm starts up from behind,
# and it gets there in the tick in which the shot leaves.
const SWING_AT := 0.86
const WING_BEAT := 0.11
const WING_RATE := 4.2
const TAIL_WAVE := 0.26
const TAIL_RATE := 6.0
const SHUFFLE_RATE := 4.4
const SHUFFLE_ROLL := 0.13
const SHUFFLE_YAW := 0.14
const SHUFFLE_HOP := 0.15
const SHUFFLE_LAG_ROLL := 0.24
const SHUFFLE_LAG_PITCH := 0.11
# Landed badly, it reels from side to side this often, less each time.
const REEL_S := 0.8
const REEL_TIMES := 2.0
const REEL := 0.24
const TREMBLE := 0.010
const STRAIN := 0.045
const STRAIN_LIFT := 0.1
# What stands on springs leans this much more than the wagon under it.
const SPRUNG := 2.3

# For a test that wants this one though the library has the other.
static var script_only := false

var _row: Dictionary
var _facts: Dictionary
# In the order of the row.
var _poses: Array
var _skeleton: Skeleton3D
var _off := PackedVector3Array()
var _rot: Array[Quaternion] = []
var _from_off := PackedVector3Array()
var _from_rot: Array[Quaternion] = []
# Where the wind-up has it, before the first parts set off for the blow.
var _wound_off := PackedVector3Array()
var _wound_rot: Array[Quaternion] = []
var _wheels := PackedFloat32Array()
# How far its enemy has moved a part from its place, and what it moves by itself: [turn, shift]. Both by bone.
var _slides: Dictionary[int, Vector3] = {}
var _stirs: Dictionary[int, Array] = {}
var _goal: Array
var _near: Array
var _top: Array
var _struck: Array
var _flags := 0
var _reach := 1.0
var _progress := 0.0
var _beat := 0.0
var _led := false
var _throws_at := 1.0
var _motion := 1.0


static func reset_for_tests() -> void:
	script_only = false


# What sets the bones of one machine: this, or the same out of the library.
static func of(row: Dictionary, skeleton: Skeleton3D) -> Object:
	if not script_only and ClassDB.class_exists(&"MachinePoserNative") and OS.get_environment("HORDE_NATIVE") != "0":
		var fast: Object = ClassDB.instantiate(&"MachinePoserNative")
		var scene: PackedScene = row.scene
		var id := scene.get_instance_id()
		if not row.has("packed"):
			row["packed"] = true
			fast.call(&"define", id, _packed(row))
		fast.call(&"begin", id, skeleton.get_instance_id())
		return fast
	var bones: Object = (load("res://src/presentation/machine_bones.gd") as GDScript).new()
	bones.call(&"_begin", row, skeleton)
	return bones


# The facts of a kind in the order in which define() in machine_poser.inc reads them. `row.moves` are the facts that
# machine_body.gd knows by the kind's name.
static func _packed(row: Dictionary) -> PackedFloat64Array:
	var moves: Dictionary = row.moves
	var names: PackedStringArray = row.names
	var feet: Array = row.feet
	var all_poses: Dictionary = row.poses
	var out: Array = [names.size(), feet.size(), all_poses.size(), row.root]
	for part: String in ["sway", "sprung", "head", "give", "whirl", "reel", "spin"]:
		out.append(moves[part])
	for is_so: String in ["hoisted", "throws", "shuffles", "prop", "lamp"]:
		out.append(1.0 if moves[is_so] else 0.0)
	out.append_array([row.trail, row.weight])
	for i in names.size():
		var waits: Array = moves.waits[i]
		out.append_array(_three(row.origins[i]) + _four(row.into[i]) + _four(row.own[i]))
		out.append_array([row.rolls[i], row.late[i], row.lands[i], moves.parts[i], moves.nth[i], moves.wing[i], moves.tail[i], 0.0 if waits.is_empty() else 1.0])
		out.append_array(_three(Vector3.UP) + [0.0, 1.0] if waits.is_empty() else _three(waits[0]) + [waits[1], waits[2]])
	for foot: Array in feet:
		var joints: Array = foot[3]
		out.append_array([foot[0]] + _three(foot[1]) + [foot[2], joints.size()])
		for joint: Array in joints:
			out.append_array([joint[0]] + _three(joint[1]))
	for pose: Array in all_poses.values():
		for i in names.size():
			out.append_array(_three(pose[0][i]) + _four(pose[1][i]))
	return PackedFloat64Array(out)


static func _three(at: Vector3) -> Array:
	return [at.x, at.y, at.z]


static func _four(q: Quaternion) -> Array:
	return [q.x, q.y, q.z, q.w]


func _begin(row: Dictionary, skeleton: Skeleton3D) -> void:
	_row = row
	_facts = row.moves
	var all_poses: Dictionary = row.poses
	_poses = all_poses.values()
	_skeleton = skeleton
	settle(0)


# Straight to this pose, with nothing left over.
func settle(pose: int) -> void:
	var rest: Array = _poses[pose]
	var off: PackedVector3Array = rest[0]
	var rot: Array[Quaternion] = rest[1]
	_off = off.duplicate()
	_rot = rot.duplicate()
	_from_off = _off.duplicate()
	_from_rot = _rot.duplicate()
	_wound_off = _off.duplicate()
	_wound_rot = _rot.duplicate()
	var _sized := _wheels.resize(_off.size())
	_wheels.fill(0.0)
	_stirs.clear()


# The poses that aim() mixes, by their place in the row: where it goes, where its wind-up or its haul starts from, the
# top of its throw, and its blow. And what kind of pose it is.
func poses(goal: int, near: int, top: int, blow: int, flags: int) -> void:
	_goal = _poses[goal]
	_near = _poses[near]
	_top = _poses[top]
	_struck = _poses[blow]
	_flags = flags


# The next pose starts from where it stands now, or from where its wind-up had it.
func leave(wound: bool) -> void:
	_from_off = _wound_off.duplicate() if wound else _off.duplicate()
	_from_rot = _wound_rot.duplicate() if wound else _rot.duplicate()


# What it whirls has gone round this far, and from here on tips over forward with the mast. Seen from the front it is
# the same either way round.
func tip_over(whirl: float) -> void:
	var hang: int = _facts.whirl
	_from_rot[hang] = _from_rot[hang] * Quaternion(Vector3.BACK, whirl) * Quaternion(Vector3.UP, PI)


# Wheels turn with the ground they cover. Those in the air spin by themselves.
func drive(went: float, spins: float, all_loose: bool, loose: int) -> void:
	for i in _wheels.size():
		if _row.rolls[i] > 0.0:
			var turned: float = spins if all_loose or i == loose else went / _row.rolls[i]
			_wheels[i] = fposmod(_wheels[i] + turned, TAU)


func turn(bone: int, angle: float) -> void:
	if bone >= 0:
		_wheels[bone] = angle


func slide(bone: int, off: Vector3) -> void:
	_slides[bone] = off


func stir(bone: int, turned: Quaternion, shift: Vector3) -> void:
	_stirs[bone] = [turned, shift]


# How far along the wind-up is, as the ratchet shows it, for a part that moves so late.
func _pull(late: float) -> float:
	var trail: float = CLIMB_TRAIL * _row.trail
	var cocked := COCKED * _throws_at * (SWING_AT if _row.throws else 1.0) - trail
	var teeth := clampf((_progress - trail * late) / cocked, 0.0, 1.0) * TEETH
	return (floorf(teeth) + smoothstep(0.0, PULL, fposmod(teeth, 1.0))) / TEETH


# How far a part that moves so late is on its way into the blow. 1 is there, and past it it swings on.
func _blow(late: float, lands: bool) -> float:
	var from := -LEAD_S * float(_row.weight) * (1.0 - late) if _led else FOLLOW_S * late * float(_row.trail)
	var there: float = STRIKE_S * sqrt(late) if _led else from + STRIKE_S
	if _beat < there:
		var way := clampf((_beat - from) / (there - from), 0.0, 1.0)
		return way * way
	var on := _beat - there
	var swing: float = _row.trail * SWING_ON * sin(on / (SWING_ON_S * float(_row.weight)) * TAU) * exp(-SWING_FADE * on) * _motion
	return 1.0 - absf(swing) if lands else 1.0 + swing


func aim(reach: float, progress: float, beat: float, led: bool, tug: float, throws_at: float, motion: float) -> void:
	_reach = reach
	_progress = progress
	_beat = beat
	_led = led
	_throws_at = throws_at
	_motion = motion
	var winds := (_flags & WINDS) != 0
	var throws: bool = winds and _row.throws
	var trail: float = _row.trail
	var near_off: PackedVector3Array = _near[0]
	var near_rot: Array[Quaternion] = _near[1]
	for i in _off.size():
		var late: float = _row.late[i]
		var off: Vector3 = _goal[0][i]
		var rot: Quaternion = _goal[1][i]
		if winds:
			var pull := _pull(late)
			off = near_off[i].lerp(off, pull)
			rot = near_rot[i].slerp(rot, pull)
		elif _flags & HAULS:
			off = near_off[i].lerp(off, 1.0 - tug)
			rot = near_rot[i].slerp(rot, 1.0 - tug)
		if throws:
			# The whole swing is over in the tick in which the shot leaves, and the wagon under it is there first.
			var from := lerpf(SWING_AT, 1.0, 0.4 * late * trail)
			var swing := clampf((_progress - from) / (lerpf(SWING_AT, 1.0, 1.0 - 0.5 * (1.0 - late) * trail) - from), 0.0, 1.0)
			off = off.lerp(_top[0][i], swing * swing)
			rot = rot.slerp(_top[1][i], swing * swing)
		var mix := _blow(late, _row.lands[i] > 0) if _flags & STRIKES else smoothstep(TRAIL * trail * late, 1.0 - TRAIL * trail * (1.0 - late), _reach)
		_off[i] = _from_off[i].lerp(off, mix)
		_rot[i] = _from_rot[i].slerp(rot, mix)
		if winds:
			_wound_off[i] = _off[i]
			_wound_rot[i] = _rot[i]
			if _led:
				var sets_off := _blow(late, false)
				_off[i] = _off[i].lerp(_struck[0][i], sets_off)
				_rot[i] = _rot[i].slerp(_struck[1][i], sets_off)


# Sets every bone. Gives back how far the machine is lifted so that its feet stay on the ground.
func write(reach: float, motion: float, clock: float, clip_time: float, speed: float, lean: Vector2, head: Vector2, askew: Quaternion,
		strain: float, waits: float, give: float, whirl: float, lag: float, reeled: float, spin: float, planted: float, tick: float) -> float:
	_reach = reach
	_motion = motion
	var root: int = _row.root
	var winds := (_flags & WINDS) != 0
	var drives := absf(speed) > 0.25 and not winds and not _flags & STRIKES
	var moving_flat := drives and not _flags & HUNG
	var prop_walk: bool = _facts.prop and moving_flat
	var lamp_walk: bool = _facts.lamp and moving_flat
	var gait := clampf(absf(speed) / 3.8, 0.0, 1.35) * motion if _facts.shuffles and drives else 0.0
	var flat_gait := clampf(absf(speed) / 3.4, 0.0, 1.2) * motion if (prop_walk or lamp_walk) else 0.0
	var beat := fposmod(clock * SHUFFLE_RATE, TAU)
	var step_side := tanh(sin(beat) * 3.5)
	var step_lift := pow(absf(cos(beat)), 0.7)
	var lag_side := tanh(sin(beat - 0.85) * 3.2)
	# Prop crew: ~1 short flat shove per second (zero roll/hop); roof load lags behind & pitches back 4-6 deg.
	var shove_phase := fposmod(clock * 1.05, 1.0)
	var shove_push := (1.0 - exp(-shove_phase * 8.0)) * (1.0 - shove_phase) * 0.16 * flat_gait if prop_walk else 0.0
	var roof_lag := sin(maxf(0.0, shove_phase - 0.14) * TAU) * deg_to_rad(5.0) * flat_gait if prop_walk else 0.0
	# Lamp swarm: lamp nods & 3-phase turn-taking sway (arms/heads 120 deg apart; feet stay grounded).
	var lamp_cycle := clock * 5.2
	var beats := (0.0 if _flags & RED else 1.0) * motion
	for i in _off.size():
		var off := _off[i]
		var rot := _rot[i]
		var part: int = _facts.parts[i]
		if i == root:
			var shake := 0.0
			if winds:
				shake = TREMBLE * _reach * sin(clock * 70.0) * motion
			if _flags & REELS and clip_time < REEL_S:
				shake += REEL * sin(clip_time / REEL_S * REEL_TIMES * TAU) * (1.0 - clip_time / REEL_S) * motion
			if strain > 0.0:
				shake += STRAIN * strain * sin(clock * 34.0) * motion
				off.y += STRAIN_LIFT * strain * motion
			if gait > 0.0:
				rot = Quaternion(Vector3.UP, step_side * SHUFFLE_YAW * gait) * Quaternion(Vector3.RIGHT, lean.x + (step_lift - 0.5) * 0.08 * gait) * Quaternion(Vector3.BACK, lean.y + shake + step_side * SHUFFLE_ROLL * gait) * rot
				off.y += step_lift * SHUFFLE_HOP * gait
			elif prop_walk:
				# Picture-only flat shove on the skids: no roll, no vertical hop.
				off.z -= shove_push
				rot = Quaternion(Vector3.RIGHT, lean.x * 0.25) * Quaternion(Vector3.BACK, shake) * rot
			elif lamp_walk:
				var leg_turn := sin(lamp_cycle) * 0.07 * flat_gait
				var leg_push := absf(cos(lamp_cycle * 1.5)) * 0.06 * flat_gait
				off.z -= leg_push
				rot = Quaternion(Vector3.UP, leg_turn) * Quaternion(Vector3.RIGHT, lean.x * 0.35 + sin(lamp_cycle * 1.5) * 0.025 * flat_gait) * Quaternion(Vector3.BACK, shake + cos(lamp_cycle) * 0.022 * flat_gait) * rot
			else:
				var jolt := sin(clock * 23.0) * minf(absf(speed), 8.0) * 0.0016 * motion
				rot = Quaternion(Vector3.RIGHT, lean.x + jolt) * Quaternion(Vector3.BACK, lean.y + shake) * rot
				off.y += absf(jolt) * 1.5
		elif prop_walk and part == 1:
			rot = Quaternion(Vector3.RIGHT, roof_lag) * Quaternion(Vector3.BACK, sin(shove_phase * TAU - 0.6) * deg_to_rad(2.2) * flat_gait) * rot
		elif lamp_walk and part == 2:
			rot = Quaternion(Vector3.RIGHT, sin(lamp_cycle * 1.5 - 0.4) * deg_to_rad(9.0) * flat_gait) * rot
		elif lamp_walk and part == 3:
			var phase: float = lamp_cycle + float(_facts.nth[i]) * TAU / 3.0
			rot = Quaternion(Vector3.RIGHT, sin(phase) * deg_to_rad(8.0) * flat_gait) * Quaternion(Vector3.UP, cos(phase) * deg_to_rad(6.0) * flat_gait) * rot
		elif lamp_walk and part == 4:
			var phase: float = lamp_cycle + float(_facts.nth[i]) * TAU / 3.0 - 0.55
			rot = Quaternion(Vector3.RIGHT, sin(phase) * deg_to_rad(10.0) * flat_gait) * rot
		elif i == _facts.sway and gait > 0.0:
			rot = Quaternion(Vector3.BACK, -lag_side * SHUFFLE_LAG_ROLL * gait) * Quaternion(Vector3.RIGHT, sin(beat * 2.0 - 0.7) * SHUFFLE_LAG_PITCH * gait) * rot
		elif i == _facts.sprung:
			rot = Quaternion(Vector3.RIGHT, lean.x * SPRUNG) * Quaternion(Vector3.BACK, lean.y * SPRUNG) * rot
		elif i == _facts.head:
			rot = Quaternion(Vector3.UP, head.x) * Quaternion(Vector3.RIGHT, head.y) * rot
		var swings: Array = _facts.waits[i]
		if waits > 0.0 and not swings.is_empty():
			rot = Quaternion(swings[0], float(swings[1]) * sin(clock / float(swings[2]) * TAU) * smoothstep(0.0, 1.0, waits) * motion) * rot
		if i == _facts.give and give != 0.0:
			if _facts.hoisted:
				off.y += give
			else:
				rot = Quaternion(Vector3.UP, give) * rot
		if _slides.has(i):
			off += _slides[i]
		if _stirs.has(i):
			rot *= _stirs[i][0]
			off += _stirs[i][1]
		if i == _facts.whirl:
			rot = rot * Quaternion(Vector3.BACK, whirl) * Quaternion(Vector3.RIGHT, lag)
		elif i == _facts.reel:
			rot = Quaternion(Vector3.RIGHT, reeled) * rot
		if spin != 0.0 and i == _facts.spin:
			rot *= Quaternion(Vector3.UP, spin)
		elif _facts.wing[i] != 0.0:
			rot *= Quaternion(Vector3.BACK, WING_BEAT * sin(clock * WING_RATE) * float(_facts.wing[i]) * beats)
		elif _facts.tail[i] >= 0.0:
			rot *= Quaternion(Vector3.UP, TAIL_WAVE * sin(clock * TAIL_RATE - 1.1 * float(_facts.tail[i])) * motion)
		if i == root:
			planted = move_toward(planted, _sunk(off, rot) * (smoothstep(0.0, 1.0, _reach) if winds else 1.0), PLANT * tick) if _flags & PLANTED else maxf(0.0, planted - UNPLANT * tick)
			off.y += planted
		if _wheels[i] != 0.0:
			rot *= Quaternion(Vector3.RIGHT, _wheels[i])
		if i == _facts.head:
			rot = askew * rot
		_skeleton.set_bone_pose_position(i, _row.origins[i] + _row.into[i] * off)
		_skeleton.set_bone_pose_rotation(i, _row.into[i] * rot * _row.own[i])
	return planted


# How deep its lowest foot would be in the ground with its body like this.
func _sunk(off: Vector3, rot: Quaternion) -> float:
	var low := 0.0
	var middle: float = _row.origins[_row.root].y + off.y
	for foot: Array in _row.feet:
		var bone: int = foot[0]
		var at: Vector3 = foot[1]
		if bone != _row.root:
			at += _off[bone]
		for joint: Array in foot[3]:
			var link: int = joint[0]
			var pivot: Vector3 = joint[1]
			at = pivot + _off[link] + _rot[link] * (at - pivot)
		low = minf(low, middle + (rot * at).y - float(foot[2]))
	return -low
