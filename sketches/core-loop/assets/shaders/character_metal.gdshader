shader_type spatial;

// Everything hammered, cast or sewn onto a pilot's ball. COLOR is the coat and its kind:
// 0 paint on steel, 0.25 bare steel, 0.5 brass and copper, 0.75 glaze, 1 leather.
// UV.x is how far an edge sticks out, UV.y the open sky. UV2.x - 1 is the petal, UV2.y = 1 swings with it.

#include "res://assets/shaders/character_surface.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 1.15;
uniform float wear : hint_range(0.0, 1.0) = 0.5;
uniform vec4 dust : source_color = vec4(0.62, 0.43, 0.29, 0.30);
// How far the petals stand open, 0..1, for the right and the left side, and one petal that opens alone.
uniform vec2 open = vec2(0.0);
uniform vec2 lone = vec2(-1.0, 0.0);

varying vec3 at;
varying vec3 facing;
varying flat float kind;

const float HINGE_X = 0.500;
const float HINGE_R = 0.868;
const float PETALS = 8.0;

mat3 chr_turn(vec3 axis, float a) {
	float c = cos(a), s = sin(a);
	vec3 t = axis * (1.0 - c);
	return mat3(vec3(c) * vec3(1.0, 0.0, 0.0) + t * axis.x + s * vec3(0.0, axis.z, -axis.y),
		vec3(0.0, c, 0.0) + t * axis.y + s * vec3(-axis.z, 0.0, axis.x),
		vec3(0.0, 0.0, c) + t * axis.z + s * vec3(axis.y, -axis.x, 0.0));
}

void vertex() {
	at = VERTEX;
	facing = NORMAL;
	kind = floor(COLOR.a * 4.0 + 0.5);
	if (UV2.y > 0.5) {
		float n = floor(UV2.x - 0.5);
		float side = n < PETALS ? 1.0 : -1.0;
		float a = TAU * (mod(n, PETALS) + 0.5) / PETALS;
		// Model space is Y up and -Z ahead; the petals were laid out with Z up and Y ahead.
		vec3 out_way = vec3(0.0, sin(a), -cos(a));
		vec3 axis = normalize(cross(out_way, vec3(side, 0.0, 0.0)));
		float swing = (side > 0.0 ? open.x : open.y) + (abs(lone.x - n) < 0.5 ? lone.y : 0.0);
		mat3 turn = chr_turn(axis, -swing * 1.35);
		vec3 pin = vec3(side * HINGE_X, 0.0, 0.0) + out_way * HINGE_R;
		VERTEX = pin + turn * (VERTEX - pin);
		NORMAL = turn * NORMAL;
	}
}

void fragment() {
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
	vec3 bare = vec3(0.40, 0.385, 0.36);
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
		c = mix(c * 1.1, bare * 1.35, rubbed);
		c = mix(c, stain, rust * 0.85 * (1.0 - rubbed));
		metal = 0.95 - rust * 0.75 * (1.0 - rubbed);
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
	float settled = smoothstep(0.35, 0.95, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.0 + (1.0 - sky) * 0.9 + d.b * 0.45) * dust.a;
	ALBEDO = mix(c, dust.rgb, settled) * mix(0.55, 1.0, sky);
	METALLIC = metal * (1.0 - settled);
	ROUGHNESS = clamp(mix(rough, 0.9, settled), 0.06, 1.0);
	SPECULAR = 0.5;
	AO = sky;
	AO_LIGHT_AFFECT = 0.15;
	vec3 side = normalize(dFdx(VERTEX));
	vec3 up = cross(NORMAL, side);
	NORMAL = normalize(NORMAL + (side * bump.x + up * bump.y) * 0.35);
}
