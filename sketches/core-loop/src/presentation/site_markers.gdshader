shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// One smoke plume of site_markers.gd: a quad that turns about its own vertical axis to face the eye, drawing a column of
// smoke that widens and thins as it rises. UV.y is 0 at the top and 1 at the foot (Godot's QuadMesh). site_markers.gd
// sets every uniform from its KINDS row ; near_alpha and seed are each plume's own, and near_alpha follows the eye.
uniform vec4 tint : source_color = vec4(0.92, 0.9, 0.85, 1.0);
uniform float alpha = 0.5;
uniform float near_alpha = 1.0;
// Plume half-width at the foot and at the top, as shares of the quad's half-width.
uniform float foot = 0.12;
uniform float crown = 0.9;
// How far the plume leans and curls (share of the quad's half-width) and how fast the curl travels.
uniform float sway = 0.3;
uniform float sway_hz = 0.2;
// Rise speed in quad heights a second, and the noise grain across and up the plume.
uniform float rise = 0.08;
uniform vec2 grain = vec2(3.0, 6.0);
// Puffs: 0 is one unbroken wisp; above 0, this many puffs stand in the quad at once, with gaps between them.
uniform float puffs = 0.0;
// 0 keeps the puffs evenly spaced; up to 1 bunches them into a stutter that drifts off the beat.
uniform float stutter = 0.0;
uniform float seed = 0.0;
// How dark the plume's rim goes, as a share of its tint (1 is no rim).
uniform float rim_dark = 1.0;
// A fire's light on the plume's foot (the furnace kind): its colour, and in alpha its strength; 0 is none.
uniform vec4 glow : source_color = vec4(0.0);
// How much light falls on the smoke: 1 under the open sky, less under a roof.
uniform float shade = 1.0;

// Whole-number arithmetic, so that two cells always agree about the corner they share. With the usual fract(sin())
// a rounding error can part them, and the smoke shows straight cuts there.
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	return float(((q.x ^ q.y) * 1597334673u) >> 8u) / 16777216.0;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	return noise(p) * 0.56 + noise(p * 2.13 + vec2(4.7, 9.2)) * 0.29 + noise(p * 4.31 + vec2(11.3, 3.1)) * 0.15;
}

void vertex() {
	// Turn about the model's own up axis toward the eye, keeping its scale (BaseMaterial3D's BILLBOARD_FIXED_Y).
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0),
		vec4(0.0, 1.0, 0.0, 0.0),
		vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float up = 1.0 - UV.y;
	float t = TIME + seed * 17.0;
	// Domain-warped rise keeps the column turbulent and connected instead of pinching into beads.
	vec2 drift = vec2(seed * 31.0, -t * rise);
	float warp_x = (fbm(vec2(up * grain.y * 0.55, t * sway_hz * 1.4) + drift) - 0.5) * 0.65;
	float warp_y = (fbm(vec2(up * grain.y * 0.4 + 5.3, (UV.x - 0.5) * grain.x) + drift) - 0.5) * 0.12;
	float lean = sway * up * sin(up * 4.2 - t * sway_hz * 6.2832 + seed * 6.2832) + warp_x * (0.28 + 0.72 * up);
	float x = (UV.x - 0.5) * 2.0 - lean;
	float half_w = mix(foot, crown, pow(up, 0.58));
	float billow_mod = 1.0;
	if (puffs > 0.0) {
		// Gentle rising swells wrapped with turbulence so signal smoke breathes without separating into discs.
		float phase = (up + warp_y) * max(puffs * 0.5, 1.0) - t * rise * max(puffs * 0.5, 1.0);
		phase += stutter * 0.28 * sin(phase * 1.7 + t * 0.6);
		float swell = 0.5 + 0.5 * sin(phase * 6.28318);
		half_w *= mix(0.84, 1.12, swell);
		billow_mod = mix(0.76, 1.06, swell);
	}
	vec2 p = vec2(x * grain.x, (up + warp_y - t * rise) * grain.y) + seed * 31.0;
	float wisp = fbm(p);
	float core_billow = fbm(p * 0.68 + vec2(2.1, 6.4));
	// Soft billowing edge and interior wisps so the plume reads as translucent smoke at 30, 150, and 500 m.
	float edge = abs(x) + (wisp - 0.5) * half_w * 0.95;
	float shape = 1.0 - smoothstep(half_w * 0.12, half_w * 1.12, edge);
	float density = shape * mix(0.55, 1.05, core_billow * 0.65 + wisp * 0.35) * billow_mod;
	// Never a hard side: the smoke thins out cleanly before the quad's own edges.
	density *= 1.0 - smoothstep(0.72, 0.98, abs(UV.x - 0.5) * 2.0);
	float ends = smoothstep(0.0, 0.09, up) * pow(1.0 - up, 1.25);
	// Light from one side with gentle cooling aloft so volume reads against bright and dark skies.
	float side = smoothstep(-half_w, half_w, x + (wisp - 0.5) * 0.45);
	float rim = smoothstep(half_w * 0.32, half_w * 1.05, edge);
	vec3 base_col = tint.rgb * mix(0.92, 1.05, up);
	ALBEDO = base_col * mix(0.66, 1.06, side * 0.58 + core_billow * 0.42) * mix(1.0, rim_dark, rim) * shade;
	// The furnace lights the column from below: strongest at the foot, gone a fifth of the way up, with a slow flicker.
	float lit = glow.a * pow(1.0 - up, 8.0) * (0.85 + 0.15 * sin(t * 2.3 + wisp * 6.0));
	ALBEDO = mix(ALBEDO, glow.rgb * 1.3, clamp(lit, 0.0, 1.0));
	ALPHA = clamp(density * ends * alpha * near_alpha, 0.0, 0.92);
}
