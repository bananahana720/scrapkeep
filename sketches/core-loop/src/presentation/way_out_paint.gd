extends MeshInstance3D

const Palette := preload("res://src/core/palette.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")


# The way out on the floor: one chevron just past the warning's edge, where the ball leaves it. Nothing of it
# lies on the red. Inside, the danger mark's small chevron at the ball (ui/danger_mark.gd) points the way,
# in a crowd the rim chevron here.
const HALF_SPAN_M := 0.75
const SWEEP_M := 0.6
const STROKE_M := 0.26
const KEYLINE_M := 0.08
# From the edge to the tip: the arms with their dark outline, and the edge's own line, fit between.
const HEAD_PAST_M := 1.15
# The tip comes no closer to the ball's middle than this: the arms stay off the ball.
const HEAD_MIN_M := 2.3
# In a crowd the chevron on the floor comes up over this length of way: closer in it would cross the cockpit.
const CROWD_FROM_M := 1.9
const CROWD_FADE_M := 0.85
const RIM_REACH := 2.02
const RIM_SPAN := 0.49
const RIM_SWEEP := 0.34
const RIM_STROKE := 0.14
const LIFT_M := 0.22
# How far along the way the box reaches that a key keeps clear of while no mark gives the distance.
const AHEAD_M := 3.0
# The chevron lies whole on the surface under its tip. When a ledge runs through it, it moves on along the way in
# strides of LEDGE_STEP_M, LEDGE_TRIES at most, until all of it lies past the ledge. A spot belongs to the surface when
# it is no further than ONE_SURFACE_M off it. The surface's slope is taken over SLOPE_M to each side.
const LEDGE_STEP_M := 0.25
const LEDGE_TRIES := 9
const ONE_SURFACE_M := 0.35
const SLOPE_M := 0.25
const PRIORITY := Threat.LINE_PRIORITY + 1

# The guide draws over hostile paint, even through foreground bodies. Follow
# the displayed ball every frame, including frames between floor samples.
const PAINT_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, skip_vertex_transform;
global uniform vec4 horde_sight_ball;
varying flat vec3 ball_view;

void vertex() {
	ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	if (dot(UV, UV) > 0.0 && horde_sight_ball.w > 0.0) {
		// The rim chevron carries its ground-plane offsets in UV. Keep its
		// bearing and size even when the floor is edge-on to the camera.
		vec2 right = normalize(INV_VIEW_MATRIX[0].xz);
		vec2 ahead = vec2(right.y, -right.x);
		VERTEX = ball_view + vec3(dot(UV, right), dot(UV, ahead), 0.0) * horde_sight_ball.w;
	} else {
		VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
}

void fragment() {
	vec3 across = ball_view - VIEW * dot(ball_view, VIEW);
	float r2 = horde_sight_ball.w * horde_sight_ball.w;
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * (r2 > 0.0 ? smoothstep(1.69 * r2, 2.56 * r2, dot(across, across)) : 1.0);
}"""

var ball: Callable
var ground: Callable
# What the mark the ball is in lies on. The arrow out of it lies on the same.
var _under
var _watch
var _mesh := ImmediateMesh.new()
var _wo_accum := 0.0


func _init() -> void:
	name = "WayOutPaint"
	top_level = true
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16.0
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = PAINT_SHADER
	mat.render_priority = PRIORITY
	material_override = mat
	visible = false


func setup(watch, ball_ref: Callable, ground_ref: Callable) -> void:
	_watch = watch
	ball = ball_ref
	ground = ground_ref


func _process(delta: float) -> void:
	if _watch == null or not ball.is_valid():
		paint({}, Vector3.ZERO)
		return
	var tree := get_tree() if is_inside_tree() else null
	var horde_on := tree != null and tree.root != null and bool(tree.root.get_meta("horde_active", false))
	if horde_on and delta > 0.0:
		_wo_accum += delta
		if _wo_accum < 0.048:
			return
		_wo_accum = 0.0
	else:
		_wo_accum = 0.0
	paint({} if LandingBook.launch_leads() else _watch.escape(), ball.call(), horde_on)


func paint(escape: Dictionary, at: Vector3, crowded := false) -> void:
	var dir: Vector3 = escape.get("dir", Vector3.ZERO)
	if dir.length_squared() <= 0.0:
		if visible:
			visible = false
			_mesh.clear_surfaces()
		return
	visible = true
	_mesh.clear_surfaces()
	_under = escape.get("terrain")
	var strokes := strokes_for(at, dir, float(escape.get("metres", 0.0)), crowded)
	var fills: Array = []
	var surface := _lay(strokes, Vector3(dir.x, 0.0, dir.z).normalized())
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for stroke in strokes:
		var origin := Vector2(at.x, at.z) if stroke.get("rim", false) else Vector2.INF
		var tall := func(corners: Array[Vector3]) -> Array[float]:
			var heights: Array[float] = []
			for p in corners:
				heights.append(surface.d + surface.normal.dot(p) + LIFT_M if origin == Vector2.INF else at.y)
			return heights
		var keyline := outline(stroke)
		_tri(keyline, tall.call(keyline), Color(Palette.CHARCOAL.srgb_to_linear(), stroke["alpha"]), origin)
		var fill := _corners(stroke["from"], stroke["to"], stroke["width"], 0.0)
		fills.append([fill, tall.call(fill), Color(Palette.SAND.srgb_to_linear(), stroke["alpha"]), origin])
	for fill in fills:
		_tri(fill[0], fill[1], fill[2], fill[3])
	_mesh.surface_end()


# Moves the strokes on the floor past a ledge that runs through them, and gives the surface they lie on. Its height at x, z
# is d + normal.dot(x, 0, z): `normal` holds the rise per metre and is no unit vector.
func _lay(strokes: Array[Dictionary], way: Vector3) -> Plane:
	var on_floor := strokes.filter(func(stroke: Dictionary) -> bool: return not stroke.get("rim", false))
	if on_floor.is_empty():
		return Plane()
	var first := Plane()
	for i in LEDGE_TRIES + 1:
		var on := way * LEDGE_STEP_M * i
		var surface := _surface(on_floor[0]["to"] + on)
		if i == 0:
			first = surface
		if on_floor.all(func(stroke: Dictionary) -> bool:
				return outline(stroke).all(func(corner: Vector3) -> bool:
					var spot := corner + on
					return absf(_height(spot) - surface.d - surface.normal.dot(spot)) <= ONE_SURFACE_M)):
			for stroke: Dictionary in on_floor:
				stroke["from"] += on
				stroke["to"] += on
			return surface
	# A step beside the way goes on for longer: the chevron stays where it was, still whole.
	return first


func _surface(tip: Vector3) -> Plane:
	var height := _height(tip)
	var rise := Vector3(_rise(tip, Vector3.RIGHT, height), 0.0, _rise(tip, Vector3.BACK, height))
	return Plane(rise, height - rise.dot(tip))


# The rise per metre along `axis`: the gentler of the two sides, because a ledge close by is no slope.
func _rise(tip: Vector3, axis: Vector3, height: float) -> float:
	var ahead := (_height(tip + axis * SLOPE_M) - height) / SLOPE_M
	var behind := (height - _height(tip - axis * SLOPE_M)) / SLOPE_M
	return ahead if absf(ahead) < absf(behind) else behind


static func strokes_for(at: Vector3, dir: Vector3, metres: float, crowded := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var way := Vector3(dir.x, 0.0, dir.z).normalized()
	var side := Vector3(-way.z, 0.0, way.x)
	var foot := Vector3(at.x, 0.0, at.z)
	var alpha := clampf((metres - CROWD_FROM_M) / CROWD_FADE_M, 0.0, 1.0) if crowded else 1.0
	if alpha > 0.0:
		var head := foot + way * maxf(metres + HEAD_PAST_M, HEAD_MIN_M)
		for arm in [side, -side]:
			out.append({"from": head - way * SWEEP_M + arm * HALF_SPAN_M, "to": head, "width": STROKE_M, "alpha": alpha})
	if crowded:
		var tip := foot + way * RIM_REACH
		for arm in [side, -side]:
			out.append({"from": tip - way * RIM_SWEEP + arm * RIM_SPAN, "to": tip,
				"width": RIM_STROKE, "alpha": 0.92, "rim": true})
	return out


# What the chevron covers on the screen, reckoned and not looked up: a mark that is a tick old has not painted it yet.
# With no mark the arrows of a stopped ball's way out (stop_warning.gd) stand there, from the ball on.
func box_of(cam: Camera3D, at: Vector3, dir: Vector3, escape: Dictionary) -> Rect2:
	_under = escape.get("terrain")
	var box := Rect2()
	for metres: float in ([float(escape["metres"])] if escape.has("metres") else [0.0, AHEAD_M]):
		for stroke in strokes_for(at, dir, metres):
			for corner in outline(stroke):
				var spot := Vector3(corner.x, _height(corner) + LIFT_M, corner.z)
				if cam.is_position_behind(spot):
					continue
				var on := cam.unproject_position(spot)
				box = box.expand(on) if box.has_area() else Rect2(on, Vector2.ONE)
	return box


# The painted area of a stroke, its dark outline included.
static func outline(stroke: Dictionary) -> Array[Vector3]:
	return _corners(stroke["from"], stroke["to"], stroke["width"] + KEYLINE_M * 2.0, KEYLINE_M)


static func _corners(from: Vector3, to: Vector3, width: float, cap: float) -> Array[Vector3]:
	var along := (to - from).normalized()
	from -= along * cap
	to += along * cap
	var across := Vector3(-along.z, 0.0, along.x) * width * 0.5
	return [from - across, from + across, to + across, to - across]


func _tri(corners: Array[Vector3], heights: Array[float], color: Color, origin: Vector2) -> void:
	for index in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = corners[index]
		_mesh.surface_set_uv(Vector2(p.x, p.z) - origin if origin != Vector2.INF else Vector2.ZERO)
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(Vector3(p.x, heights[index], p.z))


func _height(p: Vector3) -> float:
	if is_instance_valid(_under):
		return Telegraph.ground_under(_under, p)
	if ground.is_valid():
		return float(ground.call(p.x, p.z))
	return ball.call().y if ball.is_valid() else 0.0
