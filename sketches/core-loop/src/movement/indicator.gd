extends Node3D

# The player's own marks: where a shot reaches, where a throw lands, which way a kick goes. Thin lines in the pilot's
# colour, hidden by whatever stands in front and never drawn over the ball, its tools or its pilot (own_mark.gdshader).

const SimClock := preload("res://src/core/sim_clock.gd")
const Palette := preload("res://src/core/palette.gd")
const OwnMark := preload("res://src/movement/own_mark.gdshader")


const LIFT := 0.12
const RENDER_PRIORITY := 3
const SEGMENTS := 48
const FILL_ALPHA := 0.15
const EDGE := 0.12
const EXTENT := 0.06
const LINE_ALPHA := 0.9
# The ball with its tools and its pilot: no mark is drawn inside it or across it.
const HULL := 1.6
# Its glass with the pilot in it. A line behind the ball shows from here on, where no tool stands before it.
const GLASS := 1.15
# Its tool points reach this far. An arrow starts beyond them and is cut in front of and behind them.
const TOOLS := 2.2
# A solid arrow comes up once its whole head stands this far clear of them, and goes when the head touches them again.
const HEAD_CLEAR := 0.15
# On these parks' pale floors a pilot's colour stands out less than 1.5 to 1 in grey, so there a thin dark edge goes round
# every line. It stands out this far on each side.
const PALE_FLOORS := ["park_pit"]
const DARK_EDGE := 0.05
# A lane with an open end at the ball ends in a head as wide as itself: its depth as a share of the lane's length, and
# the least and the most of it. The side lines run on beside it, so the lane is as wide at its end as where it strikes.
# From behind the ball the head lies nearly edge-on, so its two strokes are this much heavier.
const LANE_HEAD := Vector3(0.15, 0.5, 3.0)
const HEAD_STROKE := 1.8
# A mark that starts nearer to the ground than DRAPE lies on it all along, in steps this long, as the shots do. One that
# starts in the air stays there.
const DRAPE_STEP := 1.5
const DRAPE := 1.5
# The ticks that name the pilot stand on the last metres of a lane, not all along it.
const TICKS_END := 3.0
# The arrow head at the end of an aim mark: its length and half its width.
const HEAD := Vector2(0.9, 0.38)
const KEYLINE := 0.08
const DASH := 0.9
const GAP := 0.6
const BREATHE := 0.5
const COLLAPSE := 0.12
const TICK_STEP_DEG := 30.0
const TICK_LEN := 0.45
const LENS_CLEAR := 1.5
const LENS_FULL := 4.0
const LAST_SHAPE_CAP := 64

var shapes := {}
var last_shape := {}
# Where the ball is seen, and the height of the ground at a point. Without them no ball is spared and no ground followed.
var ball_at := Callable()
var ground_at := Callable()
# Lines wear a thin dark edge (lie_on).
var dark_edge := false
var _collapsing := {}

var _mesh: MeshInstance3D
var _tris: ImmediateMesh
var _materials: Array = []
var _k := 1.0
var _anchor := Vector3.ZERO
var _dirty := false
var _on_ground := false
var _rebuild_count := 0
var _head_out := false


func _ready() -> void:
	top_level = true
	_tris = ImmediateMesh.new()
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _tris
	_materials = [mark_material(false), mark_material(true)]
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)


# Palette vertex colors are sRGB; without vertex_color_is_srgb Forward+ reads them as linear light.
static func material(aim: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.render_priority = RENDER_PRIORITY
	if aim:
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		mat.distance_fade_min_distance = LENS_CLEAR
		mat.distance_fade_max_distance = LENS_FULL
	return mat


static func mark_material(aim: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = OwnMark
	mat.render_priority = RENDER_PRIORITY
	if aim:
		mat.set_shader_parameter("lens", Vector2(LENS_CLEAR, LENS_FULL))
	return mat


static func is_aim(shape: Dictionary) -> bool:
	return bool(shape.get("aim", false))


# ImmediateMesh errors if a surface ends with zero vertices.
static func draws(shape: Dictionary) -> bool:
	match String(shape.get("kind", "")):
		"ring", "line", "cone":
			return true
		"marks":
			return not (shape["points"] as Array).is_empty()
		"arc":
			var count := (shape["points"] as Array).size()
			return count >= 2 or (count == 1 and bool(shape.get("blocked", false)))
	return false


# The park whose floor the marks lie on from now on.
func lie_on(park: String) -> void:
	dark_edge = park in PALE_FLOORS
	_dirty = true


func set_shape(layer: String, shape: Dictionary) -> void:
	shapes[layer] = shape
	if last_shape.has(layer):
		last_shape.erase(layer)
	last_shape[layer] = shape
	while last_shape.size() > LAST_SHAPE_CAP:
		last_shape.erase(last_shape.keys()[0])
	_collapsing.erase(layer)
	_dirty = true


func clear(layer: String) -> void:
	if shapes.erase(layer):
		_dirty = true


func clear_all() -> void:
	if not shapes.is_empty() or not _collapsing.is_empty():
		_dirty = true
	shapes.clear()
	_collapsing.clear()
	last_shape.clear()


func collapse(layer: String) -> void:
	if shapes.has(layer):
		_collapsing[layer] = {"shape": shapes[layer], "t": 0.0}
		shapes.erase(layer)
		_dirty = true


func collapse_all() -> void:
	for layer in shapes.keys():
		collapse(layer)


func collapsing(layer: String) -> bool:
	return _collapsing.has(layer)


static func style(shape: Dictionary, now: float) -> Dictionary:
	if shape.get("blocked", false):
		return {"edge": Palette.SAND, "fill": Color(Palette.SAND, 0.0), "dashed": true, "cross": true}
	var color: Color = shape.get("color", Color.WHITE)
	var fill_alpha := FILL_ALPHA
	if float(shape.get("fill", 0.0)) >= 1.0:
		fill_alpha *= 1.0 + 0.8 * (0.5 + 0.5 * sin(TAU * now / BREATHE))
	var kind := String(shape.get("kind", ""))
	return {"edge": color, "fill": Color(color, fill_alpha), "dashed": kind == "arc" or kind == "cone", "cross": false}


static func cone_tips(shape: Dictionary) -> Array:
	var apex: Vector3 = shape["apex"]
	var dir: Vector3 = (shape["dir"] as Vector3).normalized()
	var length: float = shape["length"]
	if is_aim(shape):
		return [apex + dir * length]
	var side := _cone_side(dir)
	var spread := tan(float(shape["half_angle"]))
	return [apex + (dir + side * spread).normalized() * length, apex + (dir - side * spread).normalized() * length, apex + dir * length]


static func _cone_side(dir: Vector3) -> Vector3:
	var side := dir.cross(Vector3.UP)
	return side.normalized() if side.length_squared() > 0.001 else Vector3.RIGHT


func _has_breathing() -> bool:
	for shape in shapes.values():
		if not bool(shape.get("blocked", false)) and float(shape.get("fill", 0.0)) >= 1.0:
			return true
	return false


# An open lane makes room for the ball, which rolls on.
func _has_open() -> bool:
	return ball_at.is_valid() and shapes.values().any(func(shape: Dictionary): return shape.has("open"))


func _process(delta: float) -> void:
	if _tris == null:
		return
	if ball_at.is_valid() and not (shapes.is_empty() and _collapsing.is_empty()):
		for mat in _materials:
			mat.set_shader_parameter("ball", ball_at.call())
			mat.set_shader_parameter("hull", TOOLS if mat == _materials[1] else HULL)
			mat.set_shader_parameter("behind", TOOLS if mat == _materials[1] else GLASS)
	if not _collapsing.is_empty():
		_dirty = true
		for layer in _collapsing.keys():
			_collapsing[layer]["t"] += delta
			if _collapsing[layer]["t"] >= COLLAPSE:
				_collapsing.erase(layer)
	if not _dirty and not _has_breathing() and not _has_open():
		return
	_dirty = false
	_rebuild_count += 1
	_tris.clear_surfaces()
	var was_out := _head_out
	_head_out = false
	if shapes.is_empty() and _collapsing.is_empty():
		return
	var now := SimClock.display_msec() / 1000.0
	var drawn := [[], []]
	for layer in shapes:
		if draws(shapes[layer]):
			if shapes[layer].get("solid", false):
				if not _head_clear(shapes[layer], TOOLS if was_out else TOOLS + HEAD_CLEAR):
					continue
				_head_out = true
			drawn[int(is_aim(shapes[layer]))].append([shapes[layer], 1.0])
	for layer in _collapsing:
		var entry: Dictionary = _collapsing[layer]
		if draws(entry["shape"]):
			drawn[int(is_aim(entry["shape"]))].append([entry["shape"], 1.0 - clampf(entry["t"] / COLLAPSE, 0.0, 1.0)])
	for i in drawn.size():
		if drawn[i].is_empty():
			continue
		_tris.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _materials[i])
		for item in drawn[i]:
			_k = item[1]
			_draw(item[0], now)
		_tris.surface_end()


func _origin(shape: Dictionary) -> Vector3:
	match String(shape.get("kind", "")):
		"ring":
			return shape["centre"]
		"line":
			return shape["from"]
		"cone":
			return shape["apex"]
		"arc", "marks":
			return shape["points"][0] if not (shape["points"] as Array).is_empty() else Vector3.ZERO
	return Vector3.ZERO


func _p(point: Vector3) -> Vector3:
	return _anchor + (point - _anchor) * _k + Vector3.UP * LIFT


func _draw(shape: Dictionary, now: float) -> void:
	_anchor = _origin(shape)
	var look := style(shape, now)
	# A full charge breathes in the line itself.
	var edge := Color(look["edge"], LINE_ALPHA * (0.75 + 0.25 * sin(TAU * now / BREATHE) if float(shape.get("fill", 0.0)) >= 1.0 else 1.0))
	var dashed: bool = look["dashed"]
	var ticks := String(shape.get("ticks", "")) if not shape.get("blocked", false) else ""
	var kind := String(shape.get("kind", ""))
	_on_ground = ground_at.is_valid() and (kind == "ring" or kind == "line") and absf(_anchor.y - float(ground_at.call(_anchor))) < DRAPE
	match kind:
		"ring":
			var centre: Vector3 = shape["centre"]
			var radius: float = shape["radius"]
			if shape.has("full_radius") and float(shape["full_radius"]) > radius + 0.05:
				_circle(centre, shape["full_radius"], EXTENT, edge, true, 1.0)
			_circle(centre, radius, EDGE, edge, dashed, 1.0)
			var sweep: float = shape.get("fill", 0.0)
			if sweep > 0.0 and not shape.get("blocked", false):
				_circle(centre, radius * 0.92, EDGE, Color(edge, 0.85), false, sweep)
			_ring_ticks(centre, radius, ticks, edge)
			if look["cross"]:
				_cross(centre)
		"line":
			var from: Vector3 = shape["from"]
			var to: Vector3 = shape["to"]
			var width: float = shape["width"]
			var full: bool = shape.has("full_to") and not to.is_equal_approx(shape["full_to"])
			if shape.has("open"):
				if full:
					_open_lane(from, shape["full_to"], width, EXTENT, edge, true, shape["open"])
				_open_lane(from, to, width, EDGE, edge, dashed, shape["open"])
				if shape["open"] == "from":
					var ahead := from.direction_to(to)
					_lane_ticks(from + ahead * TOOLS, to, width, ticks, edge)
			else:
				if full:
					_lane_outline(from, shape["full_to"], width, EXTENT, edge, true)
				_lane_outline(from, to, width, EDGE, edge, dashed)
				_lane_ticks(from, to, width, ticks, edge)
			if look["cross"]:
				_cross(to)
		"arc":
			var points: Array = shape["points"]
			for i in range(1, points.size()):
				if i % 2 == 1:
					_ribbon(points[i - 1], points[i], EDGE, edge)
			if look["cross"] and not points.is_empty():
				_cross(points[-1])
		"cone":
			var apex: Vector3 = shape["apex"]
			var dir: Vector3 = (shape["dir"] as Vector3).normalized()
			var length: float = shape["length"]
			var clear_of := float(shape.get("clear", 0.0))
			if is_aim(shape):
				if not shape.get("solid", false):
					_arrow(apex + dir * maxf(clear_of, TOOLS), apex + dir * length, edge)
					return
				_solid_arrow(apex, dir, clear_of, length, edge)
				return
			for tip in cone_tips(shape):
				_dashed(apex.lerp(tip, minf(1.0, clear_of / maxf(length, 0.01))), tip, EDGE, edge)
		"marks":
			for point in shape["points"]:
				_anchor = point
				_circle(point, 0.6, EDGE, edge, false, 1.0)


func _triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for v in [a, b, c]:
		_tris.surface_set_color(color)
		_tris.surface_add_vertex(_p(v))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_triangle(a, b, c, color)
	_triangle(a, c, d, color)


static func _around(angle: float) -> Vector3:
	return Vector3(sin(angle), 0.0, -cos(angle))


func _ribbon(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var steps := maxi(1, ceili(a.distance_to(b) / DRAPE_STEP)) if _on_ground else 1
	var last := _draped(a)
	for i in steps:
		var next := _draped(a.lerp(b, float(i + 1) / steps))
		var along := next - last
		var flat := Vector3(along.x, 0.0, along.z)
		var side := flat.cross(Vector3.UP).normalized() if flat.length_squared() > 0.0001 else Vector3.RIGHT
		if dark_edge:
			_strip(last, next, side, width * 0.5 + DARK_EDGE, Color(Palette.CHARCOAL, color.a))
		_strip(last, next, side, width * 0.5, color)
		last = next


func _draped(at: Vector3) -> Vector3:
	return Vector3(at.x, ground_at.call(at), at.z) if _on_ground else at


func _strip(a: Vector3, b: Vector3, side: Vector3, half: float, color: Color) -> void:
	_quad(a + side * half, b + side * half, b - side * half, a - side * half, color)


func _cap(at: Vector3, radius: float, color: Color) -> void:
	for i in 8:
		var a := TAU * float(i) / 8.0
		var b := TAU * float(i + 1) / 8.0
		_triangle(at, at + _around(a) * radius, at + _around(b) * radius, color)


# A dashed line with a head on it. The dashes are laid from the head back, so one always touches it, and the head
# stands in two planes, so it reads from the side as well as from above.
func _arrow(from: Vector3, tip: Vector3, color: Color) -> void:
	var dir := from.direction_to(tip)
	var neck := tip - dir * minf(HEAD.x, from.distance_to(tip))
	_dashed(neck, from, EDGE, color)
	var side := _cone_side(dir)
	for out in [side, side.cross(dir)]:
		_triangle(tip, neck + out * HEAD.y, neck - out * HEAD.y, color)


# One line with a head on it and a dark edge round both, turned to the lens, so it is as wide from every side.
func _solid_arrow(apex: Vector3, dir: Vector3, near: float, far: float, color: Color) -> void:
	var from := apex + dir * near
	var tip := apex + dir * far
	var side := _lens_side(from.lerp(tip, 0.5), dir)
	var neck := tip - dir * minf(HEAD.x, far - near)
	var dark := Color(Palette.CHARCOAL, color.a)
	_strip(from - dir * DARK_EDGE, neck, side, EDGE * 0.5 + DARK_EDGE, dark)
	_triangle(tip + dir * DARK_EDGE * 2.5, neck - dir * DARK_EDGE + side * (HEAD.y + DARK_EDGE * 1.6), neck - dir * DARK_EDGE - side * (HEAD.y + DARK_EDGE * 1.6), dark)
	_strip(from, neck, side, EDGE * 0.5, color)
	_triangle(tip, neck + side * HEAD.y, neck - side * HEAD.y, color)


# Across an arrow, as the lens sees it.
func _lens_side(at: Vector3, dir: Vector3) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var side := dir.cross(camera.global_position - at) if camera != null else Vector3.ZERO
	return side.normalized() if side.length_squared() > 0.0001 else _cone_side(dir)


# No part of the head lies within `room` of the ball or behind it, where own_mark.gdshader would cut it.
func _head_clear(shape: Dictionary, room: float) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not ball_at.is_valid():
		return true
	var dir: Vector3 = (shape["dir"] as Vector3).normalized()
	var far := float(shape["length"])
	var foot: Vector3 = shape["apex"] + Vector3.UP * LIFT
	var side := _lens_side(foot + dir * (float(shape.get("clear", 0.0)) + far) * 0.5, dir) * (HEAD.y + DARK_EDGE * 1.6)
	var neck := foot + dir * (far - HEAD.x - DARK_EDGE)
	var corners := [foot + dir * (far + DARK_EDGE * 2.5), neck + side, neck - side]
	var eye := camera.global_position
	var to_ball: Vector3 = ball_at.call() - eye
	for i in 3:
		for part in 4:
			var at: Vector3 = corners[i].lerp(corners[(i + 1) % 3], part / 4.0) - eye
			var way := at.normalized()
			var along := to_ball.dot(way)
			if at.distance_to(to_ball) < room or along > 0.0 and to_ball.distance_to(way * along) < room:
				return false
	return true


func _dashed(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var length := a.distance_to(b)
	var t := 0.0
	while t < length:
		var end := minf(length, t + DASH)
		_ribbon(a.lerp(b, t / length), a.lerp(b, end / length), width, color)
		t = end + GAP


func _circle(centre: Vector3, radius: float, width: float, color: Color, dashed: bool, sweep: float) -> void:
	var count := maxi(2, int(SEGMENTS * clampf(sweep, 0.0, 1.0)))
	var step := TAU * clampf(sweep, 0.0, 1.0) / float(count)
	for i in count:
		if dashed and i % 2 == 1:
			continue
		var a := centre + _around(step * float(i)) * radius
		var b := centre + _around(step * float(i + 1)) * radius
		_ribbon(a, b, width, color)


func _lane_outline(from: Vector3, to: Vector3, width: float, stroke: float, color: Color, dashed: bool) -> void:
	var side := _lane_side(from, to) * width * 0.5
	for pair in [[from + side, to + side], [to - side, from - side], [from - side, from + side], [to + side, to - side]]:
		if dashed:
			_dashed(pair[0], pair[1], stroke, color)
		else:
			_ribbon(pair[0], pair[1], stroke, color)


static func _lane_head(length: float) -> float:
	return clampf(length * LANE_HEAD.x, LANE_HEAD.y, LANE_HEAD.z)


# A lane with no bar across the ball's end. "from": it is aimed from the ball, begins beyond the tools and ends in a
# head. "to": it is drawn in towards the ball, the head comes to it. "laid": it lies where the ball left it, no head.
func _open_lane(from: Vector3, to: Vector3, width: float, stroke: float, color: Color, dashed: bool, open: String) -> void:
	var length := from.distance_to(to)
	var start := TOOLS if open == "from" else 0.0
	var depth := 0.0 if open == "laid" else _lane_head(length)
	# A surface with nothing in it is an error, so a lane with no room for a line leaves a point.
	var point := _draped(to)
	_triangle(point, point, point, Color(color, 0.0))
	if length < start + depth:
		return
	var dir := from.direction_to(to)
	var side := _lane_side(from, to) * width * 0.5
	var foot := from + dir * start
	var neck := to - dir * depth
	var strokes := [[foot + side, to + side, 1.0], [foot - side, to - side, 1.0]]
	if depth > 0.0:
		strokes.append_array([[neck + side, to, HEAD_STROKE], [neck - side, to, HEAD_STROKE]])
	else:
		strokes.append([to + side, to - side, 1.0])
	if open == "to":
		strokes.append([from + side, from - side, 1.0])
	for line in strokes:
		for part in _beside_ball(line[0], line[1]):
			if dashed:
				_dashed(part[0], part[1], stroke * line[2], color)
			else:
				_ribbon(part[0], part[1], stroke * line[2], color)


# The parts of a line that lie clear of the ball and its tools.
func _beside_ball(a: Vector3, b: Vector3) -> Array:
	var length := a.distance_to(b)
	if not ball_at.is_valid() or length < 0.001:
		return [[a, b]]
	var way := (b - a) / length
	var to_ball: Vector3 = ball_at.call() - a
	var along := to_ball.dot(way)
	var chord := TOOLS * TOOLS - (to_ball - way * along).length_squared()
	if chord <= 0.0:
		return [[a, b]]
	var parts := []
	var enters := along - sqrt(chord)
	var leaves := along + sqrt(chord)
	if enters > 0.0:
		parts.append([a, a + way * minf(enters, length)])
	if leaves < length:
		parts.append([a + way * maxf(leaves, 0.0), b])
	return parts


static func _lane_side(from: Vector3, to: Vector3) -> Vector3:
	var along := to - from
	along.y = 0.0
	return along.cross(Vector3.UP).normalized() if along.length_squared() > 0.0001 else Vector3.RIGHT


func _ring_ticks(centre: Vector3, radius: float, ticks: String, color: Color) -> void:
	if ticks == "":
		return
	var count := int(360.0 / TICK_STEP_DEG)
	for i in count:
		var out := _around(deg_to_rad(TICK_STEP_DEG * float(i)))
		_tick(centre + out * radius, out, ticks, color)


func _lane_ticks(from: Vector3, to: Vector3, width: float, ticks: String, color: Color) -> void:
	if ticks == "":
		return
	var side := _lane_side(from, to)
	var length := from.distance_to(to)
	var d := maxf(minf(1.0, length * 0.5), length - TICKS_END)
	while d < length:
		var at := from.lerp(to, d / length)
		_tick(at + side * width * 0.5, side, ticks, color)
		_tick(at - side * width * 0.5, -side, ticks, color)
		d += 2.0


func _tick(at: Vector3, out: Vector3, ticks: String, color: Color) -> void:
	match ticks:
		"ring":
			_cap(_draped(at + out * TICK_LEN * 0.5), 0.14, color)
		"square":
			var mid := at + out * TICK_LEN * 0.5
			var half := out * TICK_LEN * 0.3
			var side := out.cross(Vector3.UP).normalized() * TICK_LEN * 0.3
			_ribbon(mid - half - side, mid - half + side, EXTENT, color)
			_ribbon(mid - half + side, mid + half + side, EXTENT, color)
			_ribbon(mid + half + side, mid + half - side, EXTENT, color)
			_ribbon(mid + half - side, mid - half - side, EXTENT, color)
		"chevron":
			var across := out.cross(Vector3.UP).normalized() * TICK_LEN * 0.5
			var tip := at + out * TICK_LEN
			_ribbon(at + across, tip, EXTENT, color)
			_ribbon(at - across, tip, EXTENT, color)
		"lane":
			var rail := out.cross(Vector3.UP).normalized() * TICK_LEN * 0.2
			_ribbon(at + rail, at + rail + out * TICK_LEN, EXTENT, color)
			_ribbon(at - rail, at - rail + out * TICK_LEN, EXTENT, color)
		"burst":
			_ribbon(at, at + out * TICK_LEN, EXTENT, color)
		"cross":
			var mid := at + out * TICK_LEN * 0.5
			var rake := out * TICK_LEN * 0.35
			var slant := out.cross(Vector3.UP).normalized() * TICK_LEN * 0.35
			_ribbon(mid - rake - slant, mid + rake + slant, EXTENT, color)
			_ribbon(mid - rake + slant, mid + rake - slant, EXTENT, color)


func _cross(at: Vector3) -> void:
	var a := Vector3(0.6, 0.0, 0.6)
	var b := Vector3(0.6, 0.0, -0.6)
	_ribbon(at - a, at + a, EDGE * 1.5, Palette.SAND)
	_ribbon(at - b, at + b, EDGE * 1.5, Palette.SAND)
