extends SceneTree

# Trace the visible meshes against the baked descent. A non-colliding ledge can still hide
# the player, the lip of a bank, or the next turn.

const T := preload("res://tests/support/t.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Bake := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")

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
	var cut := scenery.get_node_or_null("RimCut") as Node3D
	if t.check("the mine opens over the pit descent", cut != null):
		_check_descent(cut, map, ground)
		_check_lamps(cut)
	holder.free()
	quit(t.verdict())


func _check_lamps(cut: Node3D) -> void:
	t.check("the passage adds no live combat lights", cut.find_children("*", "Light3D", true, false).is_empty())
	var fixtures := cut.find_children("Flood_*", "Node3D", true, false)
	fixtures.append_array(cut.find_children("Drive*", "Node3D", true, false).filter(
		func(view): return view.name in [&"DriveLight", &"DriveSpill"]))
	t.check("four cages and two drive sockets light the road", fixtures.size() == 6 and fixtures.all(
		func(socket): return socket.get_node_or_null("Pool") is MeshInstance3D))
	for name in ["SandstoneRoof", "SandstoneUpper", "SandstoneLower"]:
		var rock := cut.find_child(name, true, false) as MeshInstance3D
		var amber := false
		var blue := false
		if rock != null:
			var uv = rock.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
			if uv is PackedVector2Array:
				for pools: Vector2 in uv:
					amber = amber or pools.x > .1
					blue = blue or pools.y > .1
		t.check("%s carries warm and cold light" % name, amber and blue)


func _check_descent(cut: Node3D, map: ParkMap, ground: Callable) -> void:
	t.check("the overhang adds no contact or trigger", cut.find_children("*", "CollisionObject3D", true, false).is_empty())
	var triangles := PackedVector3Array()
	for view: MeshInstance3D in cut.find_children("*", "MeshInstance3D", true, false):
		# The light and dust volumes are transparent. Only the imported surfaces can hide the rider.
		if view.mesh is ArrayMesh:
			triangles.append_array(view.global_transform * view.mesh.get_faces())
	var mine := TriangleMesh.new()
	if not t.check("the imported cut has faces", mine.create_from_faces(triangles)):
		return
	var start: Vector3 = ground.call(map.spawn.x, map.spawn.y, 0.0)
	var right := Vector3.UP.cross(map.heading)
	var blocked := []
	var roofs := 0
	var under_roof := false
	var seen := 0
	var stations := range(0, 239, 2)
	for along in stations:
		var at: Vector3 = start + map.heading * along
		var centre: Vector3 = ground.call(at.x, at.z, 0.0)
		var covered := not mine.intersect_segment(centre, centre + Vector3.UP * 90.0).is_empty()
		if covered and not under_roof:
			roofs += 1
		under_roof = covered
		if mine.intersect_segment(centre + Vector3.UP * 2.0, map.landmark).is_empty():
			seen += 1
		# Both crests sit at 20 m. The outer shoulder opens into a drop to the valley.
		var shoulder := 38 + roundi(32.0 * clampf((along - 86.0) / 80.0, 0.0, 1.0))
		for offset in range(-25, shoulder + 1):
			var point: Vector3 = at + right * offset
			var feet: Vector3 = ground.call(point.x, point.z, 0.0)
			if not _clear(mine, feet, 10.0 if absi(offset) <= 12 else 7.0):
				blocked.append(Vector2i(offset, along))
	t.check("the drop alternates between rock and open sky", roofs >= 3 and not under_roof, "%d roofs" % roofs)
	t.check("the rider sees the headframe from the drop and down the chute",
		mine.intersect_segment(start + Vector3.UP * 2.0, map.landmark).is_empty()
		and seen >= stations.size() * float(map.park.landmark.sight_share), "%d of %d clear" % [seen, stations.size()])
	t.check("the centre, both banks and the bailout have jump clearance", blocked.is_empty(), str(blocked.slice(0, 3)))
	var obstruction := TriangleMesh.new()
	var ledge := BoxMesh.new()
	ledge.size = Vector3(6.0, 1.0, 6.0)
	obstruction.create_from_faces(Transform3D(Basis.IDENTITY, start + Vector3.UP * 4.0) * ledge.get_faces())
	t.check("a planted low ledge fails the same clearance check", not _clear(obstruction, start, 10.0))


func _clear(mesh: TriangleMesh, feet: Vector3, height: float) -> bool:
	return mesh.intersect_segment(feet, feet + Vector3.UP * height).is_empty()
