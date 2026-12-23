shader_type spatial;

// Everything hammered, cast or sewn onto a pilot's ball. COLOR is the coat and its kind:
// 0 paint on steel, 1/8 bare steel, 2/8 brass and copper, 3/8 glaze, 4/8 leather, 5/8 a burning bulb, 6/8 a wheel, 7/8 a raised bar on it.
// UV.x is how far an edge sticks out, UV.y the open sky. UV2.x - 1 is the cowl door, UV2.y = 1 swings with it.

#include "res://assets/shaders/character_surface.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 1.15;
uniform float wear : hint_range(0.0, 1.0) = 0.5;
uniform vec4 dust : source_color = vec4(0.62, 0.43, 0.29, 0.30);
// The cowl doors: a point on each hinge, its axis, and how far it stands open, 0..1.
uniform vec3 door_pin[10];
uniform vec3 door_axis[10];
uniform float door[10];
uniform vec3 lamp_at = vec3(0.0, 0.865, 0.02);
uniform vec3 lamp = vec3(0.0);
// How far a wheel turns while the eye holds one picture, in radians; the sign is the way it turns.
uniform float smear = 0.0;

varying vec3 at;
varying vec3 facing;
varying vec3 lamplight;
varying flat float kind;

const float SWING = 1.25;
// The dark places on a pale wheel: middle and half length, as in ball.py.
const vec2 DARKS[4] = { vec2(-1.2217, 0.0314), vec2(0.1396, 0.0314), vec2(2.1817, 0.5934), vec2(3.7525, 0.0314) };
const float BAR_HIGH = 0.024;
const vec3 TYRE = vec3(0.036, 0.029, 0.024);
const vec3 PLATE = vec3(0.86, 0.77, 0.58);

vec3 swing(vec3 p, vec3 axis, float a) {
	return p * cos(a) + cross(axis, p) * sin(a) + axis * dot(axis, p) * (1.0 - cos(a));
}

// How much of the dark passed this place while the picture was held, the newest moment counting most:
// a sharp front, a fading tail, and at no speed a wheel that seems to turn backwards.
float dark_cover(float around) {
	float way = smear < 0.0 ? -1.0 : 1.0;
	float held = max(abs(smear), 0.015);
	float cover = 0.0;
	for (int i = 0; i < 4; i++) {
		float mid = mod(way * (DARKS[i].x - around) + PI, TAU) - PI;
		vec2 span = clamp(vec2(mid - DARKS[i].y, mid + DARKS[i].y) / held, 0.0, 1.0);
		span *= 2.0 - span;
		cover += span.y - span.x;
	}
	return cover;
}

void vertex() {
	at = VERTEX;
	facing = NORMAL;
	kind = floor(COLOR.a * 8.0 + 0.5);
	if (kind > 6.5) {
		// Bars at speed would seem to stand still or run backwards: they sink into the tread before that.
		VERTEX.yz -= normalize(VERTEX.yz) * BAR_HIGH * smoothstep(0.10, 0.40, abs(smear));
	}
	if (UV2.y > 0.5) {
		int n = clamp(int(UV2.x - 0.5), 0, 9);
		float a = door[n] * SWING;
		VERTEX = door_pin[n] + swing(VERTEX - door_pin[n], door_axis[n], a);
		NORMAL = swing(NORMAL, door_axis[n], a);
	}
	lamplight = chr_lamp(VERTEX, NORMAL, lamp_at, lamp);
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
	if (kind > 5.5) {
		float blur = clamp(abs(smear) * 4.0, 0.0, 1.0);
		coat = mix(PLATE, TYRE, clamp(dark_cover(atan(at.z, at.y)), 0.0, 1.0));
		d = mix(d, vec3(0.5), blur);
		fine = mix(fine, 0.5, blur);
		rubbed *= 1.0 - blur;
		rust *= 1.0 - blur;
	}
	vec3 bare = vec3(0.43, 0.385, 0.33);
	vec3 stain = mix(vec3(0.115, 0.045, 0.018), vec3(0.25, 0.10, 0.032), fine);
	float metal = 0.0;
	float rough = 0.5;
	vec3 c = coat * (0.80 + 0.40 * d.g);
	if (kind < 0.5 || kind > 5.5) {
		c = mix(c, coat * 1.35 + 0.03, smoothstep(0.5, 0.9, d.b) * 0.25);
		c = mix(c, stain, rust * 0.8);
		c = mix(c, bare, rubbed);
		metal = rubbed * 0.9;
		rough = mix(0.42 + 0.30 * d.b, 0.34, rubbed) + rust * 0.25;
	} else if (kind < 1.5) {
		c = mix(c * 1.1, bare * 1.35, rubbed);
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
	EMISSION = kind > 4.5 && kind < 5.5 ? coat * (1.0 + 4.0 * lamp) : ALBEDO * lamplight * sky;
	METALLIC = metal * (1.0 - settled);
	ROUGHNESS = clamp(mix(rough, 0.9, settled), 0.06, 1.0);
	SPECULAR = 0.5;
	AO = sky;
	AO_LIGHT_AFFECT = 0.15;
	vec3 side = normalize(dFdx(VERTEX));
	vec3 up = cross(NORMAL, side);
	NORMAL = normalize(NORMAL + (side * bump.x + up * bump.y) * 0.35);
}
