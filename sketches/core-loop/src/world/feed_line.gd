extends MeshInstance3D

# The cable from an engine to the machine it runs: flat on the ground, then up the machine. Lamps in it run toward the machine.
# Once the engine breaks, its end there is torn, and the lamps go out one after another until the dark has reached the far end.
# It has no body, throws no shadow and stands less than 5 cm high. While the engine runs no script runs here.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const Paint := preload("res://src/world/feed_line.gdshader")

# With the tick that ends it, the last lamp is out within 0.8 s at 60 Hz too.
const DARK_S := 0.78
const HIGH_M := 0.045
const WIDE_M := 0.44
# Up on the machine it is seen from farther off, and nothing rolls there.
const CLIMB_WIDE_M := 1.0
const FLAT := 0.7
const SUNK_M := 0.04
# Short enough to follow the creases of the ground, which would swallow so flat a cable.
const STEP_M := 0.4
# From the engine's middle to where the cable is torn off beside it.
const TORN_M := 5.0
const STRANDS := 5
const STRAND_M := 0.9
const LAMP := Palette.ANCIENT
const SEEN_M := 260.0

var _long := 0.0
var _dark := -1.0


# `ground_line` holds [x, z] points from the engine to the machine's foot. `climb` goes on from there as [from, to, out] in
# the world, `out` being the side the lamps face.
func setup(ground_line: Array, climb: Array, ground: Callable, draw: bool) -> void:
	name = "FeedLine"
	top_level = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path := laid(ground_line, ground)
	for i in range(1, path.size()):
		_long += _piece(st, path[i - 1], path[i], _across(path, i - 1), _across(path, i), ground, _long)
	for part: Array in climb:
		var side: Vector3 = (part[1] - part[0]).cross(part[2]).normalized()
		_long += _piece(st, part[0], part[1], side * (CLIMB_WIDE_M / WIDE_M), side * (CLIMB_WIDE_M / WIDE_M), Callable(), _long, part[2])
	if not draw:
		return
	_strands(st, path, ground)
	st.generate_normals()
	mesh = st.commit()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = SEEN_M
	var paint := ShaderMaterial.new()
	paint.shader = Paint
	paint.set_shader_parameter("jacket", Palette.CHARCOAL.lightened(0.04))
	paint.set_shader_parameter("lamp", LAMP)
	paint.set_shader_parameter("torn_m", TORN_M)
	if MotionPrefs.reduced_motion:
		paint.set_shader_parameter("run_mps", 0.0)
	material_override = paint


func long_m() -> float:
	return _long


# How far the dark has come from the engine, and below 0 while the engine runs.
func dark_m() -> float:
	return _dark


# The engine is broken. The dark goes on by `delta`; true as long as the far end still has power.
func drain(delta: float) -> bool:
	_go_dark(maxf(_dark, 0.0) + _long / DARK_S * delta)
	return _dark < _long


# The engine broke before the player came here.
func stand_dark() -> void:
	_go_dark(_long)


func _go_dark(to_m: float) -> void:
	var next := minf(to_m, _long)
	if next == _dark:
		return
	_dark = next
	if material_override != null:
		material_override.set_shader_parameter("dark_m", _dark if _dark < _long else _long * 2.0)


static func laid(line: Array, ground: Callable) -> PackedVector3Array:
	var out := PackedVector3Array()
	var bent := _rounded(line)
	for i in bent.size():
		var to := bent[i]
		var from := to if i == 0 else bent[i - 1]
		var steps := maxi(1, ceili(from.distance_to(to) / STEP_M))
		for k in range(0 if i == 0 else 1, 1 if i == 0 else steps + 1):
			var at := from.lerp(to, float(k) / steps)
			out.append(Vector3(at.x, float(ground.call(at.x, at.y)), at.y))
	return out


# A cable lies in bends: each corner is cut twice. Both ends stay where the row has them.
static func _rounded(line: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point: Array in line:
		out.append(Vector2(point[0], point[1]))
	for turn in 2:
		var cut := PackedVector2Array([out[0]])
		for i in range(1, out.size()):
			if i > 1:
				cut.append(out[i - 1].lerp(out[i], 0.25))
			if i < out.size() - 1:
				cut.append(out[i - 1].lerp(out[i], 0.75))
		cut.append(out[-1])
		out = cut
	return out


static func _across(path: PackedVector3Array, i: int) -> Vector3:
	var way := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
	return Vector3(way.x, 0.0, way.z).cross(Vector3.UP).normalized()


# One stretch: its middle stands HIGH_M proud and both edges go into the ground. Returns its length.
static func _piece(st: SurfaceTool, a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3, ground: Callable, from_m: float, out := Vector3.UP) -> float:
	var long := a.distance_to(b)
	var ends := [[a, side_a, from_m], [b, side_b, from_m + long]]
	var rows := []
	for end: Array in ends:
		var row := []
		for edge: float in [-1.0, -FLAT, FLAT, 1.0]:
			var at: Vector3 = end[0] + end[1] * edge * WIDE_M * 0.5
			if ground.is_valid():
				at.y = float(ground.call(at.x, at.z))
			row.append([at + out * (HIGH_M if absf(edge) < 1.0 else -SUNK_M), Vector2(end[2], edge * 0.5 + 0.5)])
		rows.append(row)
	for k in 3:
		_quad(st, rows[0][k], rows[1][k], rows[1][k + 1], rows[0][k + 1], 0.0)
	return long


static func _quad(st: SurfaceTool, a: Array, b: Array, c: Array, d: Array, loose: float) -> void:
	for corner: Array in [a, b, c, a, c, d]:
		st.set_uv(corner[1])
		st.set_uv2(Vector2(loose, 0.0))
		st.add_vertex(corner[0])


# The strands spread back from the tear toward the engine, flat on the ground.
static func _strands(st: SurfaceTool, path: PackedVector3Array, ground: Callable) -> void:
	var run := 0.0
	var i := 1
	while i < path.size() - 1 and run + path[i - 1].distance_to(path[i]) < TORN_M:
		run += path[i - 1].distance_to(path[i])
		i += 1
	var way := (path[i] - path[i - 1]).normalized()
	var root := path[i - 1] + way * (TORN_M - run)
	var side := _across(path, i)
	for k in STRANDS:
		var spread := float(k) / (STRANDS - 1) - 0.5
		var from := root + side * spread * WIDE_M * 0.7
		var to := from - way * STRAND_M * (1.0 - 0.45 * absf(sin(k * 2.3))) + side * spread * 1.1
		var corners := []
		for spot: Array in [[from, 0.045], [to, 0.012], [to, -0.012], [from, -0.045]]:
			var at: Vector3 = spot[0] + side * spot[1]
			at.y = float(ground.call(at.x, at.z)) + HIGH_M
			corners.append([at, Vector2(TORN_M, 0.5)])
		_quad(st, corners[0], corners[1], corners[2], corners[3], 1.0)
