shader_type spatial;

#include "res://assets/shaders/character_surface.gdshaderinc"

uniform vec3 iris_pale : source_color = vec3(0.95, 0.66, 0.22);
uniform vec3 iris_deep : source_color = vec3(0.42, 0.19, 0.05);
uniform vec3 eye_white : source_color = vec3(0.23, 0.15, 0.10);
uniform float iris_size = 1.02;
uniform vec2 pupil_size = vec2(0.17, 0.46);
// Where the eye looks, radians right and up.
uniform vec2 gaze = vec2(0.0);

void fragment() {
	vec2 p = (UV - 0.5) * PI * vec2(1.0, -1.0) - gaze;
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec2 ux = dFdx(p), uy = dFdy(p);
	float det = ux.x * uy.y - ux.y * uy.x;
	vec3 t = normalize((dx * uy.y - dy * ux.y) * sign(det) + vec3(1e-6));
	vec3 b = normalize((dy * ux.x - dx * uy.x) * sign(det) + vec3(1e-6));
	float facing = max(dot(NORMAL, VIEW), 0.25);
	ChrEye e = chr_eye(p, vec2(dot(VIEW, t), dot(VIEW, b)) / facing, iris_pale, iris_deep, eye_white, iris_size, pupil_size);
	ALBEDO = e.colour;
	// The clear front of the eye stands out a little, so its reflection sits apart from the white.
	NORMAL = normalize(NORMAL + (t * p.x + b * p.y) * e.rim * 0.30);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.03;
}
