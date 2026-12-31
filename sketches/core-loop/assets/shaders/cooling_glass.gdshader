shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Glass that has let go of its heat: clear, green where it is thick. COLOR.r of a flying piece is the heat it still has.
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform vec3 green : source_color = vec3(0.30, 0.52, 0.42);
uniform vec3 ember : source_color = vec3(1.0, 0.36, 0.06);
uniform bool flies = false;
// How much stands in the way where one looks straight through it.
uniform float body = 0.30;

// The heat of what is left on the pipe. It goes from the edge in: the thick foot is the last to go dark.
instance uniform float warm = 0.0;

varying float heat;

void vertex() {
	heat = flies ? COLOR.r : clamp(warm * 1.6 - 0.6 * smoothstep(-0.45, 0.2, VERTEX.y), 0.0, 1.0);
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float edge = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float thick = smoothstep(0.15, 0.95, edge);
	ALBEDO = green * mix(0.35, 0.9, thick);
	EMISSION = mix(green * (0.03 + 0.16 * thick * thick), mix(ember, vec3(1.0, 0.78, 0.45), heat * (1.0 - edge)) * (0.35 + 0.75 * heat), smoothstep(0.02, 0.6, heat));
	ROUGHNESS = 0.06;
	SPECULAR = 0.75;
	ALPHA = clamp(mix(body, 0.92, thick) + heat, 0.0, 1.0);
}
