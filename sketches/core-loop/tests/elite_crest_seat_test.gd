extends SceneTree
# smoke: fixed-fps=60 timeout=240s
# The crest of an elite stands on its machine: every built kind names a place for it, the iron that carries it goes
# into the machine there, and the crest goes along when that part moves.
# --plant-no-seat takes the place away from one kind. --plant-in-the-air leaves every crest on the body's middle axis.
# --plant-in-the-screw puts the burrower's crest so near that its screw turns through it.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const Elite := preload("res://src/combat/elite_affixes.gd")
const T := preload("res://tests/support/t.gd")

const AFFIX := "verb_brace"
# The foot plate of every crest, from its middle.
const FOOT := Vector2(0.27, 0.30)
# Irons that end this near to each other hold on to the same spot.
const SAME_SPOT := 0.15
const TOUCH := 0.05
const AT := Vector2(-45.0, -26.0)
# Its crest stands on the collar, and the screw and the head turn and tilt beside it.
const SCREW := "burrower"
const SCREW_BONE := "BurrowMarker"
const NEAR_SCREW := [SCREW_BONE, -0.55, 0.34, -1.78]

var t := T.new("elite_crest_seat_test")
var no_seat := T.plant_active("--plant-no-seat")
var in_the_air := T.plant_active("--plant-in-the-air")
var in_the_screw := T.plant_active("--plant-in-the-screw")
var game


class YardGame extends Game:
	func _chosen_table():
		return YardTable


func _initialize() -> void:
	SimClock.ticks = true
	EnemyClips.headless = true
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_hooker")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)


func _run() -> void:
	if no_seat:
		MachineBody.stock("anchor_crew").table.erase("crest")
	if in_the_screw:
		MachineBody.stock(SCREW).table.crest = NEAR_SCREW
	await _boot()
	for kind: String in MachineBody.BUILT:
		await _stands(kind)
	for affix: String in Elite.biome_ids(2):
		await _clear_of_the_screw(affix)
	game.free()
	quit(t.verdict())


func _stands(kind: String) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _frames(3)
	var unit = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(AT.x, AT.y, 1.25))
	var machine = unit.machine
	# Up to its first steps a machine has no enemy to follow and only stands there.
	for i in 30:
		if machine.enemy != null:
			break
		await physics_frame
	unit.set_physics_process(false)
	await _frames(2)
	unit.apply_elite_cue(AFFIX, 1)
	var seat: Node3D = machine.crest_seat()
	if not t.check("%s says where its crest stands" % kind, seat != null):
		return
	var crown := unit.elite_cue().get_node("AffixCrown") as Node3D
	if in_the_air:
		seat.get_node("CrestHold").free()
		crown.position = Vector3(0.0, unit.half_height / unit.body_size, 0.0)
	_holds_on(kind, machine)
	await _frames(2)
	t.check("%s: the foot of the crest is on its place" % kind, crown.global_position.distance_to(seat.global_position) < 0.01,
		"%.2f m off" % crown.global_position.distance_to(seat.global_position))
	# Its owner stands still here, so nobody else wakes the body when it is far from the ball.
	machine.set_physics_process(true)
	var ahead: Vector3 = machine.global_basis * Vector3.FORWARD
	t.check("%s: at rest the crest points where the machine points" % kind, crown.global_basis.z.normalized().dot(ahead.normalized()) > 0.95)
	for i in 60:
		machine.answer("windup")
		await physics_frame
	ahead = (machine.global_basis * Vector3.FORWARD).normalized()
	var flat := Vector3(crown.global_basis.z.x, 0.0, crown.global_basis.z.z).normalized()
	t.check("%s: in the wind-up too" % kind, machine.clip == "windup" and flat.dot(ahead) > 0.9, "%s, %.2f" % [machine.clip, flat.dot(ahead)])
	t.check("%s: and the crest is still on its place" % kind, crown.global_position.distance_to(seat.global_position) < 0.05)
	machine.answer("")
	var badge := unit.elite_cue().get_node("ShapeCarrier") as Node3D
	var top: float = (crown.transform * (crown as MeshInstance3D).mesh.get_aabb()).end.y
	t.check("%s: the name stands above the crest" % kind, badge.position.y > top + 0.25)

	var was: Transform3D = seat.global_transform
	var spot: Array = MachineBody.stock(kind).table.crest
	var bone: int = machine.skeleton.find_bone(spot[0])
	machine.skeleton.set_bone_pose_rotation(bone, machine.skeleton.get_bone_pose_rotation(bone) * Quaternion(Vector3.RIGHT, 0.3))
	machine.set_physics_process(false)
	await _frames(2)
	t.check("%s: its place goes along with the part" % kind, was.basis.get_rotation_quaternion().angle_to(seat.global_basis.get_rotation_quaternion()) > 0.25)
	t.check("%s: so does the crest" % kind, crown.global_position.distance_to(seat.global_position) < 0.01
		and crown.global_basis.y.normalized().dot(seat.global_basis.y.normalized()) > 0.99)

	unit.apply_elite_cue("")
	await _frames(2)
	t.check("%s: nothing of it is left when the crest is gone" % kind, machine.skeleton.find_child("OnCrest*", false, false) == null)


# In every pose of the machine, to either side: no edge of a moving part goes through a face of the crest, nor the other way.
func _clear_of_the_screw(affix: String) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _frames(3)
	var unit = game.combat.spawn_enemy(SCREW, game.ctx.terrain.drop_point(AT.x, AT.y, 1.25))
	unit.set_physics_process(false)
	await _frames(2)
	unit.apply_elite_cue(affix, 1)
	unit.step_affix_rig(0.0)
	var machine = unit.machine
	machine.set_physics_process(false)
	var bones: Skeleton3D = machine.skeleton
	var foot := bones.find_bone(SCREW_BONE)
	var on_foot: Transform3D = (bones.global_transform * bones.get_bone_global_pose(foot)).affine_inverse() * (machine.crest_seat().get_node("CrestHold") as Node3D).global_transform
	var crown := unit.elite_cue().get_node("AffixCrown") as MeshInstance3D
	var crest_faces := crown.mesh.get_faces()
	var crest := TriangleMesh.new()
	crest.create_from_faces(crest_faces)
	var crest_edges := _edges(crest_faces)
	var parts := {}
	for bone in bones.get_bone_count():
		var body := _faces_of(machine.skin, bone)
		var faces := body.get_faces()
		if bone != foot and not faces.is_empty():
			parts[bone] = [body, _edges(faces), bones.get_bone_global_rest(bone)]
	var row: Dictionary = MachineBody.stock(SCREW)
	var through := []
	for pose: String in row.poses:
		for i in bones.get_bone_count():
			bones.set_bone_pose_position(i, row.origins[i] + row.into[i] * row.poses[pose][0][i])
			bones.set_bone_pose_rotation(i, row.into[i] * row.poses[pose][1][i] * row.own[i])
		for bone: int in parts:
			# From the crest's own space to the part as it was built.
			var over: Transform3D = parts[bone][2] * bones.get_bone_global_pose(bone).affine_inverse() * bones.get_bone_global_pose(foot) * on_foot
			if _cuts(crest_edges, over, parts[bone][0]) or _cuts(parts[bone][1], over.affine_inverse(), crest):
				through.append("%s in %s" % [bones.get_bone_name(bone), pose])
	t.check("%s with %s: nothing goes through the crest in any of its %d poses" % [SCREW, affix, row.poses.size()],
		parts.size() >= 4 and row.poses.size() >= 30 and through.is_empty(), ", ".join(through))


func _edges(faces: PackedVector3Array) -> PackedVector3Array:
	var seen := {}
	var out := PackedVector3Array()
	for i in faces.size():
		var a := faces[i]
		var b := faces[i - 2 if i % 3 == 2 else i + 1]
		if not seen.has([a, b]) and not seen.has([b, a]):
			seen[[a, b]] = true
			out.append_array([a, b])
	return out


func _cuts(edges: PackedVector3Array, over: Transform3D, body: TriangleMesh) -> bool:
	for i in range(0, edges.size(), 2):
		if not body.intersect_segment(over * edges[i], over * edges[i + 1]).is_empty():
			return true
	return false


# In the pose it was built in: the irons under the foot plate cut the faces of the part that carries them.
func _holds_on(kind: String, machine) -> void:
	var spot: Array = MachineBody.stock(kind).table.crest
	var bone: int = machine.skeleton.find_bone(spot[0])
	var body := _faces_of(machine.skin, bone)
	var foot: Vector3 = machine.skeleton.get_bone_global_rest(bone).origin + Vector3(spot[1], spot[2], spot[3])
	var bracket: Mesh = MachineBody.stock(kind).bracket
	var spots: Array[Vector3] = []
	if bracket == null:
		for x: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			for z: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var corner := foot + Vector3(x * FOOT.x, TOUCH, z * FOOT.y)
				_note(spots, body.intersect_segment(corner, corner + Vector3.DOWN * TOUCH * 2.0))
	else:
		var faces := bracket.get_faces()
		for i in faces.size():
			_note(spots, body.intersect_segment(foot + faces[i], foot + faces[i - 2 if i % 3 == 2 else i + 1]))
	t.check("%s: the crest is held in two places or more" % kind, spots.size() >= 2, "%d on %s" % [spots.size(), spot[0]])


func _note(spots: Array[Vector3], hit: Dictionary) -> void:
	if hit.is_empty():
		return
	for known in spots:
		if known.distance_to(hit.position) < SAME_SPOT:
			return
	spots.append(hit.position)


func _faces_of(skin: MeshInstance3D, bone: int) -> TriangleMesh:
	var bind := -1
	for i in skin.skin.get_bind_count():
		if String(skin.skin.get_bind_name(i)) == skin.get_parent().get_bone_name(bone) or skin.skin.get_bind_bone(i) == bone:
			bind = i
	var faces := PackedVector3Array()
	for surface in skin.mesh.get_surface_count():
		var arrays := skin.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			for slot in 4:
				if weights[i * 4 + slot] > 0.5 and bones[i * 4 + slot] == bind:
					faces.append(points[i])
	var body := TriangleMesh.new()
	body.create_from_faces(faces)
	return body
