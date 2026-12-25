extends Node3D
# A crew machine: one skinned mesh with a bone for each rigid part, posed from what its enemy is
# doing. Built by tools/blender/machines. The enemy decides, this only shows it.

const Palette := preload("res://src/core/palette.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")

const DIR := "res://assets/models/machines/"
const BUILT := ["chaser", "lobber", "boom_tender", "plated_brute", "hooker", "ramp_flipper", "mag_trapper", "dispatcher", "foreman", "drill_crew", "burrower", "lamp_swarm", "prop_crew"]
const REST := "rest"
# Each wind-up and the blow it ends in. The enemy says which one it is: windup_name().
const BLOWS := {"windup": "strike", "charge": "rush", "hurl": "hurled"}
const LANDED := ["strike", "rush", "hurled"]
# Seconds to reach each pose from the one before it. The blow is fast, everything else has weight.
const REACH := {"rest": 0.75, "notice": 0.22, "windup": 0.10, "strike": 0.06, "spent": 0.22, "work": 0.4, "off": 0.9,
	"crouch": 0.16, "stumble": 0.10, "wave": 0.26, "brace": 0.2, "hang": 0.16, "lean": 0.16, "hop": 0.08, "open": 0.1, "gather": 0.15, "dragged": 0.12,
	"charge": 0.10, "rush": 0.08, "hurl": 0.10, "hurled": 0.06}
const STRIKE_HOLD := 0.16
const SPENT_HOLD := 0.60
const NOTICE_HOLD := 0.7
# A wind-up goes up a ratchet: each tooth is a quick pull and a short stop.
const TEETH := 5.0
const PULL := 0.5
const COCKED := 0.9
const TURN_SPRING := 90.0
const TURN_DAMP := 9.0
# Poses with a side are built for the right. This is the same pose for the left.
const LEFT := ":left"
# These go to and fro between the two sides by themselves, this long on each.
const SWING := {"wave": 0.34, "hang": 0.19}
# A kind with no kicking pose of its own swings everything it has by this much.
const FLAIL := 0.24
const FREE_SPIN := 9.0
# Off balance, this wheel turns in the air.
const LOOSE_WHEEL := {"open": "WheelFL", "lean": "WheelFL"}
# Wheeled machines whose chassis bobs on its springs while these stay planted on the ground.
const GROUNDED_BONES := {
	"chaser": ["ChaserLegRL", "ChaserLegFL", "ChaserLegRR", "ChaserLegFR"],
	"ramp_flipper": ["WheelFL", "WheelFR", "WheelRL", "WheelRR", "RampPlate"],
}
# Foot-mounted machines shuffle foot to foot while walking, dragging this part behind.
const SHUFFLE_SWAY := {"hooker": "HookerDavit"}
const SHUFFLE_RATE := 4.4
const SHUFFLE_ROLL := 0.13
const SHUFFLE_YAW := 0.14
const SHUFFLE_HOP := 0.15
const SHUFFLE_LAG_ROLL := 0.24
const SHUFFLE_LAG_PITCH := 0.11
# Landed badly, it reels from side to side this often, less each time.
const REEL_S := 0.8
const REELS := 2.0
const REEL := 0.24
# While it answers a ball like this its head stays on that ball.
const WATCHING := ["notice", "windup", "strike", "charge", "rush", "hurl", "hurled", "crouch", "lean", "hop", "open", "stumble", "gather"]
# It looks a little over the ball, at whoever sits behind it.
const LOOK_OVER := 1.6
# Its lamp burns red in these, and this fast it gets there and back, in parts per second.
const RED := ["gather", "windup", "strike", "charge", "rush", "hurl", "hurled"]
const LAMP_RATE := Vector2(14.0, 5.0)
# A kind that throws has a pose "release". So far along the wind-up its arm starts up from behind,
# and it gets there in the tick in which the shot leaves.
const SWING_AT := 0.86
const LEAN := 0.022
const LEAN_MAX := 0.16
const TREMBLE := 0.010
# What stands on springs leans this much more than the wagon under it, and rocks longer.
const SPRUNG := 2.3
const SPRUNG_DAMP := 4.0
const THROW_KICK := 2.6
const HIT_KICK := Vector2(2.4, 1.7)
# When the drawn machine has caught up with its body after being held where it was struck.
const CATCH_UP := 0.125
# The head turns like a lamp on a joint: quick, with a short stop at each end.
const HEAD := "Look"
# The piece that is what it throws.
const LOAD := "load"
const HEAD_YAW := 2.4
const HEAD_UP := 0.7
const HEAD_DOWN := 0.6
const HEAD_RATE := 7.0
const IDLE_LOOK_S := 2.3
const IDLE_LOOK := 0.85
# It stands on the slope under it, up to this steep, and gets there in about 0.15 s.
const TILT_MAX := 0.6
# These stop earlier: their solid body stays upright, and further over what is drawn stands too far from what is hit.
const TILT_STOP := {"chaser": deg_to_rad(20.0), "lobber": deg_to_rad(20.0), "foreman": deg_to_rad(20.0), "dispatcher": deg_to_rad(20.0)}
const TILT_RATE := 16.0
# How far the slope under it turns before its hull is measured against it again: under half a centimetre at its edge.
const GAP_STEP := 0.002

static var enabled := true
static var plant_wheel_bob := false
static var plant_rock_sink := false
static var _stock := {}

var kind := ""
var enemy: Node3D
# The name of what it is doing now. Read by tools and tests.
var clip := REST
var clip_time := 0.0
var skeleton: Skeleton3D
var skin: MeshInstance3D

var _row: Dictionary
var _pose := REST
var _reach := 0.0
var _off := PackedVector3Array()
var _rot: Array[Quaternion] = []
var _from_off := PackedVector3Array()
var _from_rot: Array[Quaternion] = []
var _wheels := PackedFloat32Array()
var _strike_age := -1.0
var _notice_left := 0.0
var _was_working := false
var _answer := ""
# The pose the wind-up starts climbing from.
var _risen_from := "notice"
var _rising := "windup"
var _answer_left := false
# Where it has been told to look, or INF when it looks about by itself.
var _look_point := Vector3.INF
# While this says yes its lamp is out.
var _dazed := Callable()
var _head := Vector2.ZERO
var _head_bone := -1
var _sprung_bone := -1
var _sway_bone := -1
var _clock := 0.0
var _last_at := Vector3.INF
var _speed := 0.0
var _lean := Vector2.ZERO
var _lean_speed := Vector2.ZERO
var _chip := -1.0
var _load := 1.0
var _lamp := 0.0
var number := 0
# Names of the parts that are off.
var _gone := {}
# Parts drawn on their own, in a finish the enemy lights.
var _apart := {}
# Parts it has laid down somewhere for a while: not on it, but not lost either.
var _lent := {}
var _feet := 0.0
var _yaw := 0.0
# The ground's normal as it stands on it now.
var _up := Vector3.UP
# How far down its hull reaches on level ground, or NAN before it is measured, and the last slope it was measured on.
var _level_reach := NAN
var _gap_slope := Vector3.UP
var _gap_there := 0.0
# Seconds since a blow pinned what is drawn to `_struck_at`, or -1.
var _held_age := -1.0
var _hold := 0.0
var _struck_at := Vector3.ZERO


static func reset_for_tests() -> void:
	_stock.clear()
	enabled = true
	plant_wheel_bob = false
	plant_rock_sink = false


static func built(kind_name: String) -> bool:
	return enabled and kind_name in BUILT


func grounded_idle() -> bool:
	return GROUNDED_BONES.has(kind)


# What a machine of this kind falls into: a scene with one named mesh for each part. Null if it stands in
# another body or has no such file.
static func parts_scene(kind_name: String) -> PackedScene:
	var path := DIR + kind_name + "_parts.glb"
	return load(path) if built(kind_name) and ResourceLoader.exists(path) else null


# feet is the height of the ground in the parent's space.
static func stand(kind_name: String, parent: Node3D, feet: float, yaw := 0.0) -> Node3D:
	var row := stock(kind_name)
	var body: Node3D = (load("res://src/presentation/machine_body.gd") as GDScript).new()
	body.name = "Machine"
	body.kind = kind_name
	body._row = row
	body._feet = feet
	body._yaw = yaw
	body.transform = body._upright()
	var scene := (row.scene as PackedScene).instantiate()
	body.skeleton = scene.find_child("Skeleton3D", true, false)
	body.skin = scene.find_child("Machine*", true, false) as MeshInstance3D
	body.add_child(scene)
	_dress(body.skin)
	body.number = absi(hash(body.get_instance_id())) % 90 + 10
	body.skin.set_instance_shader_parameter("inst_number", body.number)
	body._head_bone = body.skeleton.find_bone(HEAD)
	body._sprung_bone = body.skeleton.find_bone(String(row.table.get("sprung", "")))
	body._sway_bone = body.skeleton.find_bone(String(SHUFFLE_SWAY.get(kind_name, "")))
	body._add_sockets()
	parent.add_child(body)
	body.settle()
	return body


static func _dress(part: MeshInstance3D) -> void:
	for i in part.mesh.get_surface_count():
		var slot := part.mesh.surface_get_material(i)
		part.set_surface_override_material(i, WornPaint.glass() if slot != null and slot.resource_name == "lamp_glass" else WornPaint.material())


# What every machine of a kind shares.
static func stock(kind_name: String) -> Dictionary:
	if _stock.has(kind_name):
		return _stock[kind_name]
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + kind_name + ".json"))
	var scene: PackedScene = load(DIR + kind_name + ".glb")
	var built_scene := scene.instantiate()
	var bones := built_scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var row := {"scene": scene, "table": table, "names": PackedStringArray(), "origins": PackedVector3Array(),
		"into": [] as Array[Quaternion], "own": [] as Array[Quaternion], "poses": {}, "rolls": PackedFloat32Array(),
		"pieces": {}, "root": 0}
	for i in bones.get_bone_count():
		var rest := bones.get_bone_rest(i)
		var up := bones.get_bone_parent(i)
		row.names.append(bones.get_bone_name(i))
		row.origins.append(rest.origin)
		row.into.append(bones.get_bone_global_rest(up).basis.get_rotation_quaternion().inverse() if up >= 0 else Quaternion.IDENTITY)
		row.own.append(bones.get_bone_global_rest(i).basis.get_rotation_quaternion())
		row.rolls.append(float(table.rolls.get(bones.get_bone_name(i), 0.0)))
		if up < 0:
			row.root = i
	var at_rest: Dictionary = table.poses.get(REST, {})
	for pose_name in table.poses:
		var off := PackedVector3Array()
		var rot: Array[Quaternion] = []
		for bone in row.names:
			var move: Array = table.poses[pose_name].get(bone, at_rest.get(bone, [0, 0, 0, 0, 0, 0, 1]))
			off.append(Vector3(move[0], move[1], move[2]))
			rot.append(Quaternion(move[3], move[4], move[5], move[6]).normalized())
		row.poses[pose_name] = [off, rot]
		row.poses[pose_name + LEFT] = _mirrored(row.names, off, rot)
	if not table.poses.has("hang"):
		row.poses["hang"] = _flailing(row, 1.0)
		row.poses["hang" + LEFT] = _flailing(row, -1.0)
	row["mouth"] = _spot_in(row, bones, "release" if row.poses.has("release") else REST, "Muzzle")
	var skin_node := built_scene.find_child("Machine*", true, false) as MeshInstance3D
	row["base"] = _base_points(skin_node.mesh) if skin_node != null and skin_node.mesh != null else PackedVector3Array()
	built_scene.free()
	var parts_file := parts_scene(kind_name)
	if parts_file != null:
		var loose := parts_file.instantiate()
		for piece in table.breaks:
			var part := loose.find_child(piece.name, true, false) as MeshInstance3D
			row.pieces[piece.name] = {"mesh": part.mesh, "bone": piece.bone, "weight": piece.weight, "rolls": piece.rolls, "tool": piece.tool,
				"heart": Vector3(piece.heart[0], piece.heart[1], piece.heart[2])}
		loose.free()
	_stock[kind_name] = row
	return row


# Where a socket is in one pose, in the space of the skeleton.
static func _spot_in(row: Dictionary, bones: Skeleton3D, pose_name: String, socket_name: String) -> Vector3:
	if not row.table.get("sockets", {}).has(socket_name):
		return Vector3.ZERO
	var spot: Array = row.table.sockets[socket_name]
	var bone := bones.find_bone(spot[0])
	var at: Vector3 = (row.own[bone] as Quaternion).inverse() * Vector3(spot[1], spot[2], spot[3])
	while bone >= 0:
		at = row.origins[bone] + row.into[bone] * (row.poses[pose_name][0][bone] + row.poses[pose_name][1][bone] * row.own[bone] * at)
		bone = bones.get_bone_parent(bone)
	return at


static func _flailing(row: Dictionary, side: float) -> Array:
	var rot: Array[Quaternion] = (row.poses[REST][1] as Array[Quaternion]).duplicate()
	for i in rot.size():
		if row.rolls[i] <= 0.0:
			rot[i] = Quaternion(Vector3.BACK if i == row.root else Vector3.RIGHT, FLAIL * side * (1.0 if i & 1 else -1.0)) * rot[i]
	return [(row.poses[REST][0] as PackedVector3Array).duplicate(), rot]


static func _mirrored(names: PackedStringArray, off: PackedVector3Array, rot: Array[Quaternion]) -> Array:
	var other := off.duplicate()
	var turned := rot.duplicate()
	for i in names.size():
		var twin := names.find(names[i].left(-1) + {"L": "R", "R": "L"}.get(names[i].right(1), "-"))
		var from := twin if twin >= 0 else i
		other[i] = Vector3(-off[from].x, off[from].y, off[from].z)
		turned[i] = Quaternion(rot[from].x, -rot[from].y, -rot[from].z, rot[from].w)
	return [other, turned]


# Extremal low vertices in rest pose (up to 16 radial sectors), so a tipped reaction pivot
# rocks on its ground edge instead of swinging the base through the floor.
static func _base_points(mesh: Mesh) -> PackedVector3Array:
	var best_score := PackedFloat32Array()
	var best_pt := PackedVector3Array()
	var used := PackedByteArray()
	best_score.resize(16)
	best_pt.resize(16)
	used.resize(16)
	used.fill(0)
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v in pts:
			if v.y > 0.35:
				continue
			var sector := clampi(int(((atan2(v.z, v.x) + PI) / TAU) * 16.0), 0, 15)
			var score := Vector2(v.x, v.z).length() - 1.5 * v.y
			if used[sector] == 0 or score > best_score[sector]:
				used[sector] = 1
				best_score[sector] = score
				best_pt[sector] = v
	var out := PackedVector3Array()
	for i in 16:
		if used[i] != 0:
			out.append(best_pt[i])
	return out


# One surface at rest, in the space of `pivot`, for a crowd's batch.
func crowd_mesh(pivot: Node3D) -> ArrayMesh:
	var at := _upright()
	var up: Node = get_parent()
	while up != null and up != pivot:
		at = (up as Node3D).transform * at
		up = up.get_parent()
	var scene := (load(DIR + kind + "_far.glb") as PackedScene).instantiate()
	var mesh := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var tool := SurfaceTool.new()
	for i in mesh.get_surface_count():
		tool.append_from(mesh, i, at)
	scene.free()
	var whole := tool.commit()
	whole.set_meta("paint", WornPaint.material())
	return whole


func _add_sockets() -> void:
	for socket_name in _row.table.get("sockets", {}):
		var spot: Array = _row.table.sockets[socket_name]
		var holder := BoneAttachment3D.new()
		holder.name = "On" + socket_name
		skeleton.add_child(holder)
		holder.bone_name = spot[0]
		var socket := Node3D.new()
		socket.name = socket_name
		holder.add_child(socket)
		var turn: Quaternion = _row.own[skeleton.find_bone(spot[0])].inverse()
		var aim := Vector3(spot[4], spot[5], spot[6])
		var side := Vector3.UP if absf(aim.y) < 0.95 else Vector3.RIGHT
		socket.transform = Transform3D(Basis(turn) * Basis.looking_at(aim, side), turn * Vector3(spot[1], spot[2], spot[3]))


# Straight to rest, with nothing left over from an earlier life.
func settle() -> void:
	var rest: Array = _row.poses[REST]
	_off = (rest[0] as PackedVector3Array).duplicate()
	_rot = (rest[1] as Array[Quaternion]).duplicate()
	_from_off = _off.duplicate()
	_from_rot = _rot.duplicate()
	_wheels.resize(_off.size())
	_wheels.fill(0.0)
	_pose = REST
	clip = REST
	clip_time = 0.0
	_reach = 1.0
	_strike_age = -1.0
	_notice_left = 0.0
	_was_working = false
	_answer = ""
	_risen_from = "notice"
	_rising = "windup"
	_look_point = Vector3.INF
	_head = Vector2.ZERO
	_last_at = Vector3.INF
	_speed = 0.0
	_lean = Vector2.ZERO
	_lean_speed = Vector2.ZERO
	_load = 1.0
	_burn(0.0)
	_gone.clear()
	_lent.clear()
	_up = Vector3.UP
	_level_reach = NAN
	transform = _upright()
	show_wear(0.0)
	_write_sizes()
	_write()


# Called by EnemyClips.seat(). Up to then the machine stands at rest.
func seat(body: Node3D) -> void:
	enemy = body
	_clock = float(absi(hash(Vector3i(body.global_position.round()))) % 97) * 0.07
	if body.has_signal("attack_phase"):
		body.connect("attack_phase", _on_attack_phase)
	set_physics_process(true)


func _ready() -> void:
	set_physics_process(enemy != null)


func _on_attack_phase(facts: Dictionary) -> void:
	if String(facts.get("phase", "")) == TelegraphRecord.PHASE_ACTIVE:
		_strike_age = 0.0
		if _sprung_bone >= 0:
			_lean_speed.x -= THROW_KICK * EnemyMotion.motion_scale


# Turns its head to a point in the world and keeps it there. Vector3.INF lets it look about again.
# Once it commits to a blow it looks at the ball, whatever it was told.
func gaze(point: Vector3) -> void:
	_look_point = point


# Its lamp is out and its head turned to this point for as long as `asked` says yes.
func daze(point: Vector3, asked: Callable) -> void:
	_dazed = asked
	gaze(point)
	# At once: further off the body stops moving with the end of its blow, and its lamp would stay red.
	_burn(-1.0)


func _is_dazed() -> bool:
	if _dazed.is_null():
		return false
	if _dazed.is_valid() and _dazed.call():
		return true
	_dazed = Callable()
	gaze(Vector3.INF)
	return false


# Whether its lamp is out.
func dark() -> bool:
	return _lamp <= -1.0


# Its lamp goes out for good and it stops moving by itself.
func go_dark() -> void:
	set_physics_process(false)
	_burn(-1.0)


func _burn(red: float) -> void:
	if red != _lamp:
		_lamp = red
		skin.set_instance_shader_parameter("inst_lamp", red)


# Where in the world the shot leaves: the mouth of its tool in the pose of the release, whatever the
# tool is doing just now.
func mouth() -> Vector3:
	return skeleton.global_transform * (_row.mouth as Vector3)


# The top of its exhaust pipe, or null.
func exhaust() -> Node3D:
	return skeleton.get_node_or_null("OnExhaust/Exhaust")


# One load of what it throws, ready to fly. Null if this kind throws nothing.
func shot() -> MeshInstance3D:
	if not _row.pieces.has(LOAD):
		return null
	var stones := MeshInstance3D.new()
	stones.mesh = _row.pieces[LOAD].mesh
	_dress(stones)
	return stones


# How much of what it throws is lying ready, 0 to 1.
func show_load(amount: float) -> void:
	_load = clampf(amount, 0.0, 1.0)
	_write_sizes()


# 0 is the Fleet's paint as issued, 1 is the old crew colours with the number showing.
func show_wear(amount: float) -> void:
	if is_equal_approx(amount, _chip):
		return
	_chip = amount
	skin.set_instance_shader_parameter("inst_chip", amount)


# How it answers a ball that comes at it, until told "": "lean", "crouch", "hop", "open" and "stumble"
# have a side, "wave" swings from side to side by itself, "brace" digs in, "gather" ducks before a wind-up. Every kind
# has "hang", kicking on a hook. False if this kind has no such pose.
func answer(pose_name: String, left := false) -> bool:
	if pose_name != "" and not _row.poses.has(pose_name):
		return false
	_answer = pose_name
	_answer_left = left
	return true


func _physics_process(delta: float) -> void:
	if not is_instance_valid(enemy):
		return
	_clock += delta
	_stand_on_ground(delta)
	_travel(delta)
	var next := _choose(delta)
	if next != _pose:
		_from_off = _off.duplicate()
		_from_rot = _rot.duplicate()
		if next in BLOWS:
			_risen_from = "gather" if _pose == "gather" else "notice"
		_pose = next
		_reach = 0.0
		clip_time = 0.0
	clip = _pose
	clip_time += delta
	_reach = minf(1.0, _reach + delta / float(REACH[_pose.trim_suffix(LEFT)]))
	_aim(_pull())
	_turn_head(delta)
	var red := -1.0 if _is_dazed() else (1.0 if _pose in RED else 0.0)
	_burn(move_toward(_lamp, red, (LAMP_RATE.x if red > _lamp else LAMP_RATE.y) * delta))
	show_wear(snappedf(1.0 - clampf(enemy.hp / maxf(enemy.max_hp, 0.001), 0.0, 1.0), 0.05))
	_write()
	_hold_still(delta)


func _upright() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _yaw), Vector3(0.0, _feet, 0.0))


# Only what is drawn tilts, and only here: the enemy's walk leaves the slope alone for a machine. The collision body stays
# upright, rests on a slope with its uphill edge and hangs over the ground in the middle, so the machine goes down by that
# gap too.
func _stand_on_ground(delta: float) -> void:
	var want := Vector3.UP
	if enemy.is_on_floor() and not enemy.hangs:
		want = enemy.get_floor_normal()
		var steep := want.angle_to(Vector3.UP)
		var stop: float = TILT_STOP.get(kind, TILT_MAX)
		if steep > stop:
			want = Vector3.UP.slerp(want, stop / steep)
	if _up == Vector3.UP and want.is_equal_approx(Vector3.UP):
		return
	_up = _up.lerp(want, 1.0 - exp(-TILT_RATE * delta)).normalized()
	if want == Vector3.UP and _up.y > 0.99999:
		_up = Vector3.UP
	# The heading alone: a knock may be rocking the parent just now.
	var ahead := (get_parent() as Node3D).global_basis.z
	var up := _up.rotated(Vector3.UP, -atan2(ahead.x, ahead.z))
	transform = Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _yaw), Vector3(0.0, _feet - _gap(), 0.0))


# How much deeper its hull reaches down to this slope than to level ground, measured under its middle. Its hull changes only with
# a part it lends.
func _gap() -> float:
	var slope: Vector3 = enemy.global_basis.orthonormalized().inverse() * _up
	if is_nan(_level_reach):
		_level_reach = _hull_reach(Vector3.UP)
		_gap_slope = Vector3.UP
		_gap_there = 0.0
	if slope.distance_squared_to(_gap_slope) > GAP_STEP * GAP_STEP:
		_gap_slope = slope
		_gap_there = _hull_reach(slope) / _up.y - _level_reach
	return _gap_there


# From the middle of the enemy down to the plane its hull rests on, for a plane with this normal. A wide part high over
# the wheels touches a steep slope before they do.
func _hull_reach(normal: Vector3) -> float:
	var deep := 0.0
	for part in enemy.get_shape_owners():
		# What it has laid down does not carry it. Far away its own shape node is switched off as well, and that one still counts.
		if enemy.is_shape_owner_disabled(part) and enemy.shape_owner_get_owner(part) == enemy:
			continue
		var at: Transform3D = enemy.shape_owner_get_transform(part)
		var down := -(at.basis.inverse() * normal)
		for i in enemy.shape_owner_get_shape_count(part):
			var shape: Shape3D = enemy.shape_owner_get_shape(part, i)
			var reach := -at.origin.dot(normal)
			if shape is BoxShape3D:
				reach += down.abs().dot(shape.size) * 0.5
			elif shape is CapsuleShape3D:
				reach += shape.radius + absf(down.y) * (shape.height * 0.5 - shape.radius)
			elif shape is CylinderShape3D:
				reach += absf(down.y) * shape.height * 0.5 + Vector2(down.x, down.z).length() * shape.radius
			deep = maxf(deep, reach)
	return deep


func _turn_head(delta: float) -> void:
	if _head_bone < 0:
		return
	var point := _look_point
	if _pose.trim_suffix(LEFT) in WATCHING and enemy.target != null:
		point = enemy.target.shown_position() + Vector3.UP * LOOK_OVER
	var want := Vector2.ZERO
	if point.is_finite():
		var to := skeleton.global_basis.orthonormalized().inverse() * (point - skeleton.to_global(skeleton.get_bone_global_pose(_head_bone).origin))
		want = Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	else:
		# A new spot every so often, and still in between.
		want.x = (absi(hash(int(_clock / IDLE_LOOK_S) * 31 + number)) % 200 / 100.0 - 1.0) * IDLE_LOOK
	want = Vector2(clampf(want.x, -HEAD_YAW, HEAD_YAW), clampf(want.y, -HEAD_DOWN, HEAD_UP))
	_head = _head.lerp(want, 1.0 - exp(-HEAD_RATE * delta))


func _choose(delta: float) -> String:
	var phase: String = enemy.attack_phase_now()
	if phase == TelegraphRecord.PHASE_STARTUP:
		_strike_age = -1.0
		_rising = enemy.windup_name()
		return _rising
	if _strike_age >= 0.0:
		_strike_age += delta
		if phase != "" or _strike_age < STRIKE_HOLD:
			return BLOWS[_rising]
		if _pose in LANDED:
			_strike_age = STRIKE_HOLD
		if _strike_age < STRIKE_HOLD + float(_row.table.get("spent", SPENT_HOLD)):
			return "spent"
		_strike_age = -1.0
	if _answer != "":
		var left: bool = fposmod(_clock, SWING[_answer] * 2.0) < SWING[_answer] if SWING.has(_answer) else _answer_left
		return _answer + LEFT if left else _answer
	var working: bool = enemy.at_work()
	if _was_working and not working:
		_notice_left = NOTICE_HOLD
	_was_working = working
	if working:
		return "work" if fposmod(_clock, 2.4) < 1.3 else REST
	if _notice_left > 0.0:
		_notice_left -= delta
		return "notice"
	return REST


# How far along the wind-up is, as the ratchet shows it.
func _pull() -> float:
	if not _pose in BLOWS:
		return 1.0
	var cocked := COCKED * (SWING_AT if _row.poses.has("release") else 1.0)
	var teeth := clampf(float(enemy.attack_progress()) / cocked, 0.0, 1.0) * TEETH
	return (floorf(teeth) + smoothstep(0.0, PULL, fposmod(teeth, 1.0))) / TEETH


func _aim(pull: float) -> void:
	var goal: Array = _row.poses[_pose]
	var near: Array = _row.poses[_risen_from]
	var swing := 0.0
	var top: Array = goal
	if _pose == "windup" and _row.poses.has("release"):
		swing = clampf((float(enemy.attack_progress()) - SWING_AT) / (1.0 - SWING_AT), 0.0, 1.0)
		swing *= swing
		top = _row.poses["release"]
	var mix := _reach * _reach if _pose in LANDED else smoothstep(0.0, 1.0, _reach)
	for i in _off.size():
		var off: Vector3 = goal[0][i]
		var rot: Quaternion = goal[1][i]
		if pull < 1.0:
			off = (near[0][i] as Vector3).lerp(off, pull)
			rot = (near[1][i] as Quaternion).slerp(rot, pull)
		if swing > 0.0:
			off = off.lerp(top[0][i], swing)
			rot = rot.slerp(top[1][i], swing)
		_off[i] = _from_off[i].lerp(off, mix)
		_rot[i] = _from_rot[i].slerp(rot, mix)


# Wheels turn with the ground they cover. The body leans back when it pulls away and nods when it stops.
func _travel(delta: float) -> void:
	var at := enemy.global_position
	if _last_at == Vector3.INF or delta <= 0.0:
		_last_at = at
		return
	var step := global_basis.orthonormalized().inverse() * (at - _last_at)
	_last_at = at
	if step.length_squared() > 4.0:
		return
	var loose := String(LOOSE_WHEEL.get(_answer, ""))
	if _answer_left and loose != "":
		loose = loose.left(-1) + "R"
	for i in _wheels.size():
		if _row.rolls[i] > 0.0:
			var free: bool = _answer == "hang" or _row.names[i] == loose
			var turned: float = FREE_SPIN * delta if free else step.z / _row.rolls[i]
			_wheels[i] = fposmod(_wheels[i] + turned, TAU)
	var speed := -step.z / delta
	var push := clampf((speed - _speed) / delta, -30.0, 30.0) if _last_at != Vector3.INF else 0.0
	_speed = speed
	var sway := EnemyMotion.motion_scale
	var want := Vector2(push * LEAN, 0.0) * sway
	_lean_speed += ((want - _lean) * TURN_SPRING - _lean_speed * (SPRUNG_DAMP if _sprung_bone >= 0 else TURN_DAMP)) * minf(delta, 1.0 / 30.0)
	_lean = (_lean + _lean_speed * delta).limit_length(LEAN_MAX)


func _write() -> void:
	var root: int = _row.root
	var sway := EnemyMotion.motion_scale
	var shuffling: bool = SHUFFLE_SWAY.has(kind) and absf(_speed) > 0.25 and _pose != "windup" and _pose != "strike"
	var moving_flat: bool = absf(_speed) > 0.25 and _pose != "windup" and _pose != "strike" and _answer != "hang"
	var prop_walk: bool = kind == "prop_crew" and moving_flat
	var lamp_walk: bool = kind == "lamp_swarm" and moving_flat
	var gait := clampf(absf(_speed) / 3.8, 0.0, 1.35) * sway if shuffling else 0.0
	var flat_gait := clampf(absf(_speed) / 3.4, 0.0, 1.2) * sway if (prop_walk or lamp_walk) else 0.0
	var beat := fposmod(_clock * SHUFFLE_RATE, TAU)
	var step_side := tanh(sin(beat) * 3.5)
	var step_lift := pow(absf(cos(beat)), 0.7)
	var lag_side := tanh(sin(beat - 0.85) * 3.2)
	# Prop crew: ~1 short flat shove per second (zero roll/hop); roof load lags behind & pitches back 4-6 deg.
	var shove_phase := fposmod(_clock * 1.05, 1.0)
	var shove_push := (1.0 - exp(-shove_phase * 8.0)) * (1.0 - shove_phase) * 0.16 * flat_gait if prop_walk else 0.0
	var roof_lag := sin(maxf(0.0, shove_phase - 0.14) * TAU) * deg_to_rad(5.0) * flat_gait if prop_walk else 0.0
	# Lamp swarm: lamp nods & 3-phase turn-taking sway (arms/heads 120 deg apart; feet stay grounded).
	var lamp_cycle := _clock * 5.2
	var pin_skel := Vector3.ZERO
	if not plant_wheel_bob and enemy != null and enemy.is_on_floor() and not enemy.hangs and _answer != "hang" and GROUNDED_BONES.has(kind) and absf(enemy.idle_offset.y) > 0.0001:
		pin_skel = skeleton.global_basis.inverse() * ((get_parent() as Node3D).global_basis * Vector3(0.0, -enemy.idle_offset.y, 0.0))
	var root_rot := Quaternion.IDENTITY
	for i in _off.size():
		var off := _off[i]
		var rot := _rot[i]
		var bone_name := String(_row.names[i])
		if i == root:
			var shake := 0.0
			if _pose in BLOWS:
				shake = TREMBLE * _reach * sin(_clock * 70.0) * sway
			if _answer == "open" and clip_time < REEL_S:
				shake += REEL * sin(clip_time / REEL_S * REELS * TAU) * (1.0 - clip_time / REEL_S) * sway
			var jolt := sin(_clock * 23.0) * minf(absf(_speed), 8.0) * 0.0016 * sway
			if gait > 0.0:
				rot = Quaternion(Vector3.UP, step_side * SHUFFLE_YAW * gait) * Quaternion(Vector3.RIGHT, _lean.x + (step_lift - 0.5) * 0.08 * gait) * Quaternion(Vector3.BACK, _lean.y + shake + step_side * SHUFFLE_ROLL * gait) * rot
				off.y += step_lift * SHUFFLE_HOP * gait
			elif prop_walk:
				# Picture-only flat shove on the skids: no roll, no vertical hop.
				off.z -= shove_push
				rot = Quaternion(Vector3.RIGHT, _lean.x * 0.25) * Quaternion(Vector3.BACK, shake) * rot
			elif lamp_walk:
				var leg_turn := sin(lamp_cycle) * 0.07 * flat_gait
				var leg_push := absf(cos(lamp_cycle * 1.5)) * 0.06 * flat_gait
				off.z -= leg_push
				rot = Quaternion(Vector3.UP, leg_turn) * Quaternion(Vector3.RIGHT, _lean.x * 0.35 + sin(lamp_cycle * 1.5) * 0.025 * flat_gait) * Quaternion(Vector3.BACK, shake + cos(lamp_cycle) * 0.022 * flat_gait) * rot
			else:
				rot = Quaternion(Vector3.RIGHT, _lean.x + jolt) * Quaternion(Vector3.BACK, _lean.y + shake) * rot
				off.y += absf(jolt) * 1.5
			var lift := _rock_lift(rot, off)
			if lift > 0.0:
				off += skeleton.global_basis.inverse() * (_up * lift)
			root_rot = rot
		elif prop_walk and bone_name == "PropCanopy":
			rot = Quaternion(Vector3.RIGHT, roof_lag) * Quaternion(Vector3.BACK, sin(shove_phase * TAU - 0.6) * deg_to_rad(2.2) * flat_gait) * rot
		elif lamp_walk and bone_name == "Look":
			rot = Quaternion(Vector3.RIGHT, sin(lamp_cycle * 1.5 - 0.4) * deg_to_rad(9.0) * flat_gait) * rot
		elif lamp_walk and bone_name.begins_with("LampArm"):
			var idx := bone_name.right(1).to_int()
			var phase := lamp_cycle + float(idx) * TAU / 3.0
			rot = Quaternion(Vector3.RIGHT, sin(phase) * deg_to_rad(8.0) * flat_gait) * Quaternion(Vector3.UP, cos(phase) * deg_to_rad(6.0) * flat_gait) * rot
		elif lamp_walk and bone_name.begins_with("Lamp") and bone_name.length() == 5:
			var idx := bone_name.right(1).to_int()
			var phase := lamp_cycle + float(idx) * TAU / 3.0 - 0.55
			rot = Quaternion(Vector3.RIGHT, sin(phase) * deg_to_rad(10.0) * flat_gait) * rot
		elif i == _sway_bone and gait > 0.0:
			rot = Quaternion(Vector3.BACK, -lag_side * SHUFFLE_LAG_ROLL * gait) * Quaternion(Vector3.RIGHT, sin(beat * 2.0 - 0.7) * SHUFFLE_LAG_PITCH * gait) * rot
		elif i == _sprung_bone:
			var give: float = SPRUNG * float(_row.table.get("sway", 1.0))
			rot = Quaternion(Vector3.RIGHT, _lean.x * give) * Quaternion(Vector3.BACK, _lean.y * give) * rot
		elif i == _head_bone:
			rot = Quaternion(Vector3.UP, _head.x) * Quaternion(Vector3.RIGHT, _head.y) * rot
		if _wheels[i] != 0.0:
			rot *= Quaternion(Vector3.RIGHT, _wheels[i])
		skeleton.set_bone_pose_position(i, _row.origins[i] + _row.into[i] * off)
		skeleton.set_bone_pose_rotation(i, _row.into[i] * rot * _row.own[i])
	if pin_skel != Vector3.ZERO:
		var pin_off := root_rot.inverse() * pin_skel
		for bn: String in GROUNDED_BONES[kind]:
			var bi := skeleton.find_bone(bn)
			if bi >= 0:
				skeleton.set_bone_pose_position(bi, _row.origins[bi] + _row.into[bi] * (_off[bi] + pin_off))


# Distance (along the floor normal) the base drops below the floor plane when the parent
# reaction pivot tilts around the capsule centre (plus any root lean on top of it).
func _rock_lift(root_rot := Quaternion.IDENTITY, root_off := Vector3.ZERO) -> float:
	if plant_rock_sink or enemy == null or enemy.hangs or _answer == "hang":
		return 0.0
	if not enemy.is_on_floor() and absf(enemy.velocity.y) > 4.0:
		return 0.0
	var parent := get_parent() as Node3D
	if parent == null or parent.transform.basis.y.y > 0.99999:
		return 0.0
	var base: PackedVector3Array = _row.get("base", PackedVector3Array())
	if base.is_empty():
		return 0.0
	var up_enemy := enemy.global_basis.orthonormalized().inverse() * _up
	var root_origin: Vector3 = _row.origins[_row.root]
	var rock_xf := parent.transform * transform
	var floor_dot := Vector3(0.0, _feet, 0.0).dot(up_enemy)
	var deep_rock := 0.0
	var rest_dip := 0.0
	for pt in base:
		var posed := root_origin + root_off + root_rot * (pt - root_origin)
		deep_rock = maxf(deep_rock, floor_dot - (rock_xf * posed).dot(up_enemy))
		rest_dip = maxf(rest_dip, -pt.y)
	return maxf(0.0, deep_rock - rest_dip)


# Draws one part by itself in this finish until it comes off. Loose, it wears the machine's paint again.
func show_apart(part_name: String, finish: Material) -> MeshInstance3D:
	var piece: Dictionary = _row.pieces[part_name]
	var bone := skeleton.find_bone(piece.bone)
	var turn: Quaternion = _row.own[bone].inverse()
	var holder := BoneAttachment3D.new()
	holder.name = "On" + part_name
	skeleton.add_child(holder)
	holder.bone_idx = skeleton.get_bone_parent(bone)
	var view := MeshInstance3D.new()
	view.mesh = piece.mesh
	for surface in view.mesh.get_surface_count():
		Palette.override_surface(view, surface, finish)
	view.transform = skeleton.get_bone_rest(bone) * Transform3D(Basis(turn), turn * (piece.heart as Vector3))
	holder.add_child(view)
	_apart[part_name] = view
	_write_sizes()
	return view


func _write_sizes() -> void:
	for part_name in _row.pieces:
		_shrink(_row.pieces[part_name].bone, 0.0 if _gone.has(part_name) or _apart.has(part_name) or _lent.has(part_name) else 1.0)
	for part_name in _apart:
		_apart[part_name].visible = not _gone.has(part_name) and not _lent.has(part_name)
	_shrink(String(_row.table.load), 0.0 if _gone.has(LOAD) else _load)


# While `away`, the part is not drawn on it, because its owner shows it somewhere else.
func lend(part_name: String, away: bool) -> void:
	if away == _lent.has(part_name):
		return
	if away:
		_lent[part_name] = true
	else:
		_lent.erase(part_name)
	# What it lays down may be part of its hull.
	_level_reach = NAN
	_write_sizes()


# A part that is not there is drawn too small to see.
func _shrink(bone_name: String, size: float) -> void:
	var bone := skeleton.find_bone(bone_name)
	if bone >= 0:
		skeleton.set_bone_pose_scale(bone, Vector3.ONE * maxf(size, 0.001))


# What can come off it, biggest first: {name, mesh, weight, rolls, tool, at}. `at` is where the part is
# now, in the world. "look" is the head with the lamp, "load" what it would have thrown. A tool is what the machine hits with; it still stands and drives without one.
func parts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for part_name in _row.pieces:
		if not _gone.has(part_name) and (part_name != LOAD or _load > 0.5):
			out.append(_part(part_name))
	return out


# Takes a part off with everything that hangs on it and hands it over, standing where it was.
# The caller puts it in the world and decides where it goes. Null if it is off already.
func take_off(part_name: String) -> Node3D:
	if _gone.has(part_name) or not _row.pieces.has(part_name) or (part_name == LOAD and _load <= 0.5):
		return null
	var row := _part(part_name)
	var loose := MeshInstance3D.new()
	loose.name = part_name
	loose.mesh = row.mesh
	loose.transform = row.at
	_dress(loose)
	loose.set_instance_shader_parameter("inst_chip", _chip)
	loose.set_instance_shader_parameter("inst_number", number)
	loose.set_instance_shader_parameter("inst_lamp", -1.0)
	_gone[part_name] = true
	for other in _row.pieces:
		if not _gone.has(other) and _hangs_on(String(_row.pieces[other].bone), String(_row.pieces[part_name].bone)):
			var hung := take_off(other)
			if hung == null:
				continue
			hung.transform = loose.transform.affine_inverse() * hung.transform
			loose.add_child(hung)
	_write_sizes()
	return loose


func _part(part_name: String) -> Dictionary:
	var piece: Dictionary = _row.pieces[part_name]
	var bone := skeleton.find_bone(piece.bone)
	var turn: Quaternion = _row.own[bone].inverse()
	var at := skeleton.get_bone_global_pose(bone) * Transform3D(Basis(turn), turn * (piece.heart as Vector3))
	if _apart.has(part_name):
		at = skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)) * (_apart[part_name] as Node3D).transform
	return {"name": part_name, "mesh": piece.mesh, "weight": piece.weight, "rolls": piece.rolls, "tool": piece.tool,
		"at": skeleton.global_transform * at}


func _hangs_on(bone_name: String, on: String) -> bool:
	var up := bone_name
	while up != "":
		if up == on:
			return true
		up = String(_row.table.parts[up][0])
	return false


# What the enemy asks of whatever plays its body.
func hit() -> void:
	var side := 1.0 if (int(_clock * 10.0) & 1) == 0 else -1.0
	_lean_speed += Vector2(HIT_KICK.x, HIT_KICK.y * side) * EnemyMotion.motion_scale


# Only what is drawn waits where it was struck. The body is already on its way, and a wind-up is never held.
func hold_contact(seconds: float) -> void:
	if seconds <= 0.0 or _pose in BLOWS or _pose in LANDED or EnemyMotion.motion_scale <= 0.0:
		return
	_hold = seconds
	_held_age = 0.0
	_struck_at = (enemy.reaction_pivot as Node3D).global_position


func _hold_still(delta: float) -> void:
	if _held_age < 0.0:
		return
	var caught_up := 1.0 if _pose in BLOWS or _pose in LANDED else smoothstep(_hold, CATCH_UP, _held_age)
	(enemy.reaction_pivot as Node3D).global_position = _struck_at.lerp(enemy.global_position, caught_up)
	_held_age = -1.0 if caught_up >= 1.0 else _held_age + delta


# What it leaves behind is not its own business.
func die(_direction: Vector3, _land := Callable(), _wreck := {}) -> bool:
	return false


func follow_hulk(_hulk: Dictionary) -> void:
	pass


func is_procedural() -> bool:
	return true


func owns_bone(_skeleton: Skeleton3D, _bone: int) -> bool:
	return false


# The machine's current ground-tilt and lean relative to visual_root (without model yaw),
# so bolted equipment faces forward and rides flush in motion.
func chassis_tilt_transform() -> Transform3D:
	var slope := transform.basis * Basis(Vector3.UP, -_yaw)
	var lean := Basis(Vector3.RIGHT, _lean.x) * Basis(Vector3.BACK, _lean.y)
	return Transform3D(slope * lean, transform.origin)


# Transform of a seat at height `mount_y` (relative to enemy center, feet at -half_height)
# rigidly carried by a moving skeleton bone such as ramp_flipper's RampPlate.
func bone_mount_transform(bone_name: String, mount_y: float, half_height: float) -> Transform3D:
	var idx := skeleton.find_bone(bone_name) if skeleton != null else -1
	if idx < 0:
		return chassis_tilt_transform()
	var seat_in_skel := Vector3(0.0, mount_y + half_height, 0.0)
	var rest_global := skeleton.get_bone_global_rest(idx)
	var pose_global := skeleton.get_bone_global_pose(idx)
	var delta_bone := pose_global * rest_global.affine_inverse()
	var at_in_parent := transform * (delta_bone * seat_in_skel)
	var bone_rot := (transform.basis * delta_bone.basis * Basis(Vector3.UP, -_yaw)).orthonormalized()
	var lean := Basis(Vector3.RIGHT, _lean.x) * Basis(Vector3.BACK, _lean.y)
	# Return a transform such that `result * Vector3(0, mount_y + half_height, 0) == at_in_parent`.
	var basis_out := bone_rot * lean
	var local_seat := Vector3(0.0, mount_y + half_height, 0.0)
	return Transform3D(basis_out, at_in_parent - basis_out * local_seat)


func state() -> Dictionary:
	return {"clip": clip, "time": clip_time, "dying": false}
