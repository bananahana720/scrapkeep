extends Node3D
# What a blow that counts gives off from the place it landed: the metal round it is lit for a moment, with a soft
# glow at its heart. Nothing is drawn round the machine. A harder blow's light reaches further and is stronger.
# One light at a time, and a new one at most three times a second. A harder blow, or one on the beat, takes over the
# light already burning and leaves its timing alone.
# From a shot's distance the soft light hardly shows that it hit, nor where: there sparks fly off the plate struck
# too, hard-edged, so they read apart from the soft puff of a blow that does nothing.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const BRIGHT_S := 0.08
const GONE_S := 0.26
const GAP_S := FlashGuard.MIN_PERIOD
# Metres the light stands above the point struck, where the ball does not cover it.
const LIFT_M := 0.9
# A light without a machine, this near the place struck, is the one of that blow.
const SAME_M := 2.5
## By ImpactLook.CONTACT rank: a gun round, a hit, a heavy one, a wreck. `glow` is the soft heart's width in metres.
const ROWS := [
	{"reach": 2.4, "energy": 2.0, "glow": 0.9},
	{"reach": 3.6, "energy": 3.5, "glow": 1.6},
	{"reach": 4.6, "energy": 5.0, "glow": 2.2},
	{"reach": 6.0, "energy": 7.0, "glow": 2.8},
]
const PEAK_ALPHA := 0.85
## A place struck further from the ball than this gets the mark: its width on the plate, and the least share of
## the screen's height it is ever drawn with (47 of 720 pixels).
const MARK_FAR_M := 6.0
const MARK_M := 1.3
const MARK_LEAST := 0.065
## With reduced motion the flecks stand where they are at this share of the mark's life, and only fade.
const STILL_AGE := 0.3
const BALL_CLEAR_M := Tuning.RADIUS * 1.32

const _MARK_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha = 1.0;
uniform float size_m = 1.3;
uniform float least = 0.065;
uniform float age = 0.0;
uniform float pull = 3.0;
uniform vec3 ball_world = vec3(0.0, -1000000.0, 0.0);
uniform float ball_m = 1.32;

void vertex() {
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float screen_m = 2.0 * max(0.01, -centre.z) / abs(PROJECTION_MATRIX[1][1]);
	float half_m = 0.5 * max(size_m, least * screen_m);
	vec3 ball = (VIEW_MATRIX * vec4(ball_world, 1.0)).xyz;
	if (ball.z < 0.0 && centre.z < 0.0) {
		// A place struck behind the ball on the screen is shown just above it: never over ball or pilot.
		float scale = centre.z / ball.z;
		float off = centre.x - ball.x * scale;
		float keep = ball_m * scale + half_m;
		if (length(centre.xy - ball.xy * scale) < keep) {
			centre.y = ball.y * scale + sqrt(max(0.0, keep * keep - off * off));
		}
	}
	// Drawn toward the eye along its own ray, so the machine it sits on does not cut it.
	float near = 1.0 - min(0.5, pull / max(0.01, -centre.z));
	POSITION = PROJECTION_MATRIX * vec4((centre + vec3(VERTEX.xy * 2.0 * half_m, 0.0)) * near, 1.0);
}

// Seven flecks: the angle each leaves at and how far it gets. They fly out of the point struck and drop, as metal
// thrown off a plate does; nothing stands still long enough to read as a drawn sign.
const vec2 FLECK[7] = vec2[](vec2(0.2, 0.95), vec2(1.1, 0.55), vec2(2.3, 0.85), vec2(3.4, 0.6), vec2(4.1, 0.9),
		vec2(4.9, 0.7), vec2(5.6, 0.8));

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// The hot point the flecks leave, gone by the middle of the mark's life.
	bool hot = length(p) < 0.26 * (1.0 - 2.0 * age);
	bool lit = hot;
	for (int i = 0; i < 7; i++) {
		vec2 along = vec2(cos(FLECK[i].x), sin(FLECK[i].x));
		vec2 from = p - along * FLECK[i].y * (0.3 + 0.6 * sqrt(age)) - vec2(0.0, 0.3 * age * age);
		float at = dot(from, along);
		float side = abs(from.x * along.y - from.y * along.x);
		lit = lit || (abs(at) < 0.17 && side < 0.085);
	}
	if (!lit) {
		discard;
	}
	ALBEDO = tint.rgb * (hot ? 2.2 : 1.5);
	ALPHA = alpha;
}
"""

const _SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha = 1.0;
uniform float pull = 1.2;
varying vec3 glow_view;

void vertex() {
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	// Drawn toward the eye along its own ray, same size on screen, so the plate it lies on does not cut it.
	float near = 1.0 - min(0.5, pull / max(0.01, -centre.z));
	glow_view = (centre + vec3(VERTEX.xy * length(MODEL_MATRIX[0].xyz), 0.0)) * near;
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(glow_view, 1.0);
}

void fragment() {
	float soft = 1.0 - smoothstep(0.0, 1.0, length(UV * 2.0 - 1.0));
	ALBEDO = tint.rgb;
	ALPHA = alpha * soft * soft * horde_coverage(glow_view, horde_ball_view);
}
"""

static var _shader_cache: Shader
static var _mark_shader_cache: Shader

## Where the ball is shown, for the mark. None is drawn while this is unset.
var ball_at := Callable()
var _mark: MeshInstance3D
var _mark_mat: ShaderMaterial
var _marked := false
var _lamp: OmniLight3D
var _glow: MeshInstance3D
var _mat: ShaderMaterial
var _age := GONE_S
var _since := GAP_S
var _rank := 0
var _peak := 1.0
var _follow: WeakRef
var _offset := Vector3.ZERO


static func reset_for_tests() -> void:
	_shader_cache = null
	_mark_shader_cache = null


static func _make_mark_material() -> ShaderMaterial:
	if _mark_shader_cache == null:
		_mark_shader_cache = Shader.new()
		_mark_shader_cache.code = _MARK_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _mark_shader_cache
	return mat


static func _make_material() -> ShaderMaterial:
	if _shader_cache == null:
		_shader_cache = Shader.new()
		_shader_cache.code = _SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _shader_cache
	return mat


static func _make_view(mat: ShaderMaterial) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func warm_views() -> Array[Node3D]:
	var mat := _make_material()
	mat.set_shader_parameter("alpha", 0.01)
	var mark := _make_mark_material()
	mark.set_shader_parameter("alpha", 0.01)
	return [_make_view(mat), _make_view(mark)]


func _init() -> void:
	name = "HitLight"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_lamp = OmniLight3D.new()
	_lamp.shadow_enabled = false
	_lamp.omni_attenuation = 1.2
	_lamp.visible = false
	_lamp.top_level = true
	add_child(_lamp)
	_mat = _make_material()
	_glow = _make_view(_mat)
	_glow.top_level = true
	_glow.extra_cull_margin = 4.0
	_glow.visible = false
	add_child(_glow)
	_mark_mat = _make_mark_material()
	_mark_mat.set_shader_parameter("size_m", MARK_M)
	_mark_mat.set_shader_parameter("least", MARK_LEAST)
	_mark_mat.set_shader_parameter("ball_m", BALL_CLEAR_M)
	_mark_mat.render_priority = 1
	_mark = _make_view(_mark_mat)
	_mark.top_level = true
	_mark.extra_cull_margin = 8.0
	_mark.visible = false
	add_child(_mark)


func _ready() -> void:
	set_process(_age < GONE_S or _since < GAP_S)


## Whether a light of this strength would show now: none as strong still burns, and none went up less than a third of a
## second ago.
func takes(strength: int) -> bool:
	return strength > _rank if live() else _since >= GAP_S


## `beat` is an ImpactLook.CONTACT row, `at` the point struck (the middle of `target` when unknown). Returns false
## where the blow adds nothing: a light as strong still burns, or one went up less than a third of a second ago.
func show_on(target: Node3D, beat: Dictionary, tint: Color, governed_alpha := 1.0, at := Vector3.INF) -> bool:
	var rank := int(beat.rank)
	if not takes(rank):
		return false
	if not live():
		_since = 0.0
		_age = 0.0
	_rank = rank
	_peak = FlashGuard.info(governed_alpha)
	_follow = weakref(target)
	var stands := target.global_position if target != null else at
	_offset = (at - stands if at.is_finite() else Vector3.ZERO) + Vector3.UP * LIFT_M
	_lamp.global_position = stands + _offset
	_lamp.light_color = tint
	_mat.set_shader_parameter("tint", Color(tint, 1.0))
	_mark_mat.set_shader_parameter("tint", Color(tint, 1.0))
	var struck := stands + _offset - Vector3.UP * LIFT_M
	_marked = ball_at.is_valid() and struck.distance_to(ball_at.call()) > MARK_FAR_M
	_lamp.visible = true
	_glow.visible = true
	_mark.visible = _marked
	set_process(true)
	_draw()
	return true


## The ball's blow landed on the beat, or a pin streak: the strongest light, on the one already burning on `target`
## or as a new one. With no target left the light stands `at` where it was struck.
func flare(target: Node3D, tint: Color, governed_alpha := 1.0, at := Vector3.INF) -> bool:
	var strongest := ROWS.size() - 1
	var on: Object = _follow.get_ref() if live() else null
	if live() and (on == target if on != null else at.is_finite() and centre().distance_to(at) < SAME_M):
		_rank = strongest
		_lamp.light_color = tint
		_mat.set_shader_parameter("tint", Color(tint, 1.0))
		_mark_mat.set_shader_parameter("tint", Color(tint, 1.0))
		_draw()
		return true
	return show_on(target, {"rank": strongest}, tint, governed_alpha, at if target == null else Vector3.INF)


func clear() -> void:
	_age = GONE_S
	_since = GAP_S
	_lamp.visible = false
	_glow.visible = false
	_mark.visible = false
	set_process(false)


func live() -> bool:
	return _age < GONE_S


## The rank of the light burning, -1 when none does.
func rank() -> int:
	return _rank if live() else -1


func colour() -> Color:
	return _lamp.light_color


func centre() -> Vector3:
	return _lamp.global_position


## Whether the hard mark on the plate is shown now.
func marked() -> bool:
	return live() and _marked


func mark_centre() -> Vector3:
	return _mark.global_position


func energy() -> float:
	return _lamp.light_energy if live() else 0.0


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	_since += delta
	if live():
		_age += delta
		if live():
			_draw()
		else:
			_lamp.visible = false
			_glow.visible = false
			_mark.visible = false
	if not live() and _since >= GAP_S:
		set_process(false)


func _draw() -> void:
	var row: Dictionary = ROWS[_rank]
	var left := 1.0 - clampf((_age - BRIGHT_S) / (GONE_S - BRIGHT_S), 0.0, 1.0)
	var target: Node3D = _follow.get_ref()
	if target != null and target.is_inside_tree():
		_lamp.global_position = target.global_position + _offset
	_glow.global_position = _lamp.global_position
	_mark.global_position = _lamp.global_position - Vector3.UP * LIFT_M
	if _marked and ball_at.is_valid():
		_mark_mat.set_shader_parameter("ball_world", ball_at.call())
		_mark_mat.set_shader_parameter("alpha", _peak * left)
		_mark_mat.set_shader_parameter("age", STILL_AGE if MotionPrefs.reduced_motion else _age / GONE_S)
	_lamp.omni_range = float(row.reach)
	_lamp.light_energy = float(row.energy) * _peak * left
	_glow.basis = Basis.IDENTITY.scaled(Vector3.ONE * float(row.glow))
	_mat.set_shader_parameter("alpha", PEAK_ALPHA * _peak * left)
