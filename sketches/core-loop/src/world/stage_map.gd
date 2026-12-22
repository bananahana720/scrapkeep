extends RefCounted

const STATION_NAMES := preload("res://src/core/alpha_defs.gd").STATION_NAMES
const Palette := preload("res://src/core/palette.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")


var title := ""
var spawn := Vector2.ZERO
var heading := Vector3(0.0, 0.0, 1.0)
var beacon := Vector2.ZERO
var scrap_lines: Array = []
var scrap_trail := {}
var basin := {}
var sites := {}
var unique_events: Array[String] = []
var play_rect := Rect2(-150.0, -150.0, 300.0, 300.0)
var vault := Vector2.ZERO
var beacon_floor := 0.0
var kickers: Array = []
var gate_slots: Array = []
var activity_sites: Array = []
var scatter := {
	"kit": [], "relief": {}, "clear": {"spawn": 6.0, "beacon": 31.0, "vault": 11.0},
	"clusters": 110, "edge_share": 0.6, "spacing": 9.0, "apron": 8.0, "mix": {}, "per_preset": {},
}


# What the open sky of this place does to a ball; empty where there is ground everywhere.
func air() -> Dictionary:
	return {}


# Land lower than this is sky, not ground. -INF where there is no open sky.
func sky_below() -> float:
	return float(air().get("net_y", -INF))


func off_line(p: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, spawn, beacon))


func near_kicker_lip(p: Vector2) -> bool:
	for k in kickers:
		var rel: Vector2 = p - (k["at"] as Vector2)
		var dir: Vector2 = k["dir"]
		var u := rel.dot(dir)
		var v := absf(rel.dot(Vector2(-dir.y, dir.x)))
		if u > -6.0 and u < 4.0 and v < float(k["width"]) * 0.5 + 1.0:
			return true
	return false


func sample(_x: float, _z: float) -> Array:
	return [0.0, Palette.SAND]


func material_at(_x: float, _z: float) -> String:
	return "sand"


func build_props(_parent: Node3D, _ground: Callable) -> void:
	pass


func overlay_height(_id: String, _x: float, _z: float, _ground: float) -> float:
	return -INF


static func box(parent: Node3D, size: Vector3, origin: Vector3, mat: Material, turn := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = origin
	body.rotation.y = turn
	var mesh := MeshInstance3D.new()
	var shape_mesh := BoxMesh.new()
	shape_mesh.size = size
	mesh.mesh = shape_mesh
	mesh.material_override = mat
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	body.add_child(mesh)
	parent.add_child(body)
	return body


static func cylinder(parent: Node3D, radius: float, height_m: float, origin: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = origin
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height_m
	mesh.mesh = cyl
	mesh.material_override = mat
	var shape := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = radius
	cyl_shape.height = height_m
	shape.shape = cyl_shape
	body.add_child(shape)
	body.add_child(mesh)
	parent.add_child(body)
	return body


static func grapple_post(parent: Node3D, foot: Vector3, height_m: float) -> void:
	var body := StaticBody3D.new()
	body.position = foot + Vector3.UP * height_m * 0.5
	var shape := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = 0.9
	cyl_shape.height = height_m
	shape.shape = cyl_shape
	body.add_child(shape)
	var mast := MeshInstance3D.new()
	mast.name = "GrappleMastMesh"
	mast.mesh = crafted_grapple_mast_mesh(0.9, height_m)
	mast.material_override = CraftPropMeshes.weathered_material(Palette.COPPER, 0.58, 0.42, 0.0, "grapple_mast")
	mast.set_meta("crafted_landmark", true)
	body.add_child(mast)
	parent.add_child(body)
	var cap_pos := foot + Vector3.UP * (height_m + 0.6)
	var frame := MeshInstance3D.new()
	frame.name = "GrappleCapFrame"
	frame.mesh = crafted_beacon_cage_mesh(1.42)
	frame.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL.lerp(Palette.COPPER, 0.28), 0.55, 0.52, 0.0, "grapple_cap_frame")
	frame.position = cap_pos
	frame.set_meta("crafted_landmark", true)
	parent.add_child(frame, true)
	var cap := MeshInstance3D.new()
	cap.name = "GrappleCapLens"
	cap.mesh = crafted_beacon_core_mesh(1.12)
	cap.material_override = CraftPropMeshes.weathered_material(Palette.AMBER, 0.35, 0.08, 1.2, "grapple_cap", false)
	cap.position = cap_pos
	cap.set_meta("crafted_landmark", true)
	parent.add_child(cap, true)


static func pylon_wall(parent: Node3D, foot: Vector3, length: float, height_m: float, turn: float) -> void:
	box(parent, Vector3(length, height_m, 1.6), foot + Vector3.UP * (height_m * 0.5 - 0.5),
		dressed_surface(Palette.VERDIGRIS, 0, Vector3(length, height_m, 1.6)), turn)


const SURFACE_SHADER_PATH := "res://assets/materials/gpw_workshop.gdshader"
static var surface_shader_path := SURFACE_SHADER_PATH
static var _surface_materials := {}
static var _surface_warnings := {}
static var _crafted_meshes := {}


static func reset_for_tests() -> void:
	surface_shader_path = SURFACE_SHADER_PATH
	_surface_materials.clear()
	_surface_warnings.clear()
	_crafted_meshes.clear()


static func _cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _crafted_meshes.has(key):
		return _crafted_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	var mesh: ArrayMesh = st.commit()
	_crafted_meshes[key] = mesh
	return mesh


static func crafted_box_mesh(size: Vector3, bevel := 0.08) -> ArrayMesh:
	var key := "box:%.2f:%.2f:%.2f:%.3f" % [size.x, size.y, size.z, bevel]
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, size, bevel, 0.35)
	)


static func bevel_ring(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, height: float, segs := 16, bevel := 0.02, uv_scale := 0.5) -> void:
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


static func bolt_ring(st: SurfaceTool, center: Vector3, ring_r: float, count: int, bolt_r: float, bolt_h: float) -> void:
	for i in count:
		var a := TAU * float(i) / float(count)
		var pos := center + Vector3(cos(a) * ring_r, 0.0, sin(a) * ring_r)
		CraftPropMeshes.bevel_cyl(st, pos, bolt_r, bolt_r * 0.88, bolt_h, 6, bolt_r * 0.2, 1.0)


static func crafted_grapple_mast_mesh(radius: float, height_m: float) -> ArrayMesh:
	var key := "grapple_mast:%.2f:%.2f" % [radius, height_m]
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		var hh := height_m * 0.5
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, radius * 0.94, radius * 0.86, height_m, 8, 0.05, 0.35)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -hh + 0.55, 0.0), radius * 1.38, radius * 1.18, 1.1, 8, 0.08, 0.35)
		bolt_ring(st, Vector3(0.0, -hh + 1.14, 0.0), radius * 1.16, 6, 0.11, 0.12)
		var ring_count := maxi(1, int(height_m / 6.5))
		for k in ring_count:
			var y := lerpf(-hh + 2.8, hh - 2.4, float(k + 1) / float(ring_count + 1))
			bevel_ring(st, Vector3(0.0, y, 0.0), radius * 0.86, radius * 1.14, 0.42, 8, 0.05, 0.45)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, hh - 0.45, 0.0), radius * 0.96, radius * 1.32, 0.9, 8, 0.07, 0.4)
	)


static func crafted_pillar_mesh(radius: float, height_m: float, segs := 12) -> ArrayMesh:
	var key := "pillar:%.2f:%.2f:%d" % [radius, height_m, segs]
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		var hh := height_m * 0.5
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, radius, radius * 0.96, height_m, segs, minf(0.35, radius * 0.08), 0.18)
		var plinth_h := minf(6.5, height_m * 0.12)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -hh + plinth_h * 0.5, 0.0), radius * 1.12, radius * 1.04, plinth_h, segs, 0.22, 0.18)
		var cap_h := minf(4.2, height_m * 0.09)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, hh - cap_h * 0.5, 0.0), radius * 0.98, radius * 1.10, cap_h, segs, 0.22, 0.18)
		for k in 4:
			var a := k * PI * 0.5
			var rib_pos := Vector3(cos(a) * (radius * 0.96), 0.0, sin(a) * (radius * 0.96))
			var rib_xf := Transform3D(Basis(Vector3.UP, -a), rib_pos)
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(radius * 0.18, height_m * 0.9, radius * 0.24), 0.08, 0.22, rib_xf)
	)


static func crafted_conduit_mesh(radius: float, height_m: float) -> ArrayMesh:
	var key := "conduit:%.2f:%.2f" % [radius, height_m]
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		var hh := height_m * 0.5
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, radius, radius, height_m, 8, minf(0.08, radius * 0.2), 0.35)
		var clamps := maxi(2, int(height_m / 11.0))
		for i in clamps:
			var y := lerpf(-hh + 2.5, hh - 2.5, float(i) / float(maxi(1, clamps - 1)))
			bevel_ring(st, Vector3(0.0, y, 0.0), radius * 0.92, radius * 1.38, 0.65, 8, 0.08, 0.45)
	)


static func crafted_band_mesh(radius: float, band_width := 0.72, band_height := 0.92) -> ArrayMesh:
	var key := "band:%.2f:%.2f:%.2f" % [radius, band_width, band_height]
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		var r_in := maxf(0.4, radius - band_width)
		bevel_ring(st, Vector3.ZERO, r_in, radius, band_height, 12, 0.12, 0.28)
		bolt_ring(st, Vector3(0.0, band_height * 0.52, 0.0), (r_in + radius) * 0.5, 8, minf(0.24, band_width * 0.32), 0.24)
		for k in 4:
			var a := k * PI * 0.5 + PI * 0.25
			var pos := Vector3(cos(a) * radius, 0.0, sin(a) * radius)
			var xf := Transform3D(Basis(Vector3.UP, -a), pos)
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.55, band_height * 1.35, 0.7), 0.08, 0.35, xf)
	)


static func crafted_beacon_cage_mesh(radius: float) -> ArrayMesh:
	var key := "beacon_cage:%.2f" % radius
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		var r := radius
		bevel_ring(st, Vector3(0.0, -r * 0.78, 0.0), r * 0.62, r * 1.06, r * 0.32, 8, r * 0.05, 0.35)
		bevel_ring(st, Vector3.ZERO, r * 0.88, r * 1.08, r * 0.20, 8, r * 0.04, 0.35)
		bevel_ring(st, Vector3(0.0, r * 0.76, 0.0), r * 0.56, r * 0.98, r * 0.28, 8, r * 0.05, 0.35)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, r * 1.12, 0.0), r * 0.74, r * 0.14, r * 0.56, 8, r * 0.04, 0.35)
		for k in 4:
			var a := k * PI * 0.5 + PI * 0.25
			var pos := Vector3(cos(a) * (r * 0.96), 0.0, sin(a) * (r * 0.96))
			var xf := Transform3D(Basis(Vector3.UP, -a), pos)
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(r * 0.22, r * 1.68, r * 0.24), r * 0.04, 0.4, xf)
	)


static func crafted_beacon_core_mesh(radius: float) -> ArrayMesh:
	var key := "beacon_core:%.2f" % radius
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		var r := radius
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, r * 0.78, r * 0.78, r * 1.16, 8, r * 0.12, 0.35)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, r * 0.66, 0.0), r * 0.70, r * 0.30, r * 0.38, 8, r * 0.06, 0.35)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -r * 0.66, 0.0), r * 0.34, r * 0.70, r * 0.38, 8, r * 0.06, 0.35)
	)


static func crafted_seam_channel_mesh(height_m: float, width := 0.95, depth := 0.74) -> ArrayMesh:
	var key := "seam_ch:%.2f:%.2f:%.2f" % [height_m, width, depth]
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		var hh := height_m * 0.5
		CraftPropMeshes.bevel_box(st, Vector3(-depth * 0.16, 0.0, 0.0), Vector3(depth * 0.68, height_m, width), 0.07, 0.3)
		for sz in [-1.0, 1.0]:
			CraftPropMeshes.bevel_box(st, Vector3(depth * 0.24, 0.0, sz * (width * 0.38)), Vector3(depth * 0.42, height_m * 0.98, width * 0.24), 0.05, 0.35)
		var ties := maxi(3, int(height_m / 11.0))
		for i in ties:
			var y := lerpf(-hh + 2.0, hh - 2.0, float(i) / float(maxi(1, ties - 1)))
			CraftPropMeshes.bevel_box(st, Vector3(depth * 0.34, y, 0.0), Vector3(depth * 0.46, 0.75, width * 1.16), 0.06, 0.4)
	)


static func crafted_seam_glow_mesh(height_m: float, width := 0.34, depth := 0.28) -> ArrayMesh:
	var key := "seam_glow:%.2f:%.2f:%.2f" % [height_m, width, depth]
	return _cached_mesh(key, func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(depth, height_m, width), 0.05, 0.35)
	)


static func dressed_surface(color: Color, kind := 1, size := Vector3.ZERO,
		fallback_color := Palette.CHARCOAL, original: Material = null) -> Material:
	var key := surface_shader_path + ":" + color.to_html() + ":" + str(kind) + ":" + str(size) + ":" + fallback_color.to_html() + ":" + (str(original.get_instance_id()) if original != null else "auto")
	if _surface_materials.has(key):
		return _surface_materials[key]
	var shader: Shader
	if ResourceLoader.exists(surface_shader_path, "Shader"):
		shader = load(surface_shader_path) as Shader
	if shader == null or shader.code.is_empty():
		if not _surface_warnings.has(surface_shader_path):
			_surface_warnings[surface_shader_path] = true
			push_warning("gpw: missing workshop shader " + surface_shader_path + "; using original surface fallback")
		var fallback: Material = original
		if fallback == null:
			fallback = Palette.solid(color) if kind == 1 else Palette.striped(color, fallback_color)
		_surface_materials[key] = fallback
		return fallback
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.resource_name = "gpw_" + str(kind)
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("surface_kind", kind)
	mat.set_shader_parameter("half_extents", size * 0.5)
	mat.set_shader_parameter("chip_width", 0.065)
	_surface_materials[key] = mat
	return mat
