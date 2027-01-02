extends SceneTree

# PLANT --plant-no-bricks -> [every mouth that is shut has its bricks, every open one has none]
# PLANT --plant-bright-salt -> [no ground is brighter than the ring that is the goal]
# PLANT --plant-high-rim -> [what stands round the bowl has its foot in the ground, and no ball gets up to it]
# PLANT --plant-lost-lump -> [a wall has its lumps, each round its own bone, and its grain stays on them]
# PLANT --plant-stuck-bone -> [every lump of a broken wall is drawn where it has fallen to]
# PLANT --plant-raw-lumps -> [while they fall, the lumps are drawn between the physics ticks, as their bodies are]
# PLANT --plant-left-lump -> [nothing is left of a lump that has gone, nor of the wall after the last]
# PLANT --plant-both-ruins -> [each rare bay shows its own ruin and nothing of the other]
# guards: src/presentation/wall_in_lumps.gd stand _process

const GreatBout := preload("res://src/world/great_bout.gd")
const GreatGround := preload("res://src/world/great_ground.gd")
const GreatPlace := preload("res://src/presentation/great_place.gd")
const GreatShow := preload("res://src/presentation/great_show.gd")
const GreatStone := preload("res://src/presentation/great_stone.gd")
const WallInLumps := preload("res://src/presentation/wall_in_lumps.gd")
const T := preload("res://tests/support/t.gd")
# A ball at 45 m a second comes up the wall to here.
const REACH_Y := 60.0
const LIGHT := Vector3(0.2126, 0.7152, 0.0722)
const LUMPS := 22


# All that a break asks of whoever looks at it.
class Onlooker:
	func shake(_much: float, _for_s: float) -> void:
		pass

	func shown_position() -> Vector3:
		return Vector3.ZERO


var t := T.new("great_place_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ground := GreatGround.new()
	ground.land = GreatGround.read("res://assets/grounds/climb.heights")
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/grounds/climb.json"))
	var place := GreatPlace.new()
	root.add_child(ground)
	root.add_child(place)
	place.setup(ground, plan)
	_mouths(place)
	_colours()
	_feet(ground)
	_bays(place)
	await _wall()
	quit(t.verdict())


func _mouths(place: GreatPlace) -> void:
	place.begin(GreatBout.FREE, [true, true, true], 0.0)
	if T.plant_active("--plant-no-bricks"):
		place.doors[2].visible = false
	var seen := [_drawn(place)]
	place.open(1)
	seen.append(_drawn(place))
	place.begin(GreatBout.THROWN, [true, false, true], 0.0)
	seen.append(_drawn(place))
	var _ok := t.eq("every mouth that is shut has its bricks, every open one has none", seen, [[true, true, true], [true, false, true], [false, false, false]])


static func _drawn(place: GreatPlace) -> Array:
	return place.doors.map(func(door: MeshInstance3D) -> bool: return door.visible and door.mesh.get_surface_count() > 0)


func _colours() -> void:
	var most := 0.0
	var goal := 0.0
	var each := RegEx.create_from_string("const vec3 (\\w+) = vec3\\(([\\d.]+), ([\\d.]+), ([\\d.]+)\\)")
	for found in each.search_all(GreatPlace.BOWL.code):
		var bright := Vector3(float(found.get_string(2)), float(found.get_string(3)), float(found.get_string(4))).dot(LIGHT)
		match found.get_string(1):
			"LIT":
				goal = bright
			"MORNING", "MORNING_FROM":
				pass
			"SALT" when T.plant_active("--plant-bright-salt"):
				most = maxf(most, bright * 2.0)
			_:
				most = maxf(most, bright)
	var _ok := t.check("no ground is brighter than the ring that is the goal", most > 0.0 and most < goal, "%.2f beside %.2f" % [most, goal])


func _feet(ground: GreatGround) -> void:
	var wrong: Array[String] = []
	for kind: String in GreatPlace.KINDS:
		var box := GreatPlace.mesh_of(GreatPlace.RIM, GreatPlace.KINDS[kind]).get_aabb()
		for at in GreatPlace.bays_of(kind):
			var foot := at.origin.y + box.position.y + (16.0 if T.plant_active("--plant-high-rim") else 0.0)
			# The front of the pier, where the ground is lowest.
			var front := at * Vector3(0.0, 0.0, 5.0)
			if foot > ground.height(front.x, front.z) or foot < REACH_Y:
				wrong.append("%s: %.1f over %.1f" % [kind, foot, ground.height(front.x, front.z)])
	var _ok := t.check("what stands round the bowl has its foot in the ground, and no ball gets up to it", wrong.is_empty(), ", ".join(wrong))


# A headless run keeps no colour of an instance, so this takes the colours from the place's own table and does to every
# corner what the shader does.
func _bays(place: GreatPlace) -> void:
	var wrong: Array[String] = []
	if not GreatStone.FINISH.shader.code.contains("VERTEX *= step(0.5, COLOR.a + COLOR.b);"):
		wrong.append("the shader no longer hides by blue and alpha")
	var ruin := GreatPlace.mesh_of(GreatPlace.RIM, "Ruin")
	var views := place.find_children("*", "MultiMeshInstance3D", false, false).filter(func(v: MultiMeshInstance3D) -> bool: return v.multimesh.mesh == ruin)
	var rare := GreatPlace.bays_of("B").size() + GreatPlace.bays_of("A").size()
	if views.size() != 1 or not views[0].multimesh.use_colors or views[0].multimesh.instance_count != rare:
		wrong.append("the rare bays are not one coloured multimesh of %d" % rare)
	var arrays := ruin.surface_get_arrays(0)
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var marks: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var wide := {}
	for kind: String in ["B", "A"]:
		var shows: Color = GreatPlace.SHOWS[kind]
		if kind == "B" and T.plant_active("--plant-both-ruins"):
			shows = Color.WHITE
		var seen := AABB()
		var astray := 0
		var count := 0
		for i in spots.size():
			var broken := marks[i].b >= 0.5
			var alone := marks[i].a >= 0.5
			var drawn := marks[i].a * shows.a + marks[i].b * shows.b >= 0.5
			if broken == alone or drawn != (broken if kind == "B" else alone):
				astray += 1
			elif drawn:
				seen = seen.expand(spots[i]) if count > 0 else AABB(spots[i], Vector3.ZERO)
				count += 1
		wide[kind] = seen.size.x
		if astray > 0 or count == 0:
			wrong.append("%s: %d corners astray, %d drawn" % [kind, astray, count])
	# Only the broken arch reaches to the next pier.
	if wide.B < wide.A + 10.0:
		wrong.append("the broken arch is %.1f wide, the pier alone %.1f" % [wide.B, wide.A])
	var _ok := t.check("each rare bay shows its own ruin and nothing of the other", wrong.is_empty(), ", ".join(wrong))


func _wall() -> void:
	var lumps := WallInLumps.Lumps.new()
	lumps.read(GreatPlace.BRICKS)
	if T.plant_active("--plant-lost-lump"):
		lumps.bones.pop_back()
		lumps.middles.pop_back()
		lumps.boxes.pop_back()
	_whole(lumps)
	var show := GreatShow.new()
	var onlooker := Onlooker.new()
	root.add_child(show)
	show.setup(onlooker, onlooker, null)
	var frame := Transform3D(Basis.from_euler(Vector3(0.0, 1.1, 0.0)), Vector3(40.0, 8.0, -25.0))
	show.break_wall(lumps, frame, frame * Vector3(0.0, 7.0, 0.0), -frame.basis.z)
	var walls := show.get_children().filter(func(n: Node) -> bool: return n.get_script() == WallInLumps)
	var wall: WallInLumps = walls[0]
	var bones: Skeleton3D = wall.get_node(wall.skeleton)
	await _falling(wall, bones, lumps)
	# Each lump is put somewhere of its own, turned and shrunk, as a fall would leave it.
	var bits: Array[Node] = []
	for i in wall.holders.size():
		var bit: RigidBody3D = wall.holders[i].get_parent()
		# Held still, and its tween with it, so that no drawn picture lags behind where it was put.
		bit.freeze = true
		bit.process_mode = Node.PROCESS_MODE_DISABLED
		bit.global_transform = Transform3D(Basis.from_euler(Vector3(0.1 * i, 0.2, -0.05 * i)), bit.global_position + Vector3(i, -0.5 * i, 2.0))
		wall.holders[i].scale = Vector3.ONE * 0.7
		bit.reset_physics_interpolation()
		bits.append(bit)
	for i in 3:
		await physics_frame
	await process_frame
	wall._process(0.0)
	if T.plant_active("--plant-stuck-bone"):
		bones.set_bone_pose(bones.find_bone("Bit05"), Transform3D(Basis.IDENTITY, lumps.middles[5]))
	var off: Array[String] = []
	var behind := 0
	for bind in wall.skin.get_bind_count():
		var bone_name := String(wall.skin.get_bind_name(bind))
		var bone := bones.find_bone(bone_name)
		var i := lumps.bones.find(bone_name)
		if bone < 0:
			off.append(bone_name + " has no bone")
		elif i < 0:
			behind += 1
			if bones.get_bone_pose_scale(bone).x > 0.001:
				off.append(bone_name + " still stands")
		else:
			var drawn := wall.global_transform * bones.get_bone_pose(bone) * wall.skin.get_bind_pose(bind)
			if not drawn.is_equal_approx(wall.holders[i].global_transform.translated_local(-lumps.middles[i])):
				off.append(bone_name)
	var _ok := t.check("every lump of a broken wall is drawn where it has fallen to", off.is_empty() and behind == 1 and wall.is_processing(), ", ".join(off))
	_gone(wall, bones, bits)
	show.free()


# Compared in the very frame the bones are set. Where a body is drawn and where its last tick left it have to differ now and
# then, or nothing was falling.
func _falling(wall: WallInLumps, bones: Skeleton3D, lumps: WallInLumps.Lumps) -> void:
	# A headless run draws as fast as it can, and 30 pictures would go by within a tick or two.
	Engine.max_fps = 120
	var off := 0
	var between := 0
	for frame in 30:
		await process_frame
		wall._process(0.0)
		var moved := false
		for bind in wall.skin.get_bind_count():
			var i := lumps.bones.find(String(wall.skin.get_bind_name(bind)))
			if i < 0:
				continue
			var bone := bones.find_bone(lumps.bones[i])
			var body := wall.holders[i].get_global_transform_interpolated()
			if T.plant_active("--plant-raw-lumps"):
				bones.set_bone_pose(bone, wall.global_transform.affine_inverse() * wall.holders[i].global_transform)
			var drawn := wall.global_transform * bones.get_bone_pose(bone) * wall.skin.get_bind_pose(bind)
			if not drawn.is_equal_approx(body.translated_local(-lumps.middles[i])):
				off += 1
			moved = moved or body.origin.distance_to(wall.holders[i].global_position) > 0.01
		between += int(moved)
	Engine.max_fps = 0
	var _ok := t.check("while they fall, the lumps are drawn between the physics ticks, as their bodies are", off == 0 and between >= 5,
		"%d bones off, %d of 30 pictures between ticks" % [off, between])


func _whole(lumps: WallInLumps.Lumps) -> void:
	var arrays := lumps.mesh.surface_get_arrays(0)
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var holds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var rest: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var rest_z: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	@warning_ignore("integer_division")
	var each := holds.size() / spots.size()
	var torn := 0
	var grain := 0
	for i in spots.size():
		if not is_equal_approx(weights[i * each], 1.0):
			torn += 1
		if rest_z[i].y < 1.5 or Vector3(rest[i].x, rest[i].y, rest_z[i].x).distance_to(spots[i]) > 0.02:
			grain += 1
	# A corner hung on the wrong bone makes its lump far wider than a few bricks.
	var wide := lumps.boxes.filter(func(box: AABB) -> bool: return box.get_longest_axis_size() > 12.0 or not box.has_point(Vector3.ZERO)).size()
	var _ok := t.check("a wall has its lumps, each round its own bone, and its grain stays on them",
		lumps.bones.size() == LUMPS and lumps.behind.size() == 1 and torn == 0 and grain == 0 and wide == 0,
		"%d lumps, %d behind, %d corners torn, %d off their grain, %d lumps astray" % [lumps.bones.size(), lumps.behind.size(), torn, grain, wide])


func _gone(wall: WallInLumps, bones: Skeleton3D, bits: Array[Node]) -> void:
	@warning_ignore("integer_division")
	var half := bits.size() / 2
	for i in half:
		bits[i].free()
	wall._process(0.0)
	var left: Array[int] = []
	for i in bits.size():
		if (bones.get_bone_pose_scale(i).x < 0.001) != (i < half):
			left.append(i)
	var early := wall.is_queued_for_deletion()
	for i in range(half, bits.size() - (1 if T.plant_active("--plant-left-lump") else 0)):
		bits[i].free()
	wall._process(0.0)
	var _ok := t.check("nothing is left of a lump that has gone, nor of the wall after the last",
		left.is_empty() and not early and wall.is_queued_for_deletion(), "bones wrong %s, gone early %s, wall left %s" % [left, early, not wall.is_queued_for_deletion()])
