extends SceneTree

# Trace the visible meshes against the baked descent. A non-colliding ledge can still hide
# the player, the lip of a bank, or the next turn.

const T := preload("res://tests/support/t.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Bake := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const PilotMask := preload("res://tools/pilot_mask.gd")
const SetDressing := preload("res://src/presentation/set_dressing.gd")
const SiteMarkers := preload("res://src/presentation/site_markers.gd")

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
		var fx := scenery.get_node("DigFx")
		_check_descent(cut, map, ground, fx)
		_check_scatter(map)
		_check_lamps(cut, ground, scenery, map, fx)
		_check_pump(cut, fx)
		_check_exhaust(cut, fx)
	holder.free()
	quit(t.verdict())


func _check_scatter(map: ParkMap) -> void:
	var rows := SetDressing.keepouts(map, 3)
	var run := Vector2(map.heading.x, map.heading.z)
	var gaps := []
	for along in range(10, 235, 2):
		var centre := map.spawn + run * along
		for offset in [-3.0, 0.0, 3.0]:
			if SetDressing.blocked(rows, centre + run.orthogonal() * offset, 0.0).is_empty():
				gaps.append(Vector2(offset, along))
	t.check("cliff-foot clutter stays out of the riding line", gaps.is_empty(), str(gaps.slice(0, 3)))
	var shoulder := map.spawn + run * 70.0 + run.orthogonal() * 24.0
	t.check("the outer shoulder still takes clutter", SetDressing.blocked(rows, shoulder, 0.0).is_empty())


func _reach(cut: Node3D, socket: Node3D) -> float:
	var pools = cut.get_node_or_null("WorkLights")
	if pools != null:
		for volume: Transform3D in pools.volumes:
			if pools.to_global(volume.origin).distance_to(socket.global_position) < .01:
				return volume.basis.x.length()
	return 0.0


func _check_lamps(cut: Node3D, ground: Callable, scenery: Node3D, map: ParkMap, fx) -> void:
	t.check("the passage adds no live combat lights", cut.find_children("*", "Light3D", true, false).is_empty())
	var fixtures := cut.find_children("Flood_*", "Node3D", true, false)
	fixtures.append_array(cut.find_children("Drive*", "Node3D", true, false).filter(
		func(view): return view.name in [&"DriveLight", &"DriveSpill"]))
	t.check("four cages and two drive sockets light the road", fixtures.size() == 6 and fixtures.all(
		func(socket): return _reach(cut, socket) > 0.0))
	var batch := cut.get_node_or_null("WorkLights") as MultiMeshInstance3D
	var shafts := cut.get_node_or_null("DustShafts") as MultiMeshInstance3D
	var all_above := true
	if batch != null:
		for volume: Transform3D in batch.volumes:
			var wp := batch.to_global(volume.origin)
			var gy: float = ground.call(wp.x, wp.z, 0.0).y
			if wp.y < gy + 0.5:
				all_above = false
	# Unburied rim-cut pools (sockets buried inside rim_wall_nw/ne or spoil_dump are culled).
	t.check("unburied rim pools share one draw above ground with independent colour and reach",
		batch != null and batch.multimesh.instance_count >= 12 and batch.multimesh.instance_count <= 24
		and batch.multimesh.use_custom_data and all_above,
		"count=%d all_above=%s" % [batch.multimesh.instance_count if batch != null else -1, str(all_above)])
	if batch != null:
		_check_shell(batch.multimesh.mesh.get_faces())
	t.check("unburied openings and cradles share one dust volume mesh",
		shafts != null and shafts.multimesh.instance_count >= 5 and shafts.multimesh.instance_count <= 8
		and shafts.multimesh.use_custom_data,
		"count=%d" % [shafts.multimesh.instance_count if shafts != null else -1])
	# Straight-fall lips tagged `lip_lamps` each carry a pair of modelled mine lamps wired to LampPool.
	var lips: Array = map.park.get("park_rows", []).filter(func(r): return bool(r.get("lip_lamps", false)))
	var bulbs := scenery.get_node_or_null("PitLipBulbs") as MultiMeshInstance3D
	var posts := scenery.get_node_or_null("PitLipPosts") as MultiMeshInstance3D
	var housing := scenery.get_node_or_null("HeadframeLampHousing") as MeshInstance3D
	var red_lamp := scenery.get_node_or_null("HeadframeRedLamp") as MeshInstance3D
	var lamps_ok: bool = not lips.is_empty() and bulbs != null and posts != null and bulbs.multimesh.instance_count == lips.size() * 2 and posts.multimesh.instance_count == lips.size() * 2 and fx.lamp_centres.size() == lips.size() * 2 and housing != null and red_lamp != null
	if lamps_ok:
		for p: Vector3 in fx.lamp_centres:
			var gy: float = ground.call(p.x, p.z, 0.0).y
			if p.y - gy < 2.0 or absf(p.x) < 7.0:
				lamps_ok = false
	t.check("every straight-fall lip carries a pair of raised modelled mine lamps wired to LampPool",
		lamps_ok, "lips=%d centres=%d" % [lips.size(), fx.lamp_centres.size()])
	for name in ["SandstoneRoof", "SandstoneUpper", "SandstoneLower", "SandstoneBenches"]:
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


func _check_shell(faces: PackedVector3Array) -> void:
	# A lamp reaches one local metre in every direction. A chord inside that
	# radius would draw a hard polygon across the outer edge of the light.
	var inner := INF
	for i in range(0, faces.size(), 3):
		var n := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
		if n.length_squared() > .000001:
			inner = minf(inner, absf(n.normalized().dot(faces[i])))
	t.check("each light encloses its falloff within 120 triangles",
			inner >= 1.0 and inner < INF and faces.size() <= 360, str([inner, faces.size() / 3]))


func _check_descent(cut: Node3D, map: ParkMap, ground: Callable, fx) -> void:
	t.check("the overhang adds no contact or trigger", cut.find_children("*", "CollisionObject3D", true, false).is_empty())
	var triangles := PackedVector3Array()
	for view: MeshInstance3D in cut.find_children("*", "MeshInstance3D", true, false):
		var material := view.material_override as ShaderMaterial
		if material != null and material.shader == preload("res://src/presentation/rim_haze.gdshader"):
			t.check("VaultHaze uses a fitted haze volume", view.name == &"VaultHaze" and view.mesh is ArrayMesh)
			continue
		# The light and dust volumes are transparent. Only the imported surfaces can hide the rider.
		if view.skin != null:
			var rig := view.get_node(view.skeleton) as Skeleton3D
			triangles.append_array(rig.global_transform * PilotMask.skinned_faces(view, rig))
		elif view.mesh is ArrayMesh:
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
	var seen_straight := 0
	var straight_stations := 0
	var stations := range(0, 253, 2)
	for along in stations:
		var at: Vector3 = start + map.heading * along
		var centre: Vector3 = ground.call(at.x, at.z, 0.0)
		var covered := not mine.intersect_segment(centre, centre + Vector3.UP * 90.0).is_empty()
		if covered and not under_roof:
			roofs += 1
		under_roof = covered
		var clear_headframe := mine.intersect_segment(centre + Vector3.UP * 2.0, map.landmark).is_empty()
		if clear_headframe:
			seen += 1
		# Past the opening bend (along >= 54), the straight road frames the red lamp uninterrupted.
		if along >= 54:
			straight_stations += 1
			if clear_headframe:
				seen_straight += 1
		# The west side drops onto the lower road. The east shoulder opens into the valley.
		var shoulder := 38 + roundi(32.0 * clampf((along - 86.0) / 80.0, 0.0, 1.0))
		# A long turn down the lower road carries well outside the bank at the exit.
		var west := 25 + roundi(20.0 * smoothstep(173.0, 247.0, along))
		for offset in range(-west, shoulder + 1):
			var point: Vector3 = at + right * offset
			var feet: Vector3 = ground.call(point.x, point.z, 0.0)
			if not _clear(mine, feet, 10.0 if absi(offset) <= 12 else 7.0):
				blocked.append(Vector2i(offset, along))
	t.check("the drop alternates between rock and open sky", roofs >= 3 and not under_roof, "%d roofs" % roofs)
	# The first ~52 m bend intentionally conceals the headframe behind SandstoneBenches for the reveal.
	t.check("the rider sees the headframe from the drop and down the chute",
		seen >= int(stations.size() * 0.75) and seen_straight >= int(straight_stations * 0.95),
		"%d of %d total, %d of %d past bend" % [seen, stations.size(), seen_straight, straight_stations])
	t.check("the centre, both banks and the bailout have jump clearance", blocked.is_empty(), str(blocked.slice(0, 3)))
	_check_undercut(cut, ground, mine)
	_check_basin(cut, ground, mine)
	_check_vault(cut, ground)
	_check_haul(cut, fx, mine)
	var obstruction := TriangleMesh.new()
	var ledge := BoxMesh.new()
	ledge.size = Vector3(6.0, 1.0, 6.0)
	obstruction.create_from_faces(Transform3D(Basis.IDENTITY, start + Vector3.UP * 4.0) * ledge.get_faces())
	t.check("a planted low ledge fails the same clearance check", not _clear(obstruction, start, 10.0))


func _clear(mesh: TriangleMesh, feet: Vector3, height: float) -> bool:
	return mesh.intersect_segment(feet, feet + Vector3.UP * height).is_empty()


func _check_undercut(cut: Node3D, ground: Callable, mine: TriangleMesh) -> void:
	var previous := INF
	var steepest_exit := 0.0
	var depth := 0.0
	var deep_metres := 0
	var straight := true
	for along in range(1, 236):
		var at := cut.to_global(Vector3(0, 0, along))
		var road: Vector3 = ground.call(at.x, at.z, 0.0)
		var bank := cut.to_global(Vector3(-1.5, 0, along))
		straight = straight and absf(ground.call(bank.x, bank.z, 0.0).y - road.y) < .15
		var lane := cut.to_global(Vector3(-15, 0, along))
		var low: Vector3 = ground.call(lane.x, lane.z, 0.0)
		depth = road.y - low.y
		if depth >= 20.0:
			deep_metres += 1
		steepest_exit = maxf(steepest_exit, low.y - previous)
		previous = low.y
	t.check("the centre line stays level across the ball's width", straight)
	t.check("the lower road holds the drop for a hundred metres", deep_metres >= 100, "%d m" % deep_metres)
	t.check("the cut runs back out before the wash without a step", absf(depth) < .2 and steepest_exit < .4,
		"%.2f m at the exit, largest rise %.2f m per metre" % [depth, steepest_exit])
	for pattern in ["Sconce_*", "Tap_*"]:
		var visible := 0
		var lit := 0
		var active := 0
		for light: Node3D in cut.find_children(pattern, "Node3D", true, false):
			var target := light.global_position
			if target.y < ground.call(target.x, target.z, 0.0).y + 0.5:
				continue
			active += 1
			var along := cut.to_local(target).z
			var at := cut.to_global(Vector3(0, 0, along - 32.0))
			var eye: Vector3 = ground.call(at.x, at.z, 2.7)
			if _exposed(eye, target, ground) and mine.intersect_segment(eye, target).is_empty():
				visible += 1
			var reach := _reach(cut, light)
			if reach > 0.0:
				var below := cut.to_global(Vector3(-15, 0, along))
				var floor_point: Vector3 = ground.call(below.x, below.z, 0.0)
				if floor_point.y < target.y and target.distance_to(floor_point) < reach:
					lit += 1
		var need_vis := mini(active, 5)
		t.check("the chase camera sees successive %s lights across the drop" % pattern, active >= 4 and visible >= need_vis, "%d/%d" % [visible, active])
		t.check("%s light reaches the lower riding line" % pattern, lit >= 2, str(lit))
	var flat := func(x: float, z: float, _pad: float) -> Vector3: return Vector3(x, 0, z)
	t.check("a planted uncut road hides the lower lamps", not _exposed(Vector3.UP * 3, Vector3(-25, -10, 32), flat))


func _exposed(eye: Vector3, target: Vector3, ground: Callable) -> bool:
	for i in range(1, 80):
		var point := eye.lerp(target, float(i) / 80.0)
		if ground.call(point.x, point.z, 0.0).y > point.y:
			return false
	return true


func _check_basin(cut: Node3D, ground: Callable, mine: TriangleMesh) -> void:
	var blocked := []
	for along in range(137, 349, 2):
		# A turn from the upper lip carries the ball all the way to the outside of the sump.
		var west := 25 + roundi(95.0 * smoothstep(145.0, 238.0, along))
		for offset in range(25, west + 1, 2):
			var at := cut.to_global(Vector3(-offset, 0, along))
			var feet: Vector3 = ground.call(at.x, at.z, .1)
			# Skip points climbing the new west rim wall face/mesa (y > 1.0).
			if feet.y > 1.0:
				continue
			if not _clear(mine, feet, 7.0):
				blocked.append(Vector2i(offset, along))
	t.check("the bank, sump and wide exit leave room to jump", blocked.is_empty(), str(blocked.slice(0, 3)))
	# Straight-fall descent measured from start (0, -608) down to the Pit floor (0, 140).
	var rim := Vector3(0.3, 0, -607.9)
	var low := Vector3(0, 0, 140)
	var fall: float = ground.call(rim.x, rim.z, 0).y - ground.call(low.x, low.z, 0).y
	t.check("the shaft descends more than fifty metres from the approach", fall > 50.0, "%.1f m" % fall)


func _check_vault(cut: Node3D, ground: Callable) -> void:
	var stone := cut.find_child("CalciteVault", true, false) as MeshInstance3D
	var rig := cut.find_child("VaultCradles", true, false) as MeshInstance3D
	if not t.check("the wash has a vaulted roof and suspended work lights", stone != null and rig != null):
		return
	var cover := TriangleMesh.new()
	cover.create_from_faces(stone.global_transform * stone.mesh.get_faces())
	var blocked := []
	var vault := TriangleMesh.new()
	vault.create_from_faces(stone.global_transform * stone.mesh.get_faces() + rig.global_transform * rig.mesh.get_faces())
	for along in range(226, 523, 4):
		for across in range(-236, 221, 4):
			var at := cut.to_global(Vector3(across, 0, along))
			var feet: Vector3 = ground.call(at.x, at.z, 0.0)
			# Skip points climbing the rim_wall_nw/rim_wall_ne cliff faces/tops (y > 1.0); enforce full headroom on all playable ground.
			if feet.y > 1.0:
				continue
			if not _clear(vault, feet, 12.0):
				blocked.append(Vector2i(across, along))
	t.check("the lower road and both wash exits have twelve metres of headroom", blocked.is_empty(), str(blocked.slice(0, 3)))
	var covered := 0
	for across in range(-180, 181, 10):
		var at := cut.to_global(Vector3(across, -44, 373))
		if not _clear(cover, at, 132.0):
			covered += 1
	t.check("the ceiling continues beyond the last rail and across both exits", covered == 37, str(covered))
	var warm := false
	var cold := false
	var prisms := 0
	var arrays := stone.mesh.surface_get_arrays(0)
	for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV]:
		warm = warm or uv.x > .5
		cold = cold or uv.y > .5
	for colour: Color in arrays[Mesh.ARRAY_COLOR]:
		if colour.a < .5:
			prisms += 1
	t.check("the roof has bright mineral facets and two colours of reflected light", warm and cold and prisms > 100)
	for pattern in ["Cradle_*", "Vein_*"]:
		var sockets := cut.find_children(pattern, "Node3D", true, false)
		var lit := 0
		var active := 0
		for socket: Node3D in sockets:
			var pos := socket.global_position
			var below: Vector3 = ground.call(pos.x, pos.z, 0.0)
			if pos.y < below.y + 0.5:
				continue
			active += 1
			if below.y < pos.y and pos.y - below.y < _reach(cut, socket):
				lit += 1
		t.check("%s casts light onto the road below each depth" % pattern, active >= 2 and lit == active, "%d/%d" % [lit, active])


func _check_haul(cut: Node3D, fx, mine: TriangleMesh) -> void:
	var lead := cut.get_node_or_null("LeadSkip") as Node3D
	var iron := cut.find_child("HaulRail", true, false) as MeshInstance3D
	var train := cut.get_node_or_null("OreTrain") as MultiMeshInstance3D
	if not t.check("a train and its headlight run on the suspended line",
			lead != null and iron != null and train != null and train.multimesh.instance_count > 1
			and lead.get_node_or_null("Headlight") is MultiMeshInstance3D):
		return
	var rail := TriangleMesh.new()
	rail.create_from_faces(iron.global_transform * iron.mesh.get_faces())
	var misses := 0
	var strikes := 0
	var top := -INF
	var bottom := INF
	for frame in 200:
		fx.drive_advanced.emit(frame * .1)
		var pose := lead.global_transform
		top = maxf(top, pose.origin.y)
		bottom = minf(bottom, pose.origin.y)
		for wheel in [-1.48, 1.48]:
			var a := pose * Vector3(wheel, .4, 0)
			var b := pose * Vector3(wheel, -.4, 0)
			if rail.intersect_segment(a, b).is_empty():
				misses += 1
		for side in [-2.5, 0.0, 2.5]:
			var sill := pose * Vector3(side, .35, 0)
			var load_top := pose * Vector3(side, 5.75, 0)
			if not mine.intersect_segment(sill, load_top).is_empty():
				strikes += 1
	t.check("both wheels stay on the rails through the return bend", misses == 0, str(misses))
	t.check("the loaded skips clear the cliff and suspension lines", strikes == 0, str(strikes))
	t.check("the skips travel between upper and lower workings", top - bottom > 48, str(top - bottom))


func _check_exhaust(cut, fx) -> void:
	var markers := SiteMarkers.new()
	root.add_child(markers)
	markers.plume_created.connect(cut.bind_plume)
	var vent := {"key": "crew:undercut_lamps", "kind": "crew", "at": Vector3.ZERO}
	var other := {"key": "crew:another", "kind": "crew", "at": Vector3.RIGHT * 45}
	markers.sync([vent, other])
	var steam: ShaderMaterial = markers.views[vent.key].material_override
	var smoke: ShaderMaterial = markers.views[other.key].material_override
	fx.drive_advanced.emit(1.0)
	var before = steam.get_shader_parameter("stroke")
	fx.drive_advanced.emit(2.0)
	t.check("only the crew at the pump exhales with the crank",
		smoke.shader == SiteMarkers.Shade and before != null and steam.get_shader_parameter("stroke") > before)
	markers.fade_for(Vector3.ZERO)
	var hidden: bool = not markers.views[vent.key].visible
	markers.fade_for(Vector3.BACK * 60)
	t.check("exhaust fades out on approach like other crew smoke", hidden and markers.views[vent.key].visible)
	markers.sync([other], true)
	markers.leave(SiteMarkers.LEAVE_S + .1)
	t.check("breaking the home clears the exhaust and leaves its mark",
		markers.leaving.is_empty() and markers.is_visited(vent.key) and not markers.views.has(vent.key))
	markers.free()


func _check_pump(cut: Node3D, fx) -> void:
	var pump := cut.find_child("CrankPump", true, false) as MeshInstance3D
	if not t.check("the drive has a rigged pump", pump != null and pump.skin != null):
		return
	var rig := pump.get_node(pump.skeleton) as Skeleton3D
	var crank := rig.find_bone("WheelCrank")
	var rod := rig.find_bone("ConnectingRod")
	var piston := rig.find_bone("Crosshead")
	if not t.check("the exposed wheel has a crank, link and piston", mini(crank, mini(rod, piston)) >= 0):
		return
	var coupled := true
	var top := INF
	var bottom := -INF
	for frame in 120:
		fx.drive_advanced.emit(frame / 30.0)
		var pin := rig.get_bone_pose(crank) * Vector3(5, 0, 0)
		var link := rig.get_bone_pose(rod)
		var slide := rig.get_bone_pose_position(piston)
		coupled = coupled and pin.distance_to(link.origin) < .001
		coupled = coupled and (link * Vector3(0, 0, 14)).distance_to(slide) < .001
		coupled = coupled and absf(slide.x) < .001
		top = minf(top, slide.z)
		bottom = maxf(bottom, slide.z)
	t.check("both pins stay coupled through the ten metre stroke", coupled and bottom - top > 9.99)
