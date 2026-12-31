extends Node3D

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")


const POOL := 4
const LIFE := 0.18
## The middle of the burst and the combo ring is left open, as a share of the mark, so the machine shows.
const BURST_HOLE := 0.36
const RING_HOLE := 0.74
const CARD_LIFE := 0.9
const FUSION_LIFE := 0.3
const SHOCKWAVE_LIFE := 0.3
const POP := 0.16
const OVERSHOOT := 1.05
const FUSION_OVERSHOOT := 1.08
const SPIN := 1.6
const CARD_TILT := 0.21
const RENDER_PRIORITY := 0
const HEAT := 0.8
## No mark is wider than this share of the picture's height, near or far.
const SCREEN_CAP := 0.2

const MODE_BURST := 0
const MODE_CARD := 1
const MODE_FUSION := 2
const MODE_SHOCKWAVE := 3

const _SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
#include "res://assets/shaders/horde_effects.gdshaderinc"
varying vec3 stamp_view;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 accent : source_color = vec4(1.0);
uniform float alpha = 1.0;
uniform float heat = 0.0;
uniform float turn = 0.0;
uniform float punch = 0.0;
uniform float progress = 0.0;
uniform int mode = 0;
uniform int style = 0;
uniform float burst_hole = 0.58;
uniform float ring_hole = 0.74;
uniform vec3 INK : source_color;
uniform vec3 LEDGER : source_color;
uniform vec3 RUST : source_color;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

float halftone(vec2 p, float freq) {
	vec2 cell = fract(p * freq) - 0.5;
	return step(length(cell), 0.24);
}

void vertex() {
	float c = cos(turn);
	float s = sin(turn);
	vec2 v = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	float k = length(MODEL_MATRIX[0].xyz);
	vec3 world = MODEL_MATRIX[3].xyz + (INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y) * k;
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	stamp_view = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(stamp_view, 1.0);
}

// A machine bursts: light runs outward in thin rays of uneven length, and a ring of soot opens behind it.
// Nothing here has an outline: the rays are hot in the middle and thin out to nothing.
vec4 rays(vec2 p, float count, float seed, float thick, vec3 hot, vec3 cool) {
	float r = length(p);
	float s = (atan(p.y, p.x) / 6.28318 + 0.5) * count;
	vec4 sum = vec4(0.0);
	for (float n = -1.0; n < 1.5; n += 1.0) {
		float i = mod(floor(s) + n, count);
		float own = hash(i + seed);
		float mid = floor(s) + n + 0.5 + (hash(i + seed + 40.0) - 0.5) * 0.8;
		float reach = mix(0.52, 1.0, own * own);
		float run = 1.0 - pow(1.0 - clamp(progress * mix(1.7, 1.1, own), 0.0, 1.0), 2.5);
		float head = mix(burst_hole + 0.06, reach, run);
		float tail = mix(burst_hole, reach * 0.94, pow(progress, 1.4));
		float along = clamp((r - tail) / max(0.02, head - tail), 0.0, 1.0);
		float off = abs(s - mid) / count * 6.28318 * r;
		float width = thick * mix(0.6, 1.4, hash(i + seed + 90.0)) * (1.0 - 0.75 * along);
		float body = (1.0 - smoothstep(width * 0.35, width, off)) * step(tail, r) * step(r, head) * smoothstep(0.0, 0.2, along + 0.05);
		float glow = (1.0 - smoothstep(0.0, width * 4.0, off)) * step(tail, r) * step(r, head) * 0.30;
		vec3 colour = mix(cool, hot, body * (1.0 - 0.55 * along) * (1.0 - 0.6 * progress));
		float a = max(body, glow);
		sum = a > sum.a ? vec4(colour, a) : sum;
	}
	return sum;
}

vec4 burst(vec2 p) {
	float r = length(p);
	if (r < burst_hole * 0.9) {
		return vec4(0.0);
	}
	vec4 lit = rays(p, mix(11.0, 17.0, punch), 3.0, 0.080 + 0.020 * punch, mix(tint.rgb * 1.6, vec3(2.4), 0.45), tint.rgb * 1.25);
	float front = mix(burst_hole, 0.94, 1.0 - pow(1.0 - progress, 2.0));
	float lump = 0.05 * sin(atan(p.y, p.x) * 7.0 + 2.0) + 0.03 * sin(atan(p.y, p.x) * 17.0);
	float soot = (1.0 - smoothstep(0.0, 0.17, abs(r - front + 0.10 + lump))) * 0.55 * (1.0 - progress) * smoothstep(burst_hole * 0.9, burst_hole * 1.1, r);
	float flash = (1.0 - smoothstep(0.0, 0.30, r - burst_hole)) * smoothstep(burst_hole * 0.9, burst_hole, r) * heat * 0.8;
	vec4 c = vec4(INK, soot);
	// The blow itself: one bright torn edge that runs ahead of the soot.
	float a = atan(p.y, p.x);
	float torn = 0.022 * sin(a * 9.0 + 1.0) + 0.014 * sin(a * 23.0);
	float lip = (1.0 - smoothstep(0.0, mix(0.075, 0.02, progress), abs(r - front - torn))) * (1.0 - progress * progress);
	c = mix(c, vec4(mix(tint.rgb * 1.3, vec3(2.0), 0.45 * lip), 1.0), lip * 0.9);
	c = mix(c, vec4(mix(tint.rgb * 1.3, vec3(2.0), 0.5), 1.0), flash);
	return vec4(mix(c.rgb, lit.rgb, lit.a), max(c.a, lit.a));
}

vec4 card(vec2 p) {
	vec2 q = abs(p) - vec2(0.92, 0.6);
	if (q.x > 0.0 || q.y > 0.0) {
		return vec4(0.0);
	}
	vec3 paper = LEDGER;
	paper = mix(paper, INK, 0.14 * halftone(p, 9.0) * step(0.22, p.x - p.y));
	paper = mix(paper, INK, 0.35 * step(abs(fract(p.y * 4.5) - 0.5), 0.05) * step(p.y, 0.3));
	float ring_d = length(p - vec2(0.38, -0.2));
	float stamp = step(ring_d, 0.31) * step(0.18, ring_d);
	float bar_a = step(abs(p.y + 0.15), 0.032) * step(abs(p.x - 0.38), 0.36);
	float bar_b = step(abs(p.y + 0.25), 0.032) * step(abs(p.x - 0.38), 0.36);
	paper = mix(paper, RUST, clamp(stamp + bar_a + bar_b, 0.0, 1.0));
	paper = mix(paper, INK, step(length(p - vec2(-0.7, 0.38)), 0.08));
	paper = mix(paper, tint.rgb, step(0.42, p.y) * step(-0.55, p.x) * step(p.x, 0.78));
	return vec4(mix(paper, INK, step(-0.09, max(q.x, q.y))), 1.0);
}

// Two effects join: two sets of rays in their two colours, and one ring that they push open.
vec4 fusion(vec2 p) {
	float r = length(p);
	float count = 11.0 + 2.0 * float(style);
	vec4 first = rays(p, count, float(style) * 7.0, 0.048, vec3(2.3), tint.rgb * 1.3);
	vec4 second = rays(p, count + 5.0, float(style) * 7.0 + 31.0, 0.034, vec3(2.0), accent.rgb * 1.2);
	float a = atan(p.y, p.x);
	// The ring is air pushed open: uneven, and it breaks up as it thins.
	float torn = 0.030 * sin(a * 5.0 + float(style)) + 0.018 * sin(a * 13.0 + 2.0);
	float front = mix(ring_hole, 0.93, 1.0 - pow(1.0 - progress, 2.0)) + torn * progress;
	float gaps = smoothstep(progress * 1.1 - 0.25, progress * 1.1 + 0.25, 0.5 + 0.3 * sin(a * 7.0 + 1.0) + 0.2 * sin(a * 17.0));
	float ring = (1.0 - smoothstep(0.0, mix(0.10, 0.05, progress), abs(r - front))) * gaps;
	vec4 c = vec4(mix(tint.rgb * 1.2, vec3(2.0), ring * heat), ring * 0.6 * step(burst_hole, r));
	c = mix(c, vec4(second.rgb, max(c.a, second.a)), second.a);
	return mix(c, vec4(first.rgb, max(c.a, first.a)), first.a);
}

// The air itself: a thin bright front with a soft body behind it, torn where the ground is rough.
vec4 shockwave(vec2 p) {
	float r = length(p);
	float a = atan(p.y, p.x);
	float torn = 0.012 * sin(a * 23.0 + 1.0) + 0.018 * sin(a * 9.0) + 0.010 * sin(a * 41.0);
	float front = mix(0.38, 0.93, progress) + torn;
	float lip = 1.0 - smoothstep(0.0, mix(0.035, 0.012, progress), abs(r - front));
	float body = smoothstep(front - mix(0.26, 0.12, progress), front, r) * step(r, front);
	vec3 colour = mix(mix(accent.rgb, tint.rgb * 1.2, 0.6), vec3(2.0), lip * (0.35 + 0.65 * heat));
	return vec4(colour, max(lip * 0.85, body * body * 0.38));
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	vec4 c = burst(p);
	if (mode == 1) {
		c = card(p);
	} else if (mode == 2) {
		c = fusion(p);
	} else if (mode == 3) {
		c = shockwave(p);
	}
	if (c.a <= 0.0) {
		discard;
	}
	ALBEDO = c.rgb;
	// No mark is drawn over the ball.
	float clear = horde_sight_ball.w > 0.0 && horde_ball_view.z < 0.0 ? rim_coverage(stamp_view, horde_ball_view, horde_sight_ball.w) : 1.0;
	ALPHA = alpha * clear * c.a;
}
"""

var reduced_motion := false
var spawned := {"burst": 0, "card": 0, "fusion": 0, "shockwave": 0, "shift_over": 0}

static var _shared_shader_cache: Shader
var _slots: Array = []
var _next := 0


static func _shared_shader() -> Shader:
	if _shared_shader_cache == null:
		_shared_shader_cache = Shader.new()
		_shared_shader_cache.code = _SHADER
	return _shared_shader_cache


static func reset_for_tests() -> void:
	_shared_shader_cache = null


func _init() -> void:
	name = "KillMark"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var shader := _shared_shader()
	for i in POOL + 1:
		var node := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		node.mesh = quad
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.render_priority = RENDER_PRIORITY
		mat.set_shader_parameter("INK", Palette.CHARCOAL)
		mat.set_shader_parameter("LEDGER", Palette.LEDGER)
		mat.set_shader_parameter("RUST", Palette.RUST)
		mat.set_shader_parameter("accent", Palette.LEDGER_CREAM)
		mat.set_shader_parameter("burst_hole", BURST_HOLE)
		mat.set_shader_parameter("ring_hole", RING_HOLE)
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.top_level = true
		node.extra_cull_margin = 2.0
		node.visible = false
		add_child(node)
		_slots.append({"node": node, "mat": mat, "t": 1.0, "life": LIFE, "size": 1.0, "mode": 0, "seed": 0.0,
			"alpha": 1.0, "style": 0, "punch": 0.0})


func _bump_spawned(key: String) -> void:
	spawned[key] = int(spawned.get(key, 0)) + 1


func fire(at: Vector3, size: float, tint: Color, governed := Vector3.ONE, punch := 0.0) -> void:
	var slot: Dictionary = _slots[_next]
	_next = (_next + 1) % POOL
	_start(slot, at, size * governed.y, tint, LIFE * governed.z, MODE_BURST, governed.x,
		Palette.LEDGER_CREAM, 0, clampf(punch, 0.0, 1.0))
	_bump_spawned("burst")


func card(at: Vector3, size := 1.6, tint := Palette.LEDGER) -> void:
	_start(_slots[POOL], at, size, tint, CARD_LIFE, MODE_CARD, 1.0, Palette.RUST, 0, 0.0)
	_bump_spawned("card")


func shift_over(at: Vector3, size := 1.85, tint := Palette.AMBER, governed := Vector3.ONE) -> void:
	fire(at, size * 1.15, tint, governed, 1.0)
	_start(_slots[POOL], at + Vector3.UP * 0.45, size * governed.y, tint, CARD_LIFE * governed.z,
		MODE_CARD, governed.x, Palette.RUST, 0, 1.0)
	_bump_spawned("card")
	_bump_spawned("shift_over")


func fusion_burst(at: Vector3, size: float, primary: Color, accent: Color, style: int, governed := Vector3.ONE) -> void:
	var slot: Dictionary = _slots[_next]
	_next = (_next + 1) % POOL
	_start(slot, at, size * governed.y, primary, FUSION_LIFE * governed.z, MODE_FUSION, governed.x,
		accent, clampi(style, 0, 5), 0.85)
	_bump_spawned("fusion")


func shockwave(at: Vector3, size: float, tint: Color, accent := Palette.LEDGER_CREAM, governed := Vector3.ONE) -> void:
	var slot: Dictionary = _slots[_next]
	_next = (_next + 1) % POOL
	_start(slot, at, size * governed.y, tint, SHOCKWAVE_LIFE * governed.z, MODE_SHOCKWAVE, governed.x,
		accent, 0, 1.0)
	_bump_spawned("shockwave")


func clear() -> void:
	for slot in _slots:
		slot["t"] = 1.0
		slot["node"].visible = false


func _start(slot: Dictionary, at: Vector3, size: float, tint: Color, life: float, mode: int, alpha: float,
		accent := Palette.LEDGER_CREAM, style := 0, punch := 0.0) -> void:
	slot["t"] = 0.0
	slot["alpha"] = FlashGuard.info(alpha)
	slot["life"] = maxf(0.05, life)
	slot["size"] = size * 0.5
	slot["mode"] = mode
	slot["style"] = style
	slot["punch"] = punch
	slot["seed"] = fmod(at.x * 1.7 + at.z * 3.1, TAU)
	var node: MeshInstance3D = slot["node"]
	node.global_position = at
	node.visible = true
	var mat: ShaderMaterial = slot["mat"]
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("accent", accent)
	mat.set_shader_parameter("mode", mode)
	mat.set_shader_parameter("style", style)
	mat.set_shader_parameter("punch", punch)
	_draw(slot)


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	for slot in _slots:
		if slot["t"] >= 1.0:
			continue
		slot["t"] = minf(1.0, slot["t"] + delta / slot["life"])
		if slot["t"] >= 1.0:
			slot["node"].visible = false
		else:
			_draw(slot)


static func shape_at(t: float, mode: int, still := false) -> Dictionary:
	if mode == MODE_CARD:
		var card_grow := 1.0 if still else lerpf(1.6, 1.0, minf(t / 0.12, 1.0))
		return {"scale": card_grow, "heat": 0.0, "alpha": 1.0 if t < 0.7 else 1.0 - (t - 0.7) / 0.3}
	if mode == MODE_FUSION:
		var f_top := 1.0 if still else FUSION_OVERSHOOT
		var f_grow := f_top * ease(t / POP, 0.35) if t < POP else lerpf(f_top, 1.0, ease((t - POP) / (1.0 - POP), 0.5))
		return {"scale": f_grow, "heat": FlashGuard.whiten(HEAT) * maxf(0.0, 1.0 - t / POP),
			"alpha": 1.0 if t < 0.5 else 1.0 - (t - 0.5) / 0.5}
	if mode == MODE_SHOCKWAVE:
		var s_grow := lerpf(0.7, 1.1, t) if still else lerpf(0.45, 1.35, ease(t, 0.3))
		return {"scale": s_grow, "heat": FlashGuard.whiten(HEAT * 0.7) * maxf(0.0, 1.0 - t / 0.25),
			"alpha": 1.0 if t < 0.35 else 1.0 - (t - 0.35) / 0.65}
	var top := 1.0 if still else OVERSHOOT
	var grow := top * ease(t / POP, 0.4) if t < POP else lerpf(top, 1.0, ease((t - POP) / (1.0 - POP), 0.5))
	return {"scale": grow, "heat": FlashGuard.whiten(HEAT) * maxf(0.0, 1.0 - t / POP),
		"alpha": 1.0 if t < 0.45 else 1.0 - (t - 0.45) / 0.55}


func _cap_for(node: Node3D, half_m: float) -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return 1.0
	return cap(half_m, node.global_position.distance_to(cam.global_position), cam.fov)


static func cap(half_m: float, eye_m: float, fov_deg: float) -> float:
	if half_m <= 0.0:
		return 1.0
	var view_h := 2.0 * eye_m * tan(deg_to_rad(fov_deg) * 0.5)
	return minf(1.0, SCREEN_CAP * view_h * 0.5 / half_m)


func _draw(slot: Dictionary) -> void:
	var t: float = slot["t"]
	var mode: int = slot["mode"]
	var look := shape_at(t, mode, reduced_motion)
	var node: MeshInstance3D = slot["node"]
	node.basis = Basis.IDENTITY.scaled(Vector3.ONE * slot["size"] * float(look["scale"]) * _cap_for(node, slot["size"] * float(look["scale"])))
	var mat: ShaderMaterial = slot["mat"]
	mat.set_shader_parameter("heat", look["heat"])
	mat.set_shader_parameter("alpha", float(look["alpha"]) * float(slot["alpha"]))
	mat.set_shader_parameter("progress", t)
	var spin_mult := 0.0 if reduced_motion else (1.4 if mode == MODE_FUSION else (0.5 if mode == MODE_SHOCKWAVE else 1.0))
	mat.set_shader_parameter("turn", (CARD_TILT if mode == MODE_CARD else slot["seed"] + SPIN * spin_mult * t))


static func warm_views() -> Array[Node3D]:
	var shader := _shared_shader()
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = RENDER_PRIORITY
	mat.set_shader_parameter("INK", Palette.CHARCOAL)
	mat.set_shader_parameter("LEDGER", Palette.LEDGER)
	mat.set_shader_parameter("RUST", Palette.RUST)
	mat.set_shader_parameter("accent", Palette.LEDGER_CREAM)
	mat.set_shader_parameter("alpha", 0.01)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.1, 0.1)
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return [node]
