extends SceneTree
# guards: src/presentation/dig_scenery.gd _bank_end_lamp_place _build_pit_waylamps _add_lip_signal _lip_lamp_places

# The Pit is an open mine. Its start and its road lie under the sky, and nothing
# that is only drawn may hide the rider, the lip of a bank or the headframe.

const T := preload("res://tests/support/t.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Bake := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const PilotMask := preload("res://tools/pilot_mask.gd")
const SetDressing := preload("res://src/presentation/set_dressing.gd")

const SKY_M := 500.0
const GRID_M := 8.0
# A beam, a lamp or a natural arch may cross the sky. A ceiling covers a whole block of the grid.
const ROOF_CELLS := 3
const ROAD_M := 252
# The tower's own lamp and iron stand around the point the rider looks at.
const HEADFRAME_M := 14.0

var t := T.new("dig_rim_cut_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var map := ParkMap.new("res://src/world/park/park_pit.json")
	var bake := Bake.load_bake("res://assets/park/park_pit")
	if not t.check("the pit and its ground load", map.ok and bake.errors.is_empty()):
		quit(t.verdict())
		return
	var ground := Terrain.park_ground_callable(bake.ground, bake.holes, bake.under)
	var holder := Node3D.new()
	root.add_child(holder)
	var scenery := DigScenery.build_park(holder, map, ground, 3)
	var faces := _faces(scenery)
	var drawn := TriangleMesh.new()
	if t.check("the pit's dressing has faces", drawn.create_from_faces(faces)):
		_check_sky(drawn, faces, map, ground)
		_check_road(drawn, map, ground)
	_check_descent(map, ground)
	_check_scatter(map)
	_check_lamps(ground, scenery, map)
	holder.free()
	quit(t.verdict())


func _at(map: ParkMap, side: float, along: float) -> Vector2:
	var run := Vector2(map.heading.x, map.heading.z)
	return map.spawn + run * along + Vector2(run.y, -run.x) * side


func _faces(scenery: Node3D) -> PackedVector3Array:
	var triangles := PackedVector3Array()
	for view: GeometryInstance3D in scenery.find_children("*", "GeometryInstance3D", true, false):
		if view is MeshInstance3D and view.skin != null:
			var rig := view.get_node(view.skeleton) as Skeleton3D
			triangles.append_array(rig.global_transform * PilotMask.skinned_faces(view, rig))
		elif view is MeshInstance3D and view.mesh is ArrayMesh:
			triangles.append_array(view.global_transform * view.mesh.get_faces())
		elif view is MultiMeshInstance3D and view.multimesh != null and view.multimesh.mesh is ArrayMesh:
			var poses: Array = view.get_meta("placements", [])
			var source: PackedVector3Array = view.multimesh.mesh.get_faces()
			for i in view.multimesh.instance_count:
				var pose: Transform3D = poses[i] if not poses.is_empty() else view.multimesh.get_instance_transform(i)
				triangles.append_array(view.global_transform * pose * source)
	return triangles


func _roofs(drawn: TriangleMesh, map: ParkMap, ground: Callable) -> Array[Vector2]:
	var rect: Rect2 = map.play_rect
	var columns := int(rect.size.x / GRID_M)
	var rows := int(rect.size.y / GRID_M)
	var covered := {}
	for row in rows:
		for column in columns:
			var at := rect.position + Vector2(column + 0.5, row + 0.5) * GRID_M
			var feet: Vector3 = ground.call(at.x, at.y, 1.0)
			if not drawn.intersect_segment(feet, feet + Vector3.UP * SKY_M).is_empty():
				covered[Vector2i(column, row)] = at
	var roofs: Array[Vector2] = []
	for cell: Vector2i in covered:
		var whole := true
		for dx in ROOF_CELLS:
			for dz in ROOF_CELLS:
				whole = whole and covered.has(cell + Vector2i(dx, dz))
		if whole:
			roofs.append(covered[cell])
	return roofs


func _check_sky(drawn: TriangleMesh, faces: PackedVector3Array, map: ParkMap, ground: Callable) -> void:
	var roofs := _roofs(drawn, map, ground)
	t.check("no drawn rock or iron roofs a %d m block of the pit" % int(ROOF_CELLS * GRID_M), roofs.is_empty(),
		"%d blocks: %s" % [roofs.size(), str(roofs.slice(0, 4))])
	var slab := BoxMesh.new()
	slab.size = Vector3(60.0, 2.0, 60.0)
	var start: Vector3 = ground.call(map.spawn.x, map.spawn.y, 0.0)
	var planted := TriangleMesh.new()
	planted.create_from_faces(faces + Transform3D(Basis.IDENTITY, start + Vector3.UP * 40.0) * slab.get_faces())
	t.check("a planted cave roof over the start fails the same check", not _roofs(planted, map, ground).is_empty())


func _check_road(drawn: TriangleMesh, map: ParkMap, ground: Callable) -> void:
	var low := []
	var hidden := []
	for along in range(0, ROAD_M + 1, 2):
		for side in range(-6, 7, 2):
			var at := _at(map, side, along)
			if not _clear(drawn, ground.call(at.x, at.y, 0.0), 10.0):
				low.append(Vector2i(side, along))
		var middle := _at(map, 0.0, along)
		var eye: Vector3 = ground.call(middle.x, middle.y, 2.0)
		var hit: Dictionary = drawn.intersect_segment(eye, map.landmark)
		if not hit.is_empty() and hit.position.distance_to(map.landmark) > HEADFRAME_M:
			hidden.append([along, hit.position.round()])
	t.check("a jump on the road from the start hits nothing that is only drawn", low.is_empty(), str(low.slice(0, 3)))
	t.check("nothing drawn stands between the rider and the headframe on that road", hidden.is_empty(), str(hidden.slice(0, 4)))
	var ledge := BoxMesh.new()
	ledge.size = Vector3(6.0, 1.0, 6.0)
	var start: Vector3 = ground.call(map.spawn.x, map.spawn.y, 0.0)
	var obstruction := TriangleMesh.new()
	obstruction.create_from_faces(Transform3D(Basis.IDENTITY, start + Vector3.UP * 4.0) * ledge.get_faces())
	t.check("a planted low ledge fails the same clearance check", not _clear(obstruction, start, 10.0))


func _clear(mesh: TriangleMesh, feet: Vector3, height: float) -> bool:
	return mesh.intersect_segment(feet, feet + Vector3.UP * height).is_empty()


func _check_descent(map: ParkMap, ground: Callable) -> void:
	var uneven := []
	for along in range(1, 236):
		var road := _at(map, 0.0, along)
		var bank := _at(map, -1.5, along)
		if absf(ground.call(bank.x, bank.y, 0.0).y - ground.call(road.x, road.y, 0.0).y) >= 0.15:
			uneven.append(along)
	t.check("the road stays level across the ball's width", uneven.is_empty(), str(uneven.slice(0, 4)))
	var fall: float = ground.call(map.spawn.x, map.spawn.y, 0.0).y - ground.call(0.0, 140.0, 0.0).y
	t.check("the pit floor lies more than fifty metres below the start", fall > 50.0, "%.1f m" % fall)


func _check_scatter(map: ParkMap) -> void:
	var rows := SetDressing.keepouts(map, 3)
	var gaps := []
	for along in range(10, 235, 2):
		for side in [-3.0, 0.0, 3.0]:
			if SetDressing.blocked(rows, _at(map, side, along), 0.0).is_empty():
				gaps.append(Vector2(side, along))
	t.check("clutter stays out of the riding line", gaps.is_empty(), str(gaps.slice(0, 3)))
	t.check("the outer shoulder still takes clutter", SetDressing.blocked(rows, _at(map, 24.0, 70.0), 0.0).is_empty())


func _check_lamps(ground: Callable, scenery: Node3D, map: ParkMap) -> void:
	t.check("the pit's dressing adds no live combat lights", scenery.find_children("*", "Light3D", true, false).is_empty())
	t.check("the pit's air carries no embers, they belong under rock",
		scenery.find_children("DigSubterraneanMotes", "", true, false).is_empty())
	# Lips tagged `lip_lamps` each carry modelled mine lamps of their own kind, wired to LampPool.
	var lips: Array = map.park.get("park_rows", []).filter(func(r): return r.has("lip_lamps"))
	var bulbs := scenery.get_node_or_null("PitLipBulbs") as MultiMeshInstance3D
	var posts := scenery.get_node_or_null("PitLipPosts") as MultiMeshInstance3D
	var fx := scenery.get_node("DigFx")
	var lamps_ok: bool = not lips.is_empty() and bulbs != null and posts != null and bulbs.multimesh.instance_count == fx.lamp_centres.size() and posts.multimesh.instance_count == fx.lamp_centres.size()
	if lamps_ok:
		for p: Vector3 in fx.lamp_centres:
			var gy: float = ground.call(p.x, p.z, 0.0).y
			if p.y - gy < 2.0 or absf(p.x) < 7.0:
				lamps_ok = false
	var kinds := {}
	for row: Dictionary in lips:
		kinds[row.lip_lamps] = true
		var lip_z := float(row.at[1]) - float(row.size[0]) * 0.5
		if not fx.lamp_centres.any(func(p: Vector3) -> bool: return absf(p.z - lip_z) < 3.0):
			lamps_ok = false
	var dark := []
	for row: Dictionary in map.park.get("park_rows", []).filter(func(r): return r.has("end_lamp")):
		var end := float(row.at[0]) + sin(deg_to_rad(float(row.yaw_deg))) * float(row.size[0]) * 0.5 * float(row.end_lamp)
		if fx == null or not fx.lamp_centres.any(func(p: Vector3) -> bool: return Vector2(p.x - end, p.z - float(row.at[1])).length() < 3.0):
			dark.append(row.id)
	t.check("a gap between two banks has a lamp at each side", dark.is_empty(), str(dark))
	t.check("no two lips carry the same lamps", kinds.size() == lips.size(), str(kinds.keys()))
	t.check("a signal stands where its lip names it", scenery.has_node("PitLipSignal"))
	t.check("every straight-fall lip carries raised modelled mine lamps wired to LampPool",
		lamps_ok, "lips=%d centres=%d" % [lips.size(), fx.lamp_centres.size()])
