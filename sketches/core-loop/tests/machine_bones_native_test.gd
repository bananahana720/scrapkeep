# guards: src/presentation/machine_bones.gd of
# guards: src/presentation/machine_bones.gd aim
# guards: src/presentation/machine_bones.gd write
# guards: src/presentation/machine_bones.gd _packed
extends SceneTree

# A machine's bones come out of the library as out of the script, to the last bit, and on Linux the library is used.

const T := preload("res://tests/support/t.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const MachineBones := preload("res://src/presentation/machine_bones.gd")

const SEED := 51
const ROUNDS := 2
const NATIVE := &"MachinePoserNative"

var t := T.new("machine_bones_native_test")
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ClassDB.class_exists(NATIVE):
		if OS.get_name() == "Linux":
			_check("the library has MachinePoserNative", false, "missing")
		else:
			print("no MachinePoserNative in the library on %s: nothing to compare" % OS.get_name())
			_check("only Linux must have the class", true)
		quit(t.verdict())
		return
	var had := OS.has_environment("HORDE_NATIVE")
	var word := OS.get_environment("HORDE_NATIVE")
	OS.unset_environment("HORDE_NATIVE")
	for kind: String in MachineBody.BUILT:
		_bones_agree(kind)
	for kind: String in MachineBody.BUILT:
		await _bodies_agree(kind)
	if had:
		OS.set_environment("HORDE_NATIVE", word)
	MachineBody.reset_for_tests()
	quit(t.verdict())


func _check(what: String, good: bool, detail := "") -> void:
	var _passed: Variant = t.check(what, good, detail)


func _num(from: float, to: float) -> float:
	return _rng.randf_range(from, to)


func _often_zero(from: float, to: float) -> float:
	return 0.0 if _rng.randf() < 0.5 else _num(from, to)


func _vec(most: float) -> Vector3:
	return Vector3(_num(-most, most), _num(-most, most), _num(-most, most))


func _turned(most: float) -> Quaternion:
	return Quaternion.from_euler(_vec(most))


func _skeleton(row: Dictionary) -> Array:
	var packed: PackedScene = row.scene
	var scene := packed.instantiate()
	root.add_child(scene)
	return [scene, scene.find_child("Skeleton3D", true, false)]


func _both(a: Object, b: Object, method: StringName, args: Array) -> void:
	var _a: Variant = a.callv(method, args)
	var _b: Variant = b.callv(method, args)


func _bones_agree(kind: String) -> void:
	var row := MachineBody.stock(kind)
	var one := _skeleton(row)
	var two := _skeleton(row)
	var slow_at: Skeleton3D = one[1]
	var fast_at: Skeleton3D = two[1]
	MachineBones.script_only = true
	var slow := MachineBones.of(row, slow_at)
	MachineBones.script_only = false
	var fast := MachineBones.of(row, fast_at)
	_check("%s: the library sets its bones" % kind, fast.get_class() == NATIVE and slow.get_class() != NATIVE, "%s and %s" % [fast.get_class(), slow.get_class()])

	_rng.seed = SEED + hash(kind)
	var all_poses: Dictionary = row.poses
	var poses := all_poses.size()
	var bones := slow_at.get_bone_count()
	var whirl: int = row.moves.whirl
	var planted := 0.0
	var bad_pose := ""
	var bad_global := ""
	var bad_return := ""
	for step in 128 * ROUNDS:
		var flags := step % 128
		var where := "step %d flags %d" % [step, flags]
		if step % 37 == 36:
			_both(slow, fast, &"settle", [_rng.randi_range(0, poses - 1)])
		_both(slow, fast, &"poses", [step % poses, _rng.randi_range(0, poses - 1), _rng.randi_range(0, poses - 1), _rng.randi_range(0, poses - 1), flags])
		if _rng.randf() < 0.6:
			_both(slow, fast, &"leave", [_rng.randf() < 0.5])
		if whirl >= 0 and _rng.randf() < 0.2:
			_both(slow, fast, &"tip_over", [_num(0.0, 3.0 * PI)])
		_both(slow, fast, &"drive", [_num(-0.3, 0.3), _num(0.0, 0.2), _rng.randf() < 0.2, _rng.randi_range(-1, bones - 1)])
		if _rng.randf() < 0.3:
			_both(slow, fast, &"turn", [_rng.randi_range(-1, bones - 1), _num(-TAU, TAU)])
		if _rng.randf() < 0.3:
			_both(slow, fast, &"slide", [_rng.randi_range(0, bones - 1), _vec(0.3)])
		if _rng.randf() < 0.3:
			_both(slow, fast, &"stir", [_rng.randi_range(0, bones - 1), _turned(0.5), _vec(0.1)])
		var motion: float = [0.0, 1.0, 1.0, _num(0.0, 1.0)][_rng.randi_range(0, 3)]
		var beat := -INF if _rng.randf() < 0.05 else _num(-0.3, 0.4)
		_both(slow, fast, &"aim", [_num(0.0, 1.0), _num(0.0, 1.1), beat, _rng.randf() < 0.5, _num(0.0, 1.0), _num(0.5, 1.0), motion])
		var said := [_num(0.0, 1.0), motion, _num(0.0, 200.0), _num(0.0, 1.6), _often_zero(-12.0, 12.0), Vector2(_num(-0.16, 0.16), _num(-0.16, 0.16)),
			Vector2(_num(-2.4, 2.4), _num(-0.6, 0.7)), _turned(0.2), _often_zero(0.0, 1.0), _often_zero(0.0, 1.0), _often_zero(-2.6, 2.6),
			_num(0.0, 3.0 * PI), _num(-1.0, 1.0), _num(-10.0, 10.0), _often_zero(0.0, TAU), planted, _num(1.0 / 120.0, 1.0 / 30.0)]
		var by_script: float = slow.callv(&"write", said)
		var by_library: float = fast.callv(&"write", said)
		planted = by_script
		if bad_return == "" and var_to_bytes(by_script) != var_to_bytes(by_library):
			bad_return = "%s: %s and %s" % [where, var_to_str(by_script), var_to_str(by_library)]
		for i in bones:
			var a := [slow_at.get_bone_pose_position(i), slow_at.get_bone_pose_rotation(i)]
			var b := [fast_at.get_bone_pose_position(i), fast_at.get_bone_pose_rotation(i)]
			if bad_pose == "" and var_to_bytes(a) != var_to_bytes(b):
				bad_pose = "%s bone %s: %s and %s" % [where, row.names[i], var_to_str(a), var_to_str(b)]
			if bad_global == "" and var_to_bytes(slow_at.get_bone_global_pose(i)) != var_to_bytes(fast_at.get_bone_global_pose(i)):
				bad_global = "%s bone %s" % [where, row.names[i]]
	_check("%s: every bone's pose is the same" % kind, bad_pose == "", bad_pose)
	_check("%s: every bone's global pose is the same" % kind, bad_global == "", bad_global)
	_check("%s: write() gives back the same" % kind, bad_return == "", bad_return)
	slow_at.owner.free()
	fast_at.owner.free()


# A machine in a pose off its rest, through what anyone may tell it.
func _stand(kind: String, parent: Node3D, script_only: bool) -> MachineBody:
	MachineBones.script_only = script_only
	var body: MachineBody = MachineBody.stand(kind, parent, 0.0)
	MachineBones.script_only = false
	var row := MachineBody.stock(kind)
	var names: PackedStringArray = row.names
	body.play_instead({"rest": "windup"})
	body.slide_part(names[names.size() - 1], Vector3(0.05, 0.1, -0.07))
	body.settle()
	return body


# What the fight reads off the bones.
func _read(body: MachineBody) -> Array:
	var row := MachineBody.stock(body.kind)
	var out := [body.mouth()]
	var table: Dictionary = row.table
	var pieces: Dictionary = row.pieces
	var sockets: Dictionary = table.get("sockets", {})
	for socket_name: String in sockets:
		out.append(body.socket_at(socket_name))
	if pieces.has("load"):
		out.append(body.load_at())
		out.append(body.load_spot())
	for bone: String in row.names:
		out.append(body.bone_mount_transform(bone, 0.8, 0.4))
	for part: Dictionary in body.parts():
		out.append(part.at)
	for uniform: String in ["inst_dent", "inst_dent_way", "inst_dent_part"]:
		out.append(body.skin.get_instance_shader_parameter(uniform))
	return out


func _bodies_agree(kind: String) -> void:
	var holders: Array[Node3D] = [Node3D.new(), Node3D.new()]
	var bodies: Array[MachineBody] = []
	for i in 2:
		root.add_child(holders[i])
		bodies.append(_stand(kind, holders[i], i == 0))
	# The sockets follow their bones a frame later.
	await process_frame
	await process_frame
	var before := [_read(bodies[0]), _read(bodies[1])]
	for body in bodies:
		body.dent(Vector3(1.0, 1.0, 0.3), Vector3(-1.0, 0.0, -0.3).normalized(), 1.0)
	await process_frame
	await process_frame
	var after := [_read(bodies[0]), _read(bodies[1])]
	_check("%s: a live machine reads the same from both" % kind, var_to_bytes(before[0]) == var_to_bytes(before[1]))
	_check("%s: and after a dent" % kind, var_to_bytes(after[0]) == var_to_bytes(after[1]))
	for holder in holders:
		holder.free()
