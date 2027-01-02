extends SkeletonModifier3D
# A pilot sitting after work: their own way of sitting and one thing they do now and then, both rows
# of bone rotations, with what they hold. Alive, they also breathe, blink, turn their head to whoever
# is speaking and flick an ear or a tail now and then. With reduced motion only the breath is left.

const Reactions := preload("res://src/presentation/pilot_reactions.gd")
const Palette := preload("res://src/core/palette.gd")

const NODE_NAME := "SeatedPose"
# How far below its own origin a pilot's seat is, at unit scale: what a crate or stool meets.
const SIT_DEPTH := 0.43
# Bone rotations from the rest pose, in degrees. Every pilot shares one skeleton.
const MOVES := {
	"knees": {"spine_01": Vector3(-8, 0, 0), "spine_02": Vector3(-8, 0, 0), "neck": Vector3(3, 0, 0),
		"head": Vector3(5, 0, 0), "upper_arm.L": Vector3(2, 3, 14), "lower_arm.L": Vector3(18, 51, -46),
		"hand.L": Vector3(4, -55, 15), "upper_arm.R": Vector3(2, -3, -14),
		"lower_arm.R": Vector3(18, -51, 46), "hand.R": Vector3(4, 55, -15)},
	"elbow_knee": {"spine_01": Vector3(-11, 4, 0), "spine_02": Vector3(-11, 4, 0), "neck": Vector3(2, 1, 5),
		"head": Vector3(3, 2, 8), "upper_arm.L": Vector3(-12, -6, 9),
		"lower_arm.L": Vector3(26, 40, -40), "hand.L": Vector3(0, -25, 2),
		"upper_arm.R": Vector3(9, 3, 39), "lower_arm.R": Vector3(18, -5, 9),
		"hand.R": Vector3(24, -42, -9)},
	"bowl": {"spine_01": Vector3(-3, 0, 0), "spine_02": Vector3(-3, 0, 0), "neck": Vector3(2, 0, 0),
		"head": Vector3(2, 0, 0), "upper_arm.L": Vector3(-5, -4, -13),
		"lower_arm.L": Vector3(-5, 21, -18), "hand.L": Vector3(5, -5, 6),
		"upper_arm.R": Vector3(-5, 4, 13), "lower_arm.R": Vector3(-5, -21, 18),
		"hand.R": Vector3(5, 5, -6)},
	"sip": {"spine_01": Vector3(-1, 0, 0), "spine_02": Vector3(-1, 0, 0), "neck": Vector3(-2, 0, 0),
		"head": Vector3(-4, 0, 0), "upper_arm.L": Vector3(15, 1, -27),
		"lower_arm.L": Vector3(-38, -7, 14), "hand.L": Vector3(30, 7, -18),
		"upper_arm.R": Vector3(15, -1, 27), "lower_arm.R": Vector3(-38, 7, -14),
		"hand.R": Vector3(30, -7, 18)},
	"wipe": {"spine_01": Vector3(-5, 0, 0), "spine_02": Vector3(-5, 0, 0), "neck": Vector3(-4, -2, 0),
		"head": Vector3(-6, -3, -1), "upper_arm.L": Vector3(-2, 1, 14),
		"lower_arm.L": Vector3(15, 54, -48), "hand.L": Vector3(5, -53, 13),
		"upper_arm.R": Vector3(41, -10, 22), "lower_arm.R": Vector3(-37, 0, -7),
		"hand.R": Vector3(36, 12, 23)},
	"turned": {"spine_01": Vector3(-3, -1, -13), "spine_02": Vector3(-3, -1, -13), "neck": Vector3(1, -1, -10),
		"head": Vector3(2, -2, -15), "upper_arm.L": Vector3(-13, -7, 3),
		"lower_arm.L": Vector3(35, 32, -36), "hand.L": Vector3(-36, -34, 17),
		"upper_arm.R": Vector3(5, -2, 1), "lower_arm.R": Vector3(-1, -63, 53),
		"hand.R": Vector3(9, 61, -3)},
	"talk": {"spine_01": Vector3(-4, 1, -9), "spine_02": Vector3(-4, 1, -9), "neck": Vector3(1, 3, -6),
		"head": Vector3(2, 4, -9), "upper_arm.L": Vector3(-15, -10, 40),
		"lower_arm.L": Vector3(40, 47, -48), "hand.L": Vector3(-2, -55, 25),
		"upper_arm.R": Vector3(8, -1, 17), "lower_arm.R": Vector3(-5, -2, 1),
		"hand.R": Vector3(24, 7, -19)},
	"tinker": {"spine_01": Vector3(-7, 0, 0), "spine_02": Vector3(-7, 0, 0), "neck": Vector3(8, 2, 0),
		"head": Vector3(12, 3, 1), "upper_arm.L": Vector3(3, -1, -16),
		"lower_arm.L": Vector3(11, 28, -27), "hand.L": Vector3(-12, -12, -7),
		"upper_arm.R": Vector3(7, 0, 17), "lower_arm.R": Vector3(11, -27, 26),
		"hand.R": Vector3(-21, 15, 9)},
	"lap": {"neck": Vector3(1, 0, 0), "head": Vector3(1, 0, 0), "upper_arm.L": Vector3(-16, -8, -16),
		"lower_arm.L": Vector3(12, 36, -34), "hand.L": Vector3(-14, -6, -16),
		"upper_arm.R": Vector3(-8, 5, 23), "lower_arm.R": Vector3(7, -33, 30),
		"hand.R": Vector3(-16, 8, 18)},
	"rag": {"spine_01": Vector3(-4, 0, 0), "spine_02": Vector3(-4, 0, 0), "neck": Vector3(5, 0, -2),
		"head": Vector3(7, 1, -4), "upper_arm.L": Vector3(-3, 0, 14),
		"lower_arm.L": Vector3(14, 55, -49), "hand.L": Vector3(5, -53, 13),
		"upper_arm.R": Vector3(1, 2, 18), "lower_arm.R": Vector3(2, -33, 30),
		"hand.R": Vector3(-4, 12, 11)},
	"clasp": {"spine_01": Vector3(-13, 0, 0), "spine_02": Vector3(-13, 0, 0), "neck": Vector3(7, 0, 0),
		"head": Vector3(11, 0, 0), "upper_arm.L": Vector3(10, -2, -33),
		"lower_arm.L": Vector3(-6, 16, -13), "hand.L": Vector3(7, 12, -1),
		"upper_arm.R": Vector3(10, 2, 33), "lower_arm.R": Vector3(-6, -16, 13),
		"hand.R": Vector3(7, -12, 1)},
	"regard": {"spine_01": Vector3(-2, 0, 0), "spine_02": Vector3(-2, 0, 0), "neck": Vector3(6, 1, 3),
		"head": Vector3(8, 2, 5), "upper_arm.L": Vector3(-13, -7, -17),
		"lower_arm.L": Vector3(14, 35, -34), "hand.L": Vector3(-15, -6, -15),
		"upper_arm.R": Vector3(9, -2, 15), "lower_arm.R": Vector3(-16, -15, 11),
		"hand.R": Vector3(34, 4, -8)},
	"splice": {"spine_01": Vector3(-6, 0, 0), "spine_02": Vector3(-6, 0, 0), "neck": Vector3(6, -2, 0),
		"head": Vector3(10, -2, -1), "upper_arm.L": Vector3(0, -1, -11),
		"lower_arm.L": Vector3(9, 30, -29), "hand.L": Vector3(-3, -13, -1),
		"upper_arm.R": Vector3(4, 0, 12), "lower_arm.R": Vector3(9, -28, 27),
		"hand.R": Vector3(-7, 16, 3)},
	"splice_look": {"spine_01": Vector3(-2, 0, 0), "spine_02": Vector3(-2, 0, 0), "neck": Vector3(2, 4, -2),
		"head": Vector3(2, 6, -3), "upper_arm.L": Vector3(8, 0, -21),
		"lower_arm.L": Vector3(-20, 16, -11), "hand.L": Vector3(26, -1, -4),
		"upper_arm.R": Vector3(16, -2, 22), "lower_arm.R": Vector3(-22, -9, 5),
		"hand.R": Vector3(20, 2, 10)},
}
# Pilot: how they sit, then what they do now and then. No two share a move.
const HABITS := {
	"pylon_engineer": ["turned", "talk"],
	"runner_gunner": ["rag", "wipe"],
	"demolitions_caster": ["bowl", "sip"],
	"tarn": ["knees", "clasp"],
	"tally": ["elbow_knee", "tinker"],
	"remembered_cannon": ["lap", "regard"],
	"line_splicer": ["splice", "splice_look"],
}
const HELD := {"bowl": "bowl", "sip": "bowl", "rag": "rag", "wipe": "rag", "tinker": "washer", "splice": "cable", "splice_look": "cable"}
const FLICKS := {"pylon_engineer": "tail.01", "runner_gunner": "crest", "demolitions_caster": "crest",
	"tarn": "tail.01", "tally": "ear.L", "remembered_cannon": "head", "line_splicer": "tail.01"}
const CYCLE := 11.0
const FIRST_MOVE := 3.2
const PLACE_GAP := 2.6
const CHANGE := 1.1
const HOLD := 3.2
const BREATH_HZ := 0.23
const BREATH := deg_to_rad(1.1)
const LOOK_YAW := deg_to_rad(48.0)
const LOOK_PITCH := deg_to_rad(16.0)
const FLICK_AT := 2.4
const FLICK_S := 0.6
const FLICK := deg_to_rad(24.0)
const PERK_S := 1.5
# An ear or a tail nods this share of a perk later than the head.
const NOD_LATE := 0.05
const OUT_FROM := 0.3
const OUT_TO := 0.7

var pilot_id := ""
var place := 0
var alive := true
var calm := false
var clock := 0.0

var _pilot: Node3D
var _animator: AnimationPlayer
var _face
var _poses: Array[Dictionary] = []
var _items := {}
var _weight := 1.0
var _target = null
var _yaw := 0.0
var _hands = null
var _lent := ""
var _pitch := 0.0
var _perk := 0.0


# Sit a fitted pilot. place is their number in the company, so that neighbours never move together.
static func seat(pilot: Node3D, id: String, number := 0) -> SkeletonModifier3D:
	var rigs := pilot.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty() or not HABITS.has(id):
		return null
	var skeleton := rigs[0] as Skeleton3D
	var sitter: SkeletonModifier3D = (load("res://src/presentation/seated_pose.gd") as GDScript).new()
	sitter.name = NODE_NAME
	sitter.pilot_id = id
	sitter.place = number
	sitter._pilot = pilot
	sitter._animator = pilot.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for move: String in HABITS[id]:
		var pose := {}
		for bone: String in MOVES[move]:
			var at := skeleton.find_bone(bone)
			if at < 0:
				continue
			var turn: Vector3 = MOVES[move][bone]
			pose[at] = skeleton.get_bone_rest(at).basis.get_rotation_quaternion() \
				* Quaternion.from_euler(turn * (PI / 180.0))
		for at in skeleton.get_bone_count():
			if skeleton.get_bone_name(at) in ["spine_01", "spine_02", "neck", "head"] and not pose.has(at):
				pose[at] = skeleton.get_bone_rest(at).basis.get_rotation_quaternion()
		sitter._poses.append(pose)
		var held := String(HELD.get(move, ""))
		if held != "" and not sitter._items.has(held):
			sitter._items[held] = _item(held)
			skeleton.add_child(sitter._items[held])
	skeleton.add_child(sitter)
	# Ahead of the rigs that add breath and glances on top of a pose.
	skeleton.move_child(sitter, 0)
	sitter._face = Reactions.driver_for(pilot, id)
	return sitter


# Turn the head to a point in the world; null looks ahead again.
func look_to(point = null) -> void:
	_target = point


# Something good happened: they sit up straight, chin high, and nod twice.
func perk() -> void:
	_perk = PERK_S


func step(delta: float, reduced := false) -> void:
	calm = reduced
	clock += delta
	_perk = maxf(0.0, _perk - delta)
	var gesturing := _animator != null and _animator.is_playing() and _animator.current_animation != "idle_loop"
	_weight = move_toward(_weight, 0.0 if gesturing else 1.0, delta * 5.0)
	if not alive:
		return
	if _face != null:
		_face.set_reduced_motion(calm)
		_face.step(delta)
	_look(delta)


# How far into their second move they are, 0 to 1.
func moving() -> float:
	if calm:
		return 0.0
	var t := fposmod(clock - FIRST_MOVE - place * PLACE_GAP, CYCLE)
	if clock < FIRST_MOVE + place * PLACE_GAP:
		return 0.0
	return smoothstep(0.0, CHANGE, t) * (1.0 - smoothstep(CHANGE + HOLD, 2.0 * CHANGE + HOLD, t))


# Pose the skeleton at once, for a caller that reads bones back.
func step_now() -> void:
	_process_modification()


# The place between their hands as last posed, in the world; null before the first pose.
func held_at() -> Variant:
	return _hands


# Leave one of their things undrawn, for a scene that hands them its own.
func lend(held: String) -> void:
	_lent = held


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _poses.size() < 2 or _weight <= 0.0:
		_show("")
		return
	var w := moving()
	for at: int in _poses[0]:
		var to: Quaternion = (_poses[0][at] as Quaternion).slerp(_poses[1].get(at, _poses[0][at]), w)
		skeleton.set_bone_pose_rotation(at, skeleton.get_bone_pose_rotation(at).slerp(to, _weight))
	var up := (skeleton.global_basis.inverse() * _pilot.global_basis * Vector3.UP).normalized()
	var fore := (skeleton.global_basis.inverse() * _pilot.global_basis * Vector3.FORWARD).normalized()
	var right := fore.cross(up)
	if not calm and w > 0.0 and HABITS[pilot_id][1] == "wipe":
		var circle := clock * 5.0
		_turn(skeleton, "lower_arm.R", up, sin(circle) * deg_to_rad(5.0) * w)
		_turn(skeleton, "lower_arm.R", right, cos(circle) * deg_to_rad(5.0) * w)
	if alive:
		var breath := sin((clock * BREATH_HZ + place * 0.31) * TAU) * BREATH * _weight
		_turn(skeleton, "spine_02", right, breath)
		# The arms stay where they rest while the chest rises.
		_turn(skeleton, "upper_arm.L", right, -breath)
		_turn(skeleton, "upper_arm.R", right, -breath)
		_turn(skeleton, "head", right, -breath * 0.5)
		_turn(skeleton, "neck", up, _yaw * 0.4)
		_turn(skeleton, "head", up, _yaw * 0.6)
		_turn(skeleton, "head", right, _pitch)
		if _perk > 0.0:
			var t := 1.0 - _perk / PERK_S
			var tall := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.7, 1.0, t)) * _weight
			var nod := 0.0 if calm else sin(t * TAU * 2.5) * tall
			_turn(skeleton, "spine_01", right, deg_to_rad(11.0) * tall)
			_turn(skeleton, "spine_02", right, deg_to_rad(8.0 + 4.0 * nod) * tall)
			_turn(skeleton, "head", right, deg_to_rad(6.0) * tall - deg_to_rad(15.0) * nod)
			var trail := 0.0 if calm or t < NOD_LATE else sin((t - NOD_LATE) * TAU * 2.5) * tall
			_turn(skeleton, String(FLICKS[pilot_id]), up, FLICK * trail * 0.8)
		_flick(skeleton, up, fore)
	# What only the second move holds comes out of the closed hand on the way there, and goes back into it.
	var before := String(HELD.get(HABITS[pilot_id][0], ""))
	var held := String(HELD.get(HABITS[pilot_id][1], "")) if w > 0.0 else before
	var out := 1.0 if held == before else smoothstep(OUT_FROM, OUT_TO, w)
	if out < 0.01:
		held = before
	_hands = skeleton.global_transform * _between(skeleton)
	_show(held if held != _lent else "")
	if held != "":
		var item: Node3D = _items[held]
		var at := skeleton.get_bone_global_pose(skeleton.find_bone("hand.R")).origin
		if held in ["bowl", "washer", "cable"]:
			at = _between(skeleton)
		item.transform = Transform3D(Basis.looking_at(fore, up).scaled(Vector3.ONE * out), at)


func _between(skeleton: Skeleton3D) -> Vector3:
	return skeleton.get_bone_global_pose(skeleton.find_bone("hand.L")).origin.lerp(
		skeleton.get_bone_global_pose(skeleton.find_bone("hand.R")).origin, 0.5)


func _show(held: String) -> void:
	for key: String in _items:
		_items[key].visible = key == held


func _look(delta: float) -> void:
	if calm:
		_yaw = 0.0
		_pitch = 0.0
		return
	var yaw := 0.0
	var pitch := 0.0
	var skeleton := get_skeleton()
	if _target != null and skeleton != null:
		var head := skeleton.global_transform * skeleton.get_bone_global_rest(skeleton.find_bone("head")).origin
		var to: Vector3 = _pilot.global_basis.orthonormalized().inverse() * ((_target as Vector3) - head)
		var flat := Vector2(to.x, to.z).length()
		if flat > 0.01:
			# A neck stops well short of whoever is behind them.
			yaw = clampf(atan2(-to.x, -to.z), -LOOK_YAW, LOOK_YAW)
			pitch = clampf(atan2(to.y, flat), -LOOK_PITCH, LOOK_PITCH)
	var rate := 1.0 - exp(-2.4 * delta)
	_yaw = lerpf(_yaw, yaw, rate)
	_pitch = lerpf(_pitch, pitch, rate)


func _flick(skeleton: Skeleton3D, up: Vector3, fore: Vector3) -> void:
	var since := clock - FLICK_AT - place * 1.7
	var u := fposmod(since, CYCLE) / FLICK_S
	if calm or since <= 0.0 or u >= 1.0:
		return
	var bone := String(FLICKS[pilot_id])
	_turn(skeleton, bone, up if bone.begins_with("tail") else fore, sin(u * PI) * FLICK * (0.4 if bone == "head" else 1.0))


# Turn a bone about an axis given in the skeleton's space, on top of its pose.
func _turn(skeleton: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var at := skeleton.find_bone(bone)
	if at < 0 or absf(angle) < 1e-5:
		return
	var parent := skeleton.get_bone_parent(at)
	if parent >= 0:
		axis = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion().inverse() * axis
	skeleton.set_bone_pose_rotation(at, Quaternion(axis.normalized(), angle) * skeleton.get_bone_pose_rotation(at))


static func _item(kind: String) -> Node3D:
	var thing := Node3D.new()
	thing.name = "Held_" + kind
	match kind:
		"bowl":
			# Enamel with a red rim, big enough to need both hands.
			_part(thing, _cup(0.14, 0.08, 0.095), Palette.LEDGER_CREAM, Vector3(0, 0.01, 0))
			_part(thing, _cup(0.146, 0.14, 0.018), Palette.RUST, Vector3(0, 0.055, 0))
			_part(thing, _cup(0.122, 0.122, 0.008), Color(0.72, 0.38, 0.16), Vector3(0, 0.063, 0))
		"rag":
			var cloth := BoxMesh.new()
			cloth.size = Vector3(0.09, 0.03, 0.08)
			_part(thing, cloth, Color(0.62, 0.3, 0.24), Vector3(0, 0.02, -0.03))
		"washer":
			var ring := TorusMesh.new()
			ring.inner_radius = 0.022
			ring.outer_radius = 0.048
			_part(thing, ring, Color(0.45, 0.32, 0.24), Vector3(0, 0.01, -0.02)).rotation.x = 1.2
		"cable":
			var coil := TorusMesh.new()
			coil.inner_radius = 0.06
			coil.outer_radius = 0.09
			_part(thing, coil, Palette.TURQUOISE.darkened(0.3), Vector3.ZERO).rotation.x = 1.3
	thing.visible = false
	return thing


static func _cup(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 24
	return mesh


static func _part(on: Node3D, mesh: Mesh, colour: Color, at: Vector3) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.55
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = at
	on.add_child(view)
	return view
