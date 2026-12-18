shader_type spatial;
render_mode diffuse_burley, specular_disabled;
#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grit : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 p;
varying vec3 slope;

void vertex() {
	p = VERTEX;
	slope = NORMAL;
}

float relief(vec3 pos, vec3 weight) {
	vec3 v = texture(rock, pos.zy).rgb * weight.x
		+ texture(grit, pos.xz).rgb * weight.y
		+ texture(rock, pos.xy).rgb * weight.z;
	return env_luma(v);
}

void fragment() {
	// Clear a sightline to a ball jumping a berm. Keep the walls beside the camera solid.
	float dist = length(VERTEX);
	if (dist < 13.0) {
		float off_axis = length(VERTEX.xy) / max(dist, .001);
		float sightline = 1.0 - smoothstep(.16, .38, off_axis);
		float dither = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(.06711, .00584))));
		if (dist < sightline * (10.5 + 2.5 * dither)) {
			discard;
		}
	}
	vec3 n = normalize(slope);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= max(dot(w, vec3(1.0)), 0.001);
	float fault = env_noise2(p.xz * 0.044) * 2.7 + env_noise2(p.xz * 0.215) * 0.55;
	vec3 bed = vec3(p.x, p.y - .035 * p.x + .074 * p.z + fault, p.z);
	float grain = relief(bed / vec3(22.0, 14.0, 22.0), w);
	float lamina = env_noise2(vec2(bed.y * 1.7, (p.x + p.z) * .05));
	float stripe = env_noise2(vec2(bed.y * .49 + grain * .47, p.x * .023 - p.z * .015));
	float crust = mix(.70, 1.30, stripe) * (.55 + grain * 1.16 + .20 * lamina);
	vec3 iron = COLOR.rgb * crust;
	// Keep the lip hard and the planes weathered, even as the seams disappear in the distance.
	float height = grain * .14 + stripe * .095 + lamina * .02;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 coarse = normalize(cross(dx, dy));
	vec3 facet = faceforward(coarse, -VIEW, coarse);
	vec3 plane = normalize(mix(NORMAL, facet, .56));
	vec3 fine = normalize(dx) * dFdx(height) + normalize(dy) * dFdy(height);
	NORMAL = normalize(plane - fine * (1.0 - smoothstep(32.0, 120.0, dist)));
	ALBEDO = iron;
	ROUGHNESS = .94;
	// UV carries amber cage light and the colder spill from the excavated drive.
	// Keep unlit rock deep in mine shadow so practical lamps and shafts carve real depth.
	vec3 pools = UV.x * vec3(1.52, .76, .24) + UV.y * vec3(.08, .58, 1.28);
	EMISSION = iron * (pools + vec3(.026, .022, .030) * (.45 + .55 * n.y));
}
