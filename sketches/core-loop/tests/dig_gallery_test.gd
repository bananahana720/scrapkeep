extends SceneTree
# guards: src/presentation/dig_scenery.gd build_park build _park_carts

# A decorative arch can hide a rider as effectively as a collider. Trace the exported
# surfaces over the live ground, including the side routes and the far rims.
const T := preload("res://tests/support/t.gd")
const Pit := preload("res://src/world/map_dig.gd")
const Sinkhole := preload("res://src/world/map_dig_deep.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Bake := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const DigFx := preload("res://src/presentation/dig_fx.gd")
const MineGallery := preload("res://src/presentation/mine_gallery.gd")
const CaveVault := preload("res://src/presentation/cave_vault.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")

# Camera and shown pilot positions while fighting across the sump (seed 7,
# warp -114 125). Include the passes back through the same spot from another angle.
const SUMP_RAYS := {
	0: [Vector3(-116.1687, -95.86418, 117.4467), Vector3(-113.9999, -99.0, 125.0)],
	3: [Vector3(-115.4356, -95.59455, 119.6957), Vector3(-113.65, -99.00001, 126.3063)],
	7: [Vector3(-114.5161, -95.2895, 123.0002), Vector3(-113.0609, -99.00001, 128.506)],
	15: [Vector3(-113.382, -95.08147, 127.3102), Vector3(-111.923, -99.0, 132.7552)],
	29: [Vector3(-111.7977, -95.21558, 129.6951), Vector3(-110.0368, -98.70278, 136.0505)],
	42: [Vector3(-114.055, -95.60271, 129.6548), Vector3(-111.3936, -98.98691, 136.3671)],
	54: [Vector3(-112.6147, -95.83602, 129.037), Vector3(-110.1035, -99.0, 136.1642)],
	66: [Vector3(-109.8687, -95.75326, 128.2158), Vector3(-108.2762, -99.00464, 135.5767)],
	77: [Vector3(-111.9978, -95.61413, 128.6747), Vector3(-109.7159, -99.00464, 135.8173)],
	83: [Vector3(-111.8537, -95.67394, 129.3294), Vector3(-109.5022, -98.98788, 136.7413)],
	95: [Vector3(-112.0945, -95.80914, 128.2909), Vector3(-109.9254, -99.0, 135.4718)],
	103: [Vector3(-111.6943, -95.89692, 128.3338), Vector3(-109.5156, -99.0, 135.5361)],
	115: [Vector3(-111.0834, -95.93351, 128.532), Vector3(-108.9995, -99.0, 135.6526)],
	125: [Vector3(-110.9905, -95.87955, 128.0504), Vector3(-109.0779, -99.0, 135.194)],
	131: [Vector3(-111.1282, -95.90593, 127.8385), Vector3(-109.3171, -99.0, 134.8784)],
	139: [Vector3(-111.8551, -95.58509, 126.1842), Vector3(-109.8745, -99.0, 133.5358)],
	146: [Vector3(-112.9885, -95.2018, 122.8016), Vector3(-110.6976, -99.0, 131.0439)],
	153: [Vector3(-113.8596, -95.12594, 120.1309), Vector3(-111.5249, -99.0, 128.5149)],
	161: [Vector3(-114.132, -95.61126, 119.4347), Vector3(-112.0065, -98.99999, 127.3379)],
	172: [Vector3(-113.7469, -95.55976, 121.6985), Vector3(-111.7736, -99.0, 129.0086)],
	177: [Vector3(-113.2404, -95.32761, 124.103), Vector3(-111.472, -99.0, 130.4879)],
}

# From the drop-in to the first big drop in both parks.
const RAIL_OVER_LAMP_M := 16.0
const APPROACH_M := 420
# A thin rail may cross the view for a quarter of a second at cruise speed.
const RAIL_BLINK_M := 5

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
	if id == "park_pit":
		_check_sump(scenery)
		t.check("the open pit hangs no gallery", room == null)
	elif t.check(id + " has underground galleries", room != null):
		t.check(id + " dressing adds neither contact nor trigger", room.find_children("*", "CollisionObject3D", true, false).is_empty())
		t.check(id + " projects its lamps without adding combat lights", room.find_children("*", "Light3D", true, false).is_empty())
		# The same gallery under its own arch, as the stepped arenas hang it: what the cave must do without.
		var bare_fx := DigFx.new()
		holder.add_child(bare_fx)
		MineGallery.hang(bare_fx, ParkDefs.BASALT_GALLERY, Transform3D.IDENTITY, func(at: Vector2) -> float: return ground.call(at.x, at.y, 0.0).y)
		var whole := bare_fx.get_node("MineGallery") as Node3D
		_check_air(id, room, fx.vault, whole)
		_check_space(id, room, ground, map, scenery, fx.vault)
		_check_tram(id, room, fx, ground, 0)
		_check_tram(id + " under the arch", whole, bare_fx, ground, 2)
		var cut := TriangleMesh.new()
		var rail := room.find_child("GantryRail", true, false) as MeshInstance3D
		cut.create_from_faces(rail.global_transform * rail.mesh.get_faces())
		t.check(id + " planted: carts on the whole loop hang loose where the cave's rail is cut", _loose_carts(whole, bare_fx, cut) > 0)
		_check_winder(id + " under the arch", whole, bare_fx, ground)
		_check_spurs(id + " under the arch", whole, bare_fx, ground)
	holder.free()


func _check_sump(scenery: Node3D) -> void:
	# Intersect actual transformed triangles, including every nearby batched prop.
	var bounds := AABB(SUMP_RAYS[0][1], Vector3.ZERO)
	for ray in SUMP_RAYS.values():
		bounds = bounds.expand(ray[1])
	bounds = bounds.grow(50.0)
	var faces := PackedVector3Array()
	var has_copper := false
	for view in scenery.get_children():
		if not view is MultiMeshInstance3D:
			continue
		var multi: MultiMesh = view.multimesh
		var poses: Array = view.get_meta("placements", [])
		for i in multi.instance_count:
			var xf: Transform3D = view.global_transform * (poses[i] if not poses.is_empty() else multi.get_instance_transform(i))
			if bounds.intersects(xf * multi.mesh.get_aabb()):
				faces.append_array(xf * multi.mesh.get_faces())
				if view.name == &"copper_vein_face_CopperVeinFace":
					has_copper = true
	t.check("a copper face still dresses the sump bank", has_copper)
	var rocks := TriangleMesh.new()
	if not t.check("the sump props have triangles", rocks.create_from_faces(faces)):
		return
	var hits := []
	var orbit_hits := 0
	for frame in SUMP_RAYS:
		var eye: Vector3 = SUMP_RAYS[frame][0]
		var rider: Vector3 = SUMP_RAYS[frame][1]
		if not rocks.intersect_segment(eye, rider).is_empty():
			hits.append(frame)
		for i in 16:
			var offset := Vector3(0, 3.5, 10).rotated(Vector3.UP, i * TAU / 16)
			if not rocks.intersect_segment(rider + offset, rider).is_empty():
				orbit_hits += 1
	var bank_hits := 0
	for z in range(120, 159):
		var rider := Vector3(-148, -99, z)
		for dz in [-9.0, 9.0]:
			if not rocks.intersect_segment(rider + Vector3(0, 3.5, dz), rider).is_empty():
				bank_hits += 1
	t.check("the copper stays recessed when riding along the west bank", bank_hits == 0, str(bank_hits))
	t.check("the pilot stays in sight across the sump", hits.is_empty(), str(hits))
	t.check("orbiting beside the sump keeps the pilot clear", orbit_hits == 0, str(orbit_hits))


# The park has a rock roof of its own. Through each of its openings one sees the sky and nothing of the gallery.
func _check_air(id: String, room: Node3D, vault: CaveVault, whole: Node3D) -> void:
	var air := room.get_node_or_null("ColdAir") as MeshInstance3D
	if not t.check(id + " has a cave roof and haze", vault != null and air != null):
		return
	var left := MineGallery.OF_THE_ARCH.filter(func(label: String) -> bool: return room.find_child(label, true, false) != null)
	t.check(id + " brings nothing that hangs from the arch or shines through it", left.is_empty(), str(left))
	var missing := MineGallery.OF_THE_ARCH.filter(func(label: String) -> bool: return label != "HoistCage" and whole.find_child(label, true, false) == null)
	t.check(id + " each of those is there under the arch", missing.is_empty(), str(missing))
	var shut := _shut_openings(id, vault, _surfaces(id, room))
	t.check(id + " every opening shows the sky, straight up and toward the sun", shut.is_empty(), str(shut))
	shut = _shut_openings(id, vault, _surfaces(id, whole, false))
	t.check(id + " planted: the whole gallery over the cave shuts its openings", not shut.is_empty())
	print("MEASURE the arch would stand in %d of %d sight lines" % [shut.size(), 2 * CaveVault.PARKS[id]["holes"].size()])
	var lamps := room.find_children("Gantry_*", "Node3D", true, false)
	var dust := room.get_node_or_null("LightShafts") as MultiMeshInstance3D
	t.check(id + " only the work lights have dust in their light", dust != null and lamps.size() >= 20
			and dust.multimesh.instance_count == lamps.size() and dust.multimesh.use_custom_data)
	var anchors := room.find_children("Gantry_Lift*", "Node3D", true, false)
	var lights = room.get_node_or_null("GantryLight")
	var lit := 0
	for socket: Node3D in anchors:
		if lights != null and lights.volumes.any(func(xf: Transform3D): return xf.origin.is_equal_approx(socket.position)):
			lit += 1
	t.check(id + " the side galleries get their own pools of light", lit == anchors.size() and lit >= 8, str(lit))


# Openings with more than a quarter of their inner half closed. The ore rail may cross one, a roof may not.
static func _shut_openings(id: String, vault: CaveVault, rock: TriangleMesh) -> Array:
	var shut := []
	var sun: Vector3 = -WorldLook.sun_way(ParkDefs.LIGHT[id])
	for hole: Dictionary in CaveVault.PARKS[id]["holes"]:
		var at: Vector2 = hole["at"]
		var height := vault.ceiling(at.x, at.y)
		for way: Vector3 in [Vector3.UP, sun]:
			var closed := 0
			for i in 25:
				var off := Vector2.from_angle(i * TAU / 8.0) * float(hole["r"]) * 0.2 * ceilf(i / 8.0)
				var from := Vector3(at.x + off.x, height, at.y + off.y)
				if not rock.intersect_segment(from, from + way * 600.0).is_empty():
					closed += 1
			if closed > 6:
				shut.append("%s %s %d of 25" % [at, "up" if way == Vector3.UP else "sun", closed])
	return shut


# A stepped arena has no roof but the gallery's arch, and daylight comes down through its rifts.
func _check_arch(id: String, room: Node3D) -> void:
	var roof := room.find_child("BrokenArch", true, false) as MeshInstance3D
	var spires := room.find_child("PendantStone", true, false) as MeshInstance3D
	if not t.check(id + " spans the wash with rock and hanging minerals", roof != null and spires != null):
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
		_check_arch(id, room)
	holder.free()


# `fitted`: the park or the arena has cut the haze to its own ground. A gallery hung alone has the plain box.
func _surfaces(id: String, room: Node3D, fitted := true) -> TriangleMesh:
	var triangles := PackedVector3Array()
	for view: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		var material := view.material_override as ShaderMaterial
		if material != null and material.shader == preload("res://src/presentation/rim_haze.gdshader"):
			t.check("ColdAir uses a fitted haze volume", view.name == &"ColdAir" and (view.mesh is ArrayMesh) == fitted)
			continue
		if view.mesh is ArrayMesh:
			triangles.append_array(view.global_transform * view.mesh.get_faces())
	var cliff := TriangleMesh.new()
	t.check(id + " has stone and steel faces", cliff.create_from_faces(triangles))
	return cliff


# Places on the cave's floor with nothing but sky overhead. Ground higher than the roof is the land above the cave.
# Under the opening of a loose slab one sees the slab, until it falls.
static func _bare_places(id: String, ground: Callable, map: ParkMap, scenery: Node3D, vault: CaveVault, but_openings: bool) -> Array:
	var faces := PackedVector3Array()
	for view: MeshInstance3D in scenery.find_children("*", "MeshInstance3D", true, false):
		if String(view.name).begins_with("Vault") or String(view.name).begins_with("Land"):
			faces.append_array(view.global_transform * view.mesh.get_faces())
	var rock := TriangleMesh.new()
	rock.create_from_faces(faces)
	var row: Dictionary = CaveVault.PARKS[id]
	var openings: Array = row["holes"].duplicate()
	for fall: Dictionary in map.park.fall_rows:
		if fall.kind == "roof_slab":
			openings.append({"at": Vector2(fall.at[0], fall.at[1]), "r": CaveVault.SLAB_HOLE_M})
	var box: Rect2 = row["box"].grow(-20.0)
	var bare := []
	for z in range(int(box.position.y), int(box.end.y), 16):
		for x in range(int(box.position.x), int(box.end.x), 16):
			var open: bool = openings.any(func(hole: Dictionary) -> bool: return Vector2(x, z).distance_to(hole["at"]) < float(hole["r"]) * 1.35)
			if but_openings and open:
				continue
			var feet: Vector3 = ground.call(x, z, 0.0)
			if feet.y < vault.ceiling(x, z) and rock.intersect_segment(feet, feet + Vector3.UP * 200.0).is_empty():
				bare.append(Vector2i(x, z))
	return bare


func _check_space(id: String, room: Node3D, ground: Callable, map: ParkMap, scenery: Node3D, vault: CaveVault) -> void:
	var cliff := _surfaces(id, room)
	var low := []
	for z in range(-800, 801, 8):
		for x in range(-800, 801, 8):
			var feet: Vector3 = ground.call(x, z, 0.0)
			if not cliff.intersect_segment(feet, feet + Vector3.UP * 15.0).is_empty():
				low.append(Vector2i(x, z))
	t.check(id + " both banks and distant chambers have jump clearance", low.is_empty(), str(low.slice(0, 4)))
	var bare := _bare_places(id, ground, map, scenery, vault, true)
	t.check(id + " the cave's rock spans every place between its openings", bare.is_empty(), "%d: %s" % [bare.size(), bare.slice(0, 6)])
	t.check(id + " planted: the openings themselves are bare", not _bare_places(id, ground, map, scenery, vault, false).is_empty())
	var approach := _approach(map)
	var hidden := _longest_hidden(approach, ground, map.landmark, cliff)
	t.check(id + " the approach keeps the shaft in sight", hidden <= RAIL_BLINK_M, "%d m" % hidden)
	var halfway := approach.sample_baked(APPROACH_M * .5)
	var wall := BoxMesh.new()
	wall.size = Vector3(30, 200, 30)
	var plug := TriangleMesh.new()
	var ahead := (Vector2(map.landmark.x, map.landmark.z) - halfway).normalized() * 40.0
	plug.create_from_faces(Transform3D(Basis.IDENTITY, Vector3(halfway.x + ahead.x, map.landmark.y - 100.0, halfway.y + ahead.y)) * wall.get_faces())
	t.check(id + " planted: a rock beside the approach hides the shaft", _longest_hidden(approach, ground, map.landmark, plug) > RAIL_BLINK_M)


static func _approach(map: ParkMap) -> Curve2D:
	# The main line a ball follows from the drop-in, straight from place to place.
	var places := {}
	for row: Dictionary in map.park.park_rows:
		places[row.id] = Vector2(row.at[0], row.at[1])
	var line := Curve2D.new()
	line.add_point(map.spawn)
	for route: Dictionary in map.park.routes:
		if route.id == "main":
			for stop: String in route.via:
				if places.has(stop):
					line.add_point(places[stop])
	return line


static func _longest_hidden(line: Curve2D, ground: Callable, sight: Vector3, rock: TriangleMesh) -> int:
	var longest := 0
	var run := 0
	for s in APPROACH_M:
		var point := line.sample_baked(s)
		var eye: Vector3 = ground.call(point.x, point.y, 2.0)
		run = 0 if rock.intersect_segment(eye, sight).is_empty() else run + 1
		longest = maxi(longest, run)
	return longest


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
# The nearest carrier that is drawn is the one that is heard, and a line that stands is silent.
func _check_rumble(id: String, room: Node3D, fx: Node, bins: MultiMesh, lamps: Array) -> void:
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.current = true
	eye.global_position = room.to_global(lamps[0].origin + Vector3(9, -22, 4))
	var rumble := room.get_node_or_null("WorldFx_ore_trolley") as Node3D
	if t.check(id + " its carriers are heard", rumble != null):
		var off := 0
		for s in 60:
			fx.drive_advanced.emit(s * 0.7)
			var count := bins.visible_instance_count if bins.visible_instance_count >= 0 else bins.instance_count
			var ear := room.to_local(eye.global_position)
			var least := INF
			for i in count:
				least = minf(least, (lamps[i].origin + Vector3.UP * 7.5).distance_to(ear))
			off += int(absf(rumble.position.distance_to(ear) - least) > 3.0)
		t.check(id + " the nearest carrier is the one heard", off == 0, "%d of 60 off" % off)
		room._process(0.01)
		var rolling := rumble.visible
		room._process(1.0)
		t.check(id + " a line that stands is silent", rolling and not rumble.visible)
	eye.free()
@warning_ignore_restore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")


func _check_tram(id: String, room: Node3D, fx: Node, ground: Callable, cages: int) -> void:
	var rail := room.find_child("GantryRail", true, false) as MeshInstance3D
	var wheels := room.get_node_or_null("Wheelsets") as MultiMeshInstance3D
	var bins := room.get_node_or_null("Carriers") as MultiMeshInstance3D
	var pools = room.get_node_or_null("BucketLight")
	if not t.check(id + " each pair of wheelsets carries a bin and a lamp", rail != null and bins != null
			and wheels != null and pools != null and bins.multimesh.instance_count > 6
			and bins.multimesh.instance_count == wheels.multimesh.instance_count
			and bins.multimesh.instance_count + cages == pools.volumes.size()):
		return
	var line := rail.global_transform * rail.mesh.get_faces()
	var beyond := room.find_child("RailBeyond", true, false) as MeshInstance3D
	if beyond != null:
		line.append_array(beyond.global_transform * beyond.mesh.get_faces())
	var track := TriangleMesh.new()
	track.create_from_faces(line)
	_check_carts(id, room, fx, track, cages == 0)
	_check_rumble(id, room, fx, bins.multimesh, pools.volumes)
	var area := AABB(pools.volumes[0].origin, Vector3.ZERO)
	var misses := 0
	var open := 0
	var clearance := INF
	for s in 340:
		fx.drive_advanced.emit(s * .5)
		var base: Vector3 = pools.volumes[0].origin
		if not _in_the_wall(base, ground):
			var below: Vector3 = ground.call(base.x, base.z, 0.0)
			clearance = minf(clearance, base.y - below.y)
			open += 1
		area = area.expand(base)
		if track.intersect_segment(base + Vector3.UP * 5.8, base + Vector3.UP * 9.0).is_empty():
			misses += 1
	t.check(id + " the ore stays under the rail through the return bends", misses == 0, str(misses))
	if cages == 0:
		var _clear := t.check(id + " the swinging loads stay above the player", clearance > 15.0 and open > 200, "%.1f m, %d of 340 in the open" % [clearance, open])
	else:
		# The whole loop, without the cave's gaps in it, dips to the park's floor in the halls the cave closes off.
		var _seen := t.check(id + " planted: loads that hang low are seen", clearance < 5.0, "%.1f m" % clearance)
	t.check(id + " ore travels from the high district to the lower mine", area.size.x > 500 and area.size.z > 800 and area.size.y > 16, str(area.size))


# Where the rail runs into the cave's wall, rock stands higher than the rail within a cart's length, and nobody is there.
static func _in_the_wall(base: Vector3, ground: Callable) -> bool:
	for i in 32:
		var off := Vector2.from_angle(TAU * i / 16.0) * (2.5 if i < 16 else 5.0)
		var rock: Vector3 = ground.call(base.x + off.x, base.z + off.y, 0.0)
		if rock.y > base.y + RAIL_OVER_LAMP_M:
			return true
	return false


# In the cave the rail has gaps where nobody sees it, and no cart may hang in one.
func _check_carts(id: String, room: Node3D, fx: Node, track: TriangleMesh, gaps: bool) -> void:
	var bins: MultiMesh = room.get_node("Carriers").multimesh
	var pools = room.get_node("BucketLight")
	var all: int = ParkDefs.BASALT_GALLERY.cars
	var fewest := all
	var most := 0
	var torn := 0
	for s in 60:
		fx.drive_advanced.emit(s * 2.9)
		var drawn := bins.visible_instance_count if bins.visible_instance_count >= 0 else all
		fewest = mini(fewest, drawn)
		most = maxi(most, drawn)
		torn += int(room.get_node("Wheelsets").multimesh.visible_instance_count != bins.visible_instance_count
				or pools.multimesh.visible_instance_count != bins.visible_instance_count)
	var loose := _loose_carts(room, fx, track)
	t.check(id + " no cart hangs where the rail has a gap", loose == 0, str(loose))
	t.check(id + " wheels, bins and lamps come and go together", torn == 0, str(torn))
	t.check(id + (" carts are always in sight, never all of them" if gaps else " every cart is on the line"),
			(fewest > 0 and most < all) if gaps else fewest == all, "%d to %d of %d" % [fewest, most, all])


# How often in one round of the loop a drawn cart has no rail over it.
static func _loose_carts(room: Node3D, fx: Node, track: TriangleMesh) -> int:
	var bins: MultiMesh = room.get_node("Carriers").multimesh
	var pools = room.get_node("BucketLight")
	var loose := 0
	for s in 60:
		fx.drive_advanced.emit(s * 2.9)
		var drawn := bins.visible_instance_count if bins.visible_instance_count >= 0 else bins.instance_count
		for i in mini(drawn, ParkDefs.BASALT_GALLERY.cars):
			var base: Vector3 = pools.volumes[i].origin
			loose += int(track.intersect_segment(base + Vector3.UP * 5.8, base + Vector3.UP * 9.0).is_empty())
	return loose


func _check_spurs(id: String, room: Node3D, fx: Node, ground: Callable) -> void:
	var rail := room.find_child("WindingBridge", true, false) as MeshInstance3D
	var lamps = room.get_node_or_null("BucketLight")
	var bays := room.find_children("Spur0_*", "Node3D", true, false)
	if not t.check(id + " has ore shuttles on the outer benches", rail != null and bays.size() >= 4 and lamps != null):
		return
	var track := TriangleMesh.new()
	track.create_from_faces(rail.global_transform * rail.mesh.get_faces())
	var warm := room.find_children("Gantry_Spur*", "Node3D", true, false)
	var cool := room.find_children("OreLode_Spur*", "Node3D", true, false)
	t.check(id + " the outer bays have work lights and mineral seams", warm.size() >= bays.size() and cool.size() >= bays.size())
	var lights = room.get_node("GantryLight")
	var unlit := []
	for socket: Node3D in warm + cool:
		var floor_point: Vector3 = ground.call(socket.position.x, socket.position.z, 0.0)
		var landed := false
		for volume: Transform3D in lights.volumes:
			var delta := volume.origin - floor_point
			if absf(delta.x) < .1 and absf(delta.z) < .1 and delta.y > 0.0 and delta.y < volume.basis.x.length() * .5:
				landed = true
				break
		if not landed:
			unlit.append(socket.name)
	t.check(id + " the floor sits in the bright half of each light pool", unlit.is_empty(), str(unlit))
	var first: int = lamps.volumes.size() - 2 - bays.size()
	var travel: Array[AABB] = []
	var clearance := INF
	var misses := 0
	for tick in 100:
		fx.drive_advanced.emit(tick * 0.4)
		for i in bays.size():
			var lamp: Vector3 = lamps.volumes[first + i].origin
			var at: Vector3 = ground.call(lamp.x, lamp.z, 0.0)
			clearance = minf(clearance, lamp.y - at.y)
			if tick == 0:
				travel.append(AABB(lamp, Vector3.ZERO))
			travel[i] = travel[i].expand(lamp)
			if track.intersect_segment(lamp + Vector3.UP * 5.9, lamp + Vector3.UP * 9.0).is_empty():
				misses += 1
	t.check(id + " the outer skips keep to their rails", misses == 0, str(misses))
	t.check(id + " the outer skips clear the jumps", clearance > 15.0, str(clearance))
	t.check(id + " each working line crosses a full bench", travel.all(func(box: AABB): return box.size.length() > 100.0), str(travel))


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
