// What Camp is built of (src/world/camp_kit.gd): a scan laid on from three sides, and what the place did to it,
// painted into the corners. Red is dust, green is wet or oil, blue is rust or soot.
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"

uniform sampler2D look : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D rough : filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 tint = vec3(1.0);
uniform float tile_m = 2.0;
uniform float roughness = 1.0;
uniform float metal = 0.0;
// Cloth carries no dirt: its red says how freely the wind moves it.
uniform float weathered = 1.0;
// What the ball itself carries stays whole: it always hangs between the lens and the ball.
uniform bool carried = false;
// Vertical posts swap side-face U/V so horizontal wood grain runs along Y.
uniform bool vertical_grain = false;
uniform vec3 stain : source_color = vec3(0.30, 0.15, 0.09);
const vec3 DUST = vec3(0.215, 0.105, 0.066);

varying vec3 lie;
varying vec3 share;

vec4 three_sides(sampler2D scan) {
	vec2 xy = vertical_grain ? lie.yx : lie.xy;
	vec2 zy = vertical_grain ? vec2(lie.y, -lie.z) : lie.zy * vec2(-1.0, 1.0);
	return texture(scan, xy) * share.z + texture(scan, lie.xz) * share.y + texture(scan, zy) * share.x;
}
