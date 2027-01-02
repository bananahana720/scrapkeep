extends Node3D

const InstanceBuffer := preload("res://src/core/instance_buffer.gd")
const Density := preload("res://src/presentation/density.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const Palette := preload("res://src/core/palette.gd")
const CraftedGear := preload("res://src/build/crafted_ball_gear.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const BOLT_SHADER := preload("res://assets/shaders/bolt_projectile.gdshader")

const MAX_LIVE := 64
const PRIORITY := 0
const WORLD_MASK := 1
const WIDTH := 0.2
const STREAK_SECONDS := 0.06
const MAX_STREAK := 7.0
# A bolt that met something is drawn this much longer, its head on the point of contact and its tail catching up, so
# the eye gets the whole way from muzzle to contact however fast it flew.
const SPENT_S := 0.05
const MIN_STREAK := 0.8
# How a gun's shot looks where it differs: times as wide, share as long, its own tone. "mouth" is how high over the ball
# the gun's visible mouth sits; a gun that has one shows a light there, leaves a "trail" that many metres wide from
# there to the contact, and throws light off a machine it hits, both in the tone "light". Rivet's is a slug from one of
# the two side guns, Sable's a thin line from each of her two prongs. "stay" is how long that line stands after the contact, all
# but its last moment at full strength, and then it starts where the mouths are now, for the ball has rolled on.
const LOOKS := {
	"rapid_laser": {"wide": 2.0, "long": 0.45, "tone": Palette.SAND, "mouth": 0.0, "trail": 0.16, "stay": 0.1, "light": Palette.LEDGER_CREAM},
	"arc_caster": {"mouth": 1.4, "trail": 0.07, "stay": 0.1, "light": Palette.ARC},
}
const LINES := 8
# At its thinnest a trail is this many pixels per metre of its width.
const LINE_PIXELS := 28.0
const LINE_ALPHA := 0.8
# A ribbon that turns its flat side to the eye. INSTANCE_CUSTOM.x is how much of its time is left: it goes from the
# muzzle on, so its last picture lies at the point of contact. No brighter than its tone, so it never glows. Only the
# pilot and the ball's edge are kept clear of it.
const LINE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
varying float left;
varying float along;
varying flat float off_glass;
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	left = INSTANCE_CUSTOM.x;
	off_glass = INSTANCE_CUSTOM.z;
	along = UV.y;
	vec3 way = MODEL_MATRIX[2].xyz;
	vec3 at = MODEL_MATRIX[3].xyz + way * (UV.y - 0.5);
	vec3 across = normalize(cross(way, INV_VIEW_MATRIX[3].xyz - at));
	float pixel = 2.0 * max(-(VIEW_MATRIX * vec4(at, 1.0)).z, 0.05) / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	at += across * (UV.x - 0.5) * max(length(MODEL_MATRIX[0].xyz), INSTANCE_CUSTOM.y * pixel);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = at;
}
void fragment() {
	float gone = (1.0 - left) * 0.9;
	ALBEDO = COLOR.rgb;
	float clear = shot_coverage(VERTEX, horde_ball_view);
	// A line from over the ball keeps off its glass altogether.
	clear = mix(clear, smoothstep(0.4, 1.0, clear), off_glass);
	ALPHA = COLOR.a * smoothstep(gone - 0.35, gone + 0.25, along) * clear;
}
"""
# A line with this much of its time left stands whole from end to end; at 1.0 it begins to go from the muzzle on.
const LINE_WHOLE := 1.4
# The light at a gun's mouth when it goes off. It has a smallest size on the screen, a share of its height, so it reads
# at any distance, and is never brighter than its tone, so nothing glows. What a hit lights is HitLight's.
const LIGHTS := 4
const MOUTH_S := 0.034
const MOUTH_SIZE := Vector2(0.34, 0.034)
# A light that comes sooner than this after the last is left out, so held fire never flickers faster than three times
# a second.
const LIGHT_EVERY_S := 0.34
const LIGHT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	vec3 at = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float tall = 2.0 * max(-at.z, 0.05) / abs(PROJECTION_MATRIX[1][1]);
	vec2 flat_size = vec2(1.0, 0.36) * max(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz) * tall);
	// It leans away from the ball, so the ball does not cut it in half.
	vec2 away = at.xy - horde_ball_view.xy * (at.z / min(horde_ball_view.z, -0.05));
	at.xy += (length(away) > 0.001 ? normalize(away) : vec2(0.0)) * flat_size * 0.6;
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = at + vec3((UV.x - 0.5) * 2.0 * flat_size.x, (0.5 - UV.y) * 2.0 * flat_size.y, 0.0);
}
void fragment() {
	vec2 p = abs(vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), 0.45 * (1.0 - smoothstep(0.0, 0.7, length(p))));
	ALPHA = COLOR.a * step(sqrt(p.x) * 0.35 + p.x * 0.65 + p.y, 1.0) * shot_coverage(VERTEX, horde_ball_view);
}
"""
# The ticks round the point where a shot bit: four that jump apart and fade, eight and larger for a shot let go at speed,
# in the colour of what is the player's own, edged in ink so they stand off any paint.
# The ball hides the way of a shot fired straight ahead, so this is what tells the player that it landed. Their size is
# a share of the screen's height, so they read at any distance. A shot that a machine shrugs off draws none.
const TICKS := 6
const TICK_S := 0.22
const TICK_TALL := 0.065
const TICK_FAST := 1.4
const TICK_SHARE_M := 2.0
const TICK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
varying flat vec2 state;
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	state = INSTANCE_CUSTOM.xy;
	vec3 at = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float tall = 2.0 * max(-at.z, 0.05) / abs(PROJECTION_MATRIX[1][1]);
	float half_size = length(MODEL_MATRIX[1].xyz) * tall;
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = at + vec3((UV.x - 0.5) * 2.0 * half_size, (0.5 - UV.y) * 2.0 * half_size, 0.0);
}
float mark(vec2 p, float turn, float gone, float rim) {
	p = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
	p = abs(p);
	p = p.x > p.y ? p : p.yx;
	float inner = mix(0.3, 0.62, gone);
	float edge = 0.09 * (1.0 - smoothstep(inner, 1.0, p.x) * 0.7);
	return step(inner - rim, p.x) * step(p.x, inner + 0.3 + rim) * step(p.y, edge + rim);
}
void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0;
	float gone = 1.0 - (1.0 - state.x) * (1.0 - state.x);
	float on = max(mark(p, 0.7854, gone, 0.0), state.y * mark(p, 0.0, gone, 0.0));
	float ink = max(mark(p, 0.7854, gone, 0.055), state.y * mark(p, 0.0, gone, 0.055));
	ALBEDO = COLOR.rgb * on;
	ALPHA = COLOR.a * ink * (1.0 - smoothstep(0.55, 1.0, state.x)) * shot_coverage(VERTEX, horde_ball_view);
}
"""
const ALPHA_FULL := 0.9
const ALPHA_CROWDED := 0.4
const CROWD_START := 16
const WAVE_RAMP := 6.0
const MULTI_BIT_WIDTH := 1.15
const DRAW_MERGE_M := 4.0
const RIVET_MUZZLE_SIDE_M := 1.26
const SPLIT_ANGLE_DEG := 18.0
const SPLIT_DAMAGE := 0.5
const SPLIT_REACH := 12.0
const BOUNCE_LIFT := 0.05
const MAX_EXTRA_BOUNCES := 2
const RICOCHET_HOME_REACH := 26.0
const RICOCHET_HOME_TURN := 0.75
const BOOMERANG_PAUSE_S := 0.15
const BOOMERANG_MAX_DAMAGE_MULT := 2.0
const BOOMERANG_MAX_WIDTH_MULT := 2.25
const BOOMERANG_RETURN_PIERCE := 4
const RAILGUN_MAX_BOOSTS := 2
# How far beside a low part a bolt still catches it. The round body keeps the whole width of the bolt.
const PART_EDGE := 0.1
const BOUND_SLACK := 0.01

static var reduce_flashes := false

# Where the player's gun has its mouths right now, for a gun whose line starts there. Empty when it shows none.
var gun_mouths: Callable
var on_hit: Callable
var on_shell: Callable
var on_stop: Callable
var on_world_hit: Callable
var on_bounce: Callable
var on_flight: Callable
var on_bolt_end: Callable
var peak_live := 0
var retired := 0
var fired := 0

var _bolts: Array = []
var _spent: Array = []
var _lines: MultiMesh
var _lights: Array = []
var _light_view: MultiMesh
var _ticks: Array = []
var _tick_view: MultiMesh
var _dark_for := 0.0
var _wall_ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, WORLD_MASK)
var _multimesh: MultiMesh
var _rivet_muzzle_shot := 0


static func bolt_mesh() -> ArrayMesh:
	return CraftedGear.bolt_dart_mesh()


static var _outline_shader: Shader


static func _outline_pass() -> ShaderMaterial:
	if _outline_shader == null:
		_outline_shader = Shader.new()
		_outline_shader.code = """shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, shadows_disabled, skip_vertex_transform;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec4 ink : source_color = vec4(0.022, 0.026, 0.032, 1.0);
uniform float width_px = 8.5;
uniform float width_cap = 0.16;
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_dir = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	float depth = max(-at.z, 0.05);
	float per_px = 2.0 * depth / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	// Thin while the shot leaves the ball, full further out, where it has to stand off the ground.
	float w = min(width_px * per_px, width_cap) * mix(0.3, 1.0, smoothstep(2.0, 9.0, distance(at, horde_ball_view)));
	vec3 screen_out = out_dir - normalize(at) * dot(out_dir, normalize(at));
	vec3 push_dir = length(screen_out) > 0.001 ? normalize(screen_out) : out_dir;
	at += push_dir * w + normalize(at) * (w * 0.06);
	VERTEX = at;
	NORMAL = out_dir;
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	if (IN_SHADOW_PASS) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}
void fragment() {
	float alpha = clamp(COLOR.a * 1.15, 0.0, 1.0);
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = ink.rgb;
	ALPHA = alpha * shot_coverage(VERTEX, horde_ball_view);
}
"""
	var out := ShaderMaterial.new()
	out.shader = _outline_shader
	out.resource_name = "bolt_projectile_outline"
	out.render_priority = PRIORITY - 1
	return out


static func fallback_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = PRIORITY
	return mat


func setup() -> void:
	name = "Bolts"
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.use_custom_data = true
	InstanceBuffer.reserve(_multimesh, MAX_LIVE)
	_multimesh.mesh = bolt_mesh()
	var view := MultiMeshInstance3D.new()
	view.multimesh = _multimesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if BOLT_SHADER != null:
		var mat := ShaderMaterial.new()
		mat.shader = BOLT_SHADER
		mat.resource_name = "bolt_projectile"
		mat.render_priority = PRIORITY
		mat.next_pass = _outline_pass()
		view.material_override = mat
	else:
		view.material_override = fallback_material()
	view.top_level = true
	add_child(view)
	var line_view := _flat_view(LINES, LINE_SHADER)
	_lines = line_view.multimesh
	add_child(line_view)
	var light_view := _flat_view(LIGHTS, LIGHT_SHADER)
	_light_view = light_view.multimesh
	add_child(light_view)
	var tick_view := _flat_view(TICKS, TICK_SHADER)
	(tick_view.material_override as ShaderMaterial).render_priority = PRIORITY
	_tick_view = tick_view.multimesh
	add_child(tick_view)


static func _flat_view(count: int, code: String) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = QuadMesh.new()
	many.instance_count = count
	many.visible_instance_count = 0
	var shader := Shader.new()
	shader.code = code
	var look := ShaderMaterial.new()
	look.shader = shader
	look.render_priority = PRIORITY - 1
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.material_override = look
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.top_level = true
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	return view


# Each flat material on one instance, for the warm-up behind the loading cover.
static func warm_views() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for code: String in [LINE_SHADER, LIGHT_SHADER, TICK_SHADER]:
		var view := _flat_view(1, code)
		view.multimesh.visible_instance_count = 1
		view.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
		view.top_level = false
		out.append(view)
	return out


# The lines standing right now, the newest first, each from a muzzle to its contact with what is left of its time.
func lines() -> Array:
	var out := []
	for i in range(_spent.size() - 1, -1, -1):
		var bolt: Dictionary = _spent[i]
		if bolt["trail"] <= 0.0:
			continue
		var from_arms: bool = bolt["line_stay"] > SPENT_S
		var left := clampf(float(bolt["line_left"]) / SPENT_S, 0.0, 1.0)
		if from_arms and bolt["line_left"] > SPENT_S:
			left = LINE_WHOLE
		for from: Vector3 in _mouths(bolt, from_arms):
			out.append({"from": from, "to": bolt["shown"], "left": left, "tone": bolt["trail_tone"], "wide": bolt["trail"], "off_glass": from_arms})
			if out.size() == LINES:
				return out
	return out


func _mouths(bolt: Dictionary, from_arms: bool) -> PackedVector3Array:
	var arms := PackedVector3Array()
	if from_arms and gun_mouths.is_valid():
		arms = gun_mouths.call()
	if arms.size() == 2 and bolt.has("mouth_side"):
		return PackedVector3Array([arms[int(bolt["mouth_side"])]])
	return arms if not arms.is_empty() else PackedVector3Array([bolt["line_from"]])


# The lights at the gun's mouth right now.
func lights() -> Array:
	return _lights


func _light(bolt: Dictionary) -> void:
	if not _look(bolt).has("light") or _dark_for > 0.0:
		return
	_dark_for = LIGHT_EVERY_S
	if _lights.size() >= LIGHTS:
		_lights.pop_front()
	_lights.append({"at": bolt["line_from"], "tone": _light_tone(bolt), "left": MOUTH_S})


# Marks the place where the bolt bit. The bolts of one volley share a mark.
func tick(bolt: Dictionary, at: Vector3) -> void:
	var fast := int(bolt.get("ball_tier", SpeedTier.WALK)) >= SpeedTier.FAST
	for held: Dictionary in _ticks:
		var held_at: Vector3 = held["at"]
		if held["age"] <= 0.0 and held_at.distance_squared_to(at) < TICK_SHARE_M * TICK_SHARE_M:
			held["fast"] = held["fast"] or fast
			return
	if _ticks.size() >= TICKS:
		_ticks.pop_front()
	_ticks.append({"at": at, "fast": fast, "age": 0.0})


func ticks() -> Array:
	return _ticks


# What a hit of this bolt throws up has the pilot's own colour, whatever bits it carries.
static func spark_tone(bolt: Dictionary) -> Color:
	return _look(bolt).get("light", Palette.SAND)


# What the bits in a bolt make of its colour wins; without any, the gun's own light.
static func _light_tone(bolt: Dictionary) -> Color:
	return _look(bolt)["light"] if ShotBits.count(int(bolt.get("bits", 0))) == 0 else tint(bolt)


static func crowd_alpha(live_count: int) -> float:
	if live_count <= CROWD_START:
		return ALPHA_FULL
	var t := clampf(float(live_count - CROWD_START) / float(MAX_LIVE - CROWD_START), 0.0, 1.0)
	return lerpf(ALPHA_FULL, ALPHA_CROWDED, t)


func live() -> int:
	return _bolts.size()


func clear() -> void:
	_bolts.clear()
	_spent.clear()
	_lights.clear()
	_ticks.clear()
	_dark_for = 0.0
	_rivet_muzzle_shot = 0
	if _multimesh != null:
		_multimesh.visible_instance_count = 0
		_lines.visible_instance_count = 0
		_light_view.visible_instance_count = 0
		_tick_view.visible_instance_count = 0


func fire(bolt: Dictionary) -> void:
	if not bolt.has("bits"):
		bolt["bits"] = 0
	if not bolt.has("spent"):
		bolt["spent"] = 0
	if _bolts.size() >= MAX_LIVE:
		_bolts.pop_front()
		retired += 1
	var dir: Vector3 = bolt["dir"]
	if dir.length_squared() < 1e-6:
		dir = Vector3.FORWARD
		bolt["dir"] = dir
	var up_hint := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	bolt["right"] = dir.cross(up_hint).normalized()
	bolt["up"] = (bolt["right"] as Vector3).cross(dir).normalized()
	bolt["draw_offset"] = _initial_draw_offset(bolt)
	bolt["travelled"] = 0.0
	bolt["age"] = 0.0
	bolt["leg_t"] = 0.0
	bolt["leg_v0"] = float(bolt["speed"])
	bolt["vel_dir"] = dir
	var shape_mode := String(bolt.get("shape_mode", ""))
	if shape_mode == "crescent":
		var ev0 := eval_leg(bolt, 0.0)
		bolt["shown"] = ev0["pos"]
	elif shape_mode == "pinch":
		var evp := eval_leg(bolt, 0.0)
		bolt["shown"] = evp["pos"]
	else:
		bolt["shown"] = bolt["origin"]
	bolt["line_from"] = _line_from(bolt)
	bolt["pierce"] = int(bolt.get("pierce", 0))
	bolt["exclude"] = (bolt.get("exclude", []) as Array).duplicate()
	bolt["acts"] = 0
	bolt["draw_slot"] = -1
	_bolts.append(bolt)
	fired += 1
	if _from_gun(bolt):
		_light(bolt)
	peak_live = maxi(peak_live, _bolts.size())


func _initial_draw_offset(bolt: Dictionary) -> Vector3:
	if bolt.has("draw_origin"):
		var off: Vector3 = (bolt["draw_origin"] as Vector3) - (bolt["origin"] as Vector3)
		return off if off.is_finite() else Vector3.ZERO
	if bolt.has("draw_offset"):
		var off: Vector3 = bolt["draw_offset"]
		return off if off.is_finite() else Vector3.ZERO
	if String(bolt.get("weapon_id", "")) == "rapid_laser" and String(bolt.get("source", "weapon")) == "weapon":
		var side := -1.0 if (_rivet_muzzle_shot % 2) == 0 else 1.0
		_rivet_muzzle_shot += 1
		bolt["mouth_side"] = 0 if side < 0.0 else 1
		return (bolt["right"] as Vector3) * (side * RIVET_MUZZLE_SIDE_M)
	return Vector3.ZERO


# A bolt straight from the gun draws its line from the gun's mouth; what splits off or glances starts where it did so.
static func _line_from(bolt: Dictionary) -> Vector3:
	var from: Vector3 = bolt["origin"]
	return from + _draw_offset(bolt) + Vector3.UP * float(_look(bolt).get("mouth", 0.0)) if _from_gun(bolt) else from


static func _from_gun(bolt: Dictionary) -> bool:
	return bolt["origin"] == bolt.get("fired_from")


static func child(parent: Dictionary, overrides: Dictionary) -> Dictionary:
	var out := parent.duplicate()
	for key in ["travelled", "age", "leg_t", "leg_v0", "vel_dir", "shown", "right", "up", "exclude", "draw_origin", "draw_offset", "bounces", "ricochet_curved",
			"boomerang", "boomerang_pause", "boomerang_returned", "boomerang_pause_s", "boomerang_damage_mult", "boomerang_width_mult", "whiplash_pull",
			"railgun_ricochet", "railgun_speed_mult", "railgun_damage_mult", "railgun_max_stacks", "railgun_boosts", "railgun_boosted_last",
			"skipped", "wp_pierce_used", "shape_mode", "ballistic", "gravity", "accel", "skip_bounces", "dress"]:
		out.erase(key)
	for key in overrides:
		out[key] = overrides[key]
	if not overrides.has("draw_origin") and not overrides.has("draw_offset"):
		out["draw_offset"] = Vector3.ZERO
	out["bits"] = ShotBits.union(0, int(parent.get("bits", 0)))
	out["spent"] = ShotBits.union(0, int(parent.get("spent", 0)))
	if out.has("extra_bounces"):
		out["extra_bounces"] = clampi(int(out["extra_bounces"]), 0, MAX_EXTRA_BOUNCES)
	return out


static func passes_left(bolt: Dictionary) -> int:
	return int(bolt.get("pierce", 0)) + (1 if _pierce_bit_ready(bolt) else 0)


static func _pierce_bit_ready(bolt: Dictionary) -> bool:
	return bit_ready(bolt, "pierce")


static func bit_ready(bolt: Dictionary, bit_name: String) -> bool:
	var b := ShotBits.bit(bit_name)
	return ShotBits.has(int(bolt.get("bits", 0)), b) and not ShotBits.has(int(bolt.get("spent", 0)), b)


static func split_spent(parent_spent: int) -> int:
	var spent := ShotBits.union(parent_spent, ShotBits.bit("split") | ShotBits.bit("pull"))
	return ShotBits.without(spent, ShotBits.bit("pierce"))


static func split_children(parent: Dictionary, point: Vector3, struck_id: int, used_dist := -1.0) -> Array:
	if not bit_ready(parent, "split"):
		return []
	var used := used_dist if used_dist >= 0.0 else float(parent.get("travelled", 0.0))
	var left := clampf(float(parent["max_dist"]) - used, 0.0, SPLIT_REACH)
	if left <= 0.05:
		return []
	var dir: Vector3 = parent["dir"]
	var axis: Vector3 = parent.get("up", Vector3.UP)
	var exclude: Array = (parent.get("exclude", []) as Array).duplicate()
	exclude.append(struck_id)
	var angle := deg_to_rad(float(parent.get("split_angle_deg", SPLIT_ANGLE_DEG)))
	var split_knock := float(parent.get("split_knock", 0.0))
	var out: Array = []
	for side in [-1.0, 1.0]:
		var kid := child(parent, {"origin": point, "dir": dir.rotated(axis, angle * side).normalized(),
			"max_dist": left, "damage": float(parent["damage"]) * SPLIT_DAMAGE, "pierce": 0})
		kid.erase("hoar")
		kid.erase("hoar_spared")
		kid["spent"] = split_spent(int(parent.get("spent", 0)))
		kid["exclude"] = exclude.duplicate()
		if split_knock > 0.0:
			kid["knock"] = maxf(float(kid.get("knock", 0.0)), split_knock)
		out.append(kid)
	return out


static func tint(bolt: Dictionary) -> Color:
	var bits := int(bolt.get("bits", 0))
	var held: Array = ShotBits.names(bits) if ShotBits.count(bits) > 0 else []
	var tone: Color = ShotBits.TABLE[held[0]]["color"] if not held.is_empty() else _look(bolt).get("tone", bolt["color"])
	return Palette.mine(tone, Palette.LEDGER_CREAM)


static func _look(bolt: Dictionary) -> Dictionary:
	return LOOKS.get(String(bolt.get("weapon_id", "")), {}) if String(bolt.get("source", "weapon")) == "weapon" else {}


static func width(bolt: Dictionary) -> float:
	var bits := int(bolt.get("bits", 0))
	return WIDTH * float(_look(bolt).get("wide", 1.0)) * float(bolt.get("width_scale", 1.0)) * (MULTI_BIT_WIDTH if ShotBits.count(bits) >= 2 else 1.0)


static func drawn_width(bolt: Dictionary) -> float:
	return width(bolt)


static func leg_axial(v0: float, accel: float, v_min: float, v_max: float, t: float) -> Dictionary:
	var tt := maxf(t, 0.0)
	var start_v := clampf(v0, maxf(v_min, 0.1), maxf(v_max, v_min))
	if absf(accel) <= 0.0001 or tt <= 0.0:
		return {"s": start_v * tt, "v": start_v}
	var target_v := v_max if accel > 0.0 else v_min
	var t_sat := (target_v - start_v) / accel
	if t_sat <= 0.0:
		return {"s": target_v * tt, "v": target_v}
	if tt <= t_sat:
		return {"s": start_v * tt + 0.5 * accel * tt * tt, "v": start_v + accel * tt}
	var s_sat := start_v * t_sat + 0.5 * accel * t_sat * t_sat
	return {"s": s_sat + target_v * (tt - t_sat), "v": target_v}


static func leg_time(v0: float, accel: float, v_min: float, v_max: float, dist: float) -> float:
	var d := maxf(dist, 0.0)
	var start_v := clampf(v0, maxf(v_min, 0.1), maxf(v_max, v_min))
	if d <= 0.0:
		return 0.0
	if absf(accel) <= 0.0001:
		return d / start_v
	var target_v := v_max if accel > 0.0 else v_min
	var t_sat := (target_v - start_v) / accel
	if t_sat <= 0.0:
		return d / maxf(target_v, 0.1)
	var s_sat := start_v * t_sat + 0.5 * accel * t_sat * t_sat
	if d >= s_sat:
		return t_sat + (d - s_sat) / maxf(target_v, 0.1)
	# Closed-form Citardauq root of 0.5*a*t^2 + v0*t - d = 0 (numerically stable for small a).
	var disc := maxf(start_v * start_v + 2.0 * accel * d, 0.0)
	return (2.0 * d) / maxf(start_v + sqrt(disc), 0.0001)


static func eval_leg(bolt: Dictionary, t: float) -> Dictionary:
	var origin: Vector3 = bolt["origin"]
	var dir: Vector3 = bolt["dir"]
	var right: Vector3 = bolt.get("right", Vector3.RIGHT)
	var up: Vector3 = bolt.get("up", Vector3.UP)
	var v0 := float(bolt.get("leg_v0", bolt["speed"]))
	var accel := float(bolt.get("accel", 0.0))
	var v_min := float(bolt.get("min_speed", 10.0))
	var v_max := float(bolt.get("max_speed", 320.0))
	var max_d := float(bolt["max_dist"])
	var g := float(bolt.get("gravity", 0.0))
	var shape := String(bolt.get("shape_mode", ""))

	var ax := leg_axial(v0, accel, v_min, v_max, t)
	var s := minf(float(ax["s"]), max_d)
	var t_eff := t
	if float(ax["s"]) > max_d and max_d > 0.0:
		t_eff = leg_time(v0, accel, v_min, v_max, max_d)
	var v := float(ax["v"])

	if shape == "crescent":
		var u := clampf(s / maxf(max_d, 0.01), 0.0, 1.0)
		var a0 := deg_to_rad(float(bolt.get("arc_start_deg", -40.0)))
		var a1 := deg_to_rad(float(bolt.get("arc_end_deg", 38.0)))
		var r0 := float(bolt.get("arc_r_start", 1.3))
		var r1 := float(bolt.get("arc_r_end", max_d))
		var ang := lerpf(a0, a1, u)
		var rad := lerpf(r0, r1, u)
		var tilt := deg_to_rad(float(bolt.get("arc_cant_deg", 0.0)))
		var plane_r := right * cos(tilt) + up * sin(tilt)
		var local_dir := dir * cos(ang) + plane_r * sin(ang)
		var arc_pos := origin + local_dir * rad + Vector3.DOWN * (0.5 * g * t_eff * t_eff)
		var da := a1 - a0
		var dr := r1 - r0
		var tang := (local_dir * dr + (-dir * sin(ang) + plane_r * cos(ang)) * (rad * da))
		return {"pos": arc_pos, "s": s, "v": v, "t_eff": t_eff, "tangent": tang.normalized() if tang.length_squared() > 0.0001 else dir}

	var pos := origin + dir * s + Vector3.DOWN * (0.5 * g * t_eff * t_eff)
	var vel_vec := dir * v + Vector3.DOWN * (g * t_eff)

	if shape == "pinch":
		var side := float(bolt.get("pinch_side", 0.0))
		var off0 := float(bolt.get("pinch_offset_m", 0.0))
		var focus := maxf(float(bolt.get("pinch_focus_m", 18.0)), 1.0)
		var conv := 1.0 - clampf(s / focus, 0.0, 1.0)
		pos += right * (side * off0 * conv)
		var b_amp := float(bolt.get("braid_amp", 0.0))
		var b_hz := float(bolt.get("braid_hz", 0.0))
		if b_amp > 0.0 and b_hz > 0.0:
			var ang_b := TAU * b_hz * t_eff + float(bolt.get("phase", 0.0))
			var env := sin(clampf(s / focus, 0.0, 1.0) * PI)
			pos += (right * cos(ang_b) + up * sin(ang_b)) * (b_amp * env)
	else:
		var amp := float(bolt.get("wave_amp", 0.0))
		if amp > 0.0:
			var ramp := clampf(s / WAVE_RAMP, 0.0, 1.0)
			var angle: float = TAU * float(bolt.get("wave_hz", 0.0)) * float(bolt.get("age", t_eff)) + float(bolt.get("phase", 0.0))
			pos += (right * cos(angle) + up * sin(angle)) * (amp * ramp)

	var tan_dir := vel_vec.normalized() if vel_vec.length_squared() > 0.0001 else dir
	return {"pos": pos, "s": s, "v": v, "t_eff": t_eff, "tangent": tan_dir}


# What of a bolt's looks holds from picture to picture, read anew only when what it is made of has changed.
static func _dress(bolt: Dictionary) -> Dictionary:
	var had: Dictionary = bolt.get("dress", {})
	var bits := int(bolt.get("bits", 0))
	var wide := float(bolt.get("width_scale", 1.0))
	if had.is_empty() or ShotBits.differ(had.bits, bits) or had.wide != wide or had.color != bolt.get("color") or had.source != bolt.get("source"):
		var held := ShotBits.count(bits)
		var flair := 0.25
		if held > 0:
			if ShotBits.has(bits, ShotBits.bit("pierce")) or ShotBits.has(bits, ShotBits.bit("heat")):
				flair = 0.90
			elif ShotBits.has(bits, ShotBits.bit("bounce")) or ShotBits.has(bits, ShotBits.bit("split")):
				flair = 0.60
		had = {"bits": bits, "wide": wide, "color": bolt.get("color"), "source": bolt.get("source"), "tint": tint(bolt) if bolt.has("color") else Color.WHITE, "width": width(bolt),
			"long": float(_look(bolt).get("long", 1.0)), "boost": clampf(float(held) / 2.0, 0.0, 1.0), "flair": flair}
		bolt["dress"] = had
	return had


func step(delta: float, space: PhysicsDirectSpaceState3D, enemies, shells: Array = []) -> void:
	if _bolts.is_empty():
		return
	var survivors: Array = []
	var spawned: Array = []
	var index: SpatialHash = enemies if enemies is SpatialHash else null
	for bolt: Dictionary in _bolts:
		if float(bolt.get("boomerang_pause", 0.0)) > 0.0:
			bolt["age"] += delta
			bolt["boomerang_pause"] = maxf(0.0, float(bolt["boomerang_pause"]) - delta)
			if float(bolt["boomerang_pause"]) <= 0.0:
				_flip_boomerang(bolt)
			survivors.append(bolt)
			continue
		var from: Vector3 = bolt["shown"]
		var before: float = bolt["travelled"]
		bolt["age"] += delta
		var is_bal: bool = bool(bolt.get("ballistic", false)) or String(bolt.get("shape_mode", "")) != ""
		var to: Vector3
		if is_bal:
			var next_t := float(bolt.get("leg_t", 0.0)) + delta
			bolt["leg_t"] = next_t
			var ev := eval_leg(bolt, next_t)
			bolt["travelled"] = float(ev["s"])
			bolt["speed"] = float(ev["v"])
			bolt["vel_dir"] = ev["tangent"]
			to = ev["pos"]
		else:
			bolt["travelled"] = minf(bolt["travelled"] + bolt["speed"] * delta, bolt["max_dist"])
			to = _position(bolt)
		var end := to
		var blocked := false
		var normal := Vector3.ZERO
		var wall_collider: Object = null
		if from.distance_squared_to(to) > 0.000001:
			_wall_ray.from = from
			_wall_ray.to = to
			var wall := space.intersect_ray(_wall_ray)
			if not wall.is_empty():
				end = wall["position"]
				normal = wall.get("normal", Vector3.ZERO)
				wall_collider = wall.get("collider", null)
				blocked = true
		var bolt_radius: float = float(bolt["radius"])
		var candidates: Array = index.query_line(from, end, bolt_radius) if index != null else enemies
		var left := from.distance_to(end) if blocked else float(bolt["max_dist"]) - before
		var target := _first_enemy(from, end, bolt_radius, candidates, bolt["exclude"], left)
		var shell := _first_shell(from, end, bolt_radius, shells)
		if not shell.is_empty() and (target.is_empty() or shell["along"] < target["along"]):
			if on_shell.is_valid() and on_shell.call(bolt, shell["shell"]):
				continue
		var stopped := false
		var flown := end
		while not target.is_empty():
			var hit_id: int = target["enemy"].get_instance_id()
			var acts := 0
			var hit_used := before + from.distance_to(target["point"])
			if String(target["part"]) != "" and int(bolt.get("pierce_on_weakpoint", 0)) > 0 \
					and not bool(bolt.get("wp_pierce_used", false)):
				bolt["pierce"] = int(bolt["pierce"]) + int(bolt["pierce_on_weakpoint"])
				bolt["wp_pierce_used"] = true
			if int(bolt["pierce"]) < 1 and _pierce_bit_ready(bolt):
				acts = ShotBits.union(acts, ShotBits.bit("pierce"))
			if bit_ready(bolt, "split") and float(bolt["max_dist"]) - hit_used > 0.05:
				acts = ShotBits.union(acts, ShotBits.bit("split"))
			bolt["acts"] = acts
			var _faceless := bolt.erase("face")
			if on_hit.is_valid():
				on_hit.call(bolt, target["enemy"], target["point"], target["part"])
			bolt["acts"] = 0
			if ShotBits.has(acts, ShotBits.bit("split")):
				spawned.append_array(split_children(bolt, target["point"], hit_id, hit_used))
				bolt["spent"] = ShotBits.union(int(bolt["spent"]), ShotBits.bit("split"))
			if bolt["pierce"] > 0:
				bolt["pierce"] -= 1
				if is_bal:
					bolt["damage"] = float(bolt["damage"]) * float(bolt.get("pierce_damage_keep", 0.90))
					var keep_v := float(bolt.get("pierce_speed_keep", 0.90))
					if keep_v < 0.999:
						var left_p := maxf(float(bolt["max_dist"]) - hit_used, 0.1)
						var v_dir: Vector3 = bolt.get("vel_dir", bolt["dir"])
						bolt["origin"] = target["point"]
						bolt["dir"] = v_dir.normalized() if v_dir.length_squared() > 1e-6 else bolt["dir"]
						bolt["leg_v0"] = maxf(float(bolt.get("min_speed", 10.0)), float(bolt["speed"]) * keep_v)
						bolt["speed"] = float(bolt["leg_v0"])
						bolt["leg_t"] = 0.0
						bolt["max_dist"] = left_p
						bolt["travelled"] = 0.0
						bolt["shown"] = target["point"]
			elif _pierce_bit_ready(bolt):
				bolt["spent"] = ShotBits.union(int(bolt["spent"]), ShotBits.bit("pierce"))
			else:
				stopped = true
				flown = target["point"]
				# Who was told of the hit has looked for the plate already.
				_spend(bolt, bolt["face"] if bolt.has("face") else _plates(target["enemy"], flown, bolt["dir"]), before + from.distance_to(flown))
				break
			(bolt["exclude"] as Array).append(hit_id)
			if index != null:
				candidates = index.query_line(from, end, bolt_radius)
			target = _first_enemy(from, end, bolt_radius, candidates, bolt["exclude"], left)
		if on_flight.is_valid():
			on_flight.call(bolt, from, flown)
		if stopped:
			if on_bolt_end.is_valid():
				on_bolt_end.call(bolt, flown, "hit")
			continue
		if blocked:
			if on_world_hit.is_valid():
				on_world_hit.call(bolt, wall_collider, end, normal)
			if _glance(bolt, end, normal, before + from.distance_to(end), enemies):
				survivors.append(bolt)
				continue
			_spend(bolt, end, before + from.distance_to(end))
			if on_stop.is_valid():
				on_stop.call(end, bolt["color"])
			if on_bolt_end.is_valid():
				on_bolt_end.call(bolt, end, "wall")
			continue
		if bolt["travelled"] >= bolt["max_dist"]:
			if bool(bolt.get("boomerang", false)) and not bool(bolt.get("boomerang_returned", false)):
				bolt["shown"] = to
				bolt["boomerang_pause"] = maxf(0.01, float(bolt.get("boomerang_pause_s", BOOMERANG_PAUSE_S)))
				survivors.append(bolt)
			elif on_bolt_end.is_valid():
				on_bolt_end.call(bolt, to, "range")
			continue
		bolt["shown"] = to
		survivors.append(bolt)
	_bolts = survivors
	for kid in spawned:
		fire(kid)


# The outside of a machine where a shot met it: the hit test answers with a point in its middle.
static func _plates(enemy: Node3D, point: Vector3, dir: Vector3) -> Vector3:
	return enemy.armour_at(point, dir) if enemy.has_method("armour_at") else point


func _spend(bolt: Dictionary, at: Vector3, flown: float) -> void:
	bolt["shown"] = at
	bolt["travelled"] = flown
	bolt["spent_left"] = SPENT_S
	bolt["draw_slot"] = -1
	bolt["trail"] = float(_look(bolt).get("trail", 0.0)) * float(bolt.get("width_scale", 1.0))
	if bolt["trail"] > 0.0:
		bolt["trail_tone"] = _light_tone(bolt)
	bolt["line_stay"] = float(_look(bolt).get("stay", SPENT_S)) if _from_gun(bolt) else SPENT_S
	bolt["line_left"] = bolt["line_stay"]
	_spent.append(bolt)


func _glance(bolt: Dictionary, at: Vector3, normal: Vector3, used: float, targets = []) -> bool:
	var left := float(bolt["max_dist"]) - used
	if normal.length_squared() < 0.0001 or left <= 0.0:
		return false
	var n := normal.normalized()
	var incoming: Vector3 = (bolt.get("vel_dir", bolt["dir"]) as Vector3).normalized()
	var bounce_ready := bit_ready(bolt, "bounce")
	var extra := clampi(int(bolt.get("extra_bounces", 0)), 0, MAX_EXTRA_BOUNCES)
	var skip_left := int(bolt.get("skip_bounces", 0))
	var use_skip := false
	if not bounce_ready and extra <= 0:
		if skip_left <= 0:
			return false
		var graze_deg := rad_to_deg(asin(clampf(absf(incoming.dot(n)), 0.0, 1.0)))
		if graze_deg > float(bolt.get("skip_max_grazing_deg", 38.0)) + 0.001:
			return false
		use_skip = true
	var dir: Vector3 = incoming.bounce(n).normalized()
	if bounce_ready:
		bolt["spent"] = ShotBits.union(int(bolt["spent"]), ShotBits.bit("bounce"))
	elif extra > 0:
		bolt["extra_bounces"] = extra - 1
	else:
		bolt["skip_bounces"] = skip_left - 1
	var lift_origin := at + n * BOUNCE_LIFT
	var do_home := bool(bolt.get("ricochet_home", false)) or (use_skip and float(bolt.get("skip_home_turn", 0.0)) > 0.0)
	if do_home:
		var home_reach := float(bolt.get("skip_home_reach_m", RICOCHET_HOME_REACH)) if use_skip else float(bolt.get("ricochet_home_reach", RICOCHET_HOME_REACH))
		var home_turn := float(bolt.get("skip_home_turn", RICOCHET_HOME_TURN)) if use_skip else float(bolt.get("ricochet_home_turn", RICOCHET_HOME_TURN))
		var ricochet_pool: Array = targets.query_radius(lift_origin, home_reach, 0.0) if targets is SpatialHash else targets
		if not ricochet_pool.is_empty():
			var curved := _ricochet_curve(dir, lift_origin, ricochet_pool, bolt.get("exclude", []), home_reach, home_turn)
			if not curved.is_equal_approx(dir):
				dir = curved
				bolt["ricochet_curved"] = true
	bolt["bounces"] = int(bolt.get("bounces", 0)) + 1
	bolt["origin"] = lift_origin
	bolt["line_from"] = lift_origin
	bolt["dir"] = dir
	bolt["vel_dir"] = dir
	bolt["max_dist"] = left
	bolt["travelled"] = 0.0
	bolt["leg_t"] = 0.0
	bolt["shown"] = bolt["origin"]
	bolt.erase("draw_origin")
	bolt["draw_offset"] = Vector3.ZERO
	var up_hint := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	bolt["right"] = dir.cross(up_hint).normalized()
	bolt["up"] = (bolt["right"] as Vector3).cross(dir).normalized()
	if use_skip:
		bolt["skipped"] = true
		var next_spd := clampf(float(bolt["speed"]) * float(bolt.get("skip_speed_mult", 0.92)),
			float(bolt.get("min_speed", 10.0)), float(bolt.get("max_speed", 320.0)))
		bolt["speed"] = next_spd
		bolt["leg_v0"] = next_spd
		bolt["damage"] = float(bolt["damage"]) * float(bolt.get("skip_damage_mult", 1.15))
		var chain_add := int(bolt.get("skip_chain_bonus", 0))
		if chain_add > 0:
			bolt["chain_jumps"] = int(bolt.get("chain_jumps", 0)) + chain_add
		if String(bolt.get("shape_mode", "")) == "pinch":
			bolt["shape_mode"] = ""
	else:
		bolt["leg_v0"] = float(bolt["speed"])
	if bool(bolt.get("railgun_ricochet", false)):
		var max_boosts := clampi(int(bolt.get("railgun_max_stacks", RAILGUN_MAX_BOOSTS)), 1, RAILGUN_MAX_BOOSTS)
		var boosts := int(bolt.get("railgun_boosts", 0))
		if boosts < max_boosts:
			bolt["railgun_boosts"] = boosts + 1
			bolt["speed"] = float(bolt["speed"]) * float(bolt.get("railgun_speed_mult", 1.40))
			bolt["leg_v0"] = float(bolt["speed"])
			bolt["damage"] = float(bolt["damage"]) * float(bolt.get("railgun_damage_mult", 1.35))
			bolt["color"] = Palette.LEDGER
			bolt["railgun_boosted_last"] = true
		else:
			bolt["railgun_boosted_last"] = false
	if on_bounce.is_valid():
		on_bounce.call(bolt, at)
	return true


func _flip_boomerang(bolt: Dictionary) -> void:
	var back_dir: Vector3 = -(bolt["dir"] as Vector3)
	if back_dir.length_squared() < 1e-6:
		back_dir = Vector3.BACK
	else:
		back_dir = back_dir.normalized()
	var dmg_mult := clampf(float(bolt.get("boomerang_damage_mult", 1.0)), 1.0, BOOMERANG_MAX_DAMAGE_MULT)
	var wid_mult := clampf(float(bolt.get("boomerang_width_mult", 1.0)), 1.0, BOOMERANG_MAX_WIDTH_MULT)
	bolt["boomerang"] = false
	bolt["boomerang_returned"] = true
	bolt["boomerang_pause"] = 0.0
	bolt["dir"] = back_dir
	bolt["vel_dir"] = back_dir
	bolt["origin"] = bolt["shown"]
	bolt["travelled"] = 0.0
	bolt["leg_t"] = 0.0
	bolt["leg_v0"] = float(bolt["speed"])
	bolt["exclude"] = []
	bolt["damage"] = float(bolt["damage"]) * dmg_mult
	bolt["width_scale"] = float(bolt.get("width_scale", 1.0)) * wid_mult
	bolt["radius"] = float(bolt["radius"]) * wid_mult
	bolt["source"] = "item_proc"
	bolt["bits"] = 0
	bolt["spent"] = 0
	bolt["chain_jumps"] = 0
	bolt["extra_bounces"] = 0
	bolt["skip_bounces"] = 0
	bolt["railgun_ricochet"] = false
	bolt["railgun_boosts"] = 0
	bolt["railgun_boosted_last"] = false
	bolt["ricochet_home"] = false
	bolt["sixth_hot"] = false
	bolt["pierce"] = maxi(int(bolt.get("pierce", 0)), BOOMERANG_RETURN_PIERCE)
	bolt["wave_amp"] = 0.0
	bolt.erase("draw_origin")
	bolt["draw_offset"] = Vector3.ZERO
	var up_hint := Vector3.UP if absf(back_dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	bolt["right"] = back_dir.cross(up_hint).normalized()
	bolt["up"] = (bolt["right"] as Vector3).cross(back_dir).normalized()


static func _ricochet_curve(reflected: Vector3, origin: Vector3, candidates: Array, exclude: Array,
		reach: float, turn: float) -> Vector3:
	var best_dir := Vector3.ZERO
	var limit_d2 := reach * reach
	var best_d2 := limit_d2
	var best: Node3D = null
	for enemy in candidates:
		if not is_instance_valid(enemy) or enemy.is_dead() or (not exclude.is_empty() and enemy.get_instance_id() in exclude):
			continue
		var centre: Vector3 = enemy.global_position
		var to: Vector3 = centre - origin
		var d2 := to.length_squared()
		if not is_finite(d2) or d2 <= 0.0001 or d2 >= limit_d2:
			continue
		if d2 < best_d2 or (d2 == best_d2 and SpatialHash.target_before(enemy, best)):
			best_d2 = d2
			best = enemy
			best_dir = to.normalized()
	if best_dir == Vector3.ZERO:
		return reflected
	var mixed := reflected.lerp(best_dir, clampf(turn, 0.0, 1.0))
	return mixed.normalized() if mixed.length_squared() > 0.0001 else best_dir


func _position(bolt: Dictionary) -> Vector3:
	var along: Vector3 = bolt["origin"] + (bolt["dir"] as Vector3) * bolt["travelled"]
	var amp: float = bolt["wave_amp"]
	if amp <= 0.0:
		return along
	var ramp := clampf(bolt["travelled"] / WAVE_RAMP, 0.0, 1.0)
	var angle: float = TAU * bolt["wave_hz"] * bolt["age"] + bolt["phase"]
	return along + ((bolt["right"] as Vector3) * cos(angle) + (bolt["up"] as Vector3) * sin(angle)) * amp * ramp


static func _is_better_hit(best: Dictionary, along: float, perp_d2: float, part: String, enemy: Node3D) -> bool:
	if best.is_empty():
		return true
	var best_along: float = best["along"]
	var best_perp_d2: float = best["perp_d2"]
	var best_part: String = best["part"]
	if along != best_along:
		return along < best_along
	if perp_d2 != best_perp_d2:
		return perp_d2 < best_perp_d2
	if part != best_part:
		if best_part == "":
			return true
		if part == "":
			return false
		return part < best_part
	return SpatialHash.target_before(enemy, best["enemy"])


# `left` is how far the bolt can still fly from `from`.
func _first_enemy(from: Vector3, to: Vector3, bolt_radius: float, candidates: Array, exclude := [], left := INF) -> Dictionary:
	var best := {}
	var mid := (from + to) * 0.5
	var half_span := from.distance_to(to) * 0.5
	var pad := half_span + maxf(bolt_radius, PART_EDGE) + BOUND_SLACK
	for enemy in candidates:
		if not is_instance_valid(enemy):
			continue
		var body: Node3D = enemy
		var machine := body as EnemyBase
		# Most machines stand nowhere near the bolt, so they are let go before anything else is asked of them.
		# A weak point may hang far from its machine, so one that shows any is always looked at in full.
		if machine != null:
			var span := pad + maxf(machine.body_reach, maxf(machine.radius, machine.half_height))
			if machine.global_position.distance_squared_to(mid) > span * span and machine.weak_points().is_empty():
				continue
		if enemy.is_dead() or (not exclude.is_empty() and enemy.get_instance_id() in exclude):
			continue
		var centre := body.global_position
		var mid_d2 := centre.distance_squared_to(mid)
		var weak_list: Array = machine.weak_points() if machine != null else enemy.weak_points()
		for weak in weak_list:
			var at: Vector3 = weak["at"]
			var w_reach: float = float(weak["radius"]) + bolt_radius
			var w_bound := half_span + w_reach + BOUND_SLACK
			if at.distance_squared_to(mid) > w_bound * w_bound:
				continue
			var near := Geometry3D.get_closest_point_to_segment(at, from, to)
			var perp_d2 := near.distance_squared_to(at)
			if perp_d2 <= w_reach * w_reach:
				var weak_along := from.distance_to(near) - 0.01
				if not is_finite(weak_along) or not is_finite(perp_d2):
					continue
				var part_id: String = String(weak["id"])
				if _is_better_hit(best, weak_along, perp_d2, part_id, enemy):
					best = {"enemy": enemy, "point": near, "part": part_id, "along": weak_along, "perp_d2": perp_d2}
		if machine != null and machine.body_reach > 0.0:
			var far := machine.body_reach + PART_EDGE
			var bound := half_span + far
			if mid_d2 <= bound * bound:
				var edge := Footprint.line_hit(enemy, from, to, minf(bolt_radius, PART_EDGE))
				if edge.is_finite():
					var edge_along := from.distance_to(edge)
					if _is_better_hit(best, edge_along, 0.0, "", enemy) \
							and (weak_list.is_empty() or not _weak_ahead(enemy, weak_list, from, (to - from).normalized(), minf(left, edge_along + far * 2.0), bolt_radius)):
						best = {"enemy": enemy, "point": edge, "part": "", "along": edge_along, "perp_d2": 0.0}
		var rad: float = machine.radius if machine != null else float(enemy.radius)
		var inner := maxf(0.0, (machine.half_height if machine != null else float(enemy.half_height)) - rad)
		var reach := rad + bolt_radius
		var cap_reach := half_span + reach + inner + BOUND_SLACK
		if mid_d2 > cap_reach * cap_reach:
			continue
		var points := Geometry3D.get_closest_points_between_segments(from, to,
			centre - Vector3.UP * inner, centre + Vector3.UP * inner)
		var body_perp_d2: float = points[0].distance_squared_to(points[1])
		if body_perp_d2 > reach * reach:
			continue
		var along := from.distance_to(points[0])
		if not is_finite(along) or not is_finite(body_perp_d2):
			continue
		if _is_better_hit(best, along, body_perp_d2, "", enemy):
			best = {"enemy": enemy, "point": points[0], "part": "", "along": along, "perp_d2": body_perp_d2}
	return best


# A low part never takes the shot from a weak point the bolt would still reach past it before the round body stops it.
func _weak_ahead(enemy: Node3D, weak_list: Array, from: Vector3, dir: Vector3, reach: float, bolt_radius: float) -> bool:
	var to := from + dir * reach
	var inner := maxf(0.0, float(enemy.half_height) - float(enemy.radius))
	var centre: Vector3 = enemy.global_position
	var body := Geometry3D.get_closest_points_between_segments(from, to, centre - Vector3.UP * inner, centre + Vector3.UP * inner)
	var stop := from.distance_to(body[0]) if body[0].distance_to(body[1]) <= float(enemy.radius) + bolt_radius else INF
	for weak in weak_list:
		var near := Geometry3D.get_closest_point_to_segment(weak["at"], from, to)
		if near.distance_to(weak["at"]) <= float(weak["radius"]) + bolt_radius and from.distance_to(near) - 0.01 <= stop:
			return true
	return false


func _first_shell(from: Vector3, to: Vector3, bolt_radius: float, shells: Array) -> Dictionary:
	var best := {}
	var best_along := INF
	for shell in shells:
		if not is_instance_valid(shell) or shell.returned:
			continue
		var at: Vector3 = shell.global_position
		var near := Geometry3D.get_closest_point_to_segment(at, from, to)
		if near.distance_to(at) <= shell.HIT_RADIUS + bolt_radius:
			var along := from.distance_to(near)
			if along < best_along:
				best_along = along
				best = {"shell": shell, "along": along}
	return best


static func custom_data(bolt: Dictionary, dress := _dress(bolt)) -> Color:
	var flow := fmod(float(bolt.get("age", 0.0)) * maxf(float(bolt.get("speed", 60.0)) / 42.0, 0.5)
		+ float(bolt.get("phase", 0.0)), 64.0)
	var flash_scale := 0.45 if reduce_flashes else 1.0
	return Color(flow, dress.boost, dress.flair, flash_scale)


func _process(delta: float) -> void:
	show_for(delta)


# Draws what stands now, then lets `delta` of its time go.
func show_for(delta: float) -> void:
	_draw_bolts()
	# Counted down after drawing, so what has just landed gets its whole time.
	for i in range(_spent.size() - 1, -1, -1):
		_spent[i]["spent_left"] -= delta
		_spent[i]["line_left"] -= delta
		if maxf(_spent[i]["spent_left"], _spent[i]["line_left"] if _spent[i]["trail"] > 0.0 else 0.0) <= 0.001:
			_spent.remove_at(i)
	for i in range(_lights.size() - 1, -1, -1):
		_lights[i]["left"] -= delta
		if _lights[i]["left"] <= 0.001:
			_lights.remove_at(i)
	for i in range(_ticks.size() - 1, -1, -1):
		_ticks[i]["age"] += delta
		if _ticks[i]["age"] >= TICK_S:
			_ticks.remove_at(i)
	_dark_for -= delta


static func tick_tall(held: Dictionary) -> float:
	return TICK_TALL * (TICK_FAST if held["fast"] else 1.0)


func _draw_ticks() -> void:
	if _tick_view.visible_instance_count != _ticks.size():
		_tick_view.visible_instance_count = _ticks.size()
	for i in _ticks.size():
		var held: Dictionary = _ticks[i]
		_tick_view.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * tick_tall(held)), held["at"]))
		_tick_view.set_instance_color(i, Color(Palette.ARC.srgb_to_linear(), 0.6 if reduce_flashes else 1.0))
		_tick_view.set_instance_custom_data(i, Color(float(held["age"]) / TICK_S, 1.0 if held["fast"] else 0.0, 0.0, 0.0))


func _draw_lines() -> void:
	var drawn := 0
	var shows := LINE_ALPHA * (0.5 if reduce_flashes else 1.0)
	if not _spent.is_empty():
		for line: Dictionary in lines():
			var way: Vector3 = line["to"] - line["from"]
			_lines.set_instance_transform(drawn, Transform3D(Basis(Vector3.RIGHT * line["wide"], Vector3.UP, way), line["from"] + way * 0.5))
			_lines.set_instance_color(drawn, Color((line["tone"] as Color).srgb_to_linear(), shows))
			_lines.set_instance_custom_data(drawn, Color(line["left"], maxf(2.0, LINE_PIXELS * line["wide"]), 1.0 if line["off_glass"] else 0.0, 0.0))
			drawn += 1
	if _lines.visible_instance_count != drawn:
		_lines.visible_instance_count = drawn


func _draw_lights() -> void:
	if _light_view.visible_instance_count != _lights.size():
		_light_view.visible_instance_count = _lights.size()
	for i in _lights.size():
		var light: Dictionary = _lights[i]
		_light_view.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(MOUTH_SIZE.x, MOUTH_SIZE.y, 1.0)), light["at"]))
		_light_view.set_instance_color(i, Color((light["tone"] as Color).srgb_to_linear(), 0.5 if reduce_flashes else 1.0))


func _draw_bolts() -> void:
	_draw_lines()
	_draw_lights()
	_draw_ticks()
	var live_count := _bolts.size()
	# A line may outlast its bolt; bolts go in the order they landed, so those whose time is up stand first.
	var over := 0
	while over < _spent.size() and _spent[over]["spent_left"] <= 0.001:
		over += 1
	var count := mini(live_count + _spent.size() - over, MAX_LIVE)
	_multimesh.visible_instance_count = count
	if count == 0:
		return
	var alpha := crowd_alpha(live_count)
	var tail := Density.SHED_STREAK_SCALE if Density.live().sheds("bolt_tails") else 1.0
	for i in count:
		var bolt: Dictionary = _bolts[i] if i < live_count else _spent[over + i - live_count]
		var dress := _dress(bolt)
		_multimesh.set_instance_transform(i, drawn_transform(bolt, tail * float(bolt.get("spent_left", SPENT_S)) / SPENT_S, dress))
		_multimesh.set_instance_color(i, drawn_color(bolt, alpha, dress))
		_multimesh.set_instance_custom_data(i, custom_data(bolt, dress))
		if bolt["draw_slot"] != i:
			_multimesh.reset_instance_physics_interpolation(i)
			bolt["draw_slot"] = i


static func _draw_offset(bolt: Dictionary) -> Vector3:
	if bolt.has("draw_offset"):
		var off: Vector3 = bolt["draw_offset"]
		return off if off.is_finite() else Vector3.ZERO
	if bolt.has("draw_origin") and bolt.has("origin"):
		var off: Vector3 = (bolt["draw_origin"] as Vector3) - (bolt["origin"] as Vector3)
		return off if off.is_finite() else Vector3.ZERO
	return Vector3.ZERO


static func _merge_weight(travelled: float) -> float:
	var t := clampf(travelled / DRAW_MERGE_M, 0.0, 1.0)
	return 1.0 - t * t * (3.0 - 2.0 * t)


static func drawn_position(bolt: Dictionary) -> Vector3:
	var head: Vector3 = bolt.get("shown", bolt.get("origin", Vector3.ZERO))
	var offset := _draw_offset(bolt)
	if offset.length_squared() <= 1e-12:
		return head
	var travelled := float(bolt.get("travelled", 0.0))
	if travelled >= DRAW_MERGE_M:
		return head
	return head + offset * _merge_weight(travelled)


static func drawn_color(bolt: Dictionary, alpha: float, dress := _dress(bolt)) -> Color:
	return Color(dress.tint, alpha)


static func drawn_transform(bolt: Dictionary, tail := 1.0, dress := _dress(bolt)) -> Transform3D:
	var dir: Vector3 = bolt.get("vel_dir", bolt["dir"])
	if dir.length_squared() < 1e-6:
		dir = Vector3.FORWARD
	else:
		dir = dir.normalized()
	var travelled := float(bolt.get("travelled", 0.0))
	var streak := minf(clampf(float(bolt["speed"]) * STREAK_SECONDS, MIN_STREAK, MAX_STREAK) * dress.long, maxf(0.2, travelled)) * tail
	# Past the merge it flies on its own line.
	var offset := _draw_offset(bolt) if travelled < DRAW_MERGE_M else Vector3.ZERO
	var vis_dir := dir
	var head: Vector3 = bolt["shown"]
	if offset.length_squared() > 1e-12:
		var t := clampf(travelled / DRAW_MERGE_M, 0.0, 1.0)
		head = head + offset * _merge_weight(travelled)
		var dw_dd := -6.0 * t * (1.0 - t) / DRAW_MERGE_M
		var tilt_scale := clampf(travelled / maxf(streak, 0.001), 0.0, 1.0)
		var tangent := dir + offset * (dw_dd * tilt_scale)
		if tangent.length_squared() > 1e-6 and tangent.dot(dir) > 0.1:
			vis_dir = tangent.normalized()
	var up_hint := Vector3.UP if absf(vis_dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	var side: float = dress.width
	var basis := Basis.looking_at(vis_dir, up_hint) * Basis.from_scale(Vector3(side, side, streak))
	return Transform3D(basis, head - vis_dir * streak * 0.5)
