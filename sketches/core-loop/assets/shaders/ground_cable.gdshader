shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Loose wire rope that lies about on a floor. UV.x goes once round it, UV.y along it in metres.
#include "res://assets/shaders/surface_wear.gdshaderinc"

uniform vec3 steel : source_color = vec3(0.1647, 0.1961, 0.1922);
uniform vec3 dust : source_color = vec3(0.7765, 0.6353, 0.4549);
const vec3 RUST = vec3(0.155, 0.07, 0.037);
// Six strands, each once round the rope in 42 centimetres.
const float STRANDS = 6.0;
const float LAY_M = 0.42;

varying vec3 world;
varying vec3 world_normal;
varying vec3 world_along;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	world_along = mat3(MODEL_MATRIX) * TANGENT;
}

void fragment() {
	vec3 n = normalize(world_normal);
	// On a cut end the two can point the same way.
	vec3 along = world_along - n * dot(world_along, n);
	along /= max(length(along), 0.0001);
	vec3 across = cross(n, along);
	Wear s = surface_wear(world, n);
	float turn = (UV.y / LAY_M + UV.x) * STRANDS;
	float drawn = 1.0 - smoothstep(0.25, 0.8, fwidth(turn));
	float lean = fract(turn) * 2.0 - 1.0;
	float groove = smoothstep(0.45, 1.0, abs(lean)) * drawn;

	float rusty = smoothstep(0.42, 0.78, s.far.x * 0.6 + s.near.x * 0.4);
	vec3 col = mix(steel * (0.85 + 0.5 * s.near.x), RUST * (0.6 + 0.8 * s.near.y), rusty);
	// Where the strands stand up, hands and boots keep the steel bare.
	float bare = (1.0 - smoothstep(0.0, 0.5, abs(lean))) * drawn * (1.0 - rusty) * s.near.w;
	col *= 1.0 + 0.9 * bare;
	col *= 1.0 - 0.68 * groove;
	// Dust lies on top, and longest in the grooves.
	float lies = smoothstep(0.35, 0.95, n.y) * smoothstep(0.25, 0.9, s.near.y * 0.35 + s.far.w * 0.35 + 0.4 * groove + 0.1);
	col = mix(col, dust * (0.65 + 0.3 * s.near.y), 0.55 * lies);

	// The slope of a round strand: it runs at right angles to its lay.
	vec3 over = across * 0.75 + along * 0.66;
	vec3 slope = over * lean * 0.75 * drawn + s.grit * 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(n + slope - n * dot(n, slope), 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = clamp(mix(mix(0.50, 0.86, rusty), 0.95, lies) - 0.14 * bare, 0.3, 1.0);
	METALLIC = 0.35 * (1.0 - rusty) * (1.0 - lies);
	AO = 1.0 - 0.45 * groove;
	AO_LIGHT_AFFECT = 0.5;
}
