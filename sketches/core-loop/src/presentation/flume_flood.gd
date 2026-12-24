extends Node3D

const Pressure := preload("res://src/combat/flume_pressure.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EROSION := preload("res://assets/park/spillway_erosion.png")
const DRYING := 5.0
# The whole floor turns dark and wet this fast once the water is on its way.
const SOAKING := 0.35

var _pool := MeshInstance3D.new()
var _front := Node3D.new()
var _water := ShaderMaterial.new()
var _sheets: Array[ShaderMaterial] = []


func _init() -> void:
	name = "Flood"
	add_child(_front)
	var deck := PlaneMesh.new()
	deck.size = Vector2.ONE * Pressure.SHORE * 2.0
	deck.subdivide_width = 159
	deck.subdivide_depth = 159
	_water.shader = preload("res://src/presentation/flume_pool.gdshader")
	_water.set_shader_parameter("erosion", EROSION)
	_water.set_shader_parameter("radius", Pressure.SHORE)
	_water.render_priority = -2
	_pool.name = "Basin"
	_pool.mesh = deck
	_pool.material_override = _water
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)
	var ribbon := PlaneMesh.new()
	ribbon.size = Vector2(32.0, 6.0)
	ribbon.subdivide_width = 159
	ribbon.subdivide_depth = 29
	for steam in [false, true]:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://src/presentation/flume_bore.gdshader")
		mat.set_shader_parameter("erosion", EROSION)
		mat.set_shader_parameter("top", Pressure.WATER_TOP)
		mat.set_shader_parameter("vapour", steam)
		mat.render_priority = 0 if steam else -1
		_sheets.append(mat)
		var sheet := MeshInstance3D.new()
		sheet.name = "Steam" if steam else "Bore"
		sheet.mesh = ribbon
		sheet.material_override = mat
		sheet.custom_aabb = AABB(Vector3(-16, 0, -7), Vector3(32, 4, 8))
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_front.add_child(sheet)


func pose(pressure: Pressure, elapsed: float) -> void:
	visible = pressure.surge != null
	if not visible:
		return
	var surge = pressure.surge
	var clock := 0.0 if MotionPrefs.reduced_motion else elapsed
	var drain: float = surge.elapsed - Pressure.RISE - Pressure.FLOOD
	var fill := pressure.flood_level()
	var wet := clampf(1.0 - drain / DRYING, 0.0, 1.0) if drain >= 0.0 else clampf(surge.elapsed / SOAKING, 0.0, 1.0)
	var advancing: bool = surge.elapsed < Pressure.RISE
	_pool.visible = wet > 0.0 or fill > 0.0
	_pool.position.y = Pressure.WATER_TOP if advancing else maxf(0.045, Pressure.WATER_TOP * fill)
	_water.set_shader_parameter("advancing", advancing)
	_water.set_shader_parameter("top", Pressure.WATER_TOP)
	_water.set_shader_parameter("clock", clock)
	_water.set_shader_parameter("fill", fill)
	_water.set_shader_parameter("wet", wet)
	_front.visible = surge.front >= 0.0 and surge.front <= surge.route.total
	if _front.visible:
		var point: Vector2 = surge.front_point()
		var heading: Vector2 = surge.front_tangent()
		_front.global_position = Vector3(point.x, global_position.y, point.y)
		_front.rotation.y = atan2(heading.x, heading.y)
		var fade := smoothstep(0.0, 4.0, minf(surge.front, surge.route.total - surge.front))
		for mat in _sheets:
			mat.set_shader_parameter("clock", clock)
			mat.set_shader_parameter("strength", fade)
