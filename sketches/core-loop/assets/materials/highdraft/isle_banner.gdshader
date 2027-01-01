shader_type spatial;
render_mode cull_disabled, specular_disabled, fog_disabled;

// The cloth that hangs down the isle's face with the Warden's mark on it: two bowed arms and three red bars, the same
// shape the player's objective carries. UV runs 0 to 1 across and down.
uniform vec3 field : source_color = vec3(0.10, 0.15, 0.24);
uniform vec3 bone : source_color = vec3(0.96, 0.87, 0.68);
uniform vec3 red : source_color = vec3(0.42, 0.20, 0.16);
uniform vec2 size_m = vec2(66.0, 96.0);
uniform vec3 haze : source_color = vec3(0.94, 0.75, 0.56);
uniform float haze_per_m = 0.0002;

// 0 with "Less motion" on: the cloth hangs still (game.gd).
global uniform float cloth_sway;

varying float away_m;

void vertex() {
	float loose = UV.y * UV.y;
	VERTEX += NORMAL * loose * cloth_sway * (sin(TIME * 0.9 + UV.y * 5.0 + UV.x * 2.0) * 2.6 + sin(TIME * 1.9 + UV.x * 7.0) * 0.8);
	away_m = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

float inked(float d, float px) {
	return 1.0 - smoothstep(-px, px, d);
}

void fragment() {
	// A swallow tail.
	if (UV.y > 1.0 - 0.16 * (1.0 - abs(UV.x - 0.5) * 2.0)) {
		discard;
	}
	vec2 m = (UV - vec2(0.5, 0.42)) * size_m;
	float px = max(fwidth(m.x), 0.02);
	float up = clamp(m.y / 25.0, -1.0, 1.0);
	float arm_x = 13.5 + 9.0 * (1.0 - up * up);
	float arms = length(vec2(abs(m.x) - arm_x, max(abs(m.y) - 25.0, 0.0))) - 4.6;
	float bars = 1000.0;
	for (int i = -1; i <= 1; i++) {
		vec2 to_bar = vec2(max(abs(m.x + 5.0) - 7.0, 0.0), m.y - float(i) * 13.0);
		bars = min(bars, length(to_bar) - 3.1);
	}
	float edge = min(UV.x, 1.0 - UV.x) * size_m.x;
	vec3 cloth = field * (0.9 + 0.2 * sin(UV.x * size_m.x * 0.7));
	cloth = mix(cloth, bone, inked(abs(edge - 3.6) - 0.9, px));
	cloth = mix(cloth, bone, inked(arms, px));
	cloth = mix(cloth, red, inked(bars, px));
	float thin = exp(-away_m * haze_per_m);
	ALBEDO = mix(haze, cloth, thin);
	ROUGHNESS = 1.0;
}
