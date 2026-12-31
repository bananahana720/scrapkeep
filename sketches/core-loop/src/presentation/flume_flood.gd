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
# The red line inside it, lit from the first drop until the water stops burning: how wide, with teeth toward the water, which
# is where it burns.
const SHORE_WIDE := 0.8
const SHORE_TOOTH := 0.9
const SHORE_PROUD := 0.1
const TOOTH_STEPS := 3
# The water begins to boil this long before it burns, boils all over as it does, and is quiet again this soon after.
const HEATS := 0.8
const HEATED := 0.3
const COOLS := 0.2

var _pool := MeshInstance3D.new()
var _front := Node3D.new()
var _shore := MeshInstance3D.new()
var _shore_paint := ShaderMaterial.new()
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
	# danger: the boiling water burns the ball
	_water.set_shader_parameter("danger_color", Palette.HAZARD)
	_water.render_priority = -2
	_pool.name = "Basin"
	_pool.mesh = deck
	_pool.material_override = _water
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)
	_shore_paint.shader = preload("res://src/presentation/flume_shore.gdshader")
	# danger: the line up to which the boiling water burns the ball
	_shore_paint.set_shader_parameter("danger_color", Palette.HAZARD)
	_shore_paint.set_shader_parameter("top", Pressure.WATER_TOP)
	_shore.name = "Shore"
	_shore.material_override = _shore_paint
	_shore.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shore.hide()
	add_child(_shore)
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
		# danger: the wave that throws the ball
		mat.set_shader_parameter("danger_color", Palette.HAZARD)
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
		var _full := at.append(_edge_of_water(TAU * i / LINE_STEPS, ground))
	_water.set_shader_parameter("sill", Pressure.SILL)
	var level := PackedByteArray()
	var _size := level.resize(LINE_STEPS)
	var mouth := Vector2.ZERO
	for i in LINE_STEPS:
		var way := Vector2.from_angle(TAU * i / LINE_STEPS)
		if way.x <= 0.0 or at[i] * way.x <= Pressure.SILL:
			continue
		at[i] = Pressure.SILL / way.x
		if ground.call(global_position.x + way.x * at[i], global_position.z + way.y * at[i]) - global_position.y < 0.3:
			level[i] = 1
			mouth = Vector2(minf(mouth.x, way.y * at[i]), maxf(mouth.y, way.y * at[i]))
	_water.set_shader_parameter("mouth", mouth)
	_draw_shore(at, level, ground)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in LINE_STEPS:
		var next := (i + 1) % LINE_STEPS
		var corners: Array[Vector3] = []
		for spot: Array in [[i, 0.0], [i, LINE_WIDE], [next, LINE_WIDE], [next, 0.0]]:
			var flat := Vector2.from_angle(TAU * spot[0] / LINE_STEPS) * (at[spot[0]] + float(spot[1]))
			var up: float = ground.call(global_position.x + flat.x, global_position.z + flat.y) - global_position.y
			corners.append(Vector3(flat.x, up + LINE_PROUD, flat.y))
		for k: int in [0, 1, 2, 0, 2, 3]:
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


# The red line, its outer edge on the high-water line. `level` marks where the water runs out over a level floor.
func _draw_shore(at: PackedFloat32Array, level: PackedByteArray, ground: Callable) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(i: int, inward: float) -> void:
		var n := i % LINE_STEPS
		var flat := Vector2.from_angle(TAU * n / LINE_STEPS) * (at[n] - inward)
		var up: float = ground.call(global_position.x + flat.x, global_position.z + flat.y) - global_position.y
		tool.set_uv(Vector2(1.0 - level[n], 0.0))
		tool.add_vertex(Vector3(flat.x, up + SHORE_PROUD, flat.y))
	for i in LINE_STEPS:
		for spot: Array in [[i, 0.0], [i + 1, 0.0], [i + 1, SHORE_WIDE], [i, 0.0], [i + 1, SHORE_WIDE], [i, SHORE_WIDE]]:
			put.call(spot[0], spot[1])
	for i in range(0, LINE_STEPS, TOOTH_STEPS):
		put.call(i, SHORE_WIDE)
		put.call(i + 2, SHORE_WIDE)
		put.call(i + 1, SHORE_WIDE + SHORE_TOOTH)
	_shore.mesh = tool.commit()


# How much of the water boils: it is seen to change before it burns, and to be over when it is.
static func boils(pressure: Pressure) -> float:
	if pressure.surge == null:
		return 0.0
	var t: float = pressure.surge.elapsed
	return smoothstep(Pressure.RISE - HEATS, Pressure.RISE - HEATED, t) * (1.0 - smoothstep(0.0, COOLS, t - Pressure.RISE - Pressure.FLOOD))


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
	_shore.hide()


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
	_water.set_shader_parameter("hot", boils(pressure))
	_shore.visible = advancing or pressure.flooded()
	_shore_paint.set_shader_parameter("fill", fill)
	_front.visible = surge.front >= 0.0 and surge.front <= surge.route.total
	if _front.visible:
		var point: Vector2 = surge.front_point()
		var heading: Vector2 = surge.front_tangent()
		_front.global_position = Vector3(point.x, global_position.y, point.y)
		_front.rotation.y = atan2(heading.x, heading.y)
		var fade := smoothstep(0.0, 4.0, minf(surge.front, surge.route.total - surge.front))
		for mat in _sheets:
			mat.set_shader_parameter("clock", clock)
			mat.set_shader_parameter("hot", boils(pressure))
			mat.set_shader_parameter("strength", fade)
