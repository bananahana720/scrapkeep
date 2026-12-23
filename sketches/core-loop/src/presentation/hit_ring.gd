extends Node3D
# The burst a machine wears when it is hit: a ring around it, open in the middle, so the machine is
# seen while it breaks or flies. Its strength is its width and thickness (ImpactLook.CONTACT). A gun
# round's ring is a small one at the point of impact. A thin ring running out ahead of the blow's own
# means the ball's blow landed on the beat (in brass: the third machine of a pin streak): the shape
# says it, not the light.
# One machine wears the full ring: while it lives only a harder hit takes it over. In a crowd up to two
# more machines wear a thin one each, the hardest hits first, so a flurry never piles up past three.
# A thin one beside the full ring is always cream: amber there is the goal lamp's and the hook's.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")

const BRIGHT_S := 0.12
const GONE_S := 0.3
const GROW_S := 0.05
const START_SHARE := 0.82
const DEFAULT_RADIUS_M := 0.7
## A tall machine widens its ring by this share of its half height, so the ring clears its head.
const TALL_SHARE := 0.8
const PRIORITY := 0
## The beat's thin ring: it starts this share of the blow ring's width, outside it, opens to the
## second share, fast at first, and is gone before the blow ring is.
const RUNNER_FROM := 1.15
const RUNNER_TO := 1.5
const RUNNER_GONE_S := 0.25
const RUNNER_BAND := 0.07
## The other machines of a crowd that wear a ring at the same time, a thin one.
const SIDE_COUNT := 2

const _SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 ink : source_color = vec3(0.14, 0.16, 0.16);
uniform float band = 0.1;
uniform float alpha = 1.0;
uniform float heat = 0.0;
uniform float pull = 0.0;
varying vec3 ring_view;

void vertex() {
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	// Drawn toward the eye along its own ray, same size on screen, so the ground and the machine do not cut it.
	float near = 1.0 - min(0.5, pull / max(0.01, -centre.z));
	ring_view = (centre + vec3(VERTEX.xy * length(MODEL_MATRIX[0].xyz), 0.0)) * near;
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(ring_view, 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float aa = max(fwidth(r), 0.004);
	float inner = 1.0 - band;
	float cover = smoothstep(inner - aa, inner, r) * (1.0 - smoothstep(1.0 - aa, 1.0, r));
	if (cover <= 0.0) {
		discard;
	}
	float keyline = min(band * 0.22, 0.022);
	float edge = max(1.0 - smoothstep(inner + keyline, inner + keyline + aa, r), smoothstep(1.0 - keyline - aa, 1.0 - keyline, r));
	ALBEDO = mix(mix(tint.rgb, vec3(1.0), heat), ink, edge);
	ALPHA = alpha * cover * horde_coverage(ring_view, horde_ball_view);
}
"""

class Beside:
	var node: MeshInstance3D
	var mat: ShaderMaterial
	var age := GONE_S
	var rank := -1
	var outer_m := 0.0
	var peak := 1.0
	var follow: WeakRef
	var offset := Vector3.ZERO


var reduced_motion := false

var _node: MeshInstance3D
var _mat: ShaderMaterial
var _runner: MeshInstance3D
var _runner_mat: ShaderMaterial
var _doubled := false
var _age := GONE_S
var _rank := -1
var _outer_m := 0.0
var _peak := 1.0
var _follow: WeakRef
var _offset := Vector3.ZERO
var _sides: Array[Beside] = []


static var _shader_cache: Shader


static func _shader() -> Shader:
	if _shader_cache == null:
		_shader_cache = Shader.new()
		_shader_cache.code = _SHADER
	return _shader_cache


static func reset_for_tests() -> void:
	_shader_cache = null


static func _make_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _shader()
	mat.render_priority = PRIORITY
	mat.set_shader_parameter("ink", Palette.CHARCOAL)
	return mat


static func _make_view(side_m: float, mat: ShaderMaterial) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(side_m, side_m)
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func warm_views() -> Array[Node3D]:
	var mat := _make_material()
	mat.set_shader_parameter("alpha", 0.01)
	return [_make_view(0.1, mat)]


static func half_width(target: Node3D) -> float:
	if target == null:
		return DEFAULT_RADIUS_M
	var radius = target.get("radius")
	var half := float(radius) if radius != null and float(radius) > 0.0 else DEFAULT_RADIUS_M
	var tall = target.get("half_height")
	return maxf(half, float(tall) * TALL_SHARE) if tall != null else half


func _init() -> void:
	name = "HitRing"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mat = _make_material()
	_node = _make_ring(_mat)
	_runner_mat = _make_material()
	_runner_mat.set_shader_parameter("band", RUNNER_BAND)
	_runner = _make_ring(_runner_mat)
	for i in SIDE_COUNT:
		var side := Beside.new()
		side.mat = _make_material()
		side.mat.set_shader_parameter("band", RUNNER_BAND)
		side.node = _make_ring(side.mat)
		_sides.append(side)


func _make_ring(mat: ShaderMaterial) -> MeshInstance3D:
	var node := _make_view(1.0, mat)
	node.top_level = true
	node.extra_cull_margin = 4.0
	node.visible = false
	add_child(node)
	return node


func _ready() -> void:
	set_process(false)


## `beat` is an ImpactLook.CONTACT row, `at` the point struck. Returns false where no ring went up:
## `target` already wears one at least as hard, or three harder hits are up.
func show_on(target: Node3D, beat: Dictionary, tint: Color, governed_alpha := 1.0, at := Vector3.INF) -> bool:
	var rank := int(beat.rank)
	var half := half_width(target)
	var outer := half * 2.0 * float(beat.width)
	var offset := at - target.global_position if beat.get("at_contact", false) and at.is_finite() else Vector3.ZERO
	var wears: bool = live() and _follow.get_ref() == target
	if live() and rank <= _rank:
		return not wears and _put_aside(target, rank, outer, FlashGuard.info(governed_alpha), offset)
	if live() and not wears:
		_demote()
	for side in _sides:
		if side.follow != null and side.follow.get_ref() == target:
			_drop(side)
	_rank = rank
	_age = 0.0
	_doubled = false
	_runner.visible = false
	_follow = weakref(target)
	_outer_m = outer
	_peak = FlashGuard.info(governed_alpha)
	_mat.set_shader_parameter("tint", Color(tint, 1.0))
	_mat.set_shader_parameter("band", float(beat.band))
	_mat.set_shader_parameter("pull", half * 1.4)
	_offset = offset
	_node.global_position = target.global_position + _offset
	_node.visible = true
	set_process(true)
	_draw()
	return true


## The full ring's machine keeps a thin one, for the rest of its time, when a harder hit takes the ring.
func _demote() -> void:
	var target: Node3D = _follow.get_ref()
	if target != null and target.is_inside_tree():
		_put_aside(target, _rank, _outer_m, _peak, _offset, _age)


## A thin ring on `target`, in a free place or the lightest hit's.
func _put_aside(target: Node3D, rank: int, outer: float, peak: float, offset: Vector3, age := 0.0) -> bool:
	var place: Beside = null
	for side in _sides:
		if side.follow != null and side.follow.get_ref() == target:
			place = side
			break
		if place == null or side.rank < place.rank:
			place = side
	if rank <= place.rank:
		return false
	place.rank = rank
	place.age = age
	place.outer_m = outer
	place.peak = peak
	place.follow = weakref(target)
	place.offset = offset
	place.mat.set_shader_parameter("tint", Color(Palette.LEDGER_CREAM, 1.0))
	place.mat.set_shader_parameter("pull", half_width(target) * 1.4)
	place.node.global_position = target.global_position + offset
	place.node.visible = true
	set_process(true)
	_draw_beside(place)
	return true


## The blow's ring round `target` and a thin one running ahead of it. A ring `target` already wears
## stays as wide and thick as it is; otherwise `beat`'s takes the ring, unless a harder hit elsewhere
## still has it.
func double(target: Node3D, beat: Dictionary, tint: Color, governed_alpha := 1.0) -> bool:
	var its_own: bool = live() and _follow.get_ref() == target and _offset == Vector3.ZERO
	if not its_own:
		if live() and _rank > int(beat.rank):
			return false
		if live() and _follow.get_ref() != target:
			_demote()
		_drop_full()
		show_on(target, beat, tint, governed_alpha)
	_rank = maxi(_rank, int(beat.rank))
	_doubled = true
	_age = 0.0
	for mat: ShaderMaterial in [_mat, _runner_mat]:
		mat.set_shader_parameter("tint", Color(tint, 1.0))
		mat.set_shader_parameter("pull", _mat.get_shader_parameter("pull"))
	_draw()
	return true


## A stronger mark (the kill stamp) is about to be drawn within `reach` of the ring: it takes the spot.
func release(at: Vector3, reach: float) -> void:
	if live() and _node.global_position.distance_to(at) <= reach:
		_drop_full()
	for side in _sides:
		if side.rank >= 0 and side.node.global_position.distance_to(at) <= reach:
			_drop(side)


func clear() -> void:
	_drop_full()
	for side in _sides:
		_drop(side)
	set_process(false)


func _drop(side: Beside) -> void:
	side.age = GONE_S
	side.rank = -1
	side.follow = null
	side.node.visible = false


func _drop_full() -> void:
	_age = GONE_S
	_rank = -1
	_doubled = false
	_node.visible = false
	_runner.visible = false


func live() -> bool:
	return _age < GONE_S


## How many machines wear a ring.
func count() -> int:
	return int(live()) + _sides.reduce(func(n: int, side: Beside): return n + int(side.rank >= 0), 0)


## The width of the thin ring `target` wears beside the full one.
func beside_m(target: Node3D) -> float:
	for side in _sides:
		if side.rank >= 0 and side.follow.get_ref() == target:
			return side.outer_m
	return 0.0


## The colour of the thin ring `target` wears beside the full one.
func beside_colour(target: Node3D) -> Color:
	for side in _sides:
		if side.rank >= 0 and side.follow.get_ref() == target:
			return side.mat.get_shader_parameter("tint")
	return Color(0.0, 0.0, 0.0, 0.0)


func outer_m() -> float:
	return _outer_m if live() else 0.0


## The thin ring's width as drawn, while it shows.
func runner_m() -> float:
	return _runner.basis.x.length() if live() and _runner.visible else 0.0


## How much of its radius the ring paints.
func band() -> float:
	return float(_mat.get_shader_parameter("band"))


func runner_band() -> float:
	return RUNNER_BAND


func colour() -> Color:
	return _mat.get_shader_parameter("tint")


func centre() -> Vector3:
	return _node.global_position


func alpha() -> float:
	return float(_mat.get_shader_parameter("alpha")) if live() else 0.0


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if live():
		_age += delta
		if not live():
			_drop_full()
		else:
			var target: Node3D = _follow.get_ref() if _follow != null else null
			if target != null and target.is_inside_tree() and target.visible:
				_node.global_position = target.global_position + _offset
			_draw()
	for side in _sides:
		if side.rank < 0:
			continue
		side.age += delta
		if side.age >= GONE_S:
			_drop(side)
			continue
		var target: Node3D = side.follow.get_ref()
		if target != null and target.is_inside_tree() and target.visible:
			side.node.global_position = target.global_position + side.offset
		_draw_beside(side)
	if count() == 0:
		set_process(false)


func _draw_beside(side: Beside) -> void:
	_size(side.node, side.outer_m, side.age)
	side.mat.set_shader_parameter("alpha", _fading(side.age, side.peak, GONE_S))


func _draw() -> void:
	var alpha_now := _fading(_age, _peak, GONE_S)
	_size(_node, _outer_m, _age)
	_mat.set_shader_parameter("alpha", alpha_now)
	_mat.set_shader_parameter("heat", FlashGuard.whiten(0.7) if _age < BRIGHT_S * 0.5 else 0.0)
	_runner.visible = _doubled and _age < RUNNER_GONE_S
	if _runner.visible:
		_runner.global_position = _node.global_position
		var left := 1.0 - _age / RUNNER_GONE_S
		var share := RUNNER_FROM if reduced_motion else lerpf(RUNNER_FROM, RUNNER_TO, 1.0 - left * left)
		_runner.basis = Basis.IDENTITY.scaled(Vector3.ONE * _outer_m * share)
		_runner_mat.set_shader_parameter("alpha", _fading(_age, _peak, RUNNER_GONE_S))


static func _fading(age: float, peak: float, gone_s: float) -> float:
	return peak * (1.0 - clampf((age - BRIGHT_S) / (gone_s - BRIGHT_S), 0.0, 1.0))


func _size(node: MeshInstance3D, metres: float, since: float) -> void:
	var grown := 1.0 if reduced_motion else lerpf(START_SHARE, 1.0, minf(since / GROW_S, 1.0))
	node.basis = Basis.IDENTITY.scaled(Vector3.ONE * metres * grown)
