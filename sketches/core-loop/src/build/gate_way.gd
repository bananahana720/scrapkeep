extends MultiMeshInstance3D

# For a player who does not know where the gates stand: chevrons on the ground light up one after another, from the ball
# to the gate the goal lamp marks. When the last one is lit the gate calls. Then they go out, and the next run starts
# where the ball is by then. A ball that is already on its way there, or nearly there, gets none. Where rock stands
# between, they lead round it.
# They lie flat, nobody can touch them, and they move neither ball nor camera.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const WayRound := preload("res://src/build/way_round.gd")

# The light has reached the gate.
signal arrived(at: Vector3)

const FIRST_M := 3.0
const APART_M := 4.0
const MOST := 32
const RUN_MS := 60.0
const RUN_LEAST_S := 0.6
const RUN_MOST_S := 1.5
const STAY_S := 0.5
const FADE_S := 0.4
const REST_S := 0.9
const LIGHT_S := 0.12
# Nearer than this, or rolling there at least this fast and this straight, the ball needs no way shown.
const NEAR_M := 14.0
const CLOSES_MS := 6.0
const STRAIGHT := 0.8
# Ground so far off the line between ball and gate is a pit or a rock beside the way.
const OFF_LINE_M := 9.0
const LIFT_M := 0.09
# A way round that was found holds as long as the ball stays this near to where it began.
const HOLDS_M := 3.0
const LIGHT_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ALPHA = COLOR.a;
}"""

var _ground := Callable()
var _blocked := Callable()
var _round: WayRound
var _to := Vector3.INF
var _clock := 0.0
var _run_s := 0.0
var _runs := false
var _called := false
var _rest_s := 0.0
var _spots: Array[Vector3] = []


func _init() -> void:
	name = "GateWay"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _chevron()
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	var light := ShaderMaterial.new()
	light.shader = Shader.new()
	light.shader.code = LIGHT_SHADER
	material_override = light


# `ground` tells the height at x, z, and `blocked` whether something stands in a ball's way between two places on it.
func setup(ground: Callable, blocked := Callable()) -> void:
	_ground = ground
	_blocked = blocked


func stop() -> void:
	_rest_s = 0.0
	_round = null
	_put_out()


func _put_out() -> void:
	_runs = false
	_spots = []
	multimesh.visible_instance_count = 0


# The spots of the run that is lit now, from the ball to the gate.
func spots() -> Array[Vector3]:
	return _spots


func step(ball: Vector3, velocity: Vector3, gate: Vector3, delta: float) -> void:
	if _runs:
		_clock += delta
		_paint()
		if _clock >= _run_s and not _called:
			_called = true
			arrived.emit(_to)
		if _clock >= _run_s + STAY_S + FADE_S:
			_put_out()
			_rest_s = REST_S
		return
	_rest_s = maxf(0.0, _rest_s - delta)
	if _rest_s > 0.0 or not needed(ball, velocity, gate):
		return
	var way := _way_to(ball, gate)
	if not way.is_empty():
		_lay(way)


# The corners of the way from the ball to the gate; empty while it is still looked for. Straight where nothing leads there.
func _way_to(ball: Vector3, gate: Vector3) -> Array[Vector3]:
	var straight: Array[Vector3] = [ball, gate]
	if not _blocked.is_valid():
		return straight
	if _round == null or gate != _to or _round.from().distance_to(ball) > HOLDS_M:
		_to = gate
		_round = WayRound.new(_ground, _blocked, ball, gate)
	_round.step()
	if not _round.done:
		return []
	return straight if _round.corners.is_empty() else _round.corners


static func needed(ball: Vector3, velocity: Vector3, gate: Vector3) -> bool:
	var way := (gate - ball) * Vector3(1.0, 0.0, 1.0)
	var roll := velocity * Vector3(1.0, 0.0, 1.0)
	if way.length() < NEAR_M:
		return false
	return roll.length() < CLOSES_MS or roll.normalized().dot(way.normalized()) < STRAIGHT


func _lay(corners: Array[Vector3]) -> void:
	var long := 0.0
	for i in corners.size() - 1:
		long += _flat(corners[i], corners[i + 1]).length()
	var apart := maxf(APART_M, (long - FIRST_M) / MOST)
	_spots = []
	var gone := FIRST_M
	var box := AABB(corners[0], Vector3.ZERO)
	for i in corners.size() - 1:
		var leg := _flat(corners[i], corners[i + 1])
		var way := leg.normalized()
		while gone < leg.length() and _spots.size() < MOST:
			var at := corners[i] + way * gone
			at.y = _ground.call(at.x, at.z)
			if absf(at.y - lerpf(corners[i].y, corners[i + 1].y, gone / leg.length())) < OFF_LINE_M:
				var up := _rise(at, way).cross(_rise(at, way.cross(Vector3.UP))) * -1.0
				multimesh.set_instance_transform(_spots.size(), Transform3D(Basis.looking_at(_rise(at, way), up), at + Vector3.UP * LIFT_M))
				_spots.append(at)
			gone += apart
		gone -= leg.length()
		box = box.expand(corners[i + 1])
	_to = corners[-1]
	_clock = 0.0
	_run_s = clampf(long / RUN_MS, RUN_LEAST_S, RUN_MOST_S)
	_called = false
	_runs = true
	multimesh.visible_instance_count = _spots.size()
	multimesh.custom_aabb = box.grow(OFF_LINE_M + 4.0)
	_paint()


static func _flat(from: Vector3, to: Vector3) -> Vector3:
	return (to - from) * Vector3(1.0, 0.0, 1.0)


# One metre that way along the ground.
func _rise(at: Vector3, way: Vector3) -> Vector3:
	var there := at + way
	return Vector3(way.x, float(_ground.call(there.x, there.z)) - at.y, way.z)


func _paint() -> void:
	var n := _spots.size()
	var out := clampf(1.0 - (_clock - _run_s - STAY_S) / FADE_S, 0.0, 1.0)
	for i in n:
		var due := 0.0 if MotionPrefs.reduced_motion else _run_s * i / maxi(1, n - 1)
		multimesh.set_instance_color(i, Color(1.0, 1.0, 1.0, out * clampf((_clock - due) / LIGHT_S, 0.0, 1.0)))


# A flat arrowhead that points to -z, amber on a dark edge: it reads on sand and on wet stone, and without its colour.
static func _chevron() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer: Array in [[0.34, 0.0, Color(0.09, 0.07, 0.05)], [0.2, 0.02, Palette.AMBER]]:
		var half: float = layer[0]
		for side: float in [-1.0, 1.0]:
			var tip := Vector3(0.0, layer[1], -0.7)
			var end := Vector3(side * 1.0, layer[1], 0.35)
			var back := Vector3(0.0, 0.0, half * 1.4)
			st.set_color(layer[2])
			for p: Vector3 in [tip - back, end - back, end + back, tip - back, end + back, tip + back]:
				st.add_vertex(p)
	return st.commit()
