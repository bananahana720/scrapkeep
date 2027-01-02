extends RefCounted

const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
static var _sheet_shader: Shader

const POUR_OFFSET := Vector3(0.0, 0.0, -6.0)
const SHEET_ALPHA := 0.55
const Weapons := preload("res://src/combat/weapons.gd")


func mount_offset(_warden, _clock: float) -> Vector3:
	return Vector3.ZERO


# Shared by the spillway edges and the renderer warmup.
static func sheet_material(alpha := SHEET_ALPHA, is_live := true) -> ShaderMaterial:
	if _sheet_shader == null:
		_sheet_shader = Shader.new()
		_sheet_shader.code = """shader_type spatial;
stencil_mode write, compare_always, 128;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform vec3 deep_col : source_color = vec3(0.08, 0.28, 0.30);
uniform vec3 mid_col : source_color = vec3(0.16, 0.44, 0.45);
uniform vec3 crest_col : source_color = vec3(0.88, 0.92, 0.88);
uniform vec3 lip_col : source_color = vec3(0.24, 0.28, 0.27);
uniform vec3 tell_col : source_color = vec3(0.76, 0.68, 0.56);
uniform vec3 ink_col : source_color = vec3(0.11, 0.10, 0.10);
uniform float opacity = 0.72;
uniform float live = 1.0;
uniform float motion = 1.0;
varying vec3 loc;
varying vec4 vcol;
void vertex() {
	loc = VERTEX;
	vcol = COLOR;
}
#include "res://assets/shaders/chase_clearance.gdshaderinc"
void fragment() {
	float t = TIME * 5.2 * motion;
	float streak = 0.5 + 0.5 * sin(loc.x * 2.1 + sin(loc.z * 0.45 - t * 0.6) * 1.6);
	float wave = 0.5 + 0.5 * sin(loc.z * 1.15 - t + streak * 1.4);
	float ripple = 0.5 + 0.5 * sin(loc.z * 2.6 - t * 1.45 - loc.x * 0.85);
	float foam = step(0.68, pow(streak, 1.7) * 0.46 + wave * 0.42 + ripple * 0.22 + vcol.b * 0.18);
	float mid_band = step(0.45, streak * 0.55 + wave * 0.45);
	float end_lip = smoothstep(5.5, 7.9, loc.z) + smoothstep(5.8, 7.9, -loc.z);
	float training_lip = smoothstep(0.60, 0.86, vcol.r);
	float trough_shade = clamp(vcol.g * 0.42, 0.0, 0.5);
	float edge = step(0.94, abs(UV.x - 0.5) * 2.0);
	vec3 water = mix(deep_col, mid_col, mid_band) * (1.0 - trough_shade * 0.45);
	float lip_foam = clamp(vcol.b * (0.45 + 0.55 * ripple) * training_lip, 0.0, 1.0);
	water = mix(water, crest_col, clamp(foam * 0.82 + end_lip * 0.65 + lip_foam * 0.55, 0.0, 1.0));
	vec3 curb = mix(lip_col, crest_col, clamp(lip_foam * 0.75 + vcol.r * 0.18, 0.0, 1.0));
	water = mix(water, curb, training_lip * 0.58);
	vec3 base = mix(tell_col, water, live);
	ALBEDO = mix(base, ink_col, edge * 0.78);
	// The warning lies on the ground and never fades; only the running water may.
	ALPHA = mix(1.0, chase_coverage(VERTEX, VIEW_MATRIX), live) * clamp(opacity + (foam * 0.20 + edge * 0.22 + training_lip * 0.16) * live, 0.0, 0.96);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = _sheet_shader
	mat.set_shader_parameter("opacity", clampf(alpha + (0.22 if is_live else 0.08), 0.0, 0.92))
	mat.set_shader_parameter("live", 1.0 if is_live else 0.0)
	mat.set_shader_parameter("motion", 0.0 if FlashGuard.on or EnemyMotion.motion_scale <= 0.0 or MotionPrefs.reduced_motion else 1.0)
	return mat


func pour_point(warden) -> Vector3:
	var offset := POUR_OFFSET
	var named = warden.spec.get("pour_offset") if "spec" in warden else null
	if named is Array and named.size() == 3:
		offset = Vector3(float(named[0]), float(named[1]), float(named[2]))
	elif named is Vector3:
		offset = named
	return warden.home + offset


func lane_origin(warden) -> Vector3:
	return pour_point(warden)


static func base_dps(weapon: String) -> float:
	var row: Dictionary = Weapons.BASE[weapon]
	if preload("res://src/core/ability_state.gd").ABILITIES.get(weapon, {}).has("pressure"):
		return float(row["damage"]) / Weapons.PRESSURE_ROLL_S
	return WeaponDriver.base_dps(Weapons.base(weapon))
