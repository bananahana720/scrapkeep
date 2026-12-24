extends MeshInstance3D

const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const CueWarm := preload("res://src/combat/boss_cue_warm.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const BAYS := 16
const DUST := 420
const QUAD := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]

var _light := ShaderMaterial.new()
var _plates := MeshInstance3D.new()
var _fracture := ShaderMaterial.new()


func _init(grain: Texture2D) -> void:
	name = "ShaftVents"
	mesh = PropMeshes.cached_mesh("waking_shaft_vents", _vents)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_light.shader = preload("res://src/presentation/arena_waking_shaft.gdshader")
	_light.set_shader_parameter("grain", grain)
	material_override = _light
	var blocks := MeshInstance3D.new()
	blocks.name = "Hoists"
	blocks.mesh = PropMeshes.cached_mesh("waking_hoists", _hoists)
	blocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var iron := StandardMaterial3D.new()
	iron.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	iron.vertex_color_use_as_albedo = true
	iron.vertex_color_is_srgb = true
	Palette.fade_scenery(iron)
	blocks.material_override = iron
	add_child(blocks)
	_plates.name = "FallingPlates"
	_plates.mesh = PropMeshes.cached_mesh("waking_falling_plates", _fragments)
	_plates.custom_aabb = AABB(Vector3(-36, -16, -36), Vector3(72, 22, 72))
	_plates.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fracture.shader = preload("res://src/presentation/arena_waking_break.gdshader")
	_fracture.set_shader_parameter("grain", grain)
	_plates.material_override = _fracture
	_plates.hide()
	add_child(_plates)


func _ready() -> void:
	var sample := MeshInstance3D.new()
	sample.mesh = _plates.mesh
	sample.material_override = _fracture
	CueWarm.submit(self, sample)


func step(clock: float, stroke: float, drop_age: float, dropped_y: float, phase := 1) -> void:
	_light.set_shader_parameter("pit", 1.0 if phase == 4 else 0.0)
	_light.set_shader_parameter("drift", clock)
	_light.set_shader_parameter("pressure", FlashGuard.info(stroke))
	_plates.visible = drop_age < 1.15 and not MotionPrefs.reduced_motion
	if _plates.visible:
		_plates.position.y = dropped_y
		_fracture.set_shader_parameter("age", drop_age)
		_fracture.set_shader_parameter("heat", FlashGuard.info(1.0))


static func _fragments() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 72:
		var size := fposmod(float(i) * 0.414214, 1.0)
		var angle := TAU * fposmod(float(i) * 0.618034, 1.0)
		var radial := Basis(Vector3.UP, angle)
		var pivot := radial.z * (5.0 + 4.0 * float(i % 7))
		st.set_uv2(Vector2(pivot.x, pivot.z))
		st.set_color(Color(size, 0.0, 0.0))
		var plate := Vector3(0.25 + size * 1.05, 0.12 + size * 0.18, 0.28 + size * 0.52)
		PropMeshes.bevel_box(st, Vector3.ZERO, plate, 0.05, 0.43, Transform3D(radial, pivot))
	st.index()
	return st.commit()


static func _hoists() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in BAYS:
		var frame := Transform3D(Basis(Vector3.UP, TAU * i / BAYS), Vector3.ZERO)
		st.set_color(Color("36464d"))
		PropMeshes.bevel_box(st, Vector3(0, 50, 35), Vector3(1.4, 1.6, 38), 0.12, 0.5, frame)
		st.set_color(Color("996135"))
		PropMeshes.bevel_box(st, Vector3(0, 50, 16.5), Vector3(6.65, 2.2, 1.2), 0.12, 0.5, frame)
	# Twin cables and a hanging brake wheel, a shade darker than the rock behind them.
	for i in BAYS:
		if i % 3 == 0:
			continue
		var radial := Basis(Vector3.UP, (i + 0.5) * TAU / BAYS)
		var seed := fposmod(i * 0.618034, 1.0)
		var y := 10.5 + 12.0 * fposmod(i * 0.414214, 1.0)
		var block := Transform3D(radial, radial * Vector3(seed * 7.0 - 2.0, y, 51.7))
		var length := 38.0 - y
		var radius := 0.85 + 0.54 * seed
		var wheel := block * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		st.set_color(Color("35434a"))
		for sign_ in [-1.0, 1.0]:
			var line := Vector3(sign_ * radius, length * 0.5, 0)
			PropMeshes.bevel_box(st, line, Vector3(0.16, length, 0.16), 0.0, 1.0, block)
		PropMeshes.bevel_cyl(st, Vector3.ZERO, radius, radius, 0.9, 12, 0.08, 1.0, wheel)
		PropMeshes.bevel_box(st, Vector3(0, -1.25, 0), Vector3(1.24, 2.3, 0.7), 0.07, 1.0, block)
		st.set_color(Color("4e5b5c"))
		PropMeshes.bevel_cyl(st, Vector3.DOWN * 0.48, radius * 0.67, radius * 0.67, 0.28, 12, 0.04, 1.0, wheel)
		PropMeshes.bevel_box(st, Vector3(0, 0.67, 0), Vector3(2.6 * radius, 0.28, 0.64), 0.04, 1.0, block)
		st.set_color(Color("a77141"))
		PropMeshes.bevel_cyl(st, Vector3.DOWN * 0.62, 0.29, 0.29, 0.28, 8, 0.02, 1.0, wheel)
		PropMeshes.bevel_box(st, Vector3(0, -1.98, 0), Vector3(1.35, 0.18, 0.76), 0.02, 1.0, block)
	st.index()
	return st.commit()


static func _vents() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Raking light between the cut faces, behind the bank and clear of the chase camera.
	for i in BAYS:
		var angle := (i + 0.5) * TAU / BAYS
		var normal := Vector3.BACK.rotated(Vector3.UP, angle)
		var tangent := Vector3.RIGHT.rotated(Vector3.UP, angle)
		var seed := fposmod(i * 0.618034, 1.0)
		var vent := normal * 55.0 + Vector3.UP * (27.0 + seed * 8.0)
		var foot := normal * 53.0 + tangent * (seed * 10.0 - 2.0) + Vector3.DOWN * 6.0
		var width := 0.65 + 0.52 * fposmod(i * 0.414214, 1.0)
		for uv in QUAD:
			var side: float = 2.0 * uv.x - 1.0
			st.set_uv(uv)
			st.set_uv2(Vector2(seed, 0.0))
			st.add_vertex(vent.lerp(foot, uv.y) + tangent * side * width * lerpf(5.0, 11.0, uv.y))
	# Broad shafts fall from an open oculus, inside the hoist ring.
	for i in 8:
		var radial := Basis(Vector3.UP, TAU * i / 8.0)
		for uv in QUAD:
			st.set_uv(uv)
			st.set_uv2(Vector2(i / 8.0, -1.0))
			st.add_vertex(radial * Vector3((uv.x - 0.5) * 8.0, 50.0 - uv.y * 44.0, 16.5 + 12.0 * uv.y))
	# The flecks share this draw. Their motion uses the fight clock, including freezes.
	for i in DUST:
		var seed := fposmod(i * 0.618034, 1.0)
		var radius := 8.0 + 40.0 * fposmod(i * 0.414214, 1.0)
		var at := Vector3.BACK.rotated(Vector3.UP, TAU * fposmod(i * 0.754878, 1.0)) * radius
		for uv in QUAD:
			st.set_uv(uv)
			st.set_uv2(Vector2(seed, 1.0))
			st.add_vertex(at)
	return st.commit()
