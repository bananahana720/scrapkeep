extends SceneTree

# A decorative arch can hide a rider as effectively as a collider. Trace the exported
# surfaces over the live ground, including the side routes and the far rims.
const T := preload("res://tests/support/t.gd")
const Pit := preload("res://src/world/map_dig.gd")
const Sinkhole := preload("res://src/world/map_dig_deep.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Bake := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")

var t := T.new("dig_gallery_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_park("park_pit", 3)
	_check_park("park_sinkhole", 4)
	_check_tiers("dig", Pit.new())
	_check_tiers("dig_deep", Sinkhole.new())
	quit(t.verdict())


func _check_park(id: String, stage: int) -> void:
	var map := ParkMap.new("res://src/world/park/%s.json" % id)
	var bake := Bake.load_bake("res://assets/park/" + id)
	if not t.check(id + " and its terrain load", map.ok and bake.errors.is_empty()):
		return
	# The bake stores one height per opening. The live lookup indexes by cell.
	var under := PackedFloat32Array()
	under.resize(bake.holes.size())
	var index := 0
	var cell: int = bake.holes.find(1)
	while cell >= 0:
		under[cell] = bake.under[index]
		index += 1
		cell = bake.holes.find(1, cell + 1)
	var ground := Terrain.park_ground_callable(bake.ground, bake.holes, under)
	var holder := Node3D.new()
	root.add_child(holder)
	var scenery := DigScenery.build_park(holder, map, ground, stage)
	var fx := scenery.get_node("DigFx")
	var room := fx.get_node_or_null("MineGallery") as Node3D
	if t.check(id + " has underground galleries", room != null):
		t.check(id + " dressing adds neither contact nor trigger", room.find_children("*", "CollisionObject3D", true, false).is_empty())
		t.check(id + " projects its lamps without adding combat lights", room.find_children("*", "Light3D", true, false).is_empty())
		_check_air(id, room)
		_check_space(id, room, ground, map)
		_check_tram(id, room, fx, ground)
		_check_winder(id, room, fx, ground)
	holder.free()


func _check_air(id: String, room: Node3D) -> void:
	var roof := room.find_child("BrokenArch", true, false) as MeshInstance3D
	var spires := room.find_child("PendantStone", true, false) as MeshInstance3D
	var air := room.get_node_or_null("ColdAir") as MeshInstance3D
	if not t.check(id + " spans the wash with rock, hanging minerals and haze", roof != null and spires != null and air != null):
		return
	var arch := TriangleMesh.new()
	arch.create_from_faces(roof.global_transform * roof.mesh.get_faces())
	var blocked := []
	var vents := room.find_children("Rift_*", "Node3D", true, false)
	for v: Node3D in vents:
		var start := v.global_position
		if not arch.intersect_segment(start, start + Vector3.UP * 400.0).is_empty():
			blocked.append(v.name)
	t.check(id + " daylight falls through open rock", vents.size() >= 6 and blocked.is_empty(), str(blocked))
	var lamps := room.find_children("Gantry_*", "Node3D", true, false)
	var dust := room.get_node_or_null("LightShafts") as MultiMeshInstance3D
	t.check(id + " skylights and work lights share the dust draw", dust != null and lamps.size() >= 20
			and dust.multimesh.instance_count == lamps.size() + vents.size() and dust.multimesh.use_custom_data)
	var anchors := room.find_children("Gantry_Lift*", "Node3D", true, false)
	var lights = room.get_node_or_null("GantryLight")
	var lit := 0
	for socket: Node3D in anchors:
		if lights != null and lights.volumes.any(func(xf: Transform3D): return xf.origin.is_equal_approx(socket.position)):
			lit += 1
	t.check(id + " the side galleries get their own pools of light", lit == anchors.size() and lit >= 8, str(lit))


func _check_tiers(id: String, map: RefCounted) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var floor_node := Node3D.new()
	floor_node.name = "Ground"
	holder.add_child(floor_node)
	var scenery := DigScenery.build(holder, map, id)
	var room := scenery.get_node_or_null("DigFx/MineGallery") as Node3D
	if t.check(id + " hangs a gallery above the stepped arena", room != null):
		var cliff := _surfaces(id, room)
		var low := []
		for z in range(-150, 151, 5):
			for x in range(-150, 151, 5):
				var feet := Vector3(x, map.sample(x, z)[0], z)
				if not cliff.intersect_segment(feet, feet + Vector3.UP * 15.0).is_empty():
					low.append(Vector2i(x, z))
		t.check(id + " leaves the tiers open", low.is_empty(), str(low.slice(0, 4)))
	holder.free()


func _surfaces(id: String, room: Node3D) -> TriangleMesh:
	var triangles := PackedVector3Array()
	for view: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		if view.mesh is ArrayMesh:
			triangles.append_array(view.global_transform * view.mesh.get_faces())
	var cliff := TriangleMesh.new()
	t.check(id + " has stone and steel faces", cliff.create_from_faces(triangles))
	return cliff


func _check_space(id: String, room: Node3D, ground: Callable, map: ParkMap) -> void:
	var cliff := _surfaces(id, room)
	var low := []
	var covered := 0
	for z in range(-800, 801, 8):
		for x in range(-800, 801, 8):
			var feet: Vector3 = ground.call(x, z, 0.0)
			if not cliff.intersect_segment(feet, feet + Vector3.UP * 15.0).is_empty():
				low.append(Vector2i(x, z))
			if x % 80 == 0 and z % 80 == 0 and not cliff.intersect_segment(feet, feet + Vector3.UP * 425.0).is_empty():
				covered += 1
	t.check(id + " both banks and distant chambers have jump clearance", low.is_empty(), str(low.slice(0, 4)))
	t.check(id + " the vault spans at least four fifths of the park", covered >= 353, str(covered))
	var misses := 0
	for s in 253:
		var point := map.spawn + Vector2(map.heading.x, map.heading.z) * s
		var eye: Vector3 = ground.call(point.x, point.y, 2.0)
		if not cliff.intersect_segment(eye, map.landmark).is_empty():
			misses += 1
	t.check(id + " the approach keeps the shaft in sight", misses == 0, str(misses))


func _check_tram(id: String, room: Node3D, fx: Node, ground: Callable) -> void:
	var rail := room.find_child("GantryRail", true, false) as MeshInstance3D
	var wheels := room.get_node_or_null("Wheelsets") as MultiMeshInstance3D
	var bins := room.get_node_or_null("Carriers") as MultiMeshInstance3D
	var pools = room.get_node_or_null("BucketLight")
	if not t.check(id + " each pair of wheelsets carries a bin and a lamp", rail != null and bins != null
			and wheels != null and pools != null and bins.multimesh.instance_count > 6
			and bins.multimesh.instance_count == wheels.multimesh.instance_count
			and bins.multimesh.instance_count + 2 == pools.volumes.size()):
		return
	var track := TriangleMesh.new()
	track.create_from_faces(rail.global_transform * rail.mesh.get_faces())
	var area := AABB(pools.volumes[0].origin, Vector3.ZERO)
	var misses := 0
	var clearance := INF
	for s in 340:
		fx.drive_advanced.emit(s * .5)
		var base: Vector3 = pools.volumes[0].origin
		var below: Vector3 = ground.call(base.x, base.z, 0.0)
		clearance = minf(clearance, base.y - below.y)
		area = area.expand(base)
		if track.intersect_segment(base + Vector3.UP * 5.8, base + Vector3.UP * 9.0).is_empty():
			misses += 1
	t.check(id + " the ore stays under the rail through the return bends", misses == 0, str(misses))
	t.check(id + " the swinging loads stay above the player", clearance > 15.0, str(clearance))
	t.check(id + " ore travels from the high district to the lower mine", area.size.x > 500 and area.size.z > 800 and area.size.y > 16, str(area.size))


func _check_winder(id: String, room: Node3D, fx: Node, ground: Callable) -> void:
	var bridge := room.find_child("WindingBridge", true, false) as MeshInstance3D
	var cages := room.get_node_or_null("Cages") as MultiMeshInstance3D
	var lamps = room.get_node_or_null("BucketLight")
	if not t.check(id + " has a winding bridge over the shaft", bridge != null
			and cages != null and cages.multimesh.instance_count == 2 and lamps != null):
		return
	var first := AABB()
	var second := AABB()
	var error := 0.0
	var floor_gap := INF
	var total := 0.0
	for s in 65:
		fx.drive_advanced.emit(s * .5)
		var a: Vector3 = lamps.volumes[-2].origin
		var b: Vector3 = lamps.volumes[-1].origin
		if s == 0:
			total = a.y + b.y
			first = AABB(a, Vector3.ZERO)
			second = AABB(b, Vector3.ZERO)
		error = maxf(error, absf(total - a.y - b.y))
		first = first.expand(a)
		second = second.expand(b)
		for base: Vector3 in [a, b]:
			var floor_point: Vector3 = ground.call(base.x, base.z, 0.0)
			floor_gap = minf(floor_gap, base.y - floor_point.y)
	t.check(id + " guide wires hold both cages over the lower landing", floor_gap > 15.0
			and first.size.x + first.size.z + second.size.x + second.size.z < .01, str(floor_gap))
	t.check(id + " the cages take turns lifting ore", first.size.y > 45.0 and second.size.y > 45.0
			and error < .001, str([first.size, second.size, error]))
