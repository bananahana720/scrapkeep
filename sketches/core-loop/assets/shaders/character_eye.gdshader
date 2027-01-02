shader_type spatial;
stencil_mode write, compare_always, 128;

#include "res://assets/shaders/character_surface.gdshaderinc"

uniform vec3 iris_pale : source_color = vec3(1.0, 0.64, 0.14);
uniform vec3 iris_deep : source_color = vec3(0.50, 0.21, 0.04);
uniform vec3 eye_white : source_color = vec3(0.97, 0.88, 0.73);
uniform float iris_size = 0.80;
uniform vec2 pupil_size = vec2(0.29, 0.34);
// 0: an iris with fibres, 1: one painted in three flat tones.
uniform float painted = 0.0;
// Where the eye looks, radians right and up.
uniform vec2 gaze = vec2(0.0);
// The lamp behind the camera, seen once in each eye: where on the eyeball, and how large.
uniform vec3 glint = vec3(-0.12, 0.17, 0.085);
uniform vec3 lamp_at = vec3(0.0, 0.865, 0.02);
uniform vec3 lamp = vec3(0.0);
uniform vec3 front_at = vec3(0.0, 0.77, -0.36);
uniform vec3 front = vec3(0.0);
uniform vec3 middle = vec3(0.0);
uniform float reach = 0.0;

varying vec3 lamplight;

void vertex() {
	VERTEX = chr_inside(VERTEX, MODEL_MATRIX, middle, reach);
	lamplight = chr_lamp(VERTEX, NORMAL, lamp_at, lamp) + chr_lamp(VERTEX, NORMAL, front_at, front);
}

void fragment() {
	vec2 p = (UV - 0.5) * PI * vec2(1.0, -1.0) - gaze;
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec2 ux = dFdx(p), uy = dFdy(p);
	float det = ux.x * uy.y - ux.y * uy.x;
	vec3 t = normalize((dx * uy.y - dy * ux.y) * sign(det) + vec3(1e-6));
	vec3 b = normalize((dy * ux.x - dx * uy.x) * sign(det) + vec3(1e-6));
	float facing = max(dot(NORMAL, VIEW), 0.25);
	ChrEye e = chr_eye(p, vec2(dot(VIEW, t), dot(VIEW, b)) / facing, iris_pale, iris_deep, eye_white, iris_size, pupil_size, painted);
	ALBEDO = e.colour;
	EMISSION = e.colour * lamplight;
	float spark = 1.0 - smoothstep(glint.z * 0.7, glint.z, length(NORMAL.xy - glint.xy));
	ALBEDO = mix(ALBEDO, vec3(1.0), spark);
	EMISSION += vec3(0.55) * spark;
	// The clear front of the eye stands out a little, so its reflection sits apart from the white.
	NORMAL = normalize(NORMAL + (t * p.x + b * p.y) * e.rim * 0.30);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.03;
}
