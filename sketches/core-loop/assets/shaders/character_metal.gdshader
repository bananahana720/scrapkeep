shader_type spatial;
stencil_mode write, compare_always, 128;

// Everything hammered, cast or sewn onto a pilot's ball. COLOR is the coat and its kind:
// 0 paint on steel, 1/8 bare steel, 2/8 brass and copper, 3/8 glaze, 4/8 leather, 5/8 a burning bulb.
// UV.x is how far an edge sticks out, UV.y the open sky.

#include "res://assets/shaders/character_surface.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 1.15;
uniform float wear : hint_range(0.0, 1.0) = 0.5;
uniform vec4 dust : source_color = vec4(0.62, 0.43, 0.29, 0.30);
uniform vec3 lamp_at = vec3(0.0, 0.865, 0.02);
uniform vec3 lamp = vec3(0.0);
// What stands outside the shell never crosses its opening: the middle of the ball in the world, and the shell's radius (0: never cut).
uniform vec3 middle = vec3(0.0);
uniform float sight = 0.0;
// The hubs and struts inside the shell are never cut in two: seen along the axle, the near side of them is left out whole.
uniform bool by_side = false;

varying vec3 at;
varying vec3 facing;
varying vec3 lamplight;
varying vec3 from_middle;
varying flat vec3 eye_way;
varying float near_side;
varying flat float kind;

void vertex() {
	at = VERTEX;
	facing = NORMAL;
	kind = floor(COLOR.a * 8.0 + 0.5);
	from_middle = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - middle;
	eye_way = normalize(CAMERA_POSITION_WORLD - middle);
	near_side = abs(VERTEX.x) > 0.35 ? sign(VERTEX.x) * dot(eye_way, normalize(MODEL_MATRIX[0].xyz)) : 0.0;
	lamplight = chr_lamp(VERTEX, NORMAL, lamp_at, lamp);
}

void fragment() {
	if (sight > 0.0 && !IN_SHADOW_PASS && (by_side ? near_side > 0.62 : chr_facing(from_middle, eye_way, sight) > CHR_OPENING)) {
		discard;
	}
	vec3 w = pow(abs(facing), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = at * scale;
	vec3 d = texture(detail, p.zy).rgb * w.x + texture(detail, p.xz + 0.37).rgb * w.y + texture(detail, p.xy + 0.71).rgb * w.z;
	vec2 bump = (texture(detail_normal, p.zy).rg * w.x + texture(detail_normal, p.xz + 0.37).rg * w.y + texture(detail_normal, p.xy + 0.71).rg * w.z) * 2.0 - 1.0;
	float fine = texture(detail, (p.zy + p.xx * 0.3) * 4.3).g;
	float edge = UV.x;
	float sky = UV.y;
	float rubbed = smoothstep(0.62 - wear * 0.42, 0.74 - wear * 0.30, edge * 0.85 + (d.g - 0.5) * 0.9 + (fine - 0.5) * 0.7);
	float rust = smoothstep(0.42, 0.75, d.r * (1.25 - sky * 0.75)) * wear;
	vec3 coat = COLOR.rgb;
	vec3 bare = vec3(0.45, 0.35, 0.255);
	vec3 stain = mix(vec3(0.115, 0.045, 0.018), vec3(0.25, 0.10, 0.032), fine);
	float metal = 0.0;
	float rough = 0.5;
	vec3 c = coat * (0.80 + 0.40 * d.g);
	if (kind < 0.5) {
		c = mix(c, coat * 1.35 + 0.03, smoothstep(0.5, 0.9, d.b) * 0.25);
		c = mix(c, stain, rust * 0.8);
		c = mix(c, bare, rubbed);
		metal = rubbed * 0.9;
		rough = mix(0.42 + 0.30 * d.b, 0.34, rubbed) + rust * 0.25;
	} else if (kind < 1.5) {
		c = mix(c * 1.1, coat * 2.4 + 0.02, rubbed);
		c = mix(c, stain, rust * 0.85 * (1.0 - rubbed));
		metal = 0.85 - rust * 0.75 * (1.0 - rubbed);
		rough = mix(0.36 + 0.30 * d.b, 0.24, rubbed) + rust * 0.30;
	} else if (kind < 2.5) {
		c = mix(c, vec3(0.10, 0.065, 0.03), smoothstep(0.75, 0.25, sky) * 0.7 + rust * 0.35);
		c = mix(c, coat * 1.5 + 0.04, rubbed * 0.8);
		metal = 0.95;
		rough = mix(0.30 + 0.30 * d.b, 0.18, rubbed);
	} else if (kind < 3.5) {
		c *= 0.85 + 0.3 * fine;
		rough = 0.10 + 0.12 * d.b;
	} else {
		c = mix(c, coat * 2.1 + 0.02, rubbed * 0.55);
		c *= 0.70 + 0.55 * fine;
		rough = 0.50 + 0.22 * d.b - rubbed * 0.12;
	}
	float settled = smoothstep(0.35, 0.95, (1.0 - sky) * 0.9 + d.b * 0.45) * dust.a;
	ALBEDO = mix(c, dust.rgb, settled) * mix(0.55, 1.0, sky);
	EMISSION = kind > 4.5 ? coat * (1.0 + 4.0 * lamp) : ALBEDO * lamplight * sky;
	METALLIC = metal * (1.0 - settled);
	ROUGHNESS = clamp(mix(rough, 0.9, settled), 0.06, 1.0);
	SPECULAR = 0.5;
	AO = sky;
	AO_LIGHT_AFFECT = 0.15;
	vec3 side = normalize(dFdx(VERTEX));
	vec3 up = cross(NORMAL, side);
	NORMAL = normalize(NORMAL + (side * bump.x + up * bump.y) * 0.35);
}
