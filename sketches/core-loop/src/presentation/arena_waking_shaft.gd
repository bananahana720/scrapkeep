extends MeshInstance3D

const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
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
	_plates.name = "FallingPlates"
	_plates.mesh = PropMeshes.cached_mesh("waking_falling_plates", _fragments)
	_plates.custom_aabb = AABB(Vector3(-36, -16, -36), Vector3(72, 22, 72))
	_plates.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fracture.shader = preload("res://src/presentation/arena_waking_break.gdshader")
	_fracture.set_shader_parameter("grain", grain)
	_plates.material_override = _fracture
	_plates.hide()
	add_child(_plates)


func step(clock: float, stroke: float, drop_age: float, dropped_y: float) -> void:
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
		var foot := normal * 51.0 + tangent * (seed * 10.0 - 2.0) + Vector3.DOWN * 6.0
		for uv in QUAD:
			var side: float = 2.0 * uv.x - 1.0
			st.set_uv(uv)
			st.set_uv2(Vector2(seed, 0.0))
			st.add_vertex(vent.lerp(foot, uv.y) + tangent * side * lerpf(5.0, 11.0, uv.y))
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
