extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")

const CONCRETE := Color("bdb6a6")
const IRON := Color("2b2724")
const BASALT := Color("3b3532")
const PINE := Color("4a5a3a")
const CAPROCK := Color("4a3a33")

# A leg stands where a ball rolls: paler than the iron overhead, with a worn, faintly lit line down each corner.
const LEG_STEEL := Color("77808c")
const LEG_EDGE := Color("9fb4cc")
const LEG_M := 2.0
const LEG_EDGE_M := 0.22
const LEG_EDGE_GLOW := 0.35

const AXLE_Y := 117.0
const SHEAVE_RADIUS := 7.0

const BEAM_ROOT := {
	"dam": Vector3(0, 22, 30),
	"penstock_tower": Vector3(17.93, 90, 115.77),
	"headframe": Vector3(0, AXLE_Y + SHEAVE_RADIUS, 0),
	"sinkhole": Vector3(0, -99, 38),
	"sky_island": Vector3(0, 200, 0),
	"spire": Vector3(0, 342, 0),
}

static var _materials := {}


static func reset_for_tests() -> void:
	_materials.clear()


static func _cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	var cache_key := "mesh:" + key
	if _materials.has(cache_key):
		return _materials[cache_key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	var mesh: ArrayMesh = st.commit()
	_materials[cache_key] = mesh
	return mesh


static func _bevel_ring(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, height: float, segs := 16, bevel := 0.02, uv_scale := 0.5) -> void:
	var hh := height * 0.5
	var b := minf(bevel, minf(hh * 0.42, (r_out - r_in) * 0.25))
	var prof := [
		Vector2(r_in + b, hh),
		Vector2(r_out - b, hh),
		Vector2(r_out, hh - b),
		Vector2(r_out, -hh + b),
		Vector2(r_out - b, -hh),
		Vector2(r_in + b, -hh),
		Vector2(r_in, -hh + b),
		Vector2(r_in, hh - b),
	]
	if b <= 0.0001:
		prof = [Vector2(r_in, hh), Vector2(r_out, hh), Vector2(r_out, -hh), Vector2(r_in, -hh)]
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var radial := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		for k in prof.size():
			var p0: Vector2 = prof[k]
			var p1: Vector2 = prof[(k + 1) % prof.size()]
			var dr := p1.x - p0.x
			var dy := p1.y - p0.y
			var fn := (radial * (-dy) + Vector3.UP * dr).normalized()
			var q0 := center + Vector3(c0 * p0.x, p0.y, s0 * p0.x)
			var q1 := center + Vector3(c1 * p0.x, p0.y, s1 * p0.x)
			var q2 := center + Vector3(c1 * p1.x, p1.y, s1 * p1.x)
			var q3 := center + Vector3(c0 * p1.x, p1.y, s0 * p1.x)
			_ring_tri(st, q0, q1, q2, fn, uv_scale)
			_ring_tri(st, q0, q2, q3, fn, uv_scale)


static func _ring_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, uv_scale: float) -> void:
	var p1 := b
	var p2 := c
	if (p1 - a).cross(p2 - a).dot(n) > 0.0:
		var tmp := p1
		p1 = p2
		p2 = tmp
	for v in [a, p1, p2]:
		st.set_normal(n)
		var an := Vector3(absf(n.x), absf(n.y), absf(n.z))
		var uv := Vector2(v.x, v.z) if (an.y >= an.x and an.y >= an.z) else (Vector2(v.z, v.y) if an.x >= an.z else Vector2(v.x, v.y))
		st.set_uv(uv * uv_scale)
		st.add_vertex(v)


static func build(kind: String, node: Node3D, to_world: Transform3D, ground := Callable(), anchor_y := INF) -> int:
	var before := node.get_child_count()
	match kind:
		"dam":
			_dam(node)
		"penstock_tower":
			_tower(node)
		"headframe":
			_headframe(node, to_world, ground)
		"sinkhole":
			_sinkhole(node)
		"sky_island":
			_isle(node, anchor_y)
		"spire":
			_spire(node)
	return node.get_child_count() - before


static func _dam(node: Node3D) -> void:
	var segments := 12
	var seg_w := 320.0 / segments + 1.0
	var arch_mesh := _cached_mesh("proxy_dam_arch", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(seg_w, 91.0, 10.0), 0.65, 0.06)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 44.5, 0.0), Vector3(seg_w + 0.6, 3.2, 12.2), 0.35, 0.08)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, -4.0, 5.6), Vector3(3.4, 82.0, 3.2), 0.3, 0.08)
	)
	for i in segments:
		var a := lerpf(-1.0, 1.0, (i + 0.5) / segments)
		var x := a * 160.0
		var z := 5.0 - 25.0 * (1.0 - a * a)
		var part := _view(node, "Arch%d" % i, arch_mesh, Vector3(x, 75.5, z), CONCRETE)
		part.rotation.y = -atan(50.0 * a / 160.0)
	var gate_mesh := _cached_mesh("proxy_dam_gate_tower", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(12.0, 20.0, 12.0), 0.55, 0.1)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 10.4, 0.0), Vector3(13.6, 2.2, 13.6), 0.32, 0.12)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				CraftPropMeshes.bevel_box(st, Vector3(sx * 5.6, 0.0, sz * 5.6), Vector3(1.6, 19.6, 1.6), 0.2, 0.14)
	)
	for side in [-1.0, 1.0]:
		var gx := 18.0 * float(side)
		_view(node, "GateTower" + ("L" if float(side) < 0.0 else "R"), gate_mesh, Vector3(gx, 131.0, -20.0), CONCRETE)
		_box(node, "GateSeam" + ("L" if float(side) < 0.0 else "R"), Vector3(1.1, 14.0, 12.6), Vector3(gx, 131.0, -20.0), Palette.ANCIENT, true)
	var gantry_mesh := _cached_mesh("proxy_dam_gantry", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(48.0, 3.0, 4.0), 0.28, 0.14)
		for sx in [-1.0, 1.0]:
			CraftPropMeshes.bevel_box(st, Vector3(sx * 22.0, 2.6, 0.0), Vector3(3.2, 4.2, 5.2), 0.24, 0.18)
	)
	_view(node, "Gantry", gantry_mesh, Vector3(0.0, 139.5, -20.0), IRON)


static func _tower(node: Node3D) -> void:
	var at := Vector3(0.0, 0.0, 58.3)
	var shaft_mesh := _cached_mesh("proxy_penstock_shaft", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 7.0, 9.0, 82.0, 12, 0.45, 0.08)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -37.0, 0.0), 9.6, 8.2, 8.0, 12, 0.4, 0.1)
		for k in 4:
			var a := k * PI * 0.5
			var pos := Vector3(cos(a) * 7.8, 0.0, sin(a) * 7.8)
			var xf := Transform3D(Basis(Vector3.UP, -a), pos)
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(1.8, 76.0, 2.2), 0.2, 0.1, xf)
	)
	_view(node, "SurgeTower", shaft_mesh, at + Vector3(0.0, 41.0, 0.0), CONCRETE)
	_cylinder(node, "Bell", 7.0, 10.0, 8.0, at + Vector3(0.0, 86.0, 0.0), CONCRETE)
	var gallery_mesh := _cached_mesh("proxy_penstock_gallery", func(st: SurfaceTool) -> void:
		_bevel_ring(st, Vector3.ZERO, 9.2, 11.4, 1.4, 12, 0.18, 0.15)
		for k in 6:
			var a := TAU * float(k) / 6.0
			var pos := Vector3(cos(a) * 10.6, 1.8, sin(a) * 10.6)
			var xf := Transform3D(Basis(Vector3.UP, -a), pos)
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.9, 3.6, 0.9), 0.12, 0.2, xf)
	)
	_view(node, "Gallery", gallery_mesh, at + Vector3(0.0, 84.0, 0.0), IRON)
	_ring(node, "TowerBeaconCollar", 8.2, 1.4, 1.2, at + Vector3(0.0, 90.2, 0.0), Palette.ANCIENT, true)


static func _headframe(node: Node3D, to_world: Transform3D, ground: Callable) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_leg(node, "FrontLeg", Vector3(12.0 * sx, 0.0, 10.0 * sz), Vector3(3.0 * sx, 110.0, 3.0 * sz), to_world, ground)
	for sz in [-1.0, 1.0]:
		_leg(node, "BackLeg", Vector3(72.0, 0.0, 40.0 + 12.0 * sz), Vector3(4.0, 110.0, 4.0 * sz), to_world, ground)
	var deck_mesh := _cached_mesh("proxy_headframe_deck", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(14.0, 3.0, 14.0), 0.35, 0.12)
		_bevel_ring(st, Vector3(0.0, 2.2, 0.0), 6.2, 7.6, 1.4, 8, 0.16, 0.15)
		for sx in [-1.0, 1.0]:
			CraftPropMeshes.bevel_box(st, Vector3(sx * 5.8, 9.0, 0.0), Vector3(1.6, 16.0, 12.0), 0.2, 0.14)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 17.4, 0.0), Vector3(14.4, 2.4, 13.0), 0.28, 0.14)
	)
	_view(node, "SheaveDeck", deck_mesh, Vector3(0.0, 110.0, 0.0), IRON)
	var sheave_mesh := _cached_mesh("proxy_headframe_sheave", func(st: SurfaceTool) -> void:
		_bevel_ring(st, Vector3.ZERO, 5.6, SHEAVE_RADIUS, 1.2, 16, 0.16, 0.18)
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 1.8, 1.8, 1.6, 12, 0.16, 0.2)
		for k in 4:
			var a := k * PI * 0.25
			var xf := Transform3D(Basis(Vector3.UP, a), Vector3.ZERO)
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(11.4, 0.65, 0.85), 0.1, 0.2, xf)
	)
	for sz in [-1.0, 1.0]:
		var wheel := _view(node, "Sheave", sheave_mesh, Vector3(0.0, AXLE_Y, 4.0 * sz), IRON)
		wheel.rotation.x = PI * 0.5


static func _sinkhole(node: Node3D) -> void:
	_ring(node, "RimCoping", 125.0, 3.0, 0.6, Vector3(0.0, 0.3, 0.0), BASALT)
	var lip_mesh := _cached_mesh("proxy_sinkhole_caisson", func(st: SurfaceTool) -> void:
		_bevel_ring(st, Vector3.ZERO, 39.2, 41.0, 1.6, 24, 0.18, 0.12)
		for k in 8:
			var a := TAU * float(k) / 8.0
			var pos := Vector3(cos(a) * 40.4, 0.2, sin(a) * 40.4)
			var xf := Transform3D(Basis(Vector3.UP, -a), pos)
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(2.4, 3.2, 1.6), 0.18, 0.18, xf)
	)
	_view(node, "CaissonLip", lip_mesh, Vector3(0.0, -100.0, 0.0), IRON)
	var cell_mesh := _cached_mesh("proxy_sinkhole_nest_cell", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(5.0, 6.0, 3.0), 0.28, 0.18)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 3.2, 0.0), Vector3(5.6, 0.9, 3.6), 0.14, 0.2)
	)
	for i in 5:
		var a := lerpf(-0.9, 0.9, i / 4.0)
		var pos := Vector3(sin(a) * 9.0, -99.0 + 6.0 * cos(a * 2.0), 38.0 + 9.0 + absf(a) * 2.0)
		_view(node, "NestCell%d" % i, cell_mesh, pos, BASALT)
		_box(node, "NestSeam%d" % i, Vector3(0.55, 4.8, 3.25), pos, IRON)


static func _isle(node: Node3D, anchor_y: float) -> void:
	var taper_mesh := _cached_mesh("proxy_isle_taper", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 3.0, 90.0, 318.0, 12, 1.8, 0.03)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 96.0, 0.0), 62.0, 82.0, 44.0, 12, 1.2, 0.04)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -18.0, 0.0), 28.0, 48.0, 52.0, 12, 1.0, 0.04)
	)
	_view(node, "Taper", taper_mesh, Vector3(0.0, 41.0, 0.0), Palette.SANDSTONE)
	var deck_mesh := _cached_mesh("proxy_isle_deck", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 90.0, 88.0, 4.0, 16, 0.85, 0.04)
	)
	_view(node, "Deck", deck_mesh, Vector3(0.0, 202.0, 0.0), PINE)
	_ring(node, "MooringRim", 89.0, 2.6, 2.2, Vector3(0.0, 204.2, 0.0), IRON)
	var tether := -118.0 - (anchor_y - node.position.y)
	if tether > 0.5:
		_cylinder(node, "Tether", 0.4, 0.4, tether, Vector3(0.0, -118.0 - tether * 0.5, 0.0), IRON)


static func _spire(node: Node3D) -> void:
	var lower_mesh := _cached_mesh("proxy_spire_lower", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 15.0, 15.0, 60.0, 12, 0.65, 0.06)
		for k in 4:
			var a := k * PI * 0.5
			var pos := Vector3(cos(a) * 14.2, -4.0, sin(a) * 14.2)
			var xf := Transform3D(Basis(Vector3.UP, -a), pos)
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(3.2, 50.0, 3.6), 0.35, 0.08, xf)
	)
	_view(node, "LowerShaft", lower_mesh, Vector3(0.0, 30.0, 0.0), Palette.SANDSTONE)
	_cylinder(node, "Shoulder", 25.0, 15.0, 60.0, Vector3(0.0, 90.0, 0.0), Palette.SANDSTONE)
	var upper_mesh := _cached_mesh("proxy_spire_upper", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 25.0, 10.0, 210.0, 12, 0.85, 0.04)
		for y in [-60.0, 10.0, 72.0]:
			var r := lerpf(25.0, 10.0, (y + 105.0) / 210.0)
			_bevel_ring(st, Vector3(0.0, y, 0.0), r - 0.8, r + 1.8, 3.2, 12, 0.35, 0.08)
	)
	_view(node, "UpperShaft", upper_mesh, Vector3(0.0, 225.0, 0.0), Palette.RUST)
	_cylinder(node, "Caprock", 8.0, 10.0, 12.0, Vector3(0.0, 336.0, 0.0), CAPROCK)
	var crown_cage := _cached_mesh("proxy_spire_crown_cage", func(st: SurfaceTool) -> void:
		_bevel_ring(st, Vector3(0.0, -3.2, 0.0), 5.6, 8.6, 2.2, 8, 0.25, 0.1)
		_bevel_ring(st, Vector3(0.0, 3.6, 0.0), 4.6, 7.2, 1.8, 8, 0.22, 0.1)
		for k in 4:
			var a := k * PI * 0.5 + PI * 0.25
			var pos := Vector3(cos(a) * 6.8, 0.2, sin(a) * 6.8)
			var xf := Transform3D(Basis(Vector3.UP, -a), pos)
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(1.6, 10.5, 1.6), 0.2, 0.14, xf)
	)
	_view(node, "SpireCrownCage", crown_cage, Vector3(0.0, 345.0, 0.0), IRON)
	_cylinder(node, "SpireCrownCore", 3.6, 4.4, 7.6, Vector3(0.0, 345.0, 0.0), Palette.ANCIENT, true)


static func _leg(node: Node3D, name: String, foot: Vector3, head: Vector3, to_world: Transform3D, ground: Callable) -> void:
	if ground.is_valid():
		var world := to_world * foot
		foot.y = float(ground.call(world.x, world.z)) - to_world.origin.y
	var span := head - foot
	var leg := _box(node, name, Vector3(LEG_M, span.length(), LEG_M), (foot + head) * 0.5, LEG_STEEL)
	leg.basis = Basis(Quaternion(Vector3.UP, span.normalized()))
	leg.material_override = _clear_paint("leg", leg.material_override)
	var edges := _cached_mesh("leg_edges:%.2f" % span.length(), func(st: SurfaceTool) -> void:
		for sx in [-0.5, 0.5]:
			for sz in [-0.5, 0.5]:
				CraftPropMeshes.bevel_box(st, Vector3(sx * LEG_M, 0.0, sz * LEG_M), Vector3(LEG_EDGE_M, span.length(), LEG_EDGE_M), 0.04, 0.18)
	)
	var trim := _view(leg, name + "Edges", edges, Vector3.ZERO, LEG_EDGE)
	trim.material_override = _clear_paint("leg_edge", Palette.solid(LEG_EDGE, LEG_EDGE_GLOW))


# Opens up between the lens and the ball, as a post in any other park does.
static func _clear_paint(key: String, source: Material) -> Material:
	var cache_key := "clear:" + key
	if not _materials.has(cache_key):
		_materials[cache_key] = ClearViewProps.material(source)
	return _materials[cache_key]


static func _box(node: Node3D, name: String, size: Vector3, at: Vector3, color: Color, emissive := false) -> MeshInstance3D:
	var key := "box:%.2f:%.2f:%.2f" % [size.x, size.y, size.z]
	var mesh := _cached_mesh(key, func(st: SurfaceTool) -> void:
		var bevel := minf(0.28, minf(size.x, minf(size.y, size.z)) * 0.22)
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, size, bevel, 0.18)
	)
	return _view(node, name, mesh, at, color, emissive)


static func _cylinder(node: Node3D, name: String, top: float, bottom: float, height: float, at: Vector3, color: Color, emissive := false) -> MeshInstance3D:
	var key := "cyl:%.2f:%.2f:%.2f" % [top, bottom, height]
	var mesh := _cached_mesh(key, func(st: SurfaceTool) -> void:
		var bevel := minf(0.45, minf(height * 0.12, minf(top, bottom) * 0.18))
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, bottom, top, height, 12, bevel, 0.12)
	)
	return _view(node, name, mesh, at, color, emissive)


static func _ring(node: Node3D, name: String, radius: float, width: float, height: float, at: Vector3, color: Color, emissive := false) -> MeshInstance3D:
	var key := "ring:%.2f:%.2f:%.2f" % [radius, width, height]
	var mesh := _cached_mesh(key, func(st: SurfaceTool) -> void:
		var r_in := maxf(0.2, radius - width * 0.5)
		var r_out := radius + width * 0.5
		var bevel := minf(0.22, minf(height * 0.3, width * 0.2))
		_bevel_ring(st, Vector3.ZERO, r_in, r_out, height, 24, bevel, 0.12)
	)
	return _view(node, name, mesh, at, color, emissive)


static func _view(node: Node3D, name: String, mesh: Mesh, at: Vector3, color: Color, emissive := false) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = name
	view.mesh = mesh
	view.material_override = _material(color, emissive)
	view.position = at
	view.set_meta("crafted_landmark", true)
	node.add_child(view, true)
	return view


static func _material(color: Color, emissive := false) -> StandardMaterial3D:
	var emit := (FlashGuard.spike(1.0, 2.0) if FlashGuard.on else 2.0) if emissive else 0.0
	var key := "%s:%.2f" % [color.to_html(), emit]
	if not _materials.has(key):
		var is_metal := color.is_equal_approx(IRON) or color.is_equal_approx(Palette.RUST)
		var roughness := 0.34 if emissive else (0.58 if is_metal else 0.84)
		var metallic := 0.08 if emissive else (0.44 if is_metal else 0.12)
		_materials[key] = CraftPropMeshes.weathered_material(
			color, roughness, metallic, emit, "landmark_proxy", not emissive, 6.0
		)
	return _materials[key]
