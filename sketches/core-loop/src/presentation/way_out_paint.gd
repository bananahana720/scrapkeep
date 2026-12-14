extends MeshInstance3D

const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")


const START_M := 1.9
const SPACING_M := 1.7
const HALF_SPAN_M := 0.75
const SWEEP_M := 0.6
const STROKE_M := 0.26
const KEYLINE_M := 0.08
const MARCH_MPS := 3.4
const FADE := 0.5
const BAR_PAST_M := 0.7
const BAR_HALF_M := 1.9
const BAR_THICK_M := 0.34
const RIM_REACH := 2.02
const RIM_SPAN := 0.49
const RIM_SWEEP := 0.34
const RIM_STROKE := 0.14
const LIFT_M := 0.22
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
var _watch
var _mesh := ImmediateMesh.new()
var _clock := 0.0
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
	_clock += delta
	var tree := get_tree() if is_inside_tree() else null
	var horde_on := tree != null and tree.root != null and bool(tree.root.get_meta("horde_active", false))
	if horde_on and delta > 0.0:
		_wo_accum += delta
		if _wo_accum < 0.048:
			return
		_wo_accum = 0.0
	else:
		_wo_accum = 0.0
	paint(_watch.escape(), ball.call(), horde_on)


func paint(escape: Dictionary, at: Vector3, crowded := false) -> void:
	var dir: Vector3 = escape.get("dir", Vector3.ZERO)
	if dir.length_squared() <= 0.0:
		if visible:
			visible = false
			_mesh.clear_surfaces()
		return
	visible = true
	_mesh.clear_surfaces()
	var strokes := strokes_for(at, dir, float(escape.get("metres", 0.0)), _clock, crowded)
	var fills: Array = []
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for stroke in strokes:
		var keyline := _corners(stroke["from"], stroke["to"], stroke["width"] + KEYLINE_M * 2.0, KEYLINE_M)
		var origin := Vector2(at.x, at.z) if stroke.get("rim", false) else Vector2.INF
		var heights: Array[float] = []
		for p in keyline:
			heights.append(_height(p) + LIFT_M if origin == Vector2.INF else at.y)
		_tri(keyline, heights, Color(Palette.CHARCOAL.srgb_to_linear(), stroke["alpha"]), origin)
		fills.append([_corners(stroke["from"], stroke["to"], stroke["width"], 0.0), heights, Color(Palette.SAND.srgb_to_linear(), stroke["alpha"]), origin])
	for fill in fills:
		_tri(fill[0], fill[1], fill[2], fill[3])
	_mesh.surface_end()


static func strokes_for(at: Vector3, dir: Vector3, metres: float, clock: float, crowded := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var way := Vector3(dir.x, 0.0, dir.z).normalized()
	var side := Vector3(-way.z, 0.0, way.x)
	var foot := Vector3(at.x, 0.0, at.z)
	var shift := fposmod(clock * MARCH_MPS, SPACING_M)
	var reach := START_M - SPACING_M + shift
	while reach <= metres:
		if reach >= START_M:
			var fade_in := clampf((reach - START_M) / (SPACING_M * FADE), 0.0, 1.0)
			var fade_out := clampf((metres - reach) / (SPACING_M * FADE), 0.0, 1.0)
			var alpha := minf(fade_in, fade_out)
			if alpha > 0.0:
				var tip := foot + way * reach
				for arm in [side, -side]:
					out.append({"from": tip - way * SWEEP_M + arm * HALF_SPAN_M, "to": tip, "width": STROKE_M, "alpha": alpha})
		reach += SPACING_M
	if crowded:
		# A wide finish line can cross the cockpit on short dodges. Give
		# the escape direction a dedicated mark outside the rolling shell.
		var tip := foot + way * RIM_REACH
		for arm in [side, -side]:
			out.append({"from": tip - way * RIM_SWEEP + arm * RIM_SPAN, "to": tip,
				"width": RIM_STROKE, "alpha": 0.92, "rim": true})
		return out
	var bar := foot + way * (maxf(metres, 0.0) + BAR_PAST_M)
	out.append({"from": bar - side * BAR_HALF_M, "to": bar + side * BAR_HALF_M, "width": BAR_THICK_M, "alpha": 1.0})
	return out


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
	if ground.is_valid():
		return float(ground.call(p.x, p.z))
	return ball.call().y if ball.is_valid() else 0.0
