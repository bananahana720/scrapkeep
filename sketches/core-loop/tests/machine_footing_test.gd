extends SceneTree
# smoke: fixed-fps=60 timeout=240s
# Nothing floats: in every pose each built machine still touches the ground it stands on, the ballast crew's stake is
# driven into it, and on a slope the machine lies along it on both sides.
# --plant-lifted-heel lifts the ballast crew's sled off its heels in the pull. --plant-tilted-twice tips every machine by
# the slope once more.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const BallastHeavy := preload("res://src/combat/ballast_heavy.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const OFF_GROUND_M := 0.06
# The hull keeps a few centimetres of its own from a slope.
const OFF_SLOPE_M := 0.10
const STAKE_DEEP_M := 0.2
# A hop leaves the ground and a machine on a hook hangs. The kite flies.
const IN_THE_AIR := ["hop", "hang"]
const FLIES := ["kite_drone"]
# It goes to its own place on the island, whatever it is spawned on.
const PICKS_ITS_PLACE := ["dispatcher"]
const SLOPE := deg_to_rad(12.0)
const ALONG := deg_to_rad(3.0)
const GAP_M := 7.0

var t := T.new("machine_footing_test")


func _initialize() -> void:
	EnemyClips.headless = true
	# The walk tilts bodies too, and stands still in a run without a picture unless told so.
	EnemyMotion.headless_idle = true
	_run.call_deferred()


func _run() -> void:
	for kind: String in MachineBody.BUILT:
		if not kind in FLIES:
			_stands(kind)
	var stake := BallastHeavy.TACKLE.instantiate()
	var post := stake.find_child("Stake", true, false) as MeshInstance3D
	t.check("the ballast crew's stake goes into the ground", post.mesh.get_aabb().position.y < -STAKE_DEEP_M, "%.2f" % post.mesh.get_aabb().position.y)
	stake.free()
	await _on_a_slope()
	quit(t.verdict())


func _stands(kind: String) -> void:
	var row: Dictionary = MachineBody.stock(kind)
	if kind == "ballast_heavy" and T.plant_active("--plant-lifted-heel"):
		var off: PackedVector3Array = row.poses.hauling[0]
		off[row.root] += Vector3.UP * 0.16
		row.poses.hauling[0] = off
	var body: Node3D = row.scene.instantiate()
	# Outside the tree a skeleton hands out its rest pose for ever.
	root.add_child(body)
	var skin := body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var bones := body.find_child("Skeleton3D", true, false) as Skeleton3D
	var floating := []
	for pose: String in row.poses:
		if pose.trim_suffix(MachineBody.LEFT) in IN_THE_AIR:
			continue
		for i in bones.get_bone_count():
			bones.set_bone_pose_position(i, row.origins[i] + row.into[i] * row.poses[pose][0][i])
			bones.set_bone_pose_rotation(i, row.into[i] * row.poses[pose][1][i] * row.own[i])
		var low: float = _lowest(skin, bones).y
		if low > OFF_GROUND_M:
			floating.append("%s %.2f m" % [pose, low])
	t.check("%s touches the ground in every pose" % kind, row.poses.size() > 1 and floating.is_empty(), ", ".join(floating))
	body.free()


# The lowest point of the drawn machine over the plane through `foot`, as (of its left half, of the whole, of its right half).
func _lowest(skin: MeshInstance3D, bones: Skeleton3D, foot := Vector3.ZERO, up := Vector3.UP) -> Vector3:
	var at: Array[Transform3D] = []
	for i in skin.skin.get_bind_count():
		var bone := skin.skin.get_bind_bone(i)
		if bone < 0:
			bone = bones.find_bone(skin.skin.get_bind_name(i))
		at.append(bones.global_transform * bones.get_bone_global_pose(bone) * skin.skin.get_bind_pose(i))
	var left := INF
	var right := INF
	for surface in skin.mesh.get_surface_count():
		var arrays := skin.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := ids.size() / points.size()
		for i in points.size():
			for slot in per:
				if weights[i * per + slot] > 0.5:
					var over := (at[ids[i * per + slot]] * points[i] - foot).dot(up)
					if points[i].x < 0.0:
						left = minf(left, over)
					else:
						right = minf(right, over)
	return Vector3(left, minf(left, right), right)


# All of them side by side on one slab.
func _on_a_slope() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	for i in 3:
		await physics_frame
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	slab.add_child(shape)
	root.add_child(slab)
	var up := Vector3.UP.rotated(Vector3.BACK, SLOPE)
	var top: Vector3 = game.player.ball_position() + Vector3(0.0, 90.0, 0.0)
	slab.global_transform = Transform3D(Basis(Vector3.BACK, SLOPE), top - up * 0.5)
	# Near enough for them to be stepped, too far for a blow.
	game.player.body().freeze = false
	game.player.reset_to(top + Vector3.UP * 26.0)
	await physics_frame
	game.player.body().freeze = true
	var units := {}
	for kind: String in MachineBody.BUILT:
		if not kind in FLIES + PICKS_ITS_PLACE:
			var x := (units.size() % 4 - 1.5) * GAP_M
			var z := (units.size() / 4 - 2) * GAP_M
			var unit = game.combat.spawn_enemy(kind, top + Vector3(x, x * tan(SLOPE) + 2.5, z))
			if "walk_speed" in unit:
				unit.walk_speed = 0.0
			units[kind] = unit
	for i in 150:
		await physics_frame
	for kind: String in units:
		var unit = units[kind]
		var machine = unit.machine
		# A leap or a lunge leans by itself.
		for i in 300:
			if machine.clip == MachineBody.REST and unit.is_on_floor():
				break
			await physics_frame
		if T.plant_active("--plant-tilted-twice"):
			machine.global_basis = Basis(Vector3.BACK, SLOPE) * machine.global_basis
		var off: float = machine.global_basis.y.angle_to(up)
		var low := _lowest(machine.skin, machine.skeleton, top, up)
		print("%s on the slope: %.1f degrees off it, left %.2f m, right %.2f m, clip %s" % [kind, rad_to_deg(off), low.x, low.z, machine.clip])
		t.check("%s lies along a slope" % kind, unit.is_on_floor() and off < ALONG, "%.1f degrees off, on the floor %s" % [rad_to_deg(off), unit.is_on_floor()])
		t.check("%s has both sides down on it" % kind, maxf(low.x, low.z) <= OFF_SLOPE_M, "left %.2f m, right %.2f m" % [low.x, low.z])
	# The flap it lays down no longer carries it, and what is left stands on the ground without it.
	var flipper = units.ramp_flipper
	# Its turn to attack is not what this measures.
	game.set_meta(AttackBudget.OFF_META, true)
	flipper.prime_attack()
	for i in 600:
		if flipper.part_apart() != null:
			break
		await physics_frame
	for i in 40:
		await physics_frame
	var stands := _lowest(flipper.machine.skin, flipper.machine.skeleton, top, up).y
	t.check("ramp_flipper stands on a slope with its flap laid down", flipper.part_apart() != null and absf(stands) <= OFF_SLOPE_M,
		"%.2f m, its flap away %s" % [stands, flipper.part_apart() != null])
	slab.free()
	game.free()
