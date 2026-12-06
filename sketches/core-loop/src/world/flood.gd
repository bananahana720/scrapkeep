extends Node3D

const Palette := preload("res://src/core/palette.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const SIREN_MAST := preload("res://assets/models/world_one/poi_siren_mast.glb")
const FloodCycle := preload("res://src/world/flood_cycle.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const SluiceValves := preload("res://src/world/sluice_valves.gd")


const DRAG := 2.6
const CURRENT := 6.0
const LIFT := 12.0
const WET_DEPTH := 2.5

var cycle: FloodCycle
var basin := {}
var sluice_valves: SluiceValves

var _floor_y := 0.0
var _plane: MeshInstance3D
var _quad: PlaneMesh
var _mast: Node3D
var _lamp: OmniLight3D
var _lamp_mesh: MeshInstance3D
var _lamp_material: StandardMaterial3D
var _klaxon_housing: MeshInstance3D
var _klaxon_beam: MeshInstance3D
var _beam_material: ShaderMaterial


static func reset_for_tests() -> void:
	CraftPropMeshes.reset_for_tests()


func setup() -> void:
	visible = false
	_plane = MeshInstance3D.new()
	_quad = PlaneMesh.new()
	_plane.name = "WaterSurface"
	_plane.mesh = _quad
	_plane.material_override = Palette.water(Palette.water_tone())
	add_child(_plane)

	_mast = Node3D.new()
	_mast.name = "KlaxonMast"
	_mast.scale = Vector3.ONE * (16.0 / 6.0)
	add_child(_mast)
	if ModelKit.whole(SIREN_MAST.resource_path, _mast) == null:
		var fallback := MeshInstance3D.new()
		fallback.name = "KlaxonTrussFallback"
		fallback.mesh = CraftPropMeshes.crane_mast(6.0)
		fallback.material_override = CraftPropMeshes.weathered_material(Palette.RUST, 0.74, 0.38, 0.0, "klaxon_mast_fallback")
		_mast.add_child(fallback)

	_lamp_material = Palette.solid(Palette.AMBER, 1.0)
	_lamp_mesh = MeshInstance3D.new()
	_lamp_mesh.name = "KlaxonBulb"
	_lamp_mesh.mesh = _klaxon_lens_mesh()
	_lamp_mesh.material_override = _lamp_material
	add_child(_lamp_mesh)

	_klaxon_housing = MeshInstance3D.new()
	_klaxon_housing.name = "KlaxonHousing"
	_klaxon_housing.mesh = _klaxon_housing_mesh()
	_klaxon_housing.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.14), 0.64, 0.52, 0.0, "klaxon_housing")
	_lamp_mesh.add_child(_klaxon_housing)

	_klaxon_beam = MeshInstance3D.new()
	_klaxon_beam.name = "KlaxonBeam"
	_klaxon_beam.mesh = _klaxon_beam_mesh()
	_beam_material = _make_beam_material()
	_klaxon_beam.material_override = _beam_material
	_klaxon_beam.visible = false
	_lamp_mesh.add_child(_klaxon_beam)

	_lamp = OmniLight3D.new()
	_lamp.light_color = Palette.AMBER
	_lamp.omni_range = 70.0
	_lamp.light_energy = 0.0
	add_child(_lamp)

	sluice_valves = SluiceValves.new()
	add_child(sluice_valves)


func configure(basin_record: Dictionary, floor_y: float, mast: Vector3) -> void:
	basin = basin_record
	_floor_y = floor_y
	if sluice_valves != null:
		var host_ctx = _resolve_ctx()
		var stage_live: bool = host_ctx != null and host_ctx.get("world") != null and host_ctx.world.get("events") != null
		if stage_live:
			sluice_valves.sync_stage(host_ctx)
		else:
			sluice_valves.clear_valves()
	visible = not basin.is_empty() and cycle != null
	if not visible:
		return
	_quad.size = basin["plane_size"]
	var centre: Vector2 = basin["plane_centre"]
	_plane.position = Vector3(centre.x, _floor_y, centre.y)
	_mast.position = mast
	_lamp_mesh.position = mast + Vector3.UP * 17.0
	_lamp.position = _lamp_mesh.position


func surface_y() -> float:
	if basin.is_empty() or cycle == null:
		return -INF
	return _floor_y + cycle.depth(basin["depth"])


func render() -> void:
	if not visible:
		return
	_plane.position.y = surface_y()
	var pulse := 0.0
	var active_klaxon := cycle.klaxon()
	if active_klaxon:
		pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.009)
	_lamp.light_energy = FlashGuard.spike(0.0, pulse * 9.0)
	_lamp_material.emission_energy_multiplier = FlashGuard.spike(0.4, 0.4 + pulse * 5.0)
	if _klaxon_beam != null:
		_klaxon_beam.visible = active_klaxon
		if active_klaxon:
			if not MotionPrefs.reduced_motion:
				_klaxon_beam.rotation.y = Time.get_ticks_msec() * 0.0022
			if _beam_material != null:
				_beam_material.set_shader_parameter("intensity", FlashGuard.spike(0.18, 0.18 + pulse * 0.44))


func in_basin(point: Vector3) -> bool:
	if basin.is_empty() or cycle == null:
		return false
	return Vector2(point.x, point.z).distance_to(basin["centre"]) < basin["radius"]


func submersion(point: Vector3) -> float:
	if not in_basin(point):
		return 0.0
	return clampf((surface_y() - point.y) / WET_DEPTH, 0.0, 1.0)


func external_accel(point: Vector3, velocity: Vector3) -> Vector3:
	var wet := submersion(point)
	if wet <= 0.0:
		return Vector3.ZERO
	var centre: Vector2 = basin["centre"]
	var to_centre := Vector3(centre.x - point.x, 0.0, centre.y - point.z)
	var current := to_centre.normalized() if to_centre.length() > 1.0 else Vector3.ZERO
	return -velocity * DRAG * wet + current * CURRENT * wet + Vector3.UP * LIFT * wet


func _resolve_ctx():
	var p := get_parent()
	while p != null:
		if "ctx" in p and p.get("ctx") != null:
			return p.get("ctx")
		p = p.get_parent()
	return null


static func _cached_mesh(_key: String, builder: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	return st.commit()


static func _klaxon_lens_mesh() -> ArrayMesh:
	return _cached_mesh("klaxon_lens", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -0.62, 0.0), 1.05, 1.24, 0.56, 8, 0.08, 0.5)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.0, 0.0), 1.26, 1.26, 0.72, 8, 0.1, 0.5)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.62, 0.0), 1.24, 0.96, 0.54, 8, 0.08, 0.5)
	)


static func _klaxon_housing_mesh() -> ArrayMesh:
	return _cached_mesh("klaxon_housing", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -1.18, 0.0), 1.62, 1.48, 0.54, 10, 0.06, 0.45)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 1.22, 0.0), 1.72, 1.12, 0.62, 10, 0.08, 0.45)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 1.72, 0.0), 0.34, 0.16, 0.48, 8, 0.03, 0.5)
		for k in 6:
			var a := TAU * float(k) / 6.0
			var xf := Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 1.46, 0.02, sin(a) * 1.46))
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.16, 2.25, 0.18), 0.025, 0.5, xf)
		for sx in [-1.0, 1.0]:
			var horn_xf := Transform3D(Basis(Vector3.FORWARD, sx * PI * 0.5), Vector3(sx * 1.95, -1.05, 0.0))
			CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.28, 0.76, 1.15, 8, 0.04, 0.5, horn_xf)
	)


static func _klaxon_beam_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var length := 19.0
	var r0 := 0.88
	var r1 := 4.2
	for side in [-1.0, 1.0]:
		for s in segs:
			var a0 := TAU * float(s) / float(segs)
			var a1 := TAU * float(s + 1) / float(segs)
			var p0 := Vector3(side * 1.1, cos(a0) * r0, sin(a0) * r0)
			var p1 := Vector3(side * 1.1, cos(a1) * r0, sin(a1) * r0)
			var p2 := Vector3(side * length, cos(a1) * r1 - 1.6, sin(a1) * r1)
			var p3 := Vector3(side * length, cos(a0) * r1 - 1.6, sin(a0) * r1)
			st.set_uv(Vector2(0.0, float(s) / float(segs)))
			st.add_vertex(p0)
			st.set_uv(Vector2(0.0, float(s + 1) / float(segs)))
			st.add_vertex(p1)
			st.set_uv(Vector2(1.0, float(s + 1) / float(segs)))
			st.add_vertex(p2)
			st.set_uv(Vector2(0.0, float(s) / float(segs)))
			st.add_vertex(p0)
			st.set_uv(Vector2(1.0, float(s + 1) / float(segs)))
			st.add_vertex(p2)
			st.set_uv(Vector2(1.0, float(s) / float(segs)))
			st.add_vertex(p3)
	st.generate_normals()
	return st.commit()


static func _make_beam_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec3 beam_color : source_color = vec3(0.95, 0.68, 0.28);
uniform float intensity = 0.45;

void fragment() {
	float along = smoothstep(0.0, 0.14, UV.x) * (1.0 - smoothstep(0.28, 1.0, UV.x));
	float fresnel = pow(max(0.0, abs(dot(normalize(NORMAL), normalize(VIEW)))), 1.8);
	ALBEDO = beam_color;
	ALPHA = clamp(along * fresnel * intensity, 0.0, 0.42);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("beam_color", Palette.AMBER.lerp(Palette.SODIUM, 0.35))
	mat.set_shader_parameter("intensity", 0.0)
	return mat
