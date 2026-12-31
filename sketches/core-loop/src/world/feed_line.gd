extends MeshInstance3D

# The armoured cable from an engine to the machine it runs: half sunk in the ground, clamped to any wall in its way, sagging between
# its clamps, then up the machine. Lamps in it run toward the machine. Once the engine breaks, its end there is torn, and the lamps
# go out one after another until the dark has reached the far end. There a few sparks fly, and one clamp on the wall has come loose.
# It has no body. On the ground it throws no shadow and stands less than 5 cm high. While the engine runs no script runs here.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const Paint := preload("res://src/world/feed_line.gdshader")

# With the tick that ends it, the last lamp is out within 0.8 s at 60 Hz too.
const DARK_S := 0.78
# On the ground only the top of the cable shows, this high, and its clamps stand a little higher.
const HIGH_M := 0.04
const GROUND_R := 0.18
# On a wall and on the machine it is seen from farther off, and nothing rolls there. It stands this far off the wall.
const WALL_R := 0.25
const OFF_M := 0.06
# How far around a point the lie of the ground is taken, and the ground's upright part up to which it counts as a wall.
const LIE_M := 0.5
const WALL := 0.75
# Over this much of its way it changes from lying on the ground to hanging on the wall.
const GROW_M := 3.0
# Short enough to follow the creases of the ground, which would swallow so flat a cable.
const STEP_M := 0.1
const CLIMB_STEP_M := 0.4
const SIDES := 10
const CLAMP_M := 4.0
const CLAMP_LONG_M := 0.2
const SAG_M := 0.35
# How far the cable drops where the loose clamp no longer holds it.
const LOOSE_M := 0.8
# From the engine's middle to where the cable is torn off beside it.
const TORN_M := 5.0
const STRANDS := 5
const STRAND_M := 0.9
const STRAND_END_M := 0.02
const SPARKS := 9
const SPARK_S := 0.45
const LAMP := Palette.ANCIENT
const SEEN_M := 260.0
enum {CABLE, STRAND, CLAMP, CLAMP_HELD, CLAMP_LOOSE, SPARK}

var _long := 0.0
var _dark := -1.0


# One place on the cable's way: where it lies, the side away from what it lies on, 0 on the ground to 1 on a wall, metres so far.
class Spot:
	var at: Vector3
	var out: Vector3
	var on_wall: float
	var s := 0.0
	var way := Vector3.FORWARD
	var centre := Vector3.ZERO
	var r := 0.0
	var drop := Color(0, 0, 0, 0)

	func _init(at_: Vector3, out_: Vector3, on_wall_: float) -> void:
		at = at_
		out = out_
		on_wall = on_wall_


# `ground_line` holds [x, z] points from the engine to the machine's foot. `climb` goes on from there as [from, to, out] in
# the world, `out` being the side the lamps face.
func setup(ground_line: Array, climb: Array, ground: Callable, draw: bool) -> void:
	name = "FeedLine"
	top_level = true
	var spots := _spots(laid(ground_line, ground), climb, ground)
	_long = spots[-1].s
	if not draw:
		return
	var loose := _place(spots)
	var low := _tool()
	var high := _tool()
	for i in range(1, spots.size()):
		_tube(low if spots[i].on_wall == 0.0 and spots[i - 1].on_wall == 0.0 else high, spots[i - 1], spots[i])
	var held := CLAMP_M
	for i in range(1, spots.size() - 1):
		var spot := spots[i]
		if spot.s < held or spot.s < TORN_M + 1.0:
			continue
		held += CLAMP_M
		var st := low if spot.on_wall == 0.0 else high
		if absf(spot.s - loose) < CLAMP_M * 0.5:
			_clamp(st, spot, CLAMP_HELD)
			_clamp(st, spot, CLAMP_LOOSE)
		else:
			_clamp(st, spot, CLAMP)
	_strands(low, spots)
	_sparks(high, spots[-1])
	mesh = low.commit()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = SEEN_M
	var paint := ShaderMaterial.new()
	paint.shader = Paint
	paint.set_shader_parameter("jacket", Palette.CHARCOAL.lightened(0.06))
	paint.set_shader_parameter("iron", Palette.STEEL.darkened(0.35))
	paint.set_shader_parameter("lamp", LAMP)
	paint.set_shader_parameter("torn_m", TORN_M)
	if MotionPrefs.reduced_motion:
		paint.set_shader_parameter("run_mps", 0.0)
	material_override = paint
	var hung := MeshInstance3D.new()
	hung.name = "OnWall"
	hung.mesh = high.commit()
	hung.material_override = paint
	hung.visibility_range_end = SEEN_M
	hung.extra_cull_margin = LOOSE_M
	add_child(hung)


func long_m() -> float:
	return _long


# How far the dark has come from the engine, and below 0 while the engine runs.
func dark_m() -> float:
	return _dark


# The engine is broken. The dark goes on by `delta`; true as long as the far end still has power.
func drain(delta: float) -> bool:
	var had_power := _dark < _long
	_go_dark(maxf(_dark, 0.0) + _long / DARK_S * delta)
	if had_power and _dark >= _long and material_override != null and is_inside_tree() and not MotionPrefs.reduced_motion:
		var spark := func(share: float) -> void: (material_override as ShaderMaterial).set_shader_parameter("spark", share)
		var _sparked := create_tween().tween_method(spark, 0.01, 1.0, SPARK_S)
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
		(material_override as ShaderMaterial).set_shader_parameter("dark_m", _dark if _dark < _long else _long * 2.0)


static func laid(line: Array, ground: Callable) -> PackedVector3Array:
	var out := PackedVector3Array()
	var bent := _rounded(line)
	for i in bent.size():
		var to := bent[i]
		var from := to if i == 0 else bent[i - 1]
		var steps := maxi(1, ceili(from.distance_to(to) / STEP_M))
		for k in range(0 if i == 0 else 1, 1 if i == 0 else steps + 1):
			var at := from.lerp(to, float(k) / steps)
			var _laid := out.append(Vector3(at.x, float(ground.call(at.x, at.y)), at.y))
	return out


# A cable lies in bends: each corner is cut twice. Both ends stay where the row has them.
static func _rounded(line: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point: Array in line:
		var _added := out.append(Vector2(point[0], point[1]))
	for turn in 2:
		var cut := PackedVector2Array([out[0]])
		for i in range(1, out.size()):
			if i > 1:
				var _near := cut.append(out[i - 1].lerp(out[i], 0.25))
			if i < out.size() - 1:
				var _far := cut.append(out[i - 1].lerp(out[i], 0.75))
		var _ended := cut.append(out[-1])
		out = cut
	return out


static func _spots(path: PackedVector3Array, climb: Array, ground: Callable) -> Array[Spot]:
	var spots: Array[Spot] = []
	for at in path:
		var rise_x := float(ground.call(at.x + LIE_M, at.z)) - float(ground.call(at.x - LIE_M, at.z))
		var rise_z := float(ground.call(at.x, at.z + LIE_M)) - float(ground.call(at.x, at.z - LIE_M))
		var away := Vector3(-rise_x, 2.0 * LIE_M, -rise_z).normalized()
		spots.append(Spot.new(at, away if away.y <= WALL else Vector3.UP, 1.0 if away.y <= WALL else 0.0))
	for part: Array in climb:
		var from: Vector3 = part[0]
		var to: Vector3 = part[1]
		var steps := maxi(1, ceili(from.distance_to(to) / CLIMB_STEP_M))
		for k in range(1, steps + 1):
			spots.append(Spot.new(from.lerp(to, float(k) / steps), part[2], 1.0))
	for i in range(1, spots.size()):
		spots[i].s = spots[i - 1].s + spots[i].at.distance_to(spots[i - 1].at)
		spots[i].on_wall = minf(spots[i].on_wall, spots[i - 1].on_wall + (spots[i].s - spots[i - 1].s) / GROW_M)
	for i in range(spots.size() - 2, -1, -1):
		spots[i].on_wall = minf(spots[i].on_wall, spots[i + 1].on_wall + (spots[i + 1].s - spots[i].s) / GROW_M)
	return spots


# Where the middle of the cable runs, with its sags. Returns where the clamp sits that comes loose: midway along the wall.
static func _place(spots: Array[Spot]) -> float:
	var first := -1.0
	for spot in spots:
		if spot.on_wall == 1.0:
			first = spot.s
			break
	var loose := -INF if first < 0.0 else roundf((first + spots[-1].s) * 0.45 / CLAMP_M) * CLAMP_M
	for i in spots.size():
		var spot := spots[i]
		spot.way = (spots[mini(i + 1, spots.size() - 1)].at - spots[maxi(i - 1, 0)].at).normalized()
		spot.out = (spot.out - spot.way * spot.out.dot(spot.way)).normalized()
		spot.r = lerpf(GROUND_R, WALL_R, spot.on_wall)
		spot.centre = spot.at + spot.out * lerpf(HIGH_M - GROUND_R, WALL_R + OFF_M, spot.on_wall)
		# Down, as far as the clamps and the wall let it: not along the cable and not into the wall.
		var down := Vector3.DOWN - spot.way * Vector3.DOWN.dot(spot.way)
		down -= spot.out * down.dot(spot.out)
		var u := fposmod(spot.s, CLAMP_M) / CLAMP_M
		spot.centre += down * SAG_M * 4.0 * u * (1.0 - u) * spot.on_wall * spot.on_wall
		var v := (spot.s - loose) / (CLAMP_M * 2.0) + 0.5
		if v > 0.0 and v < 1.0:
			var fall := down * LOOSE_M * 4.0 * v * (1.0 - v) * spot.on_wall
			spot.drop = Color(fall.x, fall.y, fall.z, loose)
	return loose


static func _tool() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	return st


# [place, normal, UV] of the point at `k` of SIDES round the cable.
static func _on_ring(spot: Spot, k: int, r: float, along := 0.0) -> Array:
	var turn := TAU * (float(k) / SIDES - 0.5)
	var away := spot.out * cos(turn) + spot.way.cross(spot.out).normalized() * sin(turn)
	return [spot.centre + away * r + spot.way * along, away, Vector2(spot.s, float(k) / SIDES)]


static func _tube(st: SurfaceTool, a: Spot, b: Spot) -> void:
	for k in SIDES:
		# The half that lies in the ground is not drawn.
		if a.on_wall == 0.0 and b.on_wall == 0.0 and absf(k + 0.5 - SIDES * 0.5) > SIDES * 0.25:
			continue
		_quad(st, [_on_ring(a, k, a.r), _on_ring(b, k, b.r), _on_ring(b, k + 1, b.r), _on_ring(a, k + 1, a.r)], [a, b, b, a], CABLE)


# An iron strap round the cable, and on a wall the plate it is bolted to.
static func _clamp(st: SurfaceTool, spot: Spot, kind: int) -> void:
	var half := CLAMP_LONG_M * 0.5
	var over := lerpf(0.005, 0.04, spot.on_wall)
	var held := Spot.new(spot.at, spot.out, spot.on_wall)
	held.s = spot.s
	held.way = spot.way
	held.centre = spot.centre
	held.r = spot.r
	if kind == CLAMP_LOOSE:
		# It turned about its upper bolt and hangs from it, open.
		var bolt := spot.at + spot.way.cross(spot.out).normalized() * spot.r * 1.7
		var turn := Basis(spot.out, 1.1)
		held.way = turn * spot.way
		held.centre = bolt + turn * (spot.centre - bolt)
		held.at = bolt + turn * (spot.at - bolt)
	for k in SIDES:
		if spot.on_wall == 0.0 and absf(k + 0.5 - SIDES * 0.5) > SIDES * 0.25:
			continue
		if kind == CLAMP_LOOSE and k < 3:
			continue
		var r := held.r + over
		_quad(st, [_on_ring(held, k, r, -half), _on_ring(held, k, r, half), _on_ring(held, k + 1, r, half), _on_ring(held, k + 1, r, -half)], [held, held, held, held], kind)
		for end: float in [-half, half]:
			var face := []
			for corner: Array in [[k, r], [k + 1, r], [k + 1, held.r * 0.9], [k, held.r * 0.9]]:
				var point := _on_ring(held, corner[0], corner[1], end)
				point[1] = held.way * signf(end)
				face.append(point)
			_quad(st, face, [held, held, held, held], kind)
	if spot.on_wall < 0.5:
		return
	var across := held.way.cross(held.out).normalized() * held.r * 1.9
	var along := held.way * half * 1.3
	var thick := held.out * (OFF_M + 0.03)
	var top: Array[Vector3] = [held.at - across - along, held.at + across - along, held.at + across + along, held.at - across + along]
	_face(st, top.map(func(p: Vector3) -> Vector3: return p + thick), held.out, held, kind)
	for i in 4:
		var a := top[i]
		var b := top[(i + 1) % 4]
		_face(st, [a, b, b + thick, a + thick], ((a + b) * 0.5 - held.at).normalized(), held, kind)


static func _face(st: SurfaceTool, points: Array, normal: Vector3, spot: Spot, kind: int) -> void:
	_quad(st, points.map(func(p: Vector3) -> Array: return [p, normal, Vector2(spot.s, 0.0)]), [spot, spot, spot, spot], kind)


# Four corners as [place, normal, UV], turned so that their front is on the side of the normals.
static func _quad(st: SurfaceTool, corners: Array, spots: Array, kind: int) -> void:
	var first: Vector3 = corners[0][0]
	var second: Vector3 = corners[1][0]
	var third: Vector3 = corners[2][0]
	var front := (third - first).cross(second - first)
	var order := [0, 1, 2, 0, 2, 3] if front.dot(corners[0][1] + corners[2][1]) >= 0.0 else [0, 2, 1, 0, 3, 2]
	for i: int in order:
		var spot: Spot = spots[i]
		st.set_normal(corners[i][1])
		st.set_uv(corners[i][2])
		st.set_uv2(Vector2(kind, 0.0))
		st.set_color(Color(1.0 - spot.on_wall, 0.0, 0.0))
		st.set_custom(0, spot.drop)
		st.add_vertex(corners[i][0])


# The strands spread back from the tear toward the engine, flat on the ground.
static func _strands(st: SurfaceTool, spots: Array[Spot]) -> void:
	var i := 1
	while i < spots.size() - 1 and spots[i].s < TORN_M:
		i += 1
	var root := spots[i]
	var side := root.way.cross(root.out).normalized()
	for k in STRANDS:
		var spread := float(k) / (STRANDS - 1) - 0.5
		var from := root.at + side * spread * GROUND_R
		var to := from - root.way * STRAND_M * (1.0 - 0.45 * absf(sin(k * 2.3))) + side * spread * 1.1
		var corners := []
		for spot: Array in [[from, 0.03, HIGH_M], [to, 0.01, STRAND_END_M], [to, -0.01, STRAND_END_M], [from, -0.03, HIGH_M]]:
			corners.append([spot[0] + side * spot[1] + root.out * spot[2], root.out, Vector2(TORN_M, 0.5)])
		_quad(st, corners, [root, root, root, root], STRAND)


# Thin slivers at the far end, each with its own way to fly.
static func _sparks(st: SurfaceTool, end: Spot) -> void:
	for k in SPARKS:
		var turn := TAU * k / SPARKS
		var fly := (end.out * 0.8 + end.way * cos(turn) + Vector3.UP * sin(turn)).normalized()
		var spot := Spot.new(end.centre, end.out, 1.0)
		var go := fly * (1.4 + 0.9 * absf(sin(k * 2.7)))
		spot.drop = Color(go.x, go.y, go.z, 0.0)
		var side := fly.cross(end.out).normalized() * 0.025
		var from := end.centre + fly * end.r
		_quad(st, [[from - side, end.out, Vector2(end.s, 0.0)], [from + fly * 0.3 - side, end.out, Vector2(end.s, 0.0)],
			[from + fly * 0.3 + side, end.out, Vector2(end.s, 0.0)], [from + side, end.out, Vector2(end.s, 0.0)]], [spot, spot, spot, spot], SPARK)
