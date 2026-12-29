# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# Nothing of the dam stands in the water that climbs it: its arm folds up against the wall while the gates open. And the
# reservoir comes over the crest behind that water, never before it, down to where it no longer lies level.

# PLANT --plant-arm-stays -> [with the gates open nothing of the dam stands before the water]: the arm does not fold
# PLANT --plant-arm-looks-out -> [once the water stands over it the arm is gone]: the folded arm stays in the water
# PLANT --plant-arm-lost -> [in the built park the arm reaches out over the yard until the gates open]: it hangs nowhere
# PLANT --plant-lake-before -> [the lake lies behind the climbing water everywhere]: it turns with the dam, out over the yard

const DamRig := preload("res://src/world/park/dam_rig.gd")
const T := preload("res://tests/support/t.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const VIEWS := ["landmark_dam", "landmark_dam_mid", "landmark_dam_far"]
# Beside the climbing water and below the foot of its wall this test does not look.
const HALF_M := 42.0
const FROM_Y := 6.0


class RigProbe extends DamRig:
	func lake(ride) -> MeshInstance3D:
		_lake = MeshInstance3D.new()
		add_child(_lake)
		_lay_lake(ride)
		return _lake


var t := T.new("dam_water_clear_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var row: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	var river: Dictionary = row.exit.river
	var foot := Vector3(river.foot[0], river.foot[1], river.foot[2])
	var landmark := Node3D.new()
	root.add_child(landmark)
	landmark.position = Vector3(row.landmark.at[0], 0.0, row.landmark.at[1])
	landmark.rotation_degrees.y = row.landmark.yaw_deg
	for view: String in VIEWS:
		landmark.add_child(load("res://assets/models/park/%s.glb" % view).instantiate())
	var rig := RigProbe.new()
	rig.landmark = landmark
	var whole := _triangles(landmark)
	landmark.add_child(rig)
	rig.cut_arm()
	var arm := rig.arm()
	t.eq("the arm and the dam have all the triangles the model had", _triangles(landmark), whole)
	t.eq("the arm is taken out of each of the dam's views", arm.get_child_count(), VIEWS.size())
	var line := DamRig.over_crest(river.bend_m, river.rise_m)
	line.insert(0, Vector2(river.bend_m, 40.0))
	line.insert(0, Vector2(23.0, 23.0))
	line.insert(0, Vector2(17.5, 10.0))
	line.insert(0, Vector2(9.0, 2.4))
	t.check("with the gates shut the arm reaches out over the yard", _before(landmark, foot, line) > 15.0)
	if not T.plant_active("--plant-arm-stays"):
		arm.rotation.x = DamRig.ARM_FOLDED
	var out := _before(landmark, foot, line)
	t.check("with the gates open nothing of the dam stands before the water", out <= 0.0, "%.1f m" % out)
	var ride := DamRide.new(row.exit, 26.0, null, Vector3.BACK)
	var lake := rig.lake(ride)
	if T.plant_active("--plant-lake-before"):
		lake.rotation = Vector3.ZERO
	var most := -INF
	var far := -INF
	var wide := 0.0
	for corner: Vector3 in lake.mesh.get_faces():
		var at := lake.global_transform * corner - foot
		most = maxf(most, _out_of(at, line) if at.y < line[-1].y - DamRig.LAKE_UNDER_M - 0.01 else -INF)
		far = maxf(far, at.z)
		wide = maxf(wide, absf(at.x))
	t.check("the lake lies behind the climbing water everywhere", most < -0.5 and far > 800.0 and wide <= HALF_M + 0.01, "%.2f m before it, and %.0f m far" % [most, far])
	# Beside the climbing water the lake has a front that ends in the air. It only shows from above, and there it lies behind.
	var sides: MeshInstance3D = lake.get_child(0)
	var lowest := INF
	var nearest := INF
	for corner: Vector3 in sides.mesh.get_faces():
		var at := sides.global_transform * corner - foot
		lowest = minf(lowest, at.y)
		nearest = minf(nearest, at.z)
	t.check("beside the climbing water the lake lies level and does not reach before the wall",
			lowest > river.rise_m - DamRig.LAKE_UNDER_M - 0.1 and nearest > river.bend_m, "%.1f m up, %.1f m on" % [lowest, nearest])
	landmark.free()
	await _in_the_park(foot, line)
	quit(t.verdict())


# The park as the game builds it, up to the moment the water comes.
func _in_the_park(foot: Vector3, line: PackedVector2Array) -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	while game.flow == null:
		await process_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _wait(1.0)
	var rig: Node = null
	for found: Node in root.find_children("DamRig", "", true, false):
		if found.landmark.global_position.distance_to(foot) < 100.0:
			rig = found
	var arm: Node3D = rig.arm()
	if T.plant_active("--plant-arm-lost"):
		arm.get_parent().remove_child(arm)
	var landmark: Node3D = rig.landmark
	var coarse := 0
	var alone: Array[String] = []
	for own: MeshInstance3D in arm.get_children():
		var view: MeshInstance3D = landmark.get_node(String(own.name).trim_prefix("Arm_"))
		if view.get_node_or_null(view.visibility_parent) != own.get_node_or_null(own.visibility_parent):
			alone.append(own.name)
	for view: MeshInstance3D in landmark.find_children("landmark_dam*", "MeshInstance3D", true, false):
		coarse += RenderingServer.mesh_get_surface(view.mesh.get_rid(), 0).get("lods", []).size()
	t.check("in the built park the arm reaches out over the yard until the gates open",
			arm.is_inside_tree() and arm.get_child_count() == VIEWS.size() and _before(landmark, foot, line) > 15.0)
	t.eq("each view of the arm is drawn when the dam's own is", alone, [] as Array[String])
	t.check("the dam keeps its coarser levels of detail", coarse >= 9, "%d" % coarse)
	game.flow.unseal()
	await _wait(DamRig.BREAKTHROUGH + 0.1)
	var out := _before(landmark, foot, line)
	t.check("in the built park nothing of the dam stands before the water when it comes", out <= 0.0, "%.1f m" % out)
	# From the yard one looks at the climbing water for as long as it runs, and waves would let the arm look out of it.
	await _wait(3.0)
	if T.plant_active("--plant-arm-looks-out"):
		arm.visible = true
	t.check("once the water stands over it the arm is gone", not arm.is_visible_in_tree())
	rig.reset_gates()
	t.check("and it is back over the yard for the next try", arm.is_visible_in_tree() and is_zero_approx(arm.rotation.x))
	game.queue_free()
	await process_frame


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _triangles(of: Node) -> int:
	var count := 0
	for view: MeshInstance3D in of.find_children("*", "MeshInstance3D", true, false):
		count += view.mesh.get_faces().size() / 3
	return count


# How far the drawn faces under `of` stand out before the water, at most. Below zero: all of them lie behind it.
func _before(of: Node, foot: Vector3, line: PackedVector2Array) -> float:
	var most := -INF
	for view: MeshInstance3D in of.find_children("*", "MeshInstance3D", true, false):
		var faces := view.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a := view.global_transform * faces[i] - foot
			var b := view.global_transform * faces[i + 1] - foot - a
			var c := view.global_transform * faces[i + 2] - foot - a
			if minf(a.z, a.z + minf(b.z, c.z)) > line[-1].x or maxf(a.y, a.y + maxf(b.y, c.y)) < FROM_Y:
				continue
			var steps := clampi(ceili(maxf(b.length(), c.length())), 1, 60)
			for p in steps + 1:
				for q in steps + 1 - p:
					var at := a + b * p / steps + c * q / steps
					if absf(at.x) < HALF_M and at.y > FROM_Y:
						most = maxf(most, _out_of(at, line))
	return most


# How far `at` lies on the yard's side of the water's line at its height.
func _out_of(at: Vector3, line: PackedVector2Array) -> float:
	for i in line.size() - 1:
		if at.y >= line[i].y and at.y <= line[i + 1].y:
			return lerpf(line[i].x, line[i + 1].x, inverse_lerp(line[i].y, line[i + 1].y, at.y)) - at.z
	return -INF
