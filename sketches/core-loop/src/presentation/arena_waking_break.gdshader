shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D grain : source_color, repeat_enable;
uniform float age;
uniform float heat;
varying float edge;

vec3 spin(vec3 v, vec3 axis, float c, float s) {
	return c * v + s * cross(axis, v) + (1.0 - c) * axis * dot(axis, v);
}

void vertex() {
	vec3 pivot = vec3(UV2.x, 0.0, UV2.y);
	vec3 radial = normalize(pivot);
	float seed = COLOR.r;
	float speed = 1.0 - seed;
	vec3 axis = normalize(vec3(-radial.z, seed * 0.7, radial.x));
	float angle = (5.0 + speed * 9.0) * age;
	edge = 1.0 - abs(NORMAL.y);
	VERTEX = pivot + spin(VERTEX - pivot, axis, cos(angle), sin(angle));
	NORMAL = spin(NORMAL, axis, cos(angle), sin(angle));
	VERTEX += radial * (1.5 + speed * 3.0) * age;
	VERTEX.y += (3.0 + speed * 6.0 - 13.0 * age) * age;
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	ALBEDO = vec3(0.38, 0.44, 0.46) * (0.52 + texture(grain, UV).r);
	METALLIC = 0.38;
	ROUGHNESS = 0.66;
	EMISSION = vec3(1.0, 0.27, 0.04) * edge * (1.0 - smoothstep(0.08, 0.87, age)) * heat;
}
