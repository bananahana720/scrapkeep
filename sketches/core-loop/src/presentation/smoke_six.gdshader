shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, world_vertex_coords, fog_disabled;

// The simulated column: two flipbook textures hold it lit from six sides, and each sun or fire
// picks its share of those six by where it stands. It takes its own cool haze with distance: the
// parks' warm ground fog would paint the whole column red.

uniform sampler2D lit_a : filter_linear_mipmap, repeat_disable; // right, top, back, opacity
uniform sampler2D lit_b : filter_linear_mipmap, repeat_disable; // left, bottom, front
// Cool of neutral: under the parks' low warm sun these come out grey-brown, not rust.
uniform vec3 body : source_color = vec3(0.37, 0.41, 0.47);
uniform vec3 foot : source_color = vec3(0.17, 0.19, 0.22);
uniform vec3 crown : source_color = vec3(0.62, 0.69, 0.78);
uniform vec3 haze : source_color = vec3(0.62, 0.69, 0.74);
uniform vec3 fire : source_color = vec3(1.0, 0.45, 0.1);
uniform float heat = 0.0;
uniform float density = 1.0;
uniform float frames = 64.0;
uniform float columns = 8.0;
uniform float rate = 12.0;
uniform float clock = 0.0;
uniform vec2 size = vec2(210.0, 480.0);
uniform vec3 wind = vec3(-120.0, 0.0, -25.0);
uniform float seed = 0.0;
uniform float mirror = 1.0;

varying vec3 right_dir;
varying vec3 up_dir;
varying vec3 face_dir;
varying vec3 rtb;
varying vec3 lbf;
varying float rise;
varying float away;

void vertex() {
	// A card that stands upright, turns to the eye about its own axis and leans with the wind.
	vec3 foot_at = MODEL_MATRIX[3].xyz;
	vec2 to_eye = INV_VIEW_MATRIX[3].xz - foot_at.xz;
	vec3 face = normalize(vec3(to_eye.x, 0.0, to_eye.y));
	vec3 right = vec3(face.z, 0.0, -face.x);
	rise = 1.0 - UV.y;
	float lean = pow(rise, 1.7);
	VERTEX = foot_at + right * (UV.x - 0.5) * size.x * (1.0 + lean * 0.35) + vec3(0.0, rise * size.y, 0.0)
			+ wind * lean;
	away = length(to_eye);
	right_dir = mat3(VIEW_MATRIX) * right;
	up_dir = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	face_dir = mat3(VIEW_MATRIX) * face;
	NORMAL = face;
}

vec2 cell(float frame, vec2 on_card) {
	float rows = ceil(frames / columns);
	vec2 uv = vec2(mirror < 0.0 ? 1.0 - on_card.x : on_card.x, on_card.y);
	return (uv + vec2(mod(frame, columns), floor(frame / columns))) / vec2(columns, rows);
}

void fragment() {
	float at = mod(clock * rate + seed * frames, frames);
	float first = floor(at);
	float share = fract(at);
	float next = mod(first + 1.0, frames);
	vec4 a = mix(texture(lit_a, cell(first, UV)), texture(lit_a, cell(next, UV)), share);
	vec3 b = mix(texture(lit_b, cell(first, UV)).rgb, texture(lit_b, cell(next, UV)).rgb, share);
	rtb = mirror < 0.0 ? vec3(b.r, a.g, a.b) : a.rgb;
	lbf = mirror < 0.0 ? vec3(a.r, b.g, b.b) : b;
	vec3 tone = mix(mix(foot, body, smoothstep(0.02, 0.3, rise)), crown, smoothstep(0.45, 1.0, rise));
	float far = smoothstep(250.0, 1800.0, away) * 0.5;
	ALBEDO = tone * (1.0 - far);
	// The open sky reaches the thin outer smoke more than its buried core.
	AO = dot(rtb + lbf, vec3(1.0 / 6.0));
	AO_LIGHT_AFFECT = 0.0;
	// Firelight reaches only the underside of the lowest billows.
	// Strongest low down and in the thick of the foot, so it has no edge of its own.
	float glow = (1.0 - smoothstep(0.0, 0.07, rise)) * smoothstep(0.0, 0.035, rise) * a.a * a.a;
	EMISSION = fire * heat * glow * (1.0 - a.g) * 0.7 + haze * far * 0.55;
	ALPHA = clamp(a.a * density, 0.0, 1.0) * (1.0 - smoothstep(0.86, 1.0, rise)) * smoothstep(0.0, 0.03, rise);
}

void light() {
	vec3 w = normalize(vec3(dot(LIGHT, right_dir), dot(LIGHT, up_dir), dot(LIGHT, face_dir)));
	float lit = (w.x > 0.0 ? rtb.x : lbf.x) * w.x * w.x
			+ (w.y > 0.0 ? rtb.y : lbf.y) * w.y * w.y
			+ (w.z > 0.0 ? lbf.z : rtb.z) * w.z * w.z;
	DIFFUSE_LIGHT += lit * ATTENUATION * LIGHT_COLOR / PI;
}
