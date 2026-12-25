extends MeshInstance3D

# The cable from an engine to the machine it runs: flat on the ground and on any wall in its way, then up the machine. Lamps in it run toward the machine.
# Once the engine breaks, its end there is torn, and the lamps go out one after another until the dark has reached the far end.
# It has no body, throws no shadow and stands less than 5 cm high. While the engine runs no script runs here.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const Paint := preload("res://src/world/feed_line.gdshader")

# With the tick that ends it, the last lamp is out within 0.8 s at 60 Hz too.
const DARK_S := 0.78
const HIGH_M := 0.045
const WIDE_M := 0.44
# Up on a wall and on the machine it is seen from farther off, and nothing rolls there.
const CLIMB_WIDE_M := 1.2
# Over this much of its way it grows from one width to the other.
const GROW_M := 3.0
# How far around a point the lie of the ground is taken, and the ground's upright part from which on it counts as a wall.
const LIE_M := 0.5
const WALL := 0.75
const FLAT := 0.7
const SUNK_M := 0.04
# Short enough to follow the creases of the ground, which would swallow so flat a cable.
const STEP_M := 0.1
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
	var lies := _lies(path, ground)
	for i in range(1, path.size()):
		_long += _piece(st, path[i - 1], path[i], lies[i - 1], lies[i], ground, _long)
	for part: Array in climb:
		var lie := [(part[1] - part[0]).cross(part[2]).normalized() * CLIMB_WIDE_M, part[2]]
		_long += _piece(st, part[0], part[1], lie, lie, Callable(), _long)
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


# How the cable lies at each point: [across it, as long as it is wide, and away from what it lies on].
static func _lies(path: PackedVector3Array, ground: Callable) -> Array:
	var out := []
	var wide := PackedFloat32Array()
	for i in path.size():
		var at := path[i]
		var rise_x := float(ground.call(at.x + LIE_M, at.z)) - float(ground.call(at.x - LIE_M, at.z))
		var rise_z := float(ground.call(at.x, at.z + LIE_M)) - float(ground.call(at.x, at.z - LIE_M))
		var away := Vector3(-rise_x, 2.0 * LIE_M, -rise_z).normalized()
		var on_wall := away.y <= WALL
		var way := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		out.append([way.cross(away).normalized() if on_wall else _across(path, i), away if on_wall else Vector3.UP])
		wide.append(CLIMB_WIDE_M if on_wall else WIDE_M)
	# It narrows evenly before it comes to flat ground, so nothing wide lies where a ball rolls.
	for order: Array in [range(1, path.size()), range(path.size() - 2, -1, -1)]:
		for i: int in order:
			var before: int = i - 1 if order[0] == 1 else i + 1
			wide[i] = minf(wide[i], wide[before] + (CLIMB_WIDE_M - WIDE_M) / GROW_M * path[i].distance_to(path[before]))
	for i in path.size():
		out[i][0] *= wide[i]
	return out


# One stretch: its middle stands HIGH_M proud and both edges go into the ground. Returns its length.
static func _piece(st: SurfaceTool, a: Vector3, b: Vector3, lie_a: Array, lie_b: Array, ground: Callable, from_m: float) -> float:
	var long := a.distance_to(b)
	var ends := [[a, lie_a, from_m], [b, lie_b, from_m + long]]
	var rows := []
	for end: Array in ends:
		var row := []
		var out: Vector3 = end[1][1]
		for edge: float in [-1.0, -FLAT, FLAT, 1.0]:
			var at: Vector3 = end[0] + end[1][0] * edge * 0.5
			if ground.is_valid() and out == Vector3.UP:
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
