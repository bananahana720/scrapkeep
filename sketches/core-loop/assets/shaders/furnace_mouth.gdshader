shader_type spatial;
render_mode unshaded, shadows_disabled;

// What one sees of a furnace through its mouth: a wall of heat, straw-yellow low down and deeper in, that breathes slowly.
#include "res://assets/shaders/world_patch.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform vec3 straw : source_color = vec3(1.0, 0.78, 0.36);
uniform vec3 ember : source_color = vec3(1.0, 0.32, 0.06);
uniform float motion = 1.0;

varying vec3 at;
varying vec3 eye;

void vertex() {
	at = VERTEX;
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float t = TIME * motion;
	// A metre behind the opening stands the glowing back wall, with the pots dark before it.
	vec3 ray = normalize(at - eye);
	vec3 deep = at + ray * min(1.4 / max(-ray.z, 0.2), 4.0);
	float lick = world_patch(vec2(deep.x * 2.0, deep.y * 1.4 - t * 0.9)) * 0.6 + world_patch(vec2(deep.x * 5.0 + 3.0, deep.y * 3.0 - t * 1.7)) * 0.4;
	float high = clamp((deep.y - 0.7) / 2.2, 0.0, 1.0);
	float heat = clamp(1.15 - high * 0.75 + 0.45 * (lick - 0.5) - 0.12 * abs(deep.x), 0.0, 1.0);
	float pots = smoothstep(0.02, 0.10, length(vec2(mod(deep.x + 0.55, 1.1) - 0.55, max(deep.y - 1.15, 0.0) * 1.2)) - 0.34);
	ALBEDO = mix(ember * 0.8, straw * 1.9, heat * heat) * mix(0.42, 1.0, pots);
}
