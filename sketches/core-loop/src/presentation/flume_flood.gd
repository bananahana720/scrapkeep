extends Node3D

const Pressure := preload("res://src/combat/flume_pressure.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const EROSION := preload("res://assets/park/spillway_erosion.png")
const DRYING := 5.0
# The whole floor turns dark and wet this fast once the water is on its way.
const SOAKING := 0.35
# The high-water line: a flat steel band on the bank where the water stops.
const LINE_STEPS := 240
const LINE_WIDE := 0.35
const LINE_PROUD := 0.05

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
	_water.set_shader_parameter("danger_color", Palette.HAZARD)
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


# Built once: it is there before the first flood and between floods. `ground` gives the height of the floor at x, z.
func draw_line(ground: Callable, steel: Material) -> void:
	var at := PackedFloat32Array()
	for i in LINE_STEPS:
		at.append(_edge_of_water(TAU * i / LINE_STEPS, ground))
	_water.set_shader_parameter("brink", Array(at).min())
	_water.set_shader_parameter("sill", Pressure.SILL)
	for i in LINE_STEPS:
		var out := cos(TAU * i / LINE_STEPS)
		if out > 0.0:
			at[i] = minf(at[i], Pressure.SILL / out)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in LINE_STEPS:
		var next := (i + 1) % LINE_STEPS
		var corners: Array[Vector3] = []
		for spot: Array in [[i, 0.0], [i, LINE_WIDE], [next, LINE_WIDE], [next, 0.0]]:
			var flat := Vector2.from_angle(TAU * spot[0] / LINE_STEPS) * (at[spot[0]] + float(spot[1]))
			var up: float = ground.call(global_position.x + flat.x, global_position.z + flat.y) - global_position.y
			corners.append(Vector3(flat.x, up + LINE_PROUD, flat.y))
		for k in [0, 1, 2, 0, 2, 3]:
			tool.set_uv(Vector2(corners[k].x, corners[k].z))
			tool.add_vertex(corners[k])
	tool.generate_normals()
	tool.generate_tangents()
	var line := MeshInstance3D.new()
	line.name = "HighWaterLine"
	line.mesh = tool.commit()
	line.material_override = steel
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)


# How far from the pump the full flood reaches this way: up the bank to its own height, or to its end where the floor is level.
func _edge_of_water(angle: float, ground: Callable) -> float:
	var out := Vector2.from_angle(angle)
	var r := Pressure.WALL
	while r < Pressure.SHORE:
		if ground.call(global_position.x + out.x * r, global_position.z + out.y * r) - global_position.y >= Pressure.WATER_TOP:
			break
		r += 0.1
	return r


# No water. The line stays.
func dry() -> void:
	_pool.hide()
	_front.hide()


func pose(pressure: Pressure, elapsed: float) -> void:
	if pressure.surge == null:
		dry()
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
	_water.set_shader_parameter("danger", 1.0 if advancing or pressure.flooded() else 0.0)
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
