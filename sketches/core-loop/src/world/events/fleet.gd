extends Node3D


const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const Palette := preload("res://src/core/palette.gd")
const EventGround := preload("res://src/world/events/event_ground.gd")
const CaveIns := preload("res://src/world/events/cave_ins.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const HULL_HEIGHT_M := 2.0
const MARK_LIFT_M := 0.15
const CAGE_HEIGHT_M := 3.6
const SHAFT_DEPTH_M := 6.0
const CAGE_DROP_S := 1.2
const CAGE_CLIMB_FROM := 0.35
const CAGE_SLAM_REACH_M := 3.0
const ZIP_DEFAULT_ANCHOR := [-60.0, 0.0]
const ZIP_DEFAULT_UP_M := 30.0
const ZIP_LAND_UP_M := 2.5
const ZIP_CUT_M := 1.8
const ZIP_IMPACT_EXTRA_M := 6.0
const ZIP_KNOCK := 22.0

var world
var active := {}
var cave_ins
var cages_dropped := 0
var lines_cut := 0
var _sites := {}
var _plan := {}
var _pending_plan_items: Array = []
var _plan_wait := 0


static func reset_for_tests() -> void:
	CraftPropMeshes.reset_for_tests()


func setup(world_ref) -> void:
	world = world_ref
	name = "FleetEvents"
	var park: Dictionary = world.terrain.map().park
	for site in park.park_rows:
		_sites[site.id] = site
	var items := []
	for row in park.get("event_rows", []):
		if row.get("family") == "fleet" and _sites.has(row.site):
			items.append({"id": row.id, "kind": row.kind, "geometry": _footprint(row)})
	if world.terrain.has_method("worker_builds") and world.terrain.worker_builds():
		_pending_plan_items = items
		_plan_wait = 1
	else:
		_plan = EventGround.plan_overlays(world, items)
	cave_ins = CaveIns.new()
	add_child(cave_ins)
	cave_ins.setup(world)
	var bus = world.ctx.events if "ctx" in world and world.ctx != null else null
	if bus != null and bus.has_signal("slammed"):
		bus.slammed.connect(on_slammed)


func handle(action: String, row: Dictionary, ctx: Dictionary) -> void:
	match row.kind:
		"lift_cage":
			_lift(action, row, ctx)
			return
		"zipline_drop":
			_zipline(action, row, ctx)
			return
		"fleet_landing":
			pass
		_:
			return
	match action:
		"telegraph":
			active[row.id] = _vessel(row)
		"land":
			if not active.has(row.id):
				return
			_set_down(row)
			world.director.activate_home(row.effect.home)
			if world.has_method("host_home_body"):
				world.host_home_body(row.effect.home)
		"end":
			_end(row)


func _footprint(row: Dictionary) -> Dictionary:
	var site: Dictionary = _sites[row.site]
	var size: Array = row.effect.footprint_m
	return {"at": Vector3(site.at[0], 0.0, site.at[1]), "yaw": deg_to_rad(float(site.yaw_deg)),
		"half": Vector2(size[0], size[1]) * 0.5}


func _vessel(row: Dictionary) -> Dictionary:
	var surface: EventGround.Surface = EventGround.planned_overlay(world, _plan, row.id).get("surface")
	if surface == null:
		surface = EventGround.overlay_surface(world, row.kind, _footprint(row))
	var mark := Node3D.new()
	mark.set_meta("row_id", row.id)
	var mesh := MeshInstance3D.new()
	mesh.name = "Vessel"
	mesh.mesh = surface.mesh
	mesh.material_override = Palette.unshaded(Palette.HAZARD)
	# A thin fill, so the ground stays readable inside the rimmed edge line.
	EventGround.see_through(mesh.material_override as StandardMaterial3D)
	# Clear of the ground, or the see-through fill breaks into patches.
	mesh.position = Vector3.UP * MARK_LIFT_M
	mark.add_child(mesh)
	mark.add_child(_edge(row))
	add_child(mark)
	return {"mark": mark, "floor_vertices": surface.vertices}


func _edge(row: Dictionary) -> MeshInstance3D:
	var geometry := _footprint(row)
	var line := MeshInstance3D.new()
	line.name = "Footprint"
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.mesh = EventGround.project_surface(world, geometry, EventGround.edge_shapes(geometry.half)).mesh
	line.material_override = EventGround.edge_line(Palette.HAZARD, geometry)
	line.position = Vector3.UP * (MARK_LIFT_M + 0.02)
	return line


# The vessel is down: its slate body stands where the warning lay, and the edge line goes.
func _settle(mark: Node3D) -> void:
	(mark.get_node("Vessel") as Node3D).position = Vector3.ZERO
	mark.get_node("Vessel").material_override = CraftPropMeshes.weathered_material(Palette.SLATE, 0.72, 0.36, 0.0, "fleet_vessel")
	if mark.has_node("Footprint"):
		mark.get_node("Footprint").free()


func _set_down(row: Dictionary) -> void:
	var state: Dictionary = active[row.id]
	var mesh: MeshInstance3D = state.mark.get_node("Vessel")
	mesh.mesh = _hull(state.floor_vertices)
	_settle(state.mark)


func _hull(floor_vertices: PackedVector3Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var up := Vector3.UP * HULL_HEIGHT_M
	for k in range(0, floor_vertices.size(), 3):
		var a := floor_vertices[k]
		var b := floor_vertices[k + 1]
		var c := floor_vertices[k + 2]
		var top_a := a + up
		var top_b := b + up
		var top_c := c + up
		vertices.append_array([c, b, a, top_a, top_b, top_c,
			a, b, top_b, a, top_b, top_a,
			b, c, top_c, b, top_c, top_b,
			c, a, top_a, c, top_a, top_c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var hull := ArrayMesh.new()
	hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return hull


func _end(row: Dictionary) -> void:
	if not active.has(row.id):
		return
	active[row.id].mark.free()
	active.erase(row.id)


func _lift(action: String, row: Dictionary, _ctx: Dictionary) -> void:
	match action:
		"telegraph":
			var mark: Node3D = _vessel(row).mark
			var site: Dictionary = _sites[row.site]
			var cage := _cage(row, world.terrain.height(site.at[0], site.at[1]))
			cage.position = Vector3.DOWN * (CAGE_HEIGHT_M + SHAFT_DEPTH_M)
			mark.add_child(cage)
			active[row.id] = {"kind": row.kind, "mark": mark, "cage": cage, "row": row, "age": 0.0,
				"lead": float(row.telegraph.lead_s), "landed": false, "dropped": false, "drop_age": 0.0}
		"land":
			if not active.has(row.id):
				return
			var state: Dictionary = active[row.id]
			state.landed = true
			state.cage.position = Vector3.ZERO
			_settle(state.mark)
			world.director.activate_home(row.effect.home)
			if world.has_method("host_home_body"):
				world.host_home_body(row.effect.home)
			if is_inside_tree():
				FoleyAudio.one_shot("lift_cage_arrive", self, state.cage.get_node("GantryTruss").global_position)
		"end":
			_end(row)


func _cage(row: Dictionary, ground: float) -> Node3D:
	var site: Dictionary = _sites[row.site]
	var footprint: Array = row.effect.footprint_m
	var half := Vector2(float(footprint[0]), float(footprint[1])) * 0.5
	var cage := Node3D.new()
	cage.name = "Cage"
	var at := Vector2(float(site.at[0]), float(site.at[1]))
	var holder := Node3D.new()
	holder.name = "GantryTruss"
	holder.position = Vector3(at.x, ground, at.y)
	holder.rotation.y = deg_to_rad(float(site.yaw_deg))
	cage.add_child(holder)

	var steel := CraftPropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.16), 0.66, 0.48, 0.0, "fleet_cage_steel")
	var hazard_mat := CraftPropMeshes.weathered_material(Palette.HAZARD, 0.62, 0.22, 0.35, "fleet_cage_deck")

	var truss := MeshInstance3D.new()
	truss.name = "CageTrussFrame"
	truss.mesh = _cage_truss_mesh(half)
	truss.material_override = steel
	holder.add_child(truss)

	var deck := MeshInstance3D.new()
	deck.name = "CageDeckPlate"
	deck.mesh = _cage_deck_mesh(half)
	deck.material_override = hazard_mat
	holder.add_child(deck)

	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var col := MeshInstance3D.new()
			col.mesh = CraftPropMeshes.gantry_column_mesh(0.38, CAGE_HEIGHT_M, 0.38)
			col.material_override = steel
			col.position = Vector3(sx * half.x, CAGE_HEIGHT_M * 0.5, sz * half.y)
			holder.add_child(col)
	return cage


func _physics_process(delta: float) -> void:
	for id in active:
		var state: Dictionary = active[id]
		match state.get("kind", ""):
			"lift_cage":
				_step_cage(state, delta)
			"zipline_drop":
				_step_line(state, delta)


func _step_cage(state: Dictionary, delta: float) -> void:
	var cage: Node3D = state.cage
	if state.dropped:
		state.drop_age += delta
		cage.position.y = -lerpf(0.0, CAGE_HEIGHT_M + SHAFT_DEPTH_M, clampf(state.drop_age / CAGE_DROP_S, 0.0, 1.0))
		return
	if state.landed:
		return
	state.age += delta
	var f := smoothstep(CAGE_CLIMB_FROM, 1.0, clampf(state.age / maxf(0.01, state.lead), 0.0, 1.0))
	cage.position.y = -lerpf(CAGE_HEIGHT_M + SHAFT_DEPTH_M, CAGE_HEIGHT_M * 0.25, f)


func on_slammed(at: Vector3, _strength := 0.0, _flatness := 0.0) -> void:
	for id in active:
		var state: Dictionary = active[id]
		if state.get("kind", "") != "lift_cage" or not state.landed or state.dropped:
			continue
		var row: Dictionary = state.row
		var site: Dictionary = _sites[row.site]
		var base: float = world.terrain.height(float(site.at[0]), float(site.at[1]))
		if absf(at.y - base) > CAGE_SLAM_REACH_M + CAGE_HEIGHT_M or not footprint_has(row, Vector2(at.x, at.z)):
			continue
		state.dropped = true
		state.drop_age = 0.0
		cages_dropped += 1
		world.director.break_home(row.effect.home)


func footprint_has(row: Dictionary, point: Vector2) -> bool:
	var site: Dictionary = _sites[row.site]
	var footprint: Array = row.effect.footprint_m
	var local := (point - Vector2(float(site.at[0]), float(site.at[1]))).rotated(deg_to_rad(float(site.yaw_deg)))
	return absf(local.x) <= float(footprint[0]) * 0.5 and absf(local.y) <= float(footprint[1]) * 0.5


func _zipline(action: String, row: Dictionary, _ctx: Dictionary) -> void:
	match action:
		"telegraph":
			var mark: Node3D = _vessel(row).mark
			var ends := zip_ends(row)
			var line := _cable(ends[0], ends[1])
			mark.add_child(line)
			active[row.id] = {"kind": row.kind, "mark": mark, "line": line, "row": row, "age": 0.0,
				"lead": float(row.telegraph.lead_s), "from": ends[0], "to": ends[1], "cut": false, "landed": false, "knocked": 0}
		"land":
			if not active.has(row.id):
				return
			var state: Dictionary = active[row.id]
			state.landed = true
			if state.cut:
				return
			state.line.get_node("Trolley").position = state.to
			FoleyAudio.one_shot("zipline_snap", self, state.to)
			_settle(state.mark)
			world.director.activate_home(row.effect.home)
			if world.has_method("host_home_body"):
				world.host_home_body(row.effect.home)
			state.knocked = _impact(row, state.to)
		"end":
			_end(row)


func zip_ends(row: Dictionary) -> Array:
	var site: Dictionary = _sites[row.site]
	var at := Vector2(float(site.at[0]), float(site.at[1]))
	var ground: float = world.terrain.height(at.x, at.y)
	var offset: Array = row.effect.get("anchor_m", ZIP_DEFAULT_ANCHOR)
	var up := float(row.effect.get("anchor_up_m", ZIP_DEFAULT_UP_M))
	var to := Vector3(at.x, ground + ZIP_LAND_UP_M, at.y)
	var from := Vector3(at.x + float(offset[0]), ground + up, at.y + float(offset[1]))
	return [from, to]


func _cable(from: Vector3, to: Vector3) -> Node3D:
	var line := Node3D.new()
	line.name = "Zipline"
	var span := to - from
	var dir := span.normalized()
	var up_ref := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	var line_basis := Basis.looking_at(dir, up_ref)

	var cable := MeshInstance3D.new()
	cable.name = "Cable"
	cable.mesh = _zipline_cable_mesh(span.length())
	cable.material_override = CraftPropMeshes.weathered_material(Palette.HAZARD.lerp(Palette.COPPER, 0.35), 0.56, 0.45, 0.4, "zipline_cable")
	cable.position = (from + to) * 0.5
	cable.basis = line_basis
	line.add_child(cable)

	var trolley := build_trolley_rig()
	trolley.position = from
	trolley.basis = line_basis
	line.add_child(trolley)
	return line


static func build_trolley_rig() -> Node3D:
	var trolley := Node3D.new()
	trolley.name = "Trolley"

	var bogie := MeshInstance3D.new()
	bogie.name = "TrolleyBogie"
	bogie.mesh = _trolley_bogie_mesh()
	bogie.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.14), 0.64, 0.52, 0.0, "trolley_bogie")
	trolley.add_child(bogie)

	var pod := MeshInstance3D.new()
	pod.name = "TrolleyPod"
	pod.mesh = _trolley_pod_mesh()
	pod.material_override = CraftPropMeshes.weathered_material(Palette.RUST.lerp(Palette.COPPER, 0.25), 0.72, 0.34, 0.0, "trolley_pod")
	trolley.add_child(pod)

	var trim := MeshInstance3D.new()
	trim.name = "TrolleyTrim"
	trim.mesh = _trolley_trim_mesh()
	trim.material_override = CraftPropMeshes.weathered_material(Palette.BRASS, 0.52, 0.48, 0.0, "trolley_trim")
	trolley.add_child(trim)

	var beacon := MeshInstance3D.new()
	beacon.name = "TrolleyBeaconLens"
	beacon.mesh = _trolley_beacon_mesh()
	beacon.material_override = Palette.solid(Palette.LEDGER_CREAM, 2.2)
	trolley.add_child(beacon)
	return trolley


func _step_line(state: Dictionary, delta: float) -> void:
	if state.landed or state.cut:
		return
	state.age += delta
	var f := clampf(state.age / maxf(0.01, state.lead), 0.0, 1.0)
	var trolley: Node3D = state.line.get_node("Trolley")
	var rider: Vector3 = state.from.lerp(state.to, f * f)
	trolley.position = rider
	if not state.has("whine") and state.lead - state.age <= FoleyAudio.WHINE_LEAD:
		state.whine = FoleyAudio.player("zipline_whine", trolley)
		if state.whine != null:
			state.whine.play()
	var player = world.ctx.player if "ctx" in world and world.ctx != null else null
	if player == null or not is_instance_valid(player) or player.state.grounded:
		return
	if cuts(state.from, state.to, player.ball_position()):
		cut_line(state)


static func cuts(from: Vector3, to: Vector3, ball: Vector3) -> bool:
	return Geometry3D.get_closest_point_to_segment(ball, from, to).distance_to(ball) <= ZIP_CUT_M


func cut_line(state: Dictionary) -> void:
	if state.cut:
		return
	state.cut = true
	lines_cut += 1
	if state.get("whine") != null and is_instance_valid(state.whine):
		state.whine.stop()
	var trolley_at: Vector3 = state.line.get_node("Trolley").global_position if state.line.is_inside_tree() else state.to
	FoleyAudio.one_shot("zipline_snap", self, trolley_at)
	state.line.get_node("Cable").visible = false
	var trolley: Node3D = state.line.get_node("Trolley")
	trolley.position.y -= 40.0
	world.director.break_home(state.row.effect.home)


func _impact(row: Dictionary, at: Vector3) -> int:
	if not is_inside_tree():
		return 0
	var footprint: Array = row.effect.footprint_m
	var reach := maxf(float(footprint[0]), float(footprint[1])) * 0.5 + ZIP_IMPACT_EXTRA_M
	var knocked := 0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy) or not enemy.has_method("knock"):
			continue
		if enemy.has_method("is_dead") and enemy.is_dead():
			continue
		var out: Vector3 = enemy.global_position - at
		out.y = 0.0
		if out.length() > reach:
			continue
		var dir := out.normalized() if out.length() > 0.1 else Vector3.FORWARD
		enemy.knock(dir + Vector3.UP * 0.3, ZIP_KNOCK)
		knocked += 1
	return knocked


func _process(_delta: float) -> void:
	if _pending_plan_items.is_empty():
		return
	if _plan_wait > 0:
		_plan_wait -= 1
		return
	var items := _pending_plan_items
	_pending_plan_items = []
	if world != null and world.terrain != null:
		_plan = EventGround.plan_overlays(world, items)


func _exit_tree() -> void:
	EventGround.settle_overlays(_plan)


func release() -> void:
	_pending_plan_items.clear()
	_plan_wait = 0
	EventGround.settle_overlays(_plan)
	_plan = {}
	for id in active.keys():
		_end({"id": id, "kind": "fleet_landing"})
	if cave_ins != null:
		cave_ins.release()
	var bus = world.ctx.events if world != null and "ctx" in world and world.ctx != null else null
	if bus != null and bus.has_signal("slammed") and bus.slammed.is_connected(on_slammed):
		bus.slammed.disconnect(on_slammed)
	_sites.clear()
	world = null


static func _cached_mesh(_key: String, builder: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	return st.commit()


static func _cage_truss_mesh(half: Vector2) -> ArrayMesh:
	var key := "cage_truss:%.2f:%.2f" % [half.x, half.y]
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		for y in [0.12, CAGE_HEIGHT_M * 0.5, CAGE_HEIGHT_M]:
			var rail_h := 0.24 if y != CAGE_HEIGHT_M * 0.5 else 0.14
			CraftPropMeshes.bevel_box(st, Vector3(0.0, y, -half.y), Vector3(half.x * 2.0, rail_h, 0.28), 0.03, 0.5)
			CraftPropMeshes.bevel_box(st, Vector3(0.0, y, half.y), Vector3(half.x * 2.0, rail_h, 0.28), 0.03, 0.5)
			CraftPropMeshes.bevel_box(st, Vector3(-half.x, y, 0.0), Vector3(0.28, rail_h, half.y * 2.0), 0.03, 0.5)
			CraftPropMeshes.bevel_box(st, Vector3(half.x, y, 0.0), Vector3(0.28, rail_h, half.y * 2.0), 0.03, 0.5)
		var diag_len := Vector2(half.x * 2.0, CAGE_HEIGHT_M).length() * 0.48
		var tilt_x := atan2(CAGE_HEIGHT_M * 0.5, half.x)
		for sz in [-1.0, 1.0]:
			var xf_a := Transform3D(Basis(Vector3.BACK, tilt_x), Vector3(-half.x * 0.5, CAGE_HEIGHT_M * 0.5, sz * half.y))
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(diag_len, 0.12, 0.14), 0.02, 0.5, xf_a)
			var xf_b := Transform3D(Basis(Vector3.BACK, -tilt_x), Vector3(half.x * 0.5, CAGE_HEIGHT_M * 0.5, sz * half.y))
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(diag_len, 0.12, 0.14), 0.02, 0.5, xf_b)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, CAGE_HEIGHT_M + 0.35, 0.0), 0.42, 0.34, 0.48, 8, 0.04, 0.5)
	)


static func _cage_deck_mesh(half: Vector2) -> ArrayMesh:
	var key := "cage_deck:%.2f:%.2f" % [half.x, half.y]
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 0.06, 0.0), Vector3(half.x * 1.72, 0.14, half.y * 1.72), 0.04, 0.5)
		for k in [-0.45, 0.0, 0.45]:
			CraftPropMeshes.bevel_box(st, Vector3(0.0, 0.15, k * half.y), Vector3(half.x * 1.56, 0.05, 0.18), 0.015, 0.5)
	)


static func _zipline_cable_mesh(length: float) -> ArrayMesh:
	var q_len := maxf(2.0, roundf(length * 2.0) * 0.5)
	var key := "zipline_cable:%.1f" % q_len
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		var rot := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.075, 0.075, q_len, 8, 0.01, 0.6, rot)
		var clamps := maxi(2, int(q_len / 12.0))
		for i in range(1, clamps):
			var z := lerpf(-q_len * 0.45, q_len * 0.45, float(i) / float(clamps))
			var c_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, z))
			CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.15, 0.15, 0.32, 8, 0.02, 0.6, c_xf)
		for sz in [-1.0, 1.0]:
			var end_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, sz * q_len * 0.49))
			CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.24, 0.24, 0.42, 8, 0.03, 0.6, end_xf)
	)


static func _trolley_bogie_mesh() -> ArrayMesh:
	return _cached_mesh("trolley_bogie", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 1.05, 0.0), Vector3(0.82, 0.34, 2.35), 0.05, 0.5)
		for sz in [-0.72, 0.72]:
			var wheel_xf := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.0, 1.38, sz))
			CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.34, 0.34, 0.28, 10, 0.04, 0.6, wheel_xf)
		for sx in [-0.78, 0.78]:
			for sz in [-0.82, 0.82]:
				CraftPropMeshes.bevel_box(st, Vector3(sx, 0.48, sz), Vector3(0.16, 0.92, 0.18), 0.03, 0.5)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, -0.96, 0.0), Vector3(0.68, 0.18, 0.68), 0.03, 0.5)
	)


static func _trolley_pod_mesh() -> ArrayMesh:
	return _cached_mesh("trolley_pod", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3(0.0, -0.1, 0.0), Vector3(2.25, 1.35, 2.3), 0.14, 0.45)
		for sx in [-1.14, 1.14]:
			for sz in [-0.65, 0.0, 0.65]:
				CraftPropMeshes.bevel_box(st, Vector3(sx, -0.1, sz), Vector3(0.14, 1.12, 0.22), 0.03, 0.5)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, -0.78, 0.0), Vector3(1.95, 0.24, 1.98), 0.06, 0.5)
	)


static func _trolley_trim_mesh() -> ArrayMesh:
	return _cached_mesh("trolley_trim", func(st: SurfaceTool) -> void:
		for sz in [-1.18, 1.18]:
			CraftPropMeshes.bevel_box(st, Vector3(0.0, -0.1, sz), Vector3(2.38, 0.32, 0.16), 0.04, 0.5)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 0.62, 0.0), Vector3(2.05, 0.14, 2.1), 0.03, 0.5)
	)


static func _trolley_beacon_mesh() -> ArrayMesh:
	return _cached_mesh("trolley_beacon", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -1.16, 0.0), 0.24, 0.3, 0.32, 8, 0.04, 0.6)
	)
