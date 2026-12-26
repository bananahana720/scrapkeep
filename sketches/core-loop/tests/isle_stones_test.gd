extends SceneTree
# smoke: timeout=60s
# PLANT --plant-bare-stone -> [no stone hangs over a ball, 0 deg]
# PLANT --plant-lip -> [round the heap the ground is bare]

# The stones that lean round the fallen mountain's tip stand on the ground: a ball swept over them from twelve sides is
# nowhere met from above, and the two beside the road out leave its running surface free. On flat ground.
# Where no road leads by, on ground that goes up and down: a ball that rolls round the heap finds the bare ground, and on
# the side it comes by there is no stone.

const Rig := preload("res://src/world/park/isle_rig.gd")
const T := preload("res://tests/support/t.gd")

const FOOT := Vector3(Rig.ASIDE_M, 0.0, 0.0)
const RADIUS := 1.0
const REACH := 24.0
const STEP := 0.5
# Down from above it: the ball may drop this far in one step and climb a little more than its own radius.
const UP := 1.2
const DROP := 4.0
const FROM_ABOVE := -0.1

var t := T.new("isle_stones_test")


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		out.resize(points.size())
		return out


class Waves:
	func height(x: float, z: float) -> float:
		return 1.6 * sin(x / 11.0) + 1.1 * sin(z / 8.0)

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		for point in points:
			out.append(height(point.x, point.y))
		return out


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var road: StaticBody3D = Rig.build_road(Vector3.UP * Rig.ROAD_RISE_M, FOOT, Flat.new())
	root.add_child(road)
	var stones := road.get_node("Rock").get_children()
	t.eq("every stone is there", stones.size(), Rig.LEANING.size())
	var nearest := INF
	for stone: MeshInstance3D in stones:
		nearest = minf(nearest, (stone.transform * stone.mesh.get_aabb()).position.x)
	t.check("none stands on the road", nearest > Rig.ROAD_LANE_M + 2.0 * RADIUS, "%.1f m from its middle" % nearest)
	if T.plant_active("--plant-bare-stone"):
		_bare(road)
	await physics_frame
	await physics_frame
	for deg in range(0, 360, 30):
		var hung := _sweep(deg_to_rad(deg))
		t.check("no stone hangs over a ball, %d deg" % deg, hung.is_empty(), str(hung.slice(0, 3)))
	road.free()
	await _heap_alone()
	quit(t.verdict())


func _heap_alone() -> void:
	var ground := Waves.new()
	var foot := Vector3(30.0, ground.height(30.0, 40.0), 40.0)
	var heap: StaticBody3D = Rig.build_heap(foot, Vector3.RIGHT, ground)
	root.add_child(heap)
	if T.plant_active("--plant-lip"):
		var sheet := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(80.0, 0.2, 80.0)
		sheet.shape = box
		heap.add_child(sheet)
		sheet.position = foot + Vector3.UP * 0.4
	await physics_frame
	await physics_frame
	var space := root.world_3d.direct_space_state
	var highest := 0.0
	var where := ""
	var top := 0.0
	for deg in range(0, 360, 3):
		var out := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(deg))
		for far in range(0, 70):
			var at := foot + out * far
			at.y = ground.height(at.x, at.z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30.0, at + Vector3.UP * 0.01))
			if hit.is_empty():
				continue
			var over: float = hit.position.y - at.y
			top = maxf(top, over)
			# On the far side the stones lean.
			if far > (Rig.HEAP_ROOM_M - 2.0 if out.x > 0.0 else Rig.HEAP_REACH.y + 1.0) and over > highest:
				highest = over
				where = "%d deg, %d m" % [deg, far]
	t.check("there is a heap", top > 3.0, "%.1f m" % top)
	t.check("round the heap the ground is bare", highest <= 0.1, "%.2f m over it at %s" % [highest, where])
	heap.free()


func _bare(road: StaticBody3D) -> void:
	var board := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 0.6, 8.0)
	board.shape = box
	road.add_child(board)
	board.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(-45.0)), FOOT + Vector3(12.0, 3.0, 0.0))


func _sweep(turn: float) -> Array:
	var space := root.world_3d.direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = RADIUS
	query.shape = ball
	var way := Vector3.RIGHT.rotated(Vector3.UP, turn)
	var side := way.cross(Vector3.UP)
	var out := []
	for lane in range(-int(REACH), int(REACH) + 1):
		var at := FOOT - way * REACH + side * lane + Vector3.UP * RADIUS
		for i in int(2.0 * REACH / STEP):
			query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.05)
			query.motion = way * STEP
			var free := space.cast_motion(query)
			if free[1] < 1.0:
				query.transform.origin += query.motion * free[1]
				query.motion = Vector3.ZERO
				var met := space.get_rest_info(query)
				if not met.is_empty() and met["normal"].y < FROM_ABOVE:
					out.append(at.snappedf(0.1))
					break
			at += way * STEP
			query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * UP)
			query.motion = Vector3.DOWN * DROP
			at.y = maxf(RADIUS, at.y + UP - DROP * space.cast_motion(query)[0])
	return out
